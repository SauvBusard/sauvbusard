package org.sauvbusard.busard_media

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Build
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.max
import kotlin.math.roundToInt

private class Decoded(val bitmap: Bitmap, val sourceWidth: Int, val sourceHeight: Int, val decoder: String)

class ImageNormalizer {
    fun normalize(path: String, maxLongSide: Int, quality: Int): Map<String, Any> {
        val file = File(path)
        if (!file.isFile || file.length() == 0L) {
            throw MediaError("empty", "Fichier absent ou vide")
        }
        var shift = 0
        while (true) {
            try {
                return attempt(file, maxLongSide, quality, shift)
            } catch (e: OutOfMemoryError) {
                shift += 1
                if (shift > 3) throw MediaError("tooLarge", "Mémoire insuffisante après ${shift} réductions")
            }
        }
    }

    private fun attempt(file: File, maxLongSide: Int, quality: Int, shift: Int): Map<String, Any> {
        val decoded = decode(file, maxLongSide, shift)
        var bitmap = decoded.bitmap
        val long = max(bitmap.width, bitmap.height)
        if (long > maxLongSide) {
            val ratio = maxLongSide.toDouble() / long
            val scaled = Bitmap.createScaledBitmap(
                bitmap,
                max(1, (bitmap.width * ratio).roundToInt()),
                max(1, (bitmap.height * ratio).roundToInt()),
                true,
            )
            if (scaled !== bitmap) bitmap.recycle()
            bitmap = scaled
        }
        if (bitmap.config != Bitmap.Config.ARGB_8888 || bitmap.hasAlpha()) {
            val flat = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(flat)
            canvas.drawColor(Color.WHITE)
            canvas.drawBitmap(bitmap, 0f, 0f, null)
            bitmap.recycle()
            bitmap = flat
        }
        val out = ByteArrayOutputStream(max(64 * 1024, bitmap.width * bitmap.height / 8))
        if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out)) {
            throw MediaError("unreadable", "Encodage JPEG intermédiaire impossible")
        }
        val result = mapOf(
            "bytes" to out.toByteArray(),
            "width" to bitmap.width,
            "height" to bitmap.height,
            "sourceWidth" to decoded.sourceWidth,
            "sourceHeight" to decoded.sourceHeight,
            "decoder" to decoded.decoder,
            "sdk" to Build.VERSION.SDK_INT,
        )
        bitmap.recycle()
        return result
    }

    private fun decode(file: File, maxLongSide: Int, shift: Int): Decoded {
        var imageDecoderFailure: String? = null
        if (Build.VERSION.SDK_INT >= 28) {
            try {
                return decodeWithImageDecoder(file, maxLongSide, shift)
            } catch (e: ImageDecoder.DecodeException) {
                if (e.error == ImageDecoder.DecodeException.SOURCE_INCOMPLETE) {
                    throw MediaError("unreadable", "Fichier tronqué")
                }
                imageDecoderFailure = "ImageDecoder erreur ${e.error}"
            } catch (e: OutOfMemoryError) {
                throw e
            } catch (e: Exception) {
                imageDecoderFailure = "ImageDecoder ${e.javaClass.simpleName}"
            }
        }
        try {
            return decodeWithBitmapFactory(file, maxLongSide, shift)
        } catch (e: MediaError) {
            if (imageDecoderFailure == null) throw e
            throw MediaError(e.code, "${e.message}; $imageDecoderFailure")
        }
    }

    private fun sampleFor(sourceLong: Int, maxLongSide: Int, shift: Int): Int {
        var sample = 1
        while (sourceLong / (sample * 2) >= maxLongSide) sample *= 2
        return sample shl shift
    }

    @Suppress("NewApi")
    private fun decodeWithImageDecoder(file: File, maxLongSide: Int, shift: Int): Decoded {
        var sourceWidth = 0
        var sourceHeight = 0
        val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, info, _ ->
            sourceWidth = info.size.width
            sourceHeight = info.size.height
            val sample = sampleFor(max(sourceWidth, sourceHeight), maxLongSide, shift)
            if (sample > 1) decoder.setTargetSampleSize(sample)
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
        }
        return Decoded(bitmap, sourceWidth, sourceHeight, "imagedecoder")
    }

    private fun decodeWithBitmapFactory(file: File, maxLongSide: Int, shift: Int): Decoded {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            throw MediaError("unsupportedFormat", "BitmapFactory ne reconnaît pas le fichier (${bounds.outMimeType})")
        }
        val options = BitmapFactory.Options().apply {
            inSampleSize = sampleFor(max(bounds.outWidth, bounds.outHeight), maxLongSide, shift)
            inPreferredConfig = Bitmap.Config.ARGB_8888
            if (Build.VERSION.SDK_INT >= 26) {
                inPreferredColorSpace = ColorSpace.get(ColorSpace.Named.SRGB)
            }
        }
        val raw = BitmapFactory.decodeFile(file.path, options)
            ?: throw MediaError("unreadable", "BitmapFactory a échoué (${bounds.outMimeType})")
        val bitmap = applyOrientation(raw, file)
        return Decoded(bitmap, bounds.outWidth, bounds.outHeight, "bitmapfactory")
    }

    private fun applyOrientation(bitmap: Bitmap, file: File): Bitmap {
        val orientation = try {
            ExifInterface(file.path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (e: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.setRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.setRotate(-90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(-90f)
            else -> return bitmap
        }
        val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (rotated !== bitmap) bitmap.recycle()
        return rotated
    }
}
