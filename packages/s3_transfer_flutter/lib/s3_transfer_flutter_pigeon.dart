import 'package:flutter/foundation.dart';

import 's3_transfer_flutter_platform_interface.dart';
import 'src/messages.g.dart';

/// An implementation of [S3TransferFlutterPlatform] that uses Pigeon, for
/// non-web platforms.
class PigeonS3TransferFlutter extends S3TransferFlutterPlatform {
  /// Creates a new plugin implementation instance.
  PigeonS3TransferFlutter({@visibleForTesting S3TransferFlutterPluginApi? api})
    : _hostApi = api ?? S3TransferFlutterPluginApi();

  final S3TransferFlutterPluginApi _hostApi;

  @override
  Future<String?> getPlatformVersion() async {
    return _hostApi.getPlatformVersion();
  }
}
