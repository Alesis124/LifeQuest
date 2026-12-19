package es.alesis.lifequest

import android.content.Context
import org.json.JSONObject
import java.io.*
import java.net.HttpURLConnection
import java.net.URL
import java.util.zip.ZipException

class ModelPack(private val app:Context) {
    private val spec=JSONObject(app.assets.open("paquete.json").bufferedReader().use{it.readText()})
    private val zipSize=spec.getLong("size")
    private val hash=spec.getString("sha256")
    private val disk=spec.getLong("installed")
    val folder=File(app.noBackupFilesDir,"ai-data-v1")
    private val stage=File(app.noBackupFilesDir,"ai-stage")
    private val part=File(app.noBackupFilesDir,"ai-incomplete")
    private val entries=spec.getJSONArray("files").let{ fs ->
        (0 until fs.length()).associate { i -> val f=fs.getJSONObject(i)
            f.getString("name") to DataInstaller.Spec(f.getLong("size"),f.getString("sha256")) }
    }
    @Volatile var cancel=false
    fun ready()=runCatching {
        File(folder,".verified").readText()==hash &&
            entries.all{ (name,f) -> File(folder,name).length()==f.size }
    }.getOrDefault(false)
    fun status()=mapOf("installed" to ready(),"size" to zipSize,"disk" to disk,
        "free" to folder.parentFile!!.usableSpace,"partial" to part.length(),"name" to spec.getString("name"))
    fun remove() {
        check(folder.deleteRecursively() && stage.deleteRecursively() && (!part.exists() || part.delete()))
    }
    private fun active(){ if(cancel) throw InterruptedIOException("cancel") }
    private fun open(url:String, secret:String, binary:Boolean, offset:Long):HttpURLConnection {
        var current=URL(url)
        repeat(5) {
            active()
            val host=current.host.lowercase()
            require(current.protocol=="https" && current.userInfo==null && current.port in listOf(-1,443) &&
                (host=="api.github.com" || host=="github.com" || host.endsWith(".githubusercontent.com")))
            val conn=current.openConnection() as HttpURLConnection
            try {
                conn.connectTimeout=16000
                conn.readTimeout=25000
                conn.instanceFollowRedirects=false
                conn.useCaches=false
                conn.setRequestProperty("User-Agent","LifeQuest-Android/0.9")
                conn.setRequestProperty("Accept-Encoding","identity")
                conn.setRequestProperty("Accept",if(binary)"application/octet-stream" else "application/vnd.github+json")
                if(offset>0) conn.setRequestProperty("Range","bytes="+offset+"-")
                if(host=="api.github.com" && secret.isNotBlank()) conn.setRequestProperty("Authorization","Bearer "+secret)
                when(conn.responseCode){
                    200,206 -> return conn
                    301,302,303,307,308 -> current=URL(current,conn.getHeaderField("Location"))
                    401,403,404 -> throw IllegalStateException("access")
                    else -> throw IOException("network")
                }
            } catch(e:Exception) { conn.disconnect(); throw e }
            conn.disconnect()
        }
        throw IOException("redirect")
    }
    private fun source(repo:String, secret:String):String {
        require(Regex("[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+").matches(repo) && ".." !in repo)
        val tag=spec.getString("tag")
        val name=spec.getString("name")
        if(secret.isBlank()) return "https://github.com/"+repo+"/releases/download/"+tag+"/"+name
        require(repo=="Alesis124/LifeQuest")
        val base="https://api.github.com/repos/"+repo+"/releases/"
        val conn=open(base+"tags/"+tag,secret,false,0)
        try{
            val assets=JSONObject(conn.inputStream.bufferedReader().use{it.readText()}).getJSONArray("assets")
            for(i in 0 until assets.length()){
                val a=assets.getJSONObject(i)
                if(a.getString("name")==name && a.getLong("size")==zipSize) return base+"assets/"+a.getLong("id")
            }
            throw IllegalStateException("access")
        }finally{conn.disconnect()}
    }
    fun install(repo:String,token:String,local:(()->InputStream?)?,notify:(String,Long,Long)->Unit) {
        if(ready())return
        stage.deleteRecursively()
        if(local!=null || part.length()>zipSize)part.delete()
        if(folder.exists() && !folder.deleteRecursively())throw IOException("directory")
        if(folder.parentFile!!.usableSpace < zipSize-part.length()+disk+8_000_000) throw IllegalStateException("storage")
        var received=part.length()
        var last=-1L
        fun emit(state:String,n:Long,total:Long){
            active()
            if(n==total || n==0L || n-last>=256000L || n<last){notify(state,n,total);last=n}
        }
        try {
            if(received<zipSize){
                val state=if(local!=null)"import" else "download"
                emit(state,received,zipSize)
                val conn=if(local!=null)null else open(source(repo,token),token,true,received)
                try {
                    if(conn?.responseCode==206){
                        val range=conn.getHeaderField("Content-Range")?:""
                        if(!range.startsWith("bytes "+received+"-") || !range.endsWith("/"+zipSize))throw ZipException("range")
                    } else received=0
                    val input=local?.invoke() ?: conn?.inputStream ?: throw IOException("missing")
                    input.use { stream ->
                        FileOutputStream(part,received>0).buffered().use { out ->
                            val buf=ByteArray(65536)
                            while(true){
                                val n=stream.read(buf)
                                if(n<0)break
                                received+=n
                                if(received>zipSize)throw ZipException("size")
                                out.write(buf,0,n)
                                emit(state,received,zipSize)
                            }
                        }
                    }
                    if(received!=zipSize)throw EOFException()
                }finally{conn?.disconnect()}
            }
            emit("verify",0,zipSize)
            var done=0L
            DataInstaller.extract(part,stage,DataInstaller.Spec(zipSize,hash),entries) { bytes ->
                if(bytes==0L)active() else {
                    done+=bytes
                    emit("install",done,disk)
                }
            }
            active()
            File(stage,".verified").writeText(hash)
            check(stage.renameTo(folder))
            part.delete()
        }catch(e:Exception){
            if(e is ZipException || local!=null || part.length()>=zipSize)part.delete()
            throw e
        }finally{ stage.deleteRecursively() }
    }
}
