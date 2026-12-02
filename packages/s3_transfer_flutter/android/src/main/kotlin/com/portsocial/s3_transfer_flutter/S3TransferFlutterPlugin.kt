package com.portsocial.s3_transfer_flutter

import io.flutter.embedding.engine.plugins.FlutterPlugin

/** S3TransferFlutterPlugin */
class S3TransferFlutterPlugin :
    FlutterPlugin,
    S3TransferFlutterPluginApi {
    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        S3TransferFlutterPluginApi.setUp(flutterPluginBinding.binaryMessenger, this)
    }

    override fun getPlatformVersion(): String = "Android ${android.os.Build.VERSION.RELEASE}"

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        S3TransferFlutterPluginApi.setUp(binding.binaryMessenger, null)
    }
}
