package es.alesis.lifequest

import android.graphics.BitmapFactory
import com.google.zxing.BinaryBitmap
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.DecodeHintType
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader

object FriendQr {
    fun read(bytes: ByteArray): String {
        require(bytes.size in 1..12_000_000)
        val options=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        BitmapFactory.decodeByteArray(bytes,0,bytes.size,options)
        require(options.outWidth in 1..16384 && options.outHeight in 1..16384)
        while(maxOf(options.outWidth,options.outHeight)/options.inSampleSize>2200) options.inSampleSize*=2
        options.inJustDecodeBounds=false
        val b=requireNotNull(BitmapFactory.decodeByteArray(bytes,0,bytes.size,options))
        try {
            val pixels=IntArray(b.width*b.height)
            b.getPixels(pixels,0,b.width,0,0,b.width,b.height)
            val image=BinaryBitmap(HybridBinarizer(RGBLuminanceSource(b.width,b.height,pixels)))
            val text=QRCodeReader().decode(image,mapOf(DecodeHintType.TRY_HARDER to true)).text.trim()
            require(text.length in 1..2600)
            return text
        } finally { b.recycle() }
    }
}
