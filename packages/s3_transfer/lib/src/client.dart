import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'authorization.dart';
import 'authorization_provider.dart';
import 'cancellation.dart';
import 'destination.dart';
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
    String? contentType,
    TransferEncryptionAlgorithm encryption = TransferEncryptionAlgorithm.none,
    TransferPriority priority = TransferPriority.normal,
  }) {
    _ensureOpen();
    late final DirectTransferHandle handle;
    handle = DirectTransferHandle(_newTransferId(), () async {
      final permit = await _transferPermits.acquire(handle.cancellationToken);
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
          handle.cancellationToken,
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
        switch (initialization.strategy) {
          case TransferUploadStrategy.singlePut:
            final request = initialization.singleRequest;
            if (request == null) {
              throw const S3TransferAuthorizationException(
                'single upload authorization has no request',
              );
            }
            return await _uploadSingle(
              handle,
              source,
              request,
              initialization.objectId,
            );
          case TransferUploadStrategy.multipart:
            return await _uploadMultipart(
              handle,
              provider,
              source,
              initialization,
            );
        }
      } finally {
        permit.release();
      }
    });
    handle.start();
    _trackHandle(handle);
    return handle;
  }

  TransferHandle download({
    required PresignedTransferRequest authorization,
    required TransferDestination destination,
    required String objectId,
  }) {
    _ensureOpen();
    late final DirectTransferHandle handle;
    handle = DirectTransferHandle(_newTransferId(), () async {
      final transferPermit = await _transferPermits.acquire(
        handle.cancellationToken,
      );
      try {
        final requestPermit = await _requestPermits.acquire(
          handle.cancellationToken,
        );
        try {
          int? totalBytes;
          var received = 0;
          final response = await transport.get(
            authorization,
            onProgress: (bytes) {
              handle._emitProgress(
                TransferProgress(
                  processedBytes: received,
                  networkBytes: bytes,
                  totalBytes: totalBytes,
                ),
              );
            },
            cancellationToken: handle.cancellationToken,
          );
          totalBytes = response.contentLength;
          TransferSink? sink;
          try {
            sink = await destination.open();
            await for (final chunk in response.body) {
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
                received != response.contentLength) {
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
            rethrow;
          }
          handle._emitProgress(
            TransferProgress(
              processedBytes: received,
              networkBytes: received,
              committedBytes: received,
              totalBytes: response.contentLength,
            ),
          );
          return TransferResult(
            transferId: handle.transferId,
            direction: TransferDirection.download,
            objectId: objectId,
            bytesTransferred: received,
            encrypted: false,
            etag: response.headers['etag'],
          );
        } finally {
          requestPermit.release();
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
    String objectId,
  ) async {
    var networkBytes = 0;
    final permit = await _requestPermits.acquire(handle.cancellationToken);
    late final TransferPutResponse response;
    try {
      response = await transport.put(
        authorization,
        source,
        onProgress: (bytes) {
          networkBytes = bytes;
          handle._emitProgress(
            TransferProgress(
              processedBytes: bytes,
              networkBytes: bytes,
              totalBytes: source.length,
            ),
          );
        },
        cancellationToken: handle.cancellationToken,
      );
    } finally {
      permit.release();
    }
    handle._beginCommit();
    final total = source.length ?? networkBytes;
    handle._emitProgress(
      TransferProgress(
        processedBytes: total,
        networkBytes: response.networkBytes,
        committedBytes: total,
        totalBytes: source.length,
      ),
    );
    return TransferResult(
      transferId: handle.transferId,
      direction: TransferDirection.upload,
      objectId: objectId,
      bytesTransferred: total,
      encrypted: false,
      etag: response.etag,
    );
  }

  Future<TransferResult> _uploadMultipart(
    DirectTransferHandle handle,
    TransferAuthorizationProvider provider,
    TransferSource source,
    UploadInitialization initialization,
  ) async {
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
      final workerCount = min(options.maxConcurrentPartsPerTransfer, partCount);
      if (partSize > options.maxBufferedBytes ||
          partSize * workerCount > options.maxBufferedBytes) {
        throw S3TransferCapacityException(
          'multipart part buffers exceed the configured byte budget',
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
          handle.cancellationToken,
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
            final requestPermit = await _requestPermits.acquire(
              handle.cancellationToken,
            );
            late final TransferPutResponse response;
            try {
              response = await transport.put(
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
                    ),
                  );
                },
                cancellationToken: handle.cancellationToken,
              );
            } finally {
              requestPermit.release();
            }
            if (response.networkBytes != partLength) {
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
            networkByPart[resultIndex] = partLength;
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
        ),
      );
      return TransferResult(
        transferId: initialization.transferId,
        direction: TransferDirection.upload,
        objectId: completion.objectId,
        bytesTransferred: totalSize,
        encrypted: false,
        etag: completion.etag,
        versionId: completion.versionId,
      );
    } catch (error) {
      if (uploadId == null) {
        rethrow;
      }
      try {
        await provider.abortMultipart(
          AbortMultipartRequest(
            transferId: initialization.transferId,
            objectId: initialization.objectId,
            uploadId: uploadId,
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

  Future<T> _providerRequest<T>(
    TransferCancellationToken token,
    Future<T> Function() operation,
  ) async {
    final permit = await _requestPermits.acquire(token);
    try {
      return await operation();
    } finally {
      permit.release();
    }
  }

  Future<MultipartCompletion> _completeWithCancellation(
    DirectTransferHandle handle,
    TransferAuthorizationProvider provider,
    MultipartCompleteRequest request,
  ) async {
    handle.cancellationToken.throwIfCancelled();
    final operation = _providerRequest(
      handle.cancellationToken,
      () => provider.completeMultipart(request),
    );
    final completion = Completer<MultipartCompletion?>();
    late final void Function() cancelListener;
    cancelListener = () {
      if (!completion.isCompleted) {
        completion.complete(null);
      }
    };
    handle.cancellationToken.addListener(cancelListener);
    unawaited(
      operation.then<void>(
        (value) {
          if (!completion.isCompleted) {
            completion.complete(value);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!completion.isCompleted) {
            completion.completeError(error, stackTrace);
          }
        },
      ),
    );
    try {
      final result = await completion.future;
      if (result == null) {
        throw const S3TransferCancelledException();
      }
      handle._beginCommittedResult();
      return result;
    } finally {
      handle.cancellationToken.removeListener(cancelListener);
    }
  }
}

final class _Semaphore {
  _Semaphore(this._capacity);

  final int _capacity;
  late int _available = _capacity;
  final Queue<_SemaphoreWaiter> _waiters = Queue<_SemaphoreWaiter>();

  Future<_SemaphorePermit> acquire(TransferCancellationToken token) async {
    token.throwIfCancelled();
    if (_available > 0 && _waiters.isEmpty) {
      _available--;
      return _SemaphorePermit(this);
    }
    final waiter = _SemaphoreWaiter();
    void cancel() {
      if (waiter.completer.isCompleted) {
        return;
      }
      _waiters.remove(waiter);
      token.removeListener(cancel);
      waiter.completer.completeError(const S3TransferCancelledException());
    }

    waiter.removeCancellation = () => token.removeListener(cancel);
    token.addListener(cancel);
    _waiters.add(waiter);
    return waiter.completer.future;
  }

  void _release() {
    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeFirst();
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
  final Completer<_SemaphorePermit> completer = Completer<_SemaphorePermit>();
  late final void Function() removeCancellation;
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
  DirectTransferHandle(this.transferId, this._operation);

  @override
  final String transferId;

  final Future<TransferResult> Function() _operation;
  final TransferCancellationToken cancellationToken =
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

  void start() {
    scheduleMicrotask(() async {
      if (cancellationToken.isCancelled) {
        _fail(const S3TransferCancelledException());
        _settled.complete();
        return;
      }
      _emitState(TransferState.preparing);
      try {
        _emitState(TransferState.transferring);
        final result = await _operation();
        cancellationToken.throwIfCancelled();
        _emitState(TransferState.completed);
        _result.complete(result);
      } on S3TransferCancelledException catch (error, stackTrace) {
        _fail(error, stackTrace);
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
    throw UnsupportedError('pause requires the multipart scheduler');
  }

  @override
  Future<void> resume() async {
    throw UnsupportedError('resume requires the multipart scheduler');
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
    cancellationToken.cancel();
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
    if (cancellationToken.isCancelled ||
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
    cancellationToken.throwIfCancelled();
    _commitStarted = true;
  }

  void _beginCommittedResult() {
    _commitStarted = true;
  }
}

String _newTransferId() {
  final random = Random.secure();
  return List<int>.generate(
    16,
    (_) => random.nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}
