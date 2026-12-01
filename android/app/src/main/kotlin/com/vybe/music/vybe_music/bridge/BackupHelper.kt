package com.vybe.music.vybe_music.bridge

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream

/**
 * Exports and imports VYBE local JSON backups strictly via Android's
 * Storage Access Framework (zero broad storage permissions).
 */
class BackupHelper(private val activity: Activity) {

    companion object {
        const val REQ_EXPORT_BACKUP = 4301
        const val REQ_IMPORT_BACKUP = 4302
        private const val MAX_BACKUP_BYTES = 5 * 1024 * 1024 // 5 MB safety guard
    }

    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportContent: String? = null
    private var pendingImportResult: MethodChannel.Result? = null

    fun exportBackup(jsonContent: String, result: MethodChannel.Result) {
        pendingExportResult?.error("CANCELLED", "Superseded by another export", null)
        pendingExportResult = result
        pendingExportContent = jsonContent

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, "vybe_backup.json")
        }
        try {
            activity.startActivityForResult(intent, REQ_EXPORT_BACKUP)
        } catch (e: Exception) {
            pendingExportResult = null
            pendingExportContent = null
            result.error("EXPORT_ERROR", e.localizedMessage, null)
        }
    }

    fun importBackup(result: MethodChannel.Result) {
        pendingImportResult?.error("CANCELLED", "Superseded by another import", null)
        pendingImportResult = result

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
        }
        try {
            activity.startActivityForResult(intent, REQ_IMPORT_BACKUP)
        } catch (e: Exception) {
            pendingImportResult = null
            result.error("IMPORT_ERROR", e.localizedMessage, null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            REQ_EXPORT_BACKUP -> {
                val res = pendingExportResult ?: return true
                val payload = pendingExportContent
                pendingExportResult = null
                pendingExportContent = null

                if (resultCode != Activity.RESULT_OK || data?.data == null || payload == null) {
                    res.success(false)
                    return true
                }
                try {
                    activity.contentResolver.openOutputStream(data.data!!)?.use { out ->
                        out.write(payload.toByteArray(Charsets.UTF_8))
                        out.flush()
                    }
                    res.success(true)
                } catch (e: Exception) {
                    res.error("EXPORT_WRITE_FAILED", e.localizedMessage, null)
                }
                return true
            }
            REQ_IMPORT_BACKUP -> {
                val res = pendingImportResult ?: return true
                pendingImportResult = null

                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    res.success(null)
                    return true
                }
                try {
                    val bytes = activity.contentResolver.openInputStream(data.data!!)?.use { input ->
                        readBoundedBytes(input, MAX_BACKUP_BYTES)
                    }
                    if (bytes == null) {
                        res.error("FILE_TOO_LARGE", "Backup exceeds 5 MB limit.", null)
                        return true
                    }
                    res.success(bytes.toString(Charsets.UTF_8))
                } catch (e: Exception) {
                    res.error("IMPORT_READ_FAILED", "Unable to read backup file.", null)
                }
                return true
            }
            else -> return false
        }
    }

    private fun readBoundedBytes(stream: InputStream, maxBytes: Int): ByteArray? {
        val out = ByteArrayOutputStream()
        val buf = ByteArray(8192)
        var total = 0
        while (true) {
            val read = stream.read(buf)
            if (read <= 0) break
            total += read
            if (total > maxBytes) return null
            out.write(buf, 0, read)
        }
        return out.toByteArray()
    }
}

