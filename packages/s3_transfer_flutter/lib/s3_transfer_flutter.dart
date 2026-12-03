import 's3_transfer_flutter_platform_interface.dart';

export 'src/file_destination.dart';
export 'src/background_transfer.dart';
export 'src/xfile_source.dart';

class S3TransferFlutter {
  Future<String?> getPlatformVersion() {
    return S3TransferFlutterPlatform.instance.getPlatformVersion();
  }
}
