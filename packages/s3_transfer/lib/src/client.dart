import 'dart:async';
import 'dart:math';

import 'authorization.dart';
import 'authorization_provider.dart';
import 'cancellation.dart';
import 'destination.dart';
import 'encrypted_source.dart';
import 'encryption.dart';
import 'errors.dart';
import 'handle.dart';
import 'models.dart';
import 'source.dart';
import 'transport.dart';

const _minimumMultipartPartSize = 5 * 1024 * 1024;
const _maximumMultipartPartSize = 5 * 1024 * 1024 * 1024;
const _maximumMultipartObjectSize = 5 * 1024 * 1024 * 1024 * 1024;

final class S3TransferClient {
  S3TransferClient({
    TransferTransport? transport,
    this.authorizationProvider,
    this.options = const TransferOptions(),
  }) : transport = transport ?? DartHttpTransferTransport() {
    _transferPermits = _Semaphore(options.maxConcurrentTransfers);
    _requestPermits = _Semaphore(options.maxConcurrentRequests);
  }

  final TransferTransport transport;
  final TransferAuthorizationProvider? authorizationProvider;
  final TransferOptions options;

  bool _closed = false;
  final Set<DirectTransferHandle> _activeHandles = <DirectTransferHandle>{};
  late final _Semaphore _transferPermits;
  late final _Semaphore _requestPermits;

  TransferHandle upload({
    required TransferSource source,
    PresignedTransferRequest? authorization,
    required String objectId,
    TransferPriority priority = TransferPriority.normal,
    String? contentType,
    TransferEncryptionAlgorithm encryption = TransferEncryptionAlgorithm.none,
  }) {
    _ensureOpen();
    if (authorization != null &&
        encryption == TransferEncryptionAlgorithm.aes256Gcm) {
      throw const S3TransferConfigurationException(
        'AES-GCM upload requires backend encryption authorization',
      );
    }
    late final DirectTransferHandle handle;
    handle = DirectTransferHandle(
      _newTransferId(),
      priority,
      source.isReplayable,
      () async {
        final permit = await _transferPermits.acquire(
          handle.cancellationToken,
          priority: priority,
        );
        try {
          if (authorization != null) {
            return await _uploadSingle(handle, source, authorization, objectId);
          }
          final provider = authorizationProvider;
          if (provider == null) {
            throw const S3TransferConfigurationException(
              'upload requires a presigned request or authorization provider',
            );
          }
          if (source.length == null && !source.isReplayable) {
            throw const S3TransferConfigurationException(
              'unknown-length one-shot uploads cannot be retried safely',
            );
          }
          final initialization = await _providerRequest(
            handle,
            () => provider.initializeUpload(
              UploadAuthorizationRequest(
                clientTransferId: handle.transferId,
                objectId: objectId,
                size: source.length,
                contentType: contentType,
                encryption: encryption,
                preferredPartSize: options.preferredPartSize,
                maximumPartCount: 10000,
              ),
            ),
          );
          final authorizedEncryption =
              initialization.encryption?.algorithm ??
              TransferEncryptionAlgorithm.none;
          TransferSource? encryptedSource;
          try {
            if (authorizedEncryption != encryption) {
              throw const S3TransferAuthorizationException(
                'backend encryption authorization does not match the upload intent',
              );
            }
            encryptedSource = await _encryptedSource(
              source,
              initialization.encryption,
            );
            if (initialization.strategy == TransferUploadStrategy.singlePut &&
                initialization.singleRequest == null) {
              throw const S3TransferAuthorizationException(
                'single upload authorization has no request',
              );
            }
          } catch (error) {
            if (initialization.strategy == TransferUploadStrategy.multipart &&
                initialization.uploadId != null) {
              try {
                await _providerCleanupRequest(
                  handle,
                  () => provider.abortMultipart(
                    AbortMultipartRequest(
                      transferId: initialization.transferId,
                      objectId: initialization.objectId,
                      uploadId: initialization.uploadId!,
                    ),
                  ),
                );
              } catch (cleanupError) {
                throw S3TransferCleanupException(
                  'encrypted upload preflight failed and abort also failed',
                  cause: '${error.runtimeType}/${cleanupError.runtimeType}',
                );
              }
            }
            rethrow;
          }
          final encrypted =
              initialization.encryption?.algorithm ==
              TransferEncryptionAlgorithm.aes256Gcm;
          switch (initialization.strategy) {
            case TransferUploadStrategy.singlePut:
              final request = initialization.singleRequest!;
              return await _uploadSingle(
                handle,
                encryptedSource,
                request,
                initialization.objectId,
                encrypted: encrypted,
                completeSinglePut: initialization.completeSinglePut,
              );
            case TransferUploadStrategy.multipart:
              return await _uploadMultipart(
                handle,
                provider,
                encryptedSource,
                initialization,
                encrypted: encrypted,
              );
          }
        } finally {
          permit.release();
        }
      },
    );
    handle.start();
    _trackHandle(handle);
    return handle;
  }

  TransferHandle download({
    PresignedTransferRequest? authorization,
    required TransferDestination destination,
    required String objectId,
    TransferPriority priority = TransferPriority.normal,
    TransferEncryptionAuthorization? encryption,
  }) {
    _ensureOpen();
    late final DirectTransferHandle handle;
    handle = DirectTransferHandle(_newTransferId(), priority, true, () async {
      final transferPermit = await _transferPermits.acquire(
        handle.cancellationToken,
        priority: priority,
      );
      try {
        int? totalBytes;
        var received = 0;
        var networkReceived = 0;
        var resolvedAuthorization = authorization;
        var resolvedEncryption = encryption;
        var resolvedObjectId = objectId;
        var resolvedTransferId = handle.transferId;
        if (resolvedAuthorization == null) {
          final provider = authorizationProvider;
          if (provider is! TransferDownloadAuthorizationProvider) {
            throw const S3TransferConfigurationException(
              'download requires a presigned request or download authorization provider',
            );
          }
          final downloadProvider =
              provider as TransferDownloadAuthorizationProvider;
          final backendAuthorization = await _providerRequest(
            handle,
            () => downloadProvider.authorizeDownload(
              DownloadAuthorizationRequest(
                clientTransferId: handle.transferId,
                objectId: objectId,
              ),
            ),
          );
          if (encryption != null &&
              (backendAuthorization.encryption == null ||
                  !_sameEncryption(
                    encryption,
                    backendAuthorization.encryption!,
                  ))) {
            throw const S3TransferAuthorizationException(
              'backend download encryption authorization conflicts with caller intent',
            );
          }
          resolvedAuthorization = backendAuthorization.request;
          resolvedEncryption = backendAuthorization.encryption;
          resolvedObjectId = backendAuthorization.objectId;
          resolvedTransferId = backendAuthorization.transferId;
        }

        final permitted = await _getWithRetry(
          handle,
          resolvedAuthorization,
          onProgress: (bytes) {
            networkReceived = bytes;
            handle._emitProgress(
              TransferProgress(
                processedBytes: received,
                networkBytes: bytes,
                totalBytes: totalBytes,
              ),
            );
          },
        );
        try {
          final response = permitted.response;
          totalBytes = response.contentLength;
          TransferSink? sink;
          try {
            sink = await destination.open();
            Stream<List<int>> plaintext = response.body;
            if (resolvedEncryption != null) {
              plaintext = decryptStream(
                response.body,
                key: resolvedEncryption.key,
                expectedContextId: resolvedEncryption.contextId,
                maxPlaintextBytes:
                    BigInt.from(response.contentLength ?? 0) > BigInt.zero
                    ? BigInt.from(response.contentLength!)
                    : (BigInt.one << 64) - BigInt.one,
              );
            }
            await for (final chunk in plaintext) {
              try {
                await sink.add(chunk);
              } catch (error, stackTrace) {
                throw S3TransferDestinationException(
                  'could not write downloaded bytes',
                  cause: error.runtimeType.toString(),
                  stackTrace: stackTrace,
                );
              }
              received += chunk.length;
              handle._emitProgress(
                TransferProgress(
                  processedBytes: received,
                  networkBytes: received,
                  totalBytes: response.contentLength,
                ),
              );
            }
            handle.cancellationToken.throwIfCancelled();
            if (response.contentLength != null &&
                networkReceived != response.contentLength) {
              throw S3TransferDestinationException(
                'download length did not match the presigned response',
              );
            }
            handle._beginCommit();
            try {
              await sink.commit();
            } catch (error, stackTrace) {
              throw S3TransferDestinationException(
                'could not commit downloaded bytes',
                cause: error.runtimeType.toString(),
                stackTrace: stackTrace,
              );
            }
          } catch (error, stackTrace) {
            if (sink == null && error is! S3TransferException) {
              throw S3TransferDestinationException(
                'could not open download destination',
                cause: error.runtimeType.toString(),
                stackTrace: stackTrace,
              );
            }
            final failure = error is EncryptionException
                ? S3TransferEncryptionException(
                    'download decryption failed',
                    cause: error.runtimeType.toString(),
                    stackTrace: stackTrace,
                  )
                : error;
            try {
              await sink?.abort();
            } catch (cleanupError) {
              throw S3TransferDestinationException(
                'download failed and destination cleanup also failed',
                cause:
                    '${error.runtimeType.toString()}/${cleanupError.runtimeType.toString()}',
                stackTrace: stackTrace,
              );
            }
            Error.throwWithStackTrace(failure, stackTrace);
          }
          handle._emitProgress(
            TransferProgress(
              processedBytes: received,
              networkBytes: networkReceived,
              committedBytes: received,
              totalBytes: response.contentLength,
            ),
          );
          return TransferResult(
            transferId: resolvedTransferId,
            direction: TransferDirection.download,
            objectId: resolvedObjectId,
            bytesTransferred: received,
            encrypted: resolvedEncryption != null,
            etag: response.headers['etag'],
          );
        } finally {
          permitted.permit.release();
        }
      } finally {
        transferPermit.release();
      }
    });
    handle.start();
    _trackHandle(handle);
    return handle;
  }

  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    final handles = _activeHandles.toList(growable: false);
    await Future.wait(handles.map((handle) => handle.cancel()));
    await Future.wait(handles.map((handle) => handle.settled));
    transport.close();
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('transfer client is closed');
    }
  }

  void _trackHandle(DirectTransferHandle handle) {
    _activeHandles.add(handle);
    unawaited(
      handle.result.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
    unawaited(
      handle.settled.whenComplete(() {
        _activeHandles.remove(handle);
      }),
    );
  }

  Future<TransferResult> _uploadSingle(
    DirectTransferHandle handle,
    TransferSource source,
    PresignedTransferRequest authorization,
    String objectId, {
    bool encrypted = false,
    Future<void> Function()? completeSinglePut,
  }) async {
    final response = await _putWithRetry(
      handle,
      authorization,
      source,
      onProgress: (bytes) {
        handle._emitProgress(
          TransferProgress(
            processedBytes: min(bytes, source.length ?? bytes),
            networkBytes: bytes,
            totalBytes: source.length,
            retryCount: handle.retryCount,
          ),
        );
      },
    );
    handle._beginCommit();
    if (completeSinglePut != null) {
      handle._emitState(TransferState.finalizing);
      await _providerRequest(handle, completeSinglePut);
    }
    final total = source.length ?? response.networkBytes;
    handle._emitProgress(
      TransferProgress(
        processedBytes: total,
        networkBytes: response.networkBytes,
        committedBytes: total,
        totalBytes: source.length,
        retryCount: handle.retryCount,
      ),
    );
    return TransferResult(
      transferId: handle.transferId,
      direction: TransferDirection.upload,
      objectId: objectId,
      bytesTransferred: total,
      encrypted: encrypted,
      etag: response.etag,
    );
  }

  Future<TransferResult> _uploadMultipart(
    DirectTransferHandle handle,
    TransferAuthorizationProvider provider,
    TransferSource source,
    UploadInitialization initialization, {
    bool encrypted = false,
  }) async {
    final uploadId = initialization.uploadId;
    final partSize = initialization.partSize;
    final maximumPartCount = initialization.maximumPartCount;
    final totalSize = source.length;
    try {
      if (uploadId == null ||
          partSize == null ||
          maximumPartCount == null ||
          totalSize == null ||
          totalSize <= 0 ||
          partSize <= 0 ||
          partSize < _minimumMultipartPartSize ||
          partSize > _maximumMultipartPartSize ||
          maximumPartCount <= 0 ||
          maximumPartCount > 10000 ||
          totalSize > _maximumMultipartObjectSize) {
        throw const S3TransferAuthorizationException(
          'multipart upload authorization is incomplete',
        );
      }
      if (!source.isReplayable) {
        throw const S3TransferConfigurationException(
          'multipart uploads require a replayable source',
        );
      }
      final partCount =
          totalSize ~/ partSize + (totalSize % partSize == 0 ? 0 : 1);
      if (partCount > maximumPartCount) {
        throw const S3TransferConfigurationException(
          'multipart upload exceeds the authorized part count',
        );
      }
      final stagedBytes = source is EncryptedTransferSource ? source.length : 0;
      final mutableBytes = options.maxBufferedBytes - stagedBytes;
      if (mutableBytes < partSize) {
        throw S3TransferCapacityException(
          'multipart staging leaves no configured part-buffer capacity',
        );
      }
      final workerCount = min(
        options.maxConcurrentPartsPerTransfer,
        min(partCount, mutableBytes ~/ partSize),
      );
      if (workerCount < 1) {
        throw S3TransferCapacityException(
          'multipart worker budget is unavailable',
        );
      }

      final authorizations = <int, PresignedUploadPart>{};
      for (final part in initialization.initialParts) {
        _addPartAuthorization(
          authorizations,
          part,
          partCount,
          partSize,
          totalSize,
        );
      }
      final missing = <int>[];
      for (var partNumber = 1; partNumber <= partCount; partNumber++) {
        if (!authorizations.containsKey(partNumber)) {
          missing.add(partNumber);
        }
      }
      for (var offset = 0; offset < missing.length; offset += 1000) {
        final end = min(offset + 1000, missing.length);
        final batch = missing.sublist(offset, end);
        final signed = await _providerRequest(
          handle,
          () => provider.presignParts(
            PresignPartsRequest(
              transferId: initialization.transferId,
              objectId: initialization.objectId,
              uploadId: uploadId,
              partNumbers: batch,
            ),
          ),
        );
        final requested = batch.toSet();
        final received = <int>{};
        for (final part in signed) {
          if (!requested.remove(part.partNumber) ||
              !received.add(part.partNumber)) {
            throw const S3TransferAuthorizationException(
              'provider returned an unexpected or duplicate part capability',
            );
          }
          _addPartAuthorization(
            authorizations,
            part,
            partCount,
            partSize,
            totalSize,
          );
        }
        if (requested.isNotEmpty) {
          throw const S3TransferAuthorizationException(
            'provider omitted requested part capabilities',
          );
        }
      }

      final results = List<UploadedTransferPart?>.filled(partCount, null);
      final networkByPart = List<int>.filled(partCount, 0);
      var nextPart = 0;
      var committedBytes = 0;
      var activeParts = 0;
      Object? firstError;

      Future<void> worker() async {
        while (true) {
          final resultIndex = nextPart++;
          if (resultIndex >= partCount || firstError != null) {
            return;
          }
          final partNumber = resultIndex + 1;
          final authorization = authorizations[partNumber];
          if (authorization == null) {
            firstError ??= const S3TransferAuthorizationException(
              'missing presigned multipart capability',
            );
            return;
          }
          final partOffset = resultIndex * partSize;
          final partLength = min(partSize, totalSize - partOffset);
          final requestLength = authorization.request.contentLength;
          if (requestLength != null && requestLength != partLength) {
            firstError ??= const S3TransferAuthorizationException(
              'presigned part length does not match the source range',
            );
            return;
          }
          try {
            activeParts++;
            final response = await _putWithRetry(
              handle,
              PresignedTransferRequest(
                url: authorization.request.url,
                method: authorization.request.method,
                expiresAt: authorization.request.expiresAt,
                headers: authorization.request.headers,
                contentLength: partLength,
              ),
              source,
              start: partOffset,
              length: partLength,
              onProgress: (bytes) {
                networkByPart[resultIndex] = bytes;
                handle._emitProgress(
                  TransferProgress(
                    processedBytes: committedBytes,
                    networkBytes: networkByPart.fold(0, (sum, value) {
                      return sum + value;
                    }),
                    committedBytes: committedBytes,
                    totalBytes: totalSize,
                    activePartCount: activeParts,
                    retryCount: handle.retryCount,
                  ),
                );
              },
            );
            if (response.successfulBytes != partLength) {
              throw const S3TransferTransportException(
                'uploaded part byte count did not match the source range',
              );
            }
            final etag = response.etag;
            if (etag == null || etag.isEmpty) {
              throw const S3TransferTransportException(
                'multipart upload response omitted an ETag',
              );
            }
            results[resultIndex] = UploadedTransferPart(
              partNumber: partNumber,
              etag: etag,
              size: partLength,
            );
            networkByPart[resultIndex] = response.networkBytes;
            committedBytes += partLength;
          } catch (error) {
            firstError ??= error;
            return;
          } finally {
            activeParts--;
          }
        }
      }

      final workers = List.generate(workerCount, (_) => worker());
      await Future.wait(workers);
      if (firstError != null) {
        Error.throwWithStackTrace(firstError!, StackTrace.current);
      }
      final parts = results.cast<UploadedTransferPart>();
      handle._emitState(TransferState.finalizing);
      final completion = await _completeWithCancellation(
        handle,
        provider,
        MultipartCompleteRequest(
          transferId: initialization.transferId,
          objectId: initialization.objectId,
          uploadId: uploadId,
          parts: parts,
        ),
      );
      handle._emitProgress(
        TransferProgress(
          processedBytes: totalSize,
          networkBytes: networkByPart.fold(0, (sum, value) => sum + value),
          committedBytes: totalSize,
          totalBytes: totalSize,
          retryCount: handle.retryCount,
        ),
      );
      return TransferResult(
        transferId: initialization.transferId,
        direction: TransferDirection.upload,
        objectId: completion.objectId,
        bytesTransferred: totalSize,
        encrypted: encrypted,
        etag: completion.etag,
        versionId: completion.versionId,
      );
    } catch (error) {
      if (uploadId == null) {
        rethrow;
      }
      try {
        await _providerCleanupRequest(
          handle,
          () => provider.abortMultipart(
            AbortMultipartRequest(
              transferId: initialization.transferId,
              objectId: initialization.objectId,
              uploadId: uploadId,
            ),
          ),
        );
      } catch (cleanupError) {
        throw S3TransferCleanupException(
          'multipart transfer failed and abort also failed',
          cause: '${error.runtimeType}/${cleanupError.runtimeType}',
        );
      }
      if (handle.cancellationToken.isCancelled) {
        throw const S3TransferCancelledException();
      }
      rethrow;
    }
  }

  Future<TransferPutResponse> _putWithRetry(
    DirectTransferHandle handle,
    PresignedTransferRequest authorization,
    TransferSource source, {
    int start = 0,
    int? length,
    TransferByteCallback? onProgress,
  }) async {
    var networkBytes = 0;
    for (
      var attempt = 1;
      attempt <= options.retryPolicy.maxAttempts;
      attempt++
    ) {
      var attemptBytes = 0;
      final permit = await _requestPermits.acquire(
        handle.cancellationToken,
        priority: handle.priority,
      );
      try {
        final response = await transport.put(
          authorization,
          source,
          start: start,
          length: length,
          onProgress: (bytes) {
            attemptBytes = bytes;
            onProgress?.call(networkBytes + bytes);
          },
          cancellationToken: handle.cancellationToken,
        );
        networkBytes += response.networkBytes;
        return TransferPutResponse(
          statusCode: response.statusCode,
          networkBytes: networkBytes,
          successfulBytes: response.successfulBytes,
          headers: response.headers,
          etag: response.etag,
        );
      } on S3TransferTransportException catch (error) {
        networkBytes += attemptBytes;
        final canRetry =
            _isRetryable(error) &&
            attempt < options.retryPolicy.maxAttempts &&
            source.isReplayable;
        if (!canRetry) {
          rethrow;
        }
        permit.release();
        handle._recordRetry();
        handle._emitState(TransferState.retrying);
        final delay = error.retryAfter ?? options.retryPolicy.delayFor(attempt);
        await _waitForRetry(handle, delay);
        handle._emitState(TransferState.transferring);
      } finally {
        permit.release();
      }
    }
    throw StateError('retry loop exhausted unexpectedly');
  }

  Future<_PermittedGetResponse> _getWithRetry(
    DirectTransferHandle handle,
    PresignedTransferRequest authorization, {
    TransferByteCallback? onProgress,
  }) async {
    for (
      var attempt = 1;
      attempt <= options.retryPolicy.maxAttempts;
      attempt++
    ) {
      final permit = await _requestPermits.acquire(
        handle.cancellationToken,
        priority: handle.priority,
      );
      var ownershipTransferred = false;
      try {
        final response = await transport.get(
          authorization,
          onProgress: onProgress,
          cancellationToken: handle.cancellationToken,
        );
        ownershipTransferred = true;
        return _PermittedGetResponse(response, permit);
      } on S3TransferTransportException catch (error) {
        if (!_isRetryable(error) ||
            attempt >= options.retryPolicy.maxAttempts) {
          rethrow;
        }

        permit.release();
        handle._recordRetry();
        handle._emitState(TransferState.retrying);
        await _waitForRetry(
          handle,
          error.retryAfter ?? options.retryPolicy.delayFor(attempt),
        );
        handle._emitState(TransferState.transferring);
      } finally {
        if (!ownershipTransferred) {
          permit.release();
        }
      }
    }
    throw StateError('retry loop exhausted unexpectedly');
  }

  Future<TransferSource> _encryptedSource(
    TransferSource source,
    TransferEncryptionAuthorization? authorization,
  ) async {
    if (authorization == null ||
        authorization.algorithm == TransferEncryptionAlgorithm.none) {
      return source;
    }
    return EncryptedTransferSource.stage(
      source,
      EncryptionOptions(
        key: authorization.key,
        contextId: authorization.contextId,
        chunkSize: authorization.chunkSize,
        knownLength: source.length == null ? null : BigInt.from(source.length!),
      ),
      maximumBytes: options.maxBufferedBytes,
    );
  }

  bool _isRetryable(S3TransferTransportException error) {
    final status = error.statusCode;
    return status == 408 || status == 429 || (status != null && status >= 500);
  }

  Future<void> _waitForRetry(
    DirectTransferHandle handle,
    Duration delay,
  ) async {
    final completer = Completer<void>();
    final timer = Timer(delay, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    late final void Function() cancel;
    cancel = () {
      timer.cancel();
      if (!completer.isCompleted) {
        completer.completeError(const S3TransferCancelledException());
      }
    };
    handle.cancellationToken.addListener(cancel);
    try {
      await completer.future;
    } finally {
      timer.cancel();
      handle.cancellationToken.removeListener(cancel);
    }
  }

  Future<T> _providerRequest<T>(
    DirectTransferHandle handle,
    Future<T> Function() operation,
  ) async {
    final permit = await _requestPermits.acquire(
      handle.cancellationToken,
      priority: handle.priority,
    );
    try {
      return await operation();
    } finally {
      permit.release();
    }
  }

  Future<T> _providerCleanupRequest<T>(
    DirectTransferHandle handle,
    Future<T> Function() operation,
  ) async {
    final permit = await _requestPermits.acquire(
      null,
      priority: handle.priority,
    );
    try {
      return await operation();
    } finally {
      permit.release();
    }
  }

  void _addPartAuthorization(
    Map<int, PresignedUploadPart> authorizations,
    PresignedUploadPart authorization,
    int partCount,
    int partSize,
    int totalSize,
  ) {
    final partNumber = authorization.partNumber;
    if (partNumber < 1 || partNumber > partCount) {
      throw const S3TransferAuthorizationException(
        'provider returned an out-of-range multipart part',
      );
    }
    if (authorizations.containsKey(partNumber)) {
      throw const S3TransferAuthorizationException(
        'provider returned a duplicate multipart part',
      );
    }
    final expectedLength = min(
      partSize,
      totalSize - (partNumber - 1) * partSize,
    );
    final authorizedLength = authorization.request.contentLength;
    if (authorizedLength != null && authorizedLength != expectedLength) {
      throw const S3TransferAuthorizationException(
        'provider presigned multipart part with the wrong length',
      );
    }
    authorizations[partNumber] = authorization;
  }

  Future<MultipartCompletion> _completeWithCancellation(
    DirectTransferHandle handle,
    TransferAuthorizationProvider provider,
    MultipartCompleteRequest request,
  ) async {
    handle.cancellationToken.throwIfCancelled();
    final permit = await _requestPermits.acquire(
      handle.cancellationToken,
      priority: handle.priority,
    );
    late final Future<MultipartCompletion> operation;
    try {
      operation = provider.completeMultipart(request);
    } catch (_) {
      permit.release();
      rethrow;
    }
    final completion = Completer<MultipartCompletion?>();
    var cancellationRequested = false;
    late final void Function() cancelListener;
    cancelListener = () {
      cancellationRequested = true;
    };
    handle.cancellationToken.addListener(cancelListener);
    unawaited(
      operation.then<void>(
        (value) {
          permit.release();
          if (!completion.isCompleted) {
            handle._beginCommittedResult();
            completion.complete(value);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          permit.release();
          if (!completion.isCompleted) {
            completion.completeError(
              cancellationRequested
                  ? const S3TransferCancelledException()
                  : error,
              stackTrace,
            );
          }
        },
      ),
    );
    try {
      final result = await completion.future;
      if (result == null) {
        throw const S3TransferCancelledException();
      }
      return result;
    } finally {
      handle.cancellationToken.removeListener(cancelListener);
    }
  }
}

final class _PermittedGetResponse {
  const _PermittedGetResponse(this.response, this.permit);

  final TransferGetResponse response;
  final _SemaphorePermit permit;
}

final class _Semaphore {
  _Semaphore(this._capacity);

  final int _capacity;
  late int _available = _capacity;
  final List<_SemaphoreWaiter> _waiters = <_SemaphoreWaiter>[];

  Future<_SemaphorePermit> acquire(
    TransferCancellationToken? token, {
    TransferPriority priority = TransferPriority.normal,
  }) async {
    token?.throwIfCancelled();
    if (_available > 0 && _waiters.isEmpty) {
      _available--;
      return _SemaphorePermit(this);
    }
    final waiter = _SemaphoreWaiter(priority);
    void cancel() {
      if (waiter.completer.isCompleted) {
        return;
      }
      _waiters.remove(waiter);
      token?.removeListener(cancel);
      waiter.completer.completeError(const S3TransferCancelledException());
    }

    waiter.removeCancellation = () => token?.removeListener(cancel);
    if (token != null) {
      token.addListener(cancel);
    }
    _waiters.add(waiter);
    return waiter.completer.future;
  }

  void _release() {
    while (_waiters.isNotEmpty) {
      var selected = 0;
      for (var index = 1; index < _waiters.length; index++) {
        final currentScore = _priorityScore(_waiters[index]);
        final selectedScore = _priorityScore(_waiters[selected]);
        if (currentScore > selectedScore) {
          selected = index;
        }
      }
      final waiter = _waiters.removeAt(selected);
      if (waiter.completer.isCompleted) {
        continue;
      }
      waiter.removeCancellation();
      waiter.completer.complete(_SemaphorePermit(this));
      return;
    }
    _available++;
  }
}

final class _SemaphoreWaiter {
  _SemaphoreWaiter(this.priority) : enqueuedAt = DateTime.now();

  final TransferPriority priority;
  final DateTime enqueuedAt;
  final Completer<_SemaphorePermit> completer = Completer<_SemaphorePermit>();
  late final void Function() removeCancellation;
}

int _priorityScore(_SemaphoreWaiter waiter) {
  final waitedIntervals =
      DateTime.now().difference(waiter.enqueuedAt).inSeconds ~/ 5;
  return min(2, waiter.priority.index + waitedIntervals);
}

final class _SemaphorePermit {
  _SemaphorePermit(this._semaphore);

  final _Semaphore _semaphore;
  bool _released = false;

  void release() {
    if (_released) {
      return;
    }
    _released = true;
    _semaphore._release();
  }
}

final class DirectTransferHandle implements TransferHandle {
  DirectTransferHandle(
    this.transferId,
    this.priority,
    this.supportsPause,
    this._operation,
  );

  @override
  final String transferId;
  final TransferPriority priority;
  final bool supportsPause;

  final Future<TransferResult> Function() _operation;
  final TransferCancellationToken _terminalCancellationToken =
      TransferCancellationToken();
  TransferCancellationToken _attemptCancellationToken =
      TransferCancellationToken();
  final StreamController<TransferState> _states =
      StreamController<TransferState>.broadcast();
  final StreamController<TransferProgress> _progress =
      StreamController<TransferProgress>.broadcast();
  final StreamController<TransferEvent> _events =
      StreamController<TransferEvent>.broadcast();
  final Completer<TransferResult> _result = Completer<TransferResult>();
  final Completer<void> _settled = Completer<void>();

  TransferState _state = TransferState.queued;
  bool _commitStarted = false;
  int _retryCount = 0;
  bool _pauseRequested = false;
  Completer<void>? _resume;

  TransferCancellationToken get cancellationToken => _attemptCancellationToken;

  @override
  TransferState get state => _state;

  @override
  Stream<TransferState> get states => _states.stream;

  @override
  Stream<TransferProgress> get progress => _progress.stream;

  @override
  Stream<TransferEvent> get events => _events.stream;

  @override
  Future<TransferResult> get result => _result.future;
  Future<void> get settled => _settled.future;
  int get retryCount => _retryCount;

  void start() {
    scheduleMicrotask(() async {
      try {
        var firstAttempt = true;
        while (true) {
          if (_terminalCancellationToken.isCancelled) {
            _fail(const S3TransferCancelledException());
            return;
          }
          _emitState(
            firstAttempt ? TransferState.preparing : TransferState.queued,
          );
          if (_pauseRequested) {
            await _waitForResume();
          }
          _emitState(TransferState.transferring);
          final operationToken = cancellationToken;
          try {
            final result = await _operation();
            if (_terminalCancellationToken.isCancelled && !_commitStarted) {
              throw const S3TransferCancelledException();
            }
            _emitState(TransferState.completed);
            _result.complete(result);
            return;
          } on S3TransferCancelledException catch (error, stackTrace) {
            if (_terminalCancellationToken.isCancelled) {
              _fail(error, stackTrace);
              return;
            }
            if (_pauseRequested) {
              await _waitForResume();
              firstAttempt = false;
              continue;
            }
            if (!identical(operationToken, cancellationToken)) {
              firstAttempt = false;
              continue;
            }
            _fail(error, stackTrace);
            return;
          } catch (error, stackTrace) {
            if (!identical(operationToken, cancellationToken)) {
              firstAttempt = false;
              continue;
            }
            if (_pauseRequested) {
              await _waitForResume();
              firstAttempt = false;
              continue;
            }
            _fail(error, stackTrace);
            return;
          }
        }
      } catch (error, stackTrace) {
        _fail(error, stackTrace);
      } finally {
        await Future.wait([
          _states.close(),
          _progress.close(),
          _events.close(),
        ]);
        if (!_settled.isCompleted) {
          _settled.complete();
        }
      }
    });
  }

  @override
  Future<void> pause() async {
    if (!supportsPause) {
      throw UnsupportedError('one-shot sources cannot be paused and resumed');
    }
    if (_commitStarted ||
        _state == TransferState.completed ||
        _state == TransferState.cancelled ||
        _state == TransferState.failed) {
      return;
    }
    _pauseRequested = true;
    _resume ??= Completer<void>();
    _emitState(TransferState.pausing);
    _attemptCancellationToken.cancel();
  }

  @override
  Future<void> resume() async {
    if (!_pauseRequested) {
      return;
    }
    _pauseRequested = false;
    if (_attemptCancellationToken.isCancelled) {
      _attemptCancellationToken = TransferCancellationToken();
    }
    _resume?.complete();
    _resume = null;
  }

  @override
  Future<void> cancel() async {
    if (_state == TransferState.completed ||
        _state == TransferState.cancelled ||
        _state == TransferState.failed) {
      return;
    }
    if (_commitStarted) {
      return;
    }
    _emitState(TransferState.cancelling);
    _terminalCancellationToken.cancel();
    _attemptCancellationToken.cancel();
    _resume?.complete();
  }

  void _emitProgress(TransferProgress value) {
    if (_state == TransferState.completed ||
        _state == TransferState.cancelled ||
        _state == TransferState.failed) {
      return;
    }
    _progress.add(value);
    _events.add(TransferProgressEvent(transferId, value));
  }

  void _emitState(TransferState value) {
    _state = value;
    if (!_states.isClosed) {
      _states.add(value);
      _events.add(TransferStateEvent(transferId, value));
    }
  }

  void _fail(Object error, [StackTrace? stackTrace]) {
    if (error is S3TransferCleanupException) {
      _emitState(TransferState.failed);
      _result.completeError(error, stackTrace);
      return;
    }
    if (_terminalCancellationToken.isCancelled ||
        error is S3TransferCancelledException) {
      _emitState(TransferState.cancelled);
      _result.completeError(error, stackTrace);
      return;
    }
    _emitState(TransferState.failed);
    if (error is S3TransferException) {
      _result.completeError(error, stackTrace);
      return;
    }
    _result.completeError(
      S3TransferCapacityException(
        'transfer operation failed',
        cause: error.runtimeType.toString(),
        stackTrace: stackTrace,
      ),
      stackTrace,
    );
  }

  void _beginCommit() {
    _terminalCancellationToken.throwIfCancelled();
    _attemptCancellationToken.throwIfCancelled();
    _commitStarted = true;
  }

  void _beginCommittedResult() {
    _commitStarted = true;
  }

  void _recordRetry() {
    _retryCount++;
  }

  Future<void> _waitForResume() async {
    _resume ??= Completer<void>();
    _emitState(TransferState.paused);
    await _resume!.future;
    if (_terminalCancellationToken.isCancelled) {
      throw const S3TransferCancelledException();
    }
    _attemptCancellationToken = TransferCancellationToken();
  }
}

String _newTransferId() {
  final random = Random.secure();
  return List<int>.generate(
    16,
    (_) => random.nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}

bool _sameEncryption(
  TransferEncryptionAuthorization left,
  TransferEncryptionAuthorization right,
) {
  return left.algorithm == right.algorithm &&
      left.chunkSize == right.chunkSize &&
      _sameBytes(left.key, right.key) &&
      _sameBytes(left.contextId, right.contextId);
}

bool _sameBytes(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
