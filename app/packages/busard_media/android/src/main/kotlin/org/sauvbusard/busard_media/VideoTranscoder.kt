package org.sauvbusard.busard_media

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.MethodChannel
import java.io.File

class VideoTranscoder(private val context: Context, private val onProgress: (Double) -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private var transformer: Transformer? = null
    private var pending: MethodChannel.Result? = null
    private var output: File? = null

    private data class SourceInfo(val frameRate: Double, val isHdr: Boolean, val decodable: Boolean)

    fun probe(source: String): Map<String, Any> {
        val retriever = MediaMetadataRetriever()
        try {
            setSource(retriever, source)
            if (retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) != "yes") {
                throw MediaError("unsupportedInput", "Aucune piste vidéo")
            }
            fun int(key: Int) = retriever.extractMetadata(key)?.toIntOrNull() ?: 0
            val rotation = int(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
            val width = int(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
            val height = int(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
            val swap = rotation % 180 != 0
            val info = sourceInfo(source)
            if (!info.decodable) {
                throw MediaError("unsupportedInput", "Codec vidéo non pris en charge par l'appareil")
            }
            return mapOf(
                "durationMs" to (retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L),
                "width" to if (swap) height else width,
                "height" to if (swap) width else height,
                "rotation" to rotation,
                "frameRate" to info.frameRate,
                "isHdr" to info.isHdr,
                "hasAudio" to (retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes"),
            )
        } finally {
            retriever.release()
        }
    }

    fun transcode(request: TranscodeRequest, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Un transcodage est déjà en cours", null)
            return
        }
        if (request.durationMs > MAX_DURATION_MS) {
            result.error("tooLong", "${request.durationMs} ms", null)
            return
        }
        if (request.durationMs < MIN_DURATION_MS) {
            result.error("tooShort", "${request.durationMs} ms", null)
            return
        }
        val info = try {
            sourceInfo(request.source)
        } catch (e: Exception) {
            result.error("unsupportedInput", e.message, null)
            return
        }
        if (info.isHdr && Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("hdrUnsupported", "Vidéo HDR : Android 10 ou plus récent requis", null)
            return
        }
        val file = File(request.output).apply {
            parentFile?.mkdirs()
            delete()
        }
        val clipping = MediaItem.ClippingConfiguration.Builder()
            .setStartPositionMs(request.startMs)
            .setEndPositionMs(request.startMs + request.durationMs)
            .build()
        val item = MediaItem.Builder().setUri(uri(request.source)).setClippingConfiguration(clipping).build()
        val effects = Effects(
            listOf(),
            listOf(
                FrameDropEffect.createDefaultFrameDropEffect(request.frameRate.toFloat()),
                Presentation.createForWidthAndHeight(request.width, request.height, Presentation.LAYOUT_SCALE_TO_FIT),
            ),
        )
        val edited = EditedMediaItem.Builder(item).setRemoveAudio(true).setEffects(effects).build()
        val composition = Composition.Builder(EditedMediaItemSequence.withVideoFrom(listOf(edited)))
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
            .build()
        val encoderSettings = VideoEncoderSettings.Builder()
            .setBitrate(request.bitrateBps)
            .setiFrameIntervalSeconds(request.keyFrameIntervalS.toFloat())
            .build()
        val encoders = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(encoderSettings)
            .setEnableFallback(true)
            .build()
        var job: Transformer? = null
        job = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setEncoderFactory(encoders)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    if (transformer !== job) return
                    finish { reply ->
                        val probe = probe(file.path)
                        reply.success(
                            mapOf(
                                "path" to file.path,
                                "bytes" to file.length(),
                                "durationMs" to probe["durationMs"]!!,
                                "width" to probe["width"]!!,
                                "height" to probe["height"]!!,
                            ),
                        )
                    }
                }

                override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                    if (transformer !== job) return
                    file.delete()
                    val code = when (exportException.errorCode) {
                        ExportException.ERROR_CODE_DECODER_INIT_FAILED,
                        ExportException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED,
                        ExportException.ERROR_CODE_IO_FILE_NOT_FOUND,
                        -> "unsupportedInput"
                        else -> "encoderFailed"
                    }
                    finish { it.error(code, exportException.message, exportException.errorCodeName) }
                }
            })
            .build()
        pending = result
        output = file
        transformer = job
        job.start(composition, file.path)
        pollProgress(job)
    }

    fun cancel() {
        val job = transformer ?: return
        job.cancel()
        output?.delete()
        finish { it.error("cancelled", "Transcodage annulé", null) }
    }

    fun frame(path: String, atMs: Long, width: Int, height: Int): ByteArray {
        val retriever = MediaMetadataRetriever()
        try {
            setSource(retriever, path)
            val timeUs = atMs * 1000
            val frame = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST, width, height)
            } else {
                retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST)
            } ?: throw MediaError("unsupportedInput", "Image introuvable à $atMs ms")
            val exact = if (frame.width == width && frame.height == height) frame else Bitmap.createScaledBitmap(frame, width, height, true)
            val pixels = IntArray(width * height)
            exact.getPixels(pixels, 0, width, 0, 0, width, height)
            val rgba = ByteArray(width * height * 4)
            for (i in pixels.indices) {
                val p = pixels[i]
                rgba[i * 4] = (p shr 16).toByte()
                rgba[i * 4 + 1] = (p shr 8).toByte()
                rgba[i * 4 + 2] = p.toByte()
                rgba[i * 4 + 3] = 0xFF.toByte()
            }
            return rgba
        } finally {
            retriever.release()
        }
    }

    private fun finish(block: (MethodChannel.Result) -> Unit) {
        val reply = pending ?: return
        pending = null
        transformer = null
        output = null
        try {
            block(reply)
        } catch (e: MediaError) {
            reply.error(e.code, e.message, null)
        } catch (e: Exception) {
            reply.error("encoderFailed", e.message, null)
        }
    }

    private fun pollProgress(job: Transformer) {
        val holder = ProgressHolder()
        main.postDelayed(object : Runnable {
            override fun run() {
                if (transformer !== job) return
                if (job.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) {
                    onProgress(holder.progress / 100.0)
                }
                main.postDelayed(this, PROGRESS_INTERVAL_MS)
            }
        }, PROGRESS_INTERVAL_MS)
    }

    private fun sourceInfo(source: String): SourceInfo {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(context, uri(source), null)
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (!mime.startsWith("video/")) continue
                val transfer = if (format.containsKey(MediaFormat.KEY_COLOR_TRANSFER)) format.getInteger(MediaFormat.KEY_COLOR_TRANSFER) else 0
                val hdr = transfer == MediaFormat.COLOR_TRANSFER_ST2084 ||
                    transfer == MediaFormat.COLOR_TRANSFER_HLG ||
                    mime == MimeTypes.VIDEO_DOLBY_VISION
                val decodable = MediaCodecList(MediaCodecList.REGULAR_CODECS)
                    .findDecoderForFormat(MediaFormat.createVideoFormat(mime, format.getInteger(MediaFormat.KEY_WIDTH), format.getInteger(MediaFormat.KEY_HEIGHT))) != null
                return SourceInfo(frameRate(format), hdr, decodable)
            }
            throw MediaError("unsupportedInput", "Aucune piste vidéo")
        } finally {
            extractor.release()
        }
    }

    private fun frameRate(format: MediaFormat): Double {
        if (!format.containsKey(MediaFormat.KEY_FRAME_RATE)) return 0.0
        return try {
            format.getInteger(MediaFormat.KEY_FRAME_RATE).toDouble()
        } catch (_: ClassCastException) {
            format.getFloat(MediaFormat.KEY_FRAME_RATE).toDouble()
        }
    }

    private fun setSource(retriever: MediaMetadataRetriever, source: String) {
        if (source.startsWith("content://") || source.startsWith("file://")) {
            retriever.setDataSource(context, Uri.parse(source))
        } else {
            retriever.setDataSource(source)
        }
    }

    private fun uri(source: String): Uri =
        if (source.startsWith("content://") || source.startsWith("file://")) Uri.parse(source) else Uri.fromFile(File(source))

    private companion object {
        const val MIN_DURATION_MS = 1000L
        const val MAX_DURATION_MS = 30500L
        const val PROGRESS_INTERVAL_MS = 250L
    }
}
