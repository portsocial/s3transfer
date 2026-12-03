import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:s3_transfer/s3_transfer.dart';

import '../s3_transfer_flutter_platform_interface.dart';
import '../src/messages.g.dart';
import 'file_destination_io.dart'
    if (dart.library.js_interop) 'file_destination_web.dart';
import 'xfile_source.dart';

final class BackgroundTransferHandle {
  BackgroundTransferHandle._({
    required this.transferId,
    required this.direction,
    required this.objectId,
    required this.platform,
  }) {
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _poll());
    scheduleMicrotask(_poll);
  }

  final String transferId;
  final TransferDirection direction;
  final String objectId;
  final S3TransferFlutterPlatform platform;
  final _states = StreamController<TransferState>.broadcast();
  final _progress = StreamController<TransferProgress>.broadcast();
  final _result = Completer<TransferResult>();
  late final Timer _timer;
  TransferState _state = TransferState.queued;
  bool _polling = false;
  bool _terminal = false;

  TransferState get state => _state;
  Stream<TransferState> get states => _states.stream;
  Stream<TransferProgress> get progress => _progress.stream;
  Future<TransferResult> get result => _result.future;

  Future<void> cancel() async {
    if (_terminal) {
      return;
    }
    _emitState(TransferState.cancelling);
    try {
      await platform.cancelBackgroundTransfer(transferId);
    } on PlatformException catch (error) {
      throw S3TransferTransportException(
        'background transfer could not be cancelled',
        cause: error.code,
      );
    }
  }

  Future<void> _poll() async {
    if (_polling || _terminal) {
      return;
    }
    _polling = true;
    try {
      final snapshot = await platform.getBackgroundTransferSnapshot(transferId);
      final nextState = _parseState(snapshot.state);
      if (nextState != _state) {
        _emitState(nextState);
      }
      _progress.add(
        TransferProgress(
          processedBytes: snapshot.bytesTransferred,
          networkBytes: snapshot.bytesTransferred,
          committedBytes: nextState == TransferState.completed
              ? snapshot.bytesTransferred
              : 0,
          totalBytes: snapshot.totalBytes,
        ),
      );
      if (nextState == TransferState.completed) {
        _terminal = true;
        _result.complete(
          TransferResult(
            transferId: transferId,
            direction: direction,
            objectId: objectId,
            bytesTransferred: snapshot.bytesTransferred,
            encrypted: false,
            etag: snapshot.etag,
          ),
        );
        await _close();
      } else if (nextState == TransferState.cancelled) {
        _terminal = true;
        _result.completeError(const S3TransferCancelledException());
        await _close();
      } else if (nextState == TransferState.failed) {
        _terminal = true;
        _result.completeError(
          S3TransferTransportException(
            'native background transfer failed',
            cause: snapshot.errorCode ?? snapshot.errorMessage,
          ),
        );
        await _close();
      }
    } on PlatformException catch (error) {
      _terminal = true;
      _emitState(TransferState.failed);
      _result.completeError(
        S3TransferTransportException(
          'background transfer status is unavailable',
          cause: error.code,
        ),
      );
      await _close();
    } finally {
      _polling = false;
    }
  }

  void _emitState(TransferState nextState) {
    _state = nextState;
    if (!_states.isClosed) {
      _states.add(nextState);
    }
  }

  Future<void> _close() async {
    _timer.cancel();
    await _states.close();
    await _progress.close();
  }
}

Future<BackgroundTransferHandle> startBackgroundUpload({
  required XFileTransferSource source,
  required PresignedTransferRequest authorization,
  required String objectId,
  String? transferId,
  S3TransferFlutterPlatform? platform,
}) {
  return _startBackgroundTransfer(
    sourcePath: source.file.path,
    authorization: authorization,
    direction: TransferDirection.upload,
    objectId: objectId,
    totalBytes: source.length,
    transferId: transferId,
    platform: platform,
  );
}

Future<BackgroundTransferHandle> startBackgroundDownload({
  required FileTransferDestination destination,
  required PresignedTransferRequest authorization,
  required String objectId,
  int maxBytes = 64 * 1024 * 1024 * 1024,
  String? transferId,
  S3TransferFlutterPlatform? platform,
}) {
  return _startBackgroundTransfer(
    sourcePath: destination.path,
    authorization: authorization,
    direction: TransferDirection.download,
    objectId: objectId,
    maxBytes: maxBytes,
    transferId: transferId,
    platform: platform,
  );
}

Future<BackgroundTransferHandle> _startBackgroundTransfer({
  required String sourcePath,
  required PresignedTransferRequest authorization,
  required TransferDirection direction,
  required String objectId,
  int? totalBytes,
  int? maxBytes,
  String? transferId,
  S3TransferFlutterPlatform? platform,
}) async {
  final expectedMethod = direction == TransferDirection.upload
      ? TransferHttpMethod.put
      : TransferHttpMethod.get;
  if (authorization.method != expectedMethod) {
    throw const S3TransferConfigurationException(
      'background presigned method does not match transfer direction',
    );
  }
  final uri = Uri.tryParse(authorization.url);
  if (uri == null ||
      !uri.isAbsolute ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment) {
    throw const S3TransferConfigurationException(
      'background transfers require an absolute HTTPS presigned URL',
    );
  }
  if (!authorization.expiresAt.isAfter(DateTime.now())) {
    throw const S3TransferAuthorizationException(
      'background presigned capability has expired',
    );
  }
  final seenHeaders = <String>{};
  for (final header in authorization.headers.entries) {
    final name = header.key.toLowerCase();
    if (!RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$").hasMatch(header.key) ||
        header.value.contains(RegExp(r'[\r\n]')) ||
        const {
          'authorization',
          'connection',
          'cookie',
          'host',
          'proxy-authorization',
          'transfer-encoding',
          'upgrade',
          'x-amz-security-token',
        }.contains(name) ||
        !seenHeaders.add(name)) {
      throw const S3TransferConfigurationException(
        'background presigned headers contain an unsafe field',
      );
    }
  }
  final selectedPlatform = platform ?? S3TransferFlutterPlatform.instance;
  final selectedTransferId = transferId ?? _newBackgroundTransferId();
  try {
    final nativeId = await selectedPlatform.startBackgroundTransfer(
      BackgroundTransferStart(
        transferId: selectedTransferId,
        direction: direction.name,
        filePath: sourcePath,
        url: authorization.url,
        headers: authorization.headers,
        contentLength: totalBytes,
        maxBytes: maxBytes,
      ),
    );
    return BackgroundTransferHandle._(
      transferId: nativeId,
      direction: direction,
      objectId: objectId,
      platform: selectedPlatform,
    );
  } on PlatformException catch (error) {
    throw S3TransferTransportException(
      'native background transfer could not be started',
      cause: error.code,
    );
  }
}

TransferState _parseState(String state) {
  return switch (state) {
    'transferring' => TransferState.transferring,
    'completed' => TransferState.completed,
    'cancelled' => TransferState.cancelled,
    'failed' => TransferState.failed,
    _ => TransferState.queued,
  };
}

String _newBackgroundTransferId() {
  final random = Random.secure();
  return List<int>.generate(
    16,
    (_) => random.nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}
