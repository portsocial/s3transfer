package com.portsocial.s3_transfer_flutter

import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import javax.net.ssl.HttpsURLConnection
import kotlinx.coroutines.Job

internal object BackgroundTransferRegistry {
    private data class Entry(
        @Volatile var state: String,
        val bytes: AtomicLong = AtomicLong(),
        val totalBytes: Long?,
        @Volatile var etag: String? = null,
        @Volatile var errorCode: String? = null,
        @Volatile var errorMessage: String? = null,
        @Volatile var connection: HttpsURLConnection? = null,
        @Volatile var job: Job? = null,
    )

    private val entries = ConcurrentHashMap<String, Entry>()

    fun add(id: String, totalBytes: Long?) {
        entries[id] = Entry(state = "queued", totalBytes = totalBytes)
    }

    fun running(id: String, job: Job) {
        entries[id]?.let {
            it.state = "transferring"
            it.job = job
        }
    }

    fun setConnection(id: String, connection: HttpsURLConnection?) {
        entries[id]?.connection = connection
    }

    fun progress(id: String, count: Long) {
        entries[id]?.bytes?.set(count)
    }

    fun complete(id: String, etag: String?) {
        entries[id]?.let {
            it.state = "completed"
            it.etag = etag
            it.connection = null
            it.job = null
        }
    }

    fun fail(id: String, code: String, message: String) {
        entries[id]?.let {
            it.state = "failed"
            it.errorCode = code
            it.errorMessage = message
            it.connection = null
            it.job = null
        }
    }

    fun cancel(id: String) {
        entries[id]?.let {
            if (it.state != "completed" && it.state != "failed") {
                it.state = "cancelled"
                it.job?.cancel()
                it.connection?.disconnect()
            }
        }
    }

    fun snapshot(id: String): BackgroundTransferSnapshot {
        val entry = entries[id]
            ?: return BackgroundTransferSnapshot(
                transferId = id,
                state = "failed",
                bytesTransferred = 0,
                errorCode = "unknown_transfer",
                errorMessage = "native transfer state is unavailable",
            )
        return BackgroundTransferSnapshot(
            transferId = id,
            state = entry.state,
            bytesTransferred = entry.bytes.get(),
            totalBytes = entry.totalBytes,
            etag = entry.etag,
            errorCode = entry.errorCode,
            errorMessage = entry.errorMessage,
        )
    }
}
