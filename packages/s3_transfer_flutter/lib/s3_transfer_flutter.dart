import 's3_transfer_flutter_platform_interface.dart';

class S3TransferFlutter {
  Future<String?> getPlatformVersion() {
    return S3TransferFlutterPlatform.instance.getPlatformVersion();
  }
}
