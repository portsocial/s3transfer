import 'package:flutter_test/flutter_test.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter_pigeon.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter_platform_interface.dart';
import 'package:s3_transfer_flutter/src/messages.g.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockS3TransferFlutterPlatform
    with MockPlatformInterfaceMixin
    implements S3TransferFlutterPlatform {
  @override
  Future<String?> getPlatformVersion() => Future.value('42');

  @override
  Future<String> startBackgroundTransfer(
    BackgroundTransferStart request,
  ) async {
    return request.transferId;
  }

  @override
  Future<BackgroundTransferSnapshot> getBackgroundTransferSnapshot(
    String transferId,
  ) async {
    return BackgroundTransferSnapshot(
      transferId: transferId,
      state: 'completed',
      bytesTransferred: 0,
    );
  }

  @override
  Future<void> cancelBackgroundTransfer(String transferId) async {}
}

void main() {
  final initialPlatform = S3TransferFlutterPlatform.instance;

  test('PigeonS3TransferFlutter is the default instance', () {
    expect(initialPlatform, isInstanceOf<PigeonS3TransferFlutter>());
  });

  test('getPlatformVersion', () async {
    S3TransferFlutter s3TransferFlutterPlugin = S3TransferFlutter();
    MockS3TransferFlutterPlatform fakePlatform =
        MockS3TransferFlutterPlatform();
    S3TransferFlutterPlatform.instance = fakePlatform;

    expect(await s3TransferFlutterPlugin.getPlatformVersion(), '42');
  });
}
