import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter_pigeon.dart';
import 'package:s3_transfer_flutter/src/messages.g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('getPlatformVersion', () async {
    final api = FakeS3TransferFlutterPluginApi(platformVersion: '42');
    final plugin = PigeonS3TransferFlutter(api: api);

    expect(await plugin.getPlatformVersion(), '42');
  });
}

/// Fake implementation of the Pigeon API that provides a pre-set response.
class FakeS3TransferFlutterPluginApi implements S3TransferFlutterPluginApi {
  FakeS3TransferFlutterPluginApi({required this.platformVersion});

  final String platformVersion;

  @override
  Future<String> getPlatformVersion() async {
    return platformVersion;
  }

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

  @override
  // ignore: non_constant_identifier_names
  BinaryMessenger? get pigeonVar_binaryMessenger => null;

  @override
  // ignore: non_constant_identifier_names
  String get pigeonVar_messageChannelSuffix => '';
}
