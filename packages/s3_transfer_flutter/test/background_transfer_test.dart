import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:s3_transfer/s3_transfer.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter_platform_interface.dart';
import 'package:s3_transfer_flutter/src/messages.g.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

void main() {
  test('background upload adopts native completion metadata', () async {
    final directory = await Directory.systemTemp.createTemp(
      's3-transfer-background-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/source.bin');
    await file.writeAsBytes([1, 2, 3]);
    final source = await XFileTransferSource.create(XFile(file.path));
    final platform = FakeBackgroundPlatform(
      snapshot: BackgroundTransferSnapshot(
        transferId: 'native-id',
        state: 'completed',
        bytesTransferred: 3,
        totalBytes: 3,
        etag: '"etag"',
      ),
    );

    final handle = await startBackgroundUpload(
      source: source,
      authorization: _authorization(TransferHttpMethod.put),
      objectId: 'object',
      platform: platform,
      transferId: 'client-id',
    );

    final result = await handle.result;
    expect(result.transferId, 'client-id');
    expect(result.bytesTransferred, 3);
    expect(result.etag, '"etag"');
    expect(platform.startedRequest!.contentLength, 3);
    expect(platform.startedRequest!.headers['x-test'], 'signed');
  });

  test('background download cancellation delegates to native', () async {
    final directory = await Directory.systemTemp.createTemp(
      's3-transfer-background-cancel-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final platform = FakeBackgroundPlatform(
      snapshot: BackgroundTransferSnapshot(
        transferId: 'transfer',
        state: 'transferring',
        bytesTransferred: 0,
      ),
    );
    final handle = await startBackgroundDownload(
      destination: FileTransferDestination('${directory.path}/download.bin'),
      authorization: _authorization(TransferHttpMethod.get),
      objectId: 'object',
      platform: platform,
      transferId: 'transfer',
    );

    await handle.cancel();
    platform.snapshot = BackgroundTransferSnapshot(
      transferId: 'transfer',
      state: 'cancelled',
      bytesTransferred: 0,
    );

    await expectLater(
      handle.result,
      throwsA(isA<S3TransferCancelledException>()),
    );
    expect(platform.cancelledTransferId, 'transfer');
  });

  test('background transfers reject non-HTTPS capabilities', () async {
    final platform = FakeBackgroundPlatform(
      snapshot: BackgroundTransferSnapshot(
        transferId: 'transfer',
        state: 'failed',
        bytesTransferred: 0,
      ),
    );
    final destination = FileTransferDestination('/tmp/download.bin');

    await expectLater(
      startBackgroundDownload(
        destination: destination,
        authorization: PresignedTransferRequest(
          url: 'http://storage.example.test/object',
          method: TransferHttpMethod.get,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
        objectId: 'object',
        platform: platform,
      ),
      throwsA(isA<S3TransferConfigurationException>()),
    );
  });
}

PresignedTransferRequest _authorization(TransferHttpMethod method) {
  return PresignedTransferRequest(
    url: 'https://storage.example.test/object',
    method: method,
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    headers: const {'x-test': 'signed'},
  );
}

final class FakeBackgroundPlatform
    with MockPlatformInterfaceMixin
    implements S3TransferFlutterPlatform {
  FakeBackgroundPlatform({required this.snapshot});

  BackgroundTransferSnapshot snapshot;
  BackgroundTransferStart? startedRequest;
  String? cancelledTransferId;

  @override
  Future<void> cancelBackgroundTransfer(String transferId) async {
    cancelledTransferId = transferId;
  }

  @override
  Future<BackgroundTransferSnapshot> getBackgroundTransferSnapshot(
    String transferId,
  ) async {
    return snapshot;
  }

  @override
  Future<String> startBackgroundTransfer(
    BackgroundTransferStart request,
  ) async {
    startedRequest = request;
    return request.transferId;
  }

  @override
  Future<String> getPlatformVersion() async => 'test';
}
