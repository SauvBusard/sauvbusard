package org.sauvbusard.busard_media

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class BusardMediaPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private lateinit var methods: MethodChannel
    private lateinit var progress: EventChannel
    private lateinit var transcoder: VideoTranscoder
    private val images = ImageNormalizer()
    private val main = Handler(Looper.getMainLooper())
    private val io: ExecutorService = Executors.newSingleThreadExecutor()
    private var sink: EventChannel.EventSink? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        transcoder = VideoTranscoder(binding.applicationContext) { value -> sink?.success(value) }
        methods = MethodChannel(binding.binaryMessenger, "org.sauvbusard.busard_media/video")
        methods.setMethodCallHandler(this)
        progress = EventChannel(binding.binaryMessenger, "org.sauvbusard.busard_media/progress")
        progress.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        transcoder.cancel()
        methods.setMethodCallHandler(null)
        progress.setStreamHandler(null)
        io.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "probe" -> background(result) { transcoder.probe(call.argument<String>("source")!!) }
            "frame" -> background(result) {
                transcoder.frame(
                    call.argument<String>("path")!!,
                    call.argument<Int>("atMs")!!.toLong(),
                    call.argument<Int>("width")!!,
                    call.argument<Int>("height")!!,
                )
            }
            "normalizeImage" -> background(result) {
                images.normalize(
                    call.argument<String>("path")!!,
                    call.argument<Int>("maxLongSide")!!,
                    call.argument<Int>("quality")!!,
                )
            }
            "transcode" -> transcoder.transcode(TranscodeRequest.from(call), result)
            "deviceInfo" -> result.success(
                mapOf(
                    "model" to "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}",
                    "os" to "Android ${android.os.Build.VERSION.RELEASE} (API ${android.os.Build.VERSION.SDK_INT})",
                    "abis" to android.os.Build.SUPPORTED_ABIS.joinToString(","),
                ),
            )
            "cancel" -> {
                transcoder.cancel()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun background(result: MethodChannel.Result, block: () -> Any) {
        io.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: MediaError) {
                main.post { result.error(e.code, e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("unsupportedInput", e.message, null) }
            } catch (e: Throwable) {
                main.post { result.error("encoderFailed", e.javaClass.simpleName, null) }
            }
        }
    }
}

class MediaError(val code: String, message: String) : Exception(message)

data class TranscodeRequest(
    val source: String,
    val output: String,
    val startMs: Long,
    val durationMs: Long,
    val width: Int,
    val height: Int,
    val frameRate: Int,
    val bitrateBps: Int,
    val keyFrameIntervalS: Int,
) {
    companion object {
        fun from(call: MethodCall) = TranscodeRequest(
            source = call.argument<String>("source")!!,
            output = call.argument<String>("output")!!,
            startMs = call.argument<Number>("startMs")!!.toLong(),
            durationMs = call.argument<Number>("durationMs")!!.toLong(),
            width = call.argument<Int>("width")!!,
            height = call.argument<Int>("height")!!,
            frameRate = call.argument<Int>("frameRate")!!,
            bitrateBps = call.argument<Int>("bitrateBps")!!,
            keyFrameIntervalS = call.argument<Int>("keyFrameIntervalS")!!,
        )
    }
}
