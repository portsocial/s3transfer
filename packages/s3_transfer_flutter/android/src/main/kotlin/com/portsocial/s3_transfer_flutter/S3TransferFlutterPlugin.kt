package com.portsocial.s3_transfer_flutter

import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import java.net.URL

/** S3TransferFlutterPlugin */
class S3TransferFlutterPlugin :
    FlutterPlugin,
    S3TransferFlutterPluginApi {
    private lateinit var applicationContext: Context

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = flutterPluginBinding.applicationContext
        S3TransferFlutterPluginApi.setUp(flutterPluginBinding.binaryMessenger, this)
    }

    override fun getPlatformVersion(): String = "Android ${android.os.Build.VERSION.RELEASE}"

    override fun startBackgroundTransfer(request: BackgroundTransferStart): String {
        require(request.direction == "upload" || request.direction == "download") {
            "unsupported background transfer direction"
        }
        val parsedUrl = URL(request.url)
        require(parsedUrl.protocol.equals("https", ignoreCase = true) &&
            parsedUrl.host.isNotBlank() &&
            parsedUrl.userInfo == null &&
            parsedUrl.ref == null) {
            "background transfers require an absolute safe HTTPS URL"
        }
        val forbiddenHeaders = setOf(
            "authorization",
            "connection",
            "cookie",
            "host",
            "proxy-authorization",
            "transfer-encoding",
            "upgrade",
            "x-amz-security-token",
        )
        require(request.headers.keys.none { it.lowercase() in forbiddenHeaders }) {
            "background transfer headers are unsafe"
        }
        BackgroundTransferRegistry.add(request.transferId, request.contentLength)
        val intent =
            Intent(applicationContext, S3TransferBackgroundService::class.java).apply {
                putExtra(S3TransferBackgroundService.TRANSFER_ID, request.transferId)
                putExtra(S3TransferBackgroundService.DIRECTION, request.direction)
                putExtra(S3TransferBackgroundService.FILE_PATH, request.filePath)
                putExtra(S3TransferBackgroundService.URL, request.url)
                putExtra(S3TransferBackgroundService.CONTENT_LENGTH, request.contentLength ?: -1L)
                putExtra(S3TransferBackgroundService.MAX_BYTES, request.maxBytes ?: Long.MAX_VALUE)
                putStringArrayListExtra(
                    S3TransferBackgroundService.HEADER_NAMES,
                    ArrayList(request.headers.keys),
                )
                request.headers.forEach { (name, value) ->
                    putExtra("${S3TransferBackgroundService.HEADER_PREFIX}$name", value)
                }
            }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            applicationContext.startForegroundService(intent)
        } else {
            applicationContext.startService(intent)
        }
        return request.transferId
    }

    override fun getBackgroundTransferSnapshot(transferId: String): BackgroundTransferSnapshot =
        BackgroundTransferRegistry.snapshot(transferId)

    override fun cancelBackgroundTransfer(transferId: String) {
        BackgroundTransferRegistry.cancel(transferId)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        S3TransferFlutterPluginApi.setUp(binding.binaryMessenger, null)
    }
}
