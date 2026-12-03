import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 's3_transfer_flutter_pigeon.dart';
import 'src/messages.g.dart';

abstract class S3TransferFlutterPlatform extends PlatformInterface {
  /// Constructs a S3TransferFlutterPlatform.
  S3TransferFlutterPlatform() : super(token: _token);

  static final Object _token = Object();

  static S3TransferFlutterPlatform _instance = PigeonS3TransferFlutter();

  /// The instance of [S3TransferFlutterPlatform] to use.
  ///
  /// Defaults to [PigeonS3TransferFlutter].
  static S3TransferFlutterPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [S3TransferFlutterPlatform] when
  /// they register themselves.
  static set instance(S3TransferFlutterPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }

  Future<String> startBackgroundTransfer(BackgroundTransferStart request) {
    throw UnimplementedError(
      'startBackgroundTransfer() has not been implemented.',
    );
  }

  Future<BackgroundTransferSnapshot> getBackgroundTransferSnapshot(
    String transferId,
  ) {
    throw UnimplementedError(
      'getBackgroundTransferSnapshot() has not been implemented.',
    );
  }

  Future<void> cancelBackgroundTransfer(String transferId) {
    throw UnimplementedError(
      'cancelBackgroundTransfer() has not been implemented.',
    );
  }
}
