package es.alesis.lifequest

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import com.google.zxing.BinaryBitmap
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.DecodeHintType
import com.google.zxing.ReaderException
import com.google.zxing.common.GlobalHistogramBinarizer
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader

object FriendQr {
    fun read(bytes: ByteArray): String {
        require(bytes.size in 1..12_000_000)
        val options=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        BitmapFactory.decodeByteArray(bytes,0,bytes.size,options)
        require(options.outWidth in 1..16384 && options.outHeight in 1..16384)
        // Android la deja en 0 por defecto y abajo se divide entre ella.
        options.inSampleSize=1
        while(maxOf(options.outWidth,options.outHeight)/options.inSampleSize>2200) options.inSampleSize*=2
        options.inJustDecodeBounds=false
        val b=requireNotNull(BitmapFactory.decodeByteArray(bytes,0,bytes.size,options))
        try {
            // Una foto de otra pantalla (muaré, brillo, desenfoque) a menudo solo
            // se lee al reducirla o con otro umbral: se prueban varias formas.
            for (side in intArrayOf(2200, 1200, 800, 560, 400)) {
                val f = side.toFloat() / maxOf(b.width, b.height)
                val small = if (f >= 1f) b else Bitmap.createScaledBitmap(b,
                    (b.width*f).toInt().coerceAtLeast(1), (b.height*f).toInt().coerceAtLeast(1), true)
                try {
                    val text = decode(small) ?: continue
                    require(text.length in 1..2600)
                    return text
                } finally { if (small !== b) small.recycle() }
            }
            throw IllegalArgumentException("sin QR")
        } finally { b.recycle() }
    }

    private fun decode(b: Bitmap): String? {
        val pixels=IntArray(b.width*b.height)
        b.getPixels(pixels,0,b.width,0,0,b.width,b.height)
        val source=RGBLuminanceSource(b.width,b.height,pixels)
        for (binarizer in listOf(HybridBinarizer(source), GlobalHistogramBinarizer(source))) {
            try {
                return QRCodeReader().decode(BinaryBitmap(binarizer),
                    mapOf(DecodeHintType.TRY_HARDER to true)).text.trim()
            } catch (_: ReaderException) {
                // Siguiente intento.
            }
        }
        return null
    }
}
