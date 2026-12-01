package com.vybe.music.vybe_music.bridge

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream

/**
 * Handles legitimate offline lyrics discovery:
 * 1. User-picked .lrc/.txt files via Android Storage Access Framework (SAF).
 * 2. Sibling .lrc file lookup when permitted by Android storage rules.
 */
class LyricsHelper(private val activity: Activity) {

    companion object {
        const val REQ_PICK_LRC = 4201
        private const val MAX_LYRICS_BYTES = 512 * 1024 // 512 KB safety guard
    }

    private var pendingPickResult: MethodChannel.Result? = null

    fun openLrcPicker(result: MethodChannel.Result) {
        pendingPickResult?.error("CANCELLED", "Superseded by another lyrics picker", null)
        pendingPickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("text/plain", "application/octet-stream", "*/*"))
        }
        try {
            activity.startActivityForResult(intent, REQ_PICK_LRC)
        } catch (e: Exception) {
            pendingPickResult = null
            result.error("PICKER_ERROR", e.localizedMessage, null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK_LRC) return false
        val res = pendingPickResult ?: return true
        pendingPickResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            res.success(null)
            return true
        }

        val uri: Uri = data.data!!
        try {
            val bytes = activity.contentResolver.openInputStream(uri)?.use { stream ->
                readBoundedBytes(stream, MAX_LYRICS_BYTES)
            }
            if (bytes == null) {
                res.error("FILE_TOO_LARGE", "Lyrics file exceeds 512 KB limit.", null)
                return true
            }
            res.success(bytes.toString(Charsets.UTF_8))
        } catch (e: Exception) {
            res.error("READ_ERROR", "Unable to read selected .lrc file.", null)
        }
        return true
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

    /**
     * Attempts to read a sibling `<trackName>.lrc` file if accessible on disk
     * (Android 10 / legacy external storage) without bypassing Scoped Storage.
     */
    fun findSidecarLrc(songUriString: String): String? {
        val songUri = try {
            Uri.parse(songUriString)
        } catch (_: Exception) {
            return null
        }
        if (songUri.scheme != ContentResolver.SCHEME_CONTENT ||
            songUri.authority != MediaStore.AUTHORITY
        ) {
            return null
        }

        // Try resolving DATA column when available and readable
        try {
            @Suppress("DEPRECATION")
            val projection = arrayOf(MediaStore.Audio.Media.DATA)
            activity.contentResolver.query(songUri, projection, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
                    if (idx >= 0) {
                        val audioPath = cursor.getString(idx)
                        if (!audioPath.isNullOrBlank()) {
                            val base = audioPath.substringBeforeLast('.')
                            val lrcFile = File("$base.lrc")
                            if (lrcFile.exists() && lrcFile.canRead() && lrcFile.length() < 512_000) {
                                return lrcFile.readText(Charsets.UTF_8)
                            }
                        }
                    }
                }
            }
        } catch (_: SecurityException) {
            return null
        } catch (_: Exception) {
            return null
        }

        // Fallback: check MediaMetadataRetriever if future API exposes embedded lyrics
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(activity.applicationContext, songUri)
                // Standard MediaMetadataRetriever doesn't expose USLT directly on all OEMs,
                // so null falls through cleanly to manual SAF .lrc picker.
            } catch (_: Exception) {
            } finally {
                try {
                    retriever.release()
                } catch (_: Exception) {
                }
            }
        }
        return null
    }
}

