package com.vybe.music.vybe_music.audio

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.database.ContentObserver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * Queries Android's MediaStore for local audio tracks using content URIs
 * (zero file duplication, Scoped Storage compliant).
 */
object MediaStoreScanner {

    private val collectionUri: Uri
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

    fun scanLocalAudio(context: Context): List<Map<String, Any?>> {
        val resolver = context.contentResolver
        val songs = mutableListOf<Map<String, Any?>>()

        val projection = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DISPLAY_NAME
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.Audio.Media.RELATIVE_PATH)
        } else {
            @Suppress("DEPRECATION")
            projection.add(MediaStore.Audio.Media.DATA)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            projection.add(MediaStore.Audio.Media.BITRATE)
        }

        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} >= 1000"
        val sortOrder = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"

        try {
            resolver.query(
                collectionUri,
                projection.toTypedArray(),
                selection,
                null,
                sortOrder
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
                val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                val trackCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
                val yearCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.YEAR)
                val addedCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
                val modifiedCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
                val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
                val mimeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
                val displayNameCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)

                val relPathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                } else {
                    -1
                }
                val dataCol = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    @Suppress("DEPRECATION")
                    cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
                } else {
                    -1
                }
                val bitrateCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    cursor.getColumnIndex(MediaStore.Audio.Media.BITRATE)
                } else {
                    -1
                }

                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idCol)
                    val durationMs = cursor.getLong(durationCol).toInt()
                    val sizeBytes = cursor.getLong(sizeCol).toInt()
                    if (durationMs <= 0 || sizeBytes <= 0) continue

                    val contentUri = ContentUris.withAppendedId(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        id
                    ).toString()

                    val displayName = cursor.getString(displayNameCol) ?: ""
                    val rawTitle = cursor.getString(titleCol)?.trim()
                    val title = if (!rawTitle.isNullOrEmpty()) rawTitle else displayName.substringBeforeLast('.')
                    val rawArtist = cursor.getString(artistCol)?.trim()
                    val artist = if (rawArtist.isNullOrEmpty() || rawArtist == "<unknown>") {
                        "Unknown Artist"
                    } else {
                        rawArtist
                    }
                    val rawAlbum = cursor.getString(albumCol)?.trim()
                    val album = if (rawAlbum.isNullOrEmpty() || rawAlbum == "<unknown>") {
                        "Unknown Album"
                    } else {
                        rawAlbum
                    }

                    val albumId = if (cursor.isNull(albumIdCol)) null else cursor.getLong(albumIdCol)
                    val trackRaw = cursor.getInt(trackCol)
                    val trackNumber = if (trackRaw >= 1000) trackRaw % 1000 else trackRaw
                    val year = cursor.getInt(yearCol)
                    val dateAdded = cursor.getLong(addedCol).toInt()
                    val dateModified = cursor.getLong(modifiedCol).toInt()
                    val mimeType = cursor.getString(mimeCol) ?: "audio/*"
                    val format = resolveFormat(mimeType, displayName)
                    val bitrate = if (bitrateCol >= 0 && !cursor.isNull(bitrateCol)) {
                        cursor.getInt(bitrateCol)
                    } else {
                        null
                    }

                    val rawFolder = when {
                        relPathCol >= 0 -> cursor.getString(relPathCol) ?: "Music/"
                        dataCol >= 0 -> File(cursor.getString(dataCol) ?: "").parent ?: "Music"
                        else -> "Music/"
                    }
                    val cleanedFolder = rawFolder.trimEnd('/', '\\')
                    val folderName = cleanedFolder.substringAfterLast('/').substringAfterLast('\\')
                        .ifEmpty { "Internal Storage" }

                    songs.add(
                        mapOf(
                            "id" to id,
                            "contentUri" to contentUri,
                            "title" to title,
                            "artist" to artist,
                            "album" to album,
                            "albumId" to albumId,
                            "durationMs" to durationMs,
                            "trackNumber" to trackNumber,
                            "year" to year,
                            "dateAdded" to dateAdded,
                            "dateModified" to dateModified,
                            "sizeBytes" to sizeBytes,
                            "mimeType" to mimeType,
                            "format" to format,
                            "bitrate" to bitrate,
                            "sampleRate" to null,
                            "folderPath" to cleanedFolder,
                            "folderName" to folderName
                        )
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        } catch (_: Exception) {
            return emptyList()
        }

        return songs
    }

    fun loadAlbumArt(context: Context, songId: Long, albumId: Long?): ByteArray? {
        val resolver = context.contentResolver
        val songUri = ContentUris.withAppendedId(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            songId
        )

        // 1. Android 10+ thumbnail loader on the audio item URI (256px fast decode)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val bitmap = resolver.loadThumbnail(songUri, Size(256, 256), null)
                return bitmapToJpegBytes(bitmap)
            } catch (_: Exception) {
                // Fall through to album art URI or embedded tag
            }
        }

        // 2. Album art content URI fallback
        if (albumId != null) {
            val albumArtUri = ContentUris.withAppendedId(
                Uri.parse("content://media/external/audio/albumart"),
                albumId
            )
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val bitmap = resolver.loadThumbnail(albumArtUri, Size(256, 256), null)
                    return bitmapToJpegBytes(bitmap)
                } else {
                    resolver.openInputStream(albumArtUri)?.use { input ->
                        val decoded = BitmapFactory.decodeStream(input)
                        if (decoded != null) return bitmapToJpegBytes(decoded)
                    }
                }
            } catch (_: Exception) {
                // Fall through to embedded picture
            }
        }

        // 3. Embedded ID3 / Vorbis cover art fallback via MediaMetadataRetriever
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, songUri)
            val embedded = retriever.embeddedPicture ?: return null
            val decoded = BitmapFactory.decodeByteArray(embedded, 0, embedded.size) ?: return embedded
            bitmapToJpegBytes(scaleDownBitmap(decoded, 256))
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    fun checkUriReadable(context: Context, uriString: String): Boolean {
        val uri = try {
            Uri.parse(uriString)
        } catch (_: Exception) {
            return false
        }
        if (uri.scheme != ContentResolver.SCHEME_CONTENT ||
            uri.authority != MediaStore.AUTHORITY
        ) {
            return false
        }
        return try {
            context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { true } ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun resolveFormat(mimeType: String, displayName: String): String {
        val lowerMime = mimeType.lowercase()
        return when {
            lowerMime.contains("mpeg") || lowerMime.contains("mp3") -> "MP3"
            lowerMime.contains("flac") -> "FLAC"
            lowerMime.contains("wav") || lowerMime.contains("x-wav") -> "WAV"
            lowerMime.contains("mp4") || lowerMime.contains("aac") -> "AAC"
            lowerMime.contains("ogg") -> "OGG"
            lowerMime.contains("opus") -> "OPUS"
            else -> {
                val ext = displayName.substringAfterLast('.', "").uppercase()
                if (ext.isNotEmpty() && ext.length <= 5) ext else "AUDIO"
            }
        }
    }

    private fun scaleDownBitmap(bitmap: Bitmap, maxDim: Int): Bitmap {
        val width = bitmap.width
        val height = bitmap.height
        if (width <= maxDim && height <= maxDim) return bitmap
        val ratio = minOf(maxDim.toFloat() / width, maxDim.toFloat() / height)
        return Bitmap.createScaledBitmap(
            bitmap,
            (width * ratio).toInt().coerceAtLeast(1),
            (height * ratio).toInt().coerceAtLeast(1),
            true
        )
    }

    private fun bitmapToJpegBytes(bitmap: Bitmap): ByteArray {
        val scaled = scaleDownBitmap(bitmap, 256)
        val out = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, 82, out)
        if (scaled !== bitmap) scaled.recycle()
        bitmap.recycle()
        return out.toByteArray()
    }
}

/**
 * Watches MediaStore audio collection for additions, edits, or deletions
 * and debounces notifications to avoid flooding Flutter during bulk copies.
 */
class MediaStoreChangeObserver(
    private val context: Context,
    private val onChanged: () -> Unit
) : ContentObserver(Handler(Looper.getMainLooper())) {

    private val handler = Handler(Looper.getMainLooper())
    private val debounceRunnable = Runnable { onChanged() }
    private var registered = false

    fun register() {
        if (registered) return
        context.contentResolver.registerContentObserver(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            true,
            this
        )
        registered = true
    }

    fun unregister() {
        if (!registered) return
        handler.removeCallbacks(debounceRunnable)
        context.contentResolver.unregisterContentObserver(this)
        registered = false
    }

    override fun onChange(selfChange: Boolean) {
        super.onChange(selfChange)
        handler.removeCallbacks(debounceRunnable)
        handler.postDelayed(debounceRunnable, 1200L)
    }
}

