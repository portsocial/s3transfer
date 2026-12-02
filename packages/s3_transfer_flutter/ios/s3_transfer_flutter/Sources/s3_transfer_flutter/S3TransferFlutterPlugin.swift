import Flutter
import UIKit

public class S3TransferFlutterPlugin: NSObject, FlutterPlugin, S3TransferFlutterPluginApi {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = S3TransferFlutterPlugin()
    S3TransferFlutterPluginApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  public func getPlatformVersion() throws -> String {
    return "iOS " + UIDevice.current.systemVersion
  }
}
