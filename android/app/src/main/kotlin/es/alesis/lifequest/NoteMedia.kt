package es.alesis.lifequest

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import java.io.File
import java.util.UUID
import io.flutter.plugin.common.MethodCall

/** Media never leaves private storage. Notes reference random names, never arbitrary paths. */
class NoteMedia(private val app:Context) {
    private val dir=File(app.noBackupFilesDir,"noteMedia").also{it.mkdirs()}
    private var recorder:MediaRecorder?=null
    private var recording:File?=null
    private var player:MediaPlayer?=null
    private var stopped:String?=null
    private fun fresh(ext:String)=File(dir,UUID.randomUUID().toString()+ext)
    private fun file(id:String):File{
        require(Regex("[a-f0-9-]{36}[.](jpg|m4a)").matches(id))
        return File(dir,id)
    }
    fun store(bytes:ByteArray):String{
        require(bytes.size in 1..16000000)
        val f=fresh(".jpg")
        try{f.writeBytes(bytes)}catch(e:Exception){f.delete();throw e}
        return f.name
    }
    fun image(id:String):ByteArray {
        val f=file(id)
        require(f.extension=="jpg" && f.length() in 1..16000000L)
        return f.readBytes()
    }
    private fun finish(discard:Boolean=false):String? {
        val f=recording ?:return null
        val r=recorder ?:return null
        recorder=null
        recording=null
        val ok=runCatching{r.stop()}.isSuccess
        r.release()
        if(discard || !ok || f.length()==0L){f.delete();return null}
        return f.name
    }
    fun pause(){
        stopPlayer()
        if(recorder!=null)stopped=finish()
    }
    private fun stopPlayer(){player?.release();player=null}
    fun close(){stopPlayer();finish(true)}
    @Suppress("DEPRECATION")
    fun command(call:MethodCall):Any? {
        when(call.method){
            "record" -> {
                check(recorder==null)
                stopPlayer()
                val f=fresh(".m4a")
                val r=if(Build.VERSION.SDK_INT>=31)MediaRecorder(app) else MediaRecorder()
                try{
                    r.setAudioSource(MediaRecorder.AudioSource.MIC)
                    r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                    r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                    r.setAudioSamplingRate(44100)
                    r.setAudioEncodingBitRate(96000)
                    r.setOutputFile(f.absolutePath)
                    r.prepare()
                    r.start()
                    recorder=r
                    recording=f
                    stopped=null
                }catch(e:Exception){r.release();f.delete();throw e}
            }
            "endRecord" -> return finish() ?:stopped.also{stopped=null}
            "play" -> {
                stopPlayer()
                val f=file(call.arguments as String)
                check(f.extension=="m4a" && recorder==null)
                val p=MediaPlayer()
                try{
                    p.setDataSource(f.absolutePath)
                    p.prepare()
                    p.setOnCompletionListener{ if(player===it)stopPlayer() }
                    p.start()
                    player=p
                    return p.duration
                }catch(e:Exception){p.release();throw e}
            }
            "stopPlay" -> stopPlayer()
            "dropMedia" -> file(call.arguments as String).delete()
            else -> throw IllegalArgumentException()
        }
        return null
    }
}
