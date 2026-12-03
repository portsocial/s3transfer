package com.portsocial.s3_transfer_flutter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.net.URL
import java.util.concurrent.atomic.AtomicInteger
import javax.net.ssl.HttpsURLConnection
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class S3TransferBackgroundService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val notificationIds = AtomicInteger(10_000)

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val transferId = intent?.getStringExtra(TRANSFER_ID)
            ?: return START_NOT_STICKY
        val direction = intent.getStringExtra(DIRECTION) ?: return START_NOT_STICKY
        val filePath = intent.getStringExtra(FILE_PATH) ?: return START_NOT_STICKY
        val url = intent.getStringExtra(URL) ?: return START_NOT_STICKY
        val contentLength = intent.getLongExtra(CONTENT_LENGTH, -1L).takeIf { it >= 0 }
        val maxBytes = intent.getLongExtra(MAX_BYTES, Long.MAX_VALUE)
        val headers = buildMap {
            intent.getStringArrayListExtra(HEADER_NAMES).orEmpty().forEach { name ->
                intent.getStringExtra("$HEADER_PREFIX$name")?.let { put(name, it) }
            }
        }
        val notification = createNotification(direction, 0)
        val notificationId = notificationIds.incrementAndGet()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                notificationId,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(notificationId, notification)
        }
        scope.launch {
            val job = kotlinx.coroutines.currentCoroutineContext()[kotlinx.coroutines.Job]!!
            BackgroundTransferRegistry.running(transferId, job)
            try {
                if (direction == "upload") {
                    upload(transferId, filePath, url, headers, contentLength)
                } else {
                    download(transferId, filePath, url, headers, maxBytes)
                }
            } catch (error: CancellationException) {
                BackgroundTransferRegistry.cancel(transferId)
            } catch (error: Exception) {
                BackgroundTransferRegistry.fail(
                    transferId,
                    error.javaClass.simpleName,
                    safeFailure(error),
                )
            } finally {
                stopSelf(startId)
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private suspend fun upload(
        transferId: String,
        filePath: String,
        url: String,
        headers: Map<String, String>,
        contentLength: Long?,
    ) {
        val source = File(filePath)
        require(source.isFile) { "upload source is not a regular file" }
        val length = contentLength ?: source.length()
        require(length == source.length()) { "signed upload length does not match file" }
        val connection = open(url, headers)
        connection.requestMethod = "PUT"
        connection.doOutput = true
        connection.setFixedLengthStreamingMode(length)
        BackgroundTransferRegistry.setConnection(transferId, connection)
        try {
            FileInputStream(source).use { input ->
                connection.outputStream.use { output ->
                    copy(transferId, input, output, length)
                }
            }
            requireSuccess(connection)
            BackgroundTransferRegistry.complete(transferId, connection.getHeaderField("ETag"))
        } finally {
            BackgroundTransferRegistry.setConnection(transferId, null)
            connection.disconnect()
        }
    }

    private suspend fun download(
        transferId: String,
        filePath: String,
        url: String,
        headers: Map<String, String>,
        maxBytes: Long,
    ) {
        val target = File(filePath)
        target.parentFile?.mkdirs()
        val temporary = File(target.parentFile, ".${target.name}.$transferId.part")
        val connection = open(url, headers)
        connection.requestMethod = "GET"
        BackgroundTransferRegistry.setConnection(transferId, connection)
        try {
            val status = connection.responseCode
            if (status !in 200..299) {
                throw IllegalStateException("HTTP $status")
            }
            val totalLength = connection.contentLengthLong.takeIf { it >= 0 }
            require(totalLength == null || totalLength <= maxBytes) {
                "download exceeds configured disk limit"
            }
            FileOutputStream(temporary).use { output ->
                copy(
                    transferId,
                    connection.inputStream,
                    output,
                    totalLength,
                    maxBytes,
                )
            }
            if (target.exists() && !target.delete()) {
                throw IllegalStateException("could not replace download target")
            }
            if (!temporary.renameTo(target)) {
                throw IllegalStateException("could not commit download")
            }
            BackgroundTransferRegistry.complete(transferId, connection.getHeaderField("ETag"))
        } catch (error: Exception) {
            temporary.delete()
            throw error
        } finally {
            BackgroundTransferRegistry.setConnection(transferId, null)
            connection.disconnect()
        }
    }

    private fun open(url: String, headers: Map<String, String>): HttpsURLConnection {
        val parsed = URL(url)
        val connection = (parsed.openConnection() as? HttpsURLConnection)
            ?: throw IllegalArgumentException("background transfer URL is not HTTPS")
        connection.instanceFollowRedirects = false
        connection.connectTimeout = 30_000
        connection.readTimeout = 30_000
        headers.forEach(connection::setRequestProperty)
        return connection
    }

    private fun requireSuccess(connection: HttpsURLConnection) {
        if (connection.responseCode !in 200..299) {
            throw IllegalStateException("HTTP ${connection.responseCode}")
        }
    }

    private suspend fun copy(
        transferId: String,
        input: InputStream,
        output: OutputStream,
        expectedLength: Long?,
        maxBytes: Long = Long.MAX_VALUE,
    ) {
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        var count = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            if (read.toLong() > maxBytes - count) {
                throw IllegalStateException("transfer exceeds configured disk limit")
            }
            output.write(buffer, 0, read)
            count += read
            BackgroundTransferRegistry.progress(transferId, count)
        }
        output.flush()
        require(expectedLength == null || count == expectedLength) {
            "transferred length did not match content length"
        }
    }

    private fun createNotification(direction: String, progress: Int): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "S3 transfers",
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        val builder =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
        return builder
            .setContentTitle(if (direction == "upload") "Uploading file" else "Downloading file")
            .setContentText("Transfer in progress")
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setProgress(100, progress, progress == 0)
            .setOngoing(true)
            .build()
    }

    private fun safeFailure(error: Exception): String =
        when (error) {
            is IllegalArgumentException,
            is IllegalStateException,
            -> error.message ?: "native transfer failed"
            else -> "native transfer failed"
        }

    companion object {
        const val TRANSFER_ID = "transferId"
        const val DIRECTION = "direction"
        const val FILE_PATH = "filePath"
        const val URL = "url"
        const val CONTENT_LENGTH = "contentLength"
        const val MAX_BYTES = "maxBytes"
        const val HEADER_NAMES = "headerNames"
        const val HEADER_PREFIX = "header."
        private const val CHANNEL_ID = "s3_transfer_background"
    }
}
