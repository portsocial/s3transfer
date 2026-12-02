import 'dart:async';
import 'dart:math';

import 'authorization.dart';
import 'cancellation.dart';
import 'destination.dart';
import 'errors.dart';
import 'handle.dart';
import 'models.dart';
import 'source.dart';
import 'transport.dart';

final class S3TransferClient {
  S3TransferClient({
    TransferTransport? transport,
    this.options = const TransferOptions(),
  }) : transport = transport ?? DartHttpTransferTransport();

  final TransferTransport transport;
  final TransferOptions options;

  bool _closed = false;
  final Set<DirectTransferHandle> _activeHandles = <DirectTransferHandle>{};

  TransferHandle upload({
    required TransferSource source,
    required PresignedTransferRequest authorization,
    required String objectId,
    TransferPriority priority = TransferPriority.normal,
  }) {
    _ensureOpen();
    late final DirectTransferHandle handle;
    handle = DirectTransferHandle(_newTransferId(), () async {
      final response = await transport.put(
        authorization,
        source,
        onProgress: (bytes) {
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
      handle._beginCommit();
      final total = source.length ?? response.networkBytes;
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
