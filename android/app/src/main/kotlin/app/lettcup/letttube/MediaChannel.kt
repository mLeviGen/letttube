package app.lettcup.letttube

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.util.concurrent.Executors

internal class MediaChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val context = activity.applicationContext
    private val channel = MethodChannel(messenger, "app.lettcup.letttube/media")

    init {
        channel.setMethodCallHandler(::handle)
    }

    fun detach() {
        channel.setMethodCallHandler(null)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "duration", "export" -> worker.execute {
                try {
                    val response = if (call.method == "duration") {
                        duration(source(call.argument("path")))
                    } else {
                        export(call)
                    }
                    activity.runOnUiThread { result.success(response) }
                } catch (error: Exception) {
                    val code = if (error is MediaFailure) error.code else "media_io"
                    activity.runOnUiThread {
                        result.error(code, error.localizedMessage ?: "Unable to process local media.", null)
                    }
                }
            }
            "open" -> try {
                open(call.argument("location"), call.argument("mimeType"))
                result.success(null)
            } catch (error: Exception) {
                val code = if (error is MediaFailure) error.code else "open_failed"
                result.error(code, error.localizedMessage ?: "Unable to open the saved media.", null)
            }
            else -> result.notImplemented()
        }
    }

    private fun source(path: String?): File {
        val file = path?.let(::File)
        if (file == null || !file.isAbsolute || !file.isFile || !file.canRead()) {
            throw MediaFailure("source_missing", "The local media file is missing or unreadable.")
        }
        return file
    }

    private fun duration(file: File): Long {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(file.path)
            return retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.takeIf { it > 0 }
                ?: throw MediaFailure("duration_unavailable", "The media duration is unavailable.")
        } finally {
            retriever.release()
        }
    }

    private fun export(call: MethodCall): Map<String, String> {
        val file = source(call.argument("path"))
        val audioOnly = call.argument<Boolean>("audioOnly") ?: false
        val mute = call.argument<Boolean>("mute") ?: false
        val startMs = call.argument<Number>("startMs")?.toLong() ?: 0L
        val endMs = call.argument<Number>("endMs")?.toLong()
        if (startMs < 0 || startMs > Long.MAX_VALUE / 1000 ||
            (endMs != null && (endMs <= startMs || endMs > Long.MAX_VALUE / 1000))
        ) {
            throw MediaFailure("invalid_range", "The trim range is invalid.")
        }
        val name = outputName(call.argument("name"), audioOnly)
        val mime = if (audioOnly) "audio/mp4" else "video/mp4"
        val audioPath = call.argument<String>("audioPath")
        val audioFile = if (!mute && audioPath != null) source(audioPath) else file
        val temporary = File.createTempFile("letttube-export-", ".mp4", context.cacheDir)
        try {
            mux(file, audioFile, temporary, audioOnly, mute, startMs * 1000, endMs?.times(1000))
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                publishDownload(temporary, name, mime)
            } else {
                publishAppFile(temporary, name)
            }
        } finally {
            temporary.delete()
        }
    }

    private fun outputName(requested: String?, audioOnly: Boolean): String {
        val extension = if (audioOnly) ".m4a" else ".mp4"
        val stem = requested.orEmpty()
            .substringBeforeLast('.', requested.orEmpty())
            .map { character ->
                if (character.isISOControl() || character in "\\/:*?\"<>|") '_' else character
            }
            .joinToString("")
            .trim(' ', '.')
            .take(55)
            .trimEnd(' ', '.')
        return stem.ifEmpty { "LettTube" } + extension
    }

    private fun mux(
        videoFile: File,
        audioFile: File,
        output: File,
        audioOnly: Boolean,
        mute: Boolean,
        startUs: Long,
        endUs: Long?,
    ) {
        val video = if (audioOnly) null else MediaExtractor()
        val audio = if (audioOnly || !mute) MediaExtractor() else null
        try {
            val videoTrack = video?.let {
                selectTrack(it, videoFile, "video/", setOf("video/avc", "video/hevc"), required = true)
            }
            val audioTrack = audio?.let {
                selectTrack(
                    it, audioFile, "audio/", setOf("audio/mp4a-latm"),
                    required = audioOnly || audioFile != videoFile,
                )
            }

            val anchorUs = if (video != null) {
                video.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                video.sampleTime.takeIf { it >= 0 }
                    ?: throw MediaFailure("empty_range", "No video sample was found in the trim range.")
            } else {
                startUs
            }
            val durationUs = (videoTrack ?: audioTrack)
                ?.takeIf { it.containsKey(MediaFormat.KEY_DURATION) }
                ?.getLong(MediaFormat.KEY_DURATION)
            if ((durationUs != null && startUs >= durationUs) ||
                (endUs != null && anchorUs >= endUs)
            ) {
                throw MediaFailure("empty_range", "The trim range is outside the media.")
            }
            if (audioTrack != null) audio?.seekTo(anchorUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            val muxer = MediaMuxer(output.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            try {
                if (videoTrack?.containsKey(MediaFormat.KEY_ROTATION) == true) {
                    muxer.setOrientationHint(videoTrack.getInteger(MediaFormat.KEY_ROTATION))
                }
                val videoIndex = videoTrack?.let(muxer::addTrack)
                val audioIndex = audioTrack?.let(muxer::addTrack)
                muxer.start()
                if (video != null && videoTrack != null && videoIndex != null &&
                    !copySamples(video, videoTrack, muxer, videoIndex, anchorUs, endUs)
                ) {
                    throw MediaFailure("empty_range", "No video samples were found in the trim range.")
                }
                if (audio != null && audioTrack != null && audioIndex != null &&
                    !copySamples(audio, audioTrack, muxer, audioIndex, anchorUs, endUs)
                ) {
                    throw MediaFailure("empty_range", "No audio samples were found in the trim range.")
                }
                muxer.stop()
            } finally {
                // release may stop a running muxer after an earlier exception.
                runCatching { muxer.release() }
            }
        } catch (error: IllegalArgumentException) {
            throw MediaFailure("unsupported_media", "This media could not be remuxed into MP4.")
        } catch (error: IllegalStateException) {
            throw MediaFailure("unsupported_media", "This media could not be remuxed into MP4.")
        } finally {
            video?.release()
            audio?.release()
        }
    }

    private fun selectTrack(
        extractor: MediaExtractor,
        file: File,
        prefix: String,
        supportedMimes: Set<String>,
        required: Boolean,
    ): MediaFormat? {
        extractor.setDataSource(file.path)
        var found = false
        for (index in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(index)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (!mime.startsWith(prefix)) continue
            found = true
            if (mime in supportedMimes) {
                extractor.selectTrack(index)
                return format
            }
        }
        val kind = prefix.trimEnd('/')
        if (found) {
            throw MediaFailure("unsupported_codec", "The $kind codec is unsupported for MP4 export.")
        }
        if (required) throw MediaFailure("missing_track", "The source has no $kind track.")
        return null
    }

    private fun copySamples(
        extractor: MediaExtractor,
        format: MediaFormat,
        muxer: MediaMuxer,
        track: Int,
        startUs: Long,
        endUs: Long?,
    ): Boolean {
        val maxInputSize = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
            format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
        } else {
            0
        }
        val initialSize = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            maxInputSize.coerceIn(64 * 1024, 1024 * 1024)
        } else {
            if (maxInputSize > MAX_SAMPLE_BYTES) {
                throw MediaFailure("unsupported_sample", "A media sample exceeds the 32 MiB export limit.")
            }
            maxOf(maxInputSize, 16 * 1024 * 1024)
        }
        var buffer = ByteBuffer.allocateDirect(initialSize)
        val info = MediaCodec.BufferInfo()
        var written = false
        while (true) {
            val timeUs = extractor.sampleTime
            if (timeUs < 0 || (endUs != null && timeUs >= endUs)) break
            if (timeUs >= startUs) {
                val flags = extractor.sampleFlags
                if (flags and (MediaExtractor.SAMPLE_FLAG_ENCRYPTED or MediaExtractor.SAMPLE_FLAG_PARTIAL_FRAME) != 0) {
                    throw MediaFailure("unsupported_sample", "The source contains protected or partial media samples.")
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    val size = extractor.sampleSize
                    if (size > MAX_SAMPLE_BYTES) {
                        throw MediaFailure("unsupported_sample", "A media sample exceeds the 32 MiB export limit.")
                    }
                    if (size > buffer.capacity()) {
                        val grownSize = (buffer.capacity() * 2).coerceAtMost(MAX_SAMPLE_BYTES)
                        buffer = ByteBuffer.allocateDirect(maxOf(size.toInt(), grownSize))
                    }
                }
                buffer.clear()
                val count = extractor.readSampleData(buffer, 0)
                if (count < 0) break
                val muxerFlags = if (flags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else {
                    0
                }
                info.set(0, count, timeUs - startUs, muxerFlags)
                muxer.writeSampleData(track, buffer, info)
                written = true
            }
            extractor.advance()
        }
        return written
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.Q)
    private fun publishDownload(file: File, name: String, mime: String): Map<String, String> {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/LettTube")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Could not create a download.")
        try {
            resolver.openOutputStream(uri)?.use { output ->
                file.inputStream().use { it.copyTo(output) }
            } ?: throw IOException("Could not write the download.")
            val finalName = resolver.query(
                uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            } ?: name
            val published = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            if (resolver.update(uri, published, null, null) != 1) {
                throw IOException("Could not publish the download.")
            }
            return mapOf("name" to finalName, "location" to uri.toString())
        } catch (error: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw error
        }
    }

    private fun publishAppFile(file: File, name: String): Map<String, String> {
        val external = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
        val directory = if (external != null) File(external, "LettTube") else File(context.filesDir, "exports")
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("Could not create the export folder.")
        val stem = name.substringBeforeLast('.')
        val extension = name.substringAfterLast('.')
        var destination = File(directory, name)
        var suffix = 1
        while (destination.exists()) {
            destination = File(directory, "$stem (${suffix++}).$extension")
        }
        val pending = File.createTempFile("letttube-", ".pending", directory)
        try {
            file.copyTo(pending, overwrite = true)
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.media", destination)
            if (!pending.renameTo(destination)) throw IOException("Could not save the export.")
            return mapOf("name" to destination.name, "location" to uri.toString())
        } finally {
            pending.delete()
        }
    }

    private fun open(location: String?, mimeType: String?) {
        val uri = location?.let(Uri::parse)
        if (uri?.scheme != "content" ||
            (uri.authority != "media" && uri.authority != "${context.packageName}.media")
        ) {
            throw MediaFailure("invalid_location", "The saved media location is invalid.")
        }
        val type = mimeType ?: context.contentResolver.getType(uri) ?: "video/mp4"
        activity.startActivity(
            Intent(Intent.ACTION_VIEW).setDataAndType(uri, type)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    private class MediaFailure(val code: String, message: String) : IOException(message)

    private companion object {
        const val MAX_SAMPLE_BYTES = 32 * 1024 * 1024
        val worker = Executors.newSingleThreadExecutor()
    }
}
