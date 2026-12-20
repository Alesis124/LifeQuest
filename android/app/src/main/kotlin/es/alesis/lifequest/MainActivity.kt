package es.alesis.lifequest

import android.Manifest.permission.*
import android.content.Intent
import android.database.ContentObserver
import android.provider.CalendarContract
import android.provider.Settings
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.content.pm.PackageManager
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import java.util.concurrent.Executors
import java.util.zip.ZipException

class MainActivity : FlutterActivity() {
    companion object {
        const val AI = "es.alesis.lifequest/assistant40"
        const val PLATFORM = "es.alesis.lifequest/phone"
        private val worker = Executors.newSingleThreadExecutor()
        private val io = Executors.newSingleThreadExecutor()
        private val ui = Handler(Looper.getMainLooper())
        private var embedding: Embedding40? = null
    }
    private val pack by lazy { ModelPack(applicationContext) }
    private val media by lazy { NoteMedia(applicationContext) }
    private val calendar by lazy { GoogleStore(applicationContext) }
    private var updates: MethodChannel? = null
    private var observing = false
    private val announce = Runnable { updates?.invokeMethod("changed", null) }
    private val calendarObserver = object : ContentObserver(ui) {
        override fun onChange(selfChange: Boolean) {
            ui.removeCallbacks(announce)
            ui.postDelayed(announce, 500L)
        }
    }
    private fun observe(enable: Boolean) {
        if (observing == enable) return
        if (enable) {
            contentResolver.registerContentObserver(CalendarContract.CONTENT_URI, true, calendarObserver)
        } else {
            contentResolver.unregisterContentObserver(calendarObserver)
            ui.removeCallbacks(announce)
        }
        observing = enable
    }
    private var phone:MethodChannel?=null
    private var request:MethodChannel.Result?=null
    private var selector:MethodChannel.Result?=null
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val app = applicationContext
        updates=MethodChannel(engine.dartExecutor.binaryMessenger, "$PLATFORM/calendar").apply {
            setMethodCallHandler { call, result ->
                try {
                    if (call.method != "watch") result.notImplemented()
                    else {
                        observe(call.arguments == true)
                        result.success(null)
                    }
                } catch (_: SecurityException) {
                    result.error("permission", null, null)
                } catch (_: Exception) {
                    result.error("operation", null, null)
                }
            }
        }
        phone=MethodChannel(engine.dartExecutor.binaryMessenger,PLATFORM).apply {setMethodCallHandler(::handle)}
        MethodChannel(engine.dartExecutor.binaryMessenger, AI).setMethodCallHandler { call, result ->
            val text = call.arguments as? String
            if (call.method != "local" || text == null)result.notImplemented()
            else async(result,true) {
                if(!pack.ready())throw IllegalStateException("missing")
                if (!Python.isStarted()) Python.start(AndroidPlatform(app))
                val py=Python.getInstance()
                py.getModule("boot_local").callAttr("configure",pack.folder.absolutePath)
                val semantic = embedding ?: Embedding40(pack.folder).also { embedding = it }
                val bridge = py.getModule("mobile40")
                bridge.callAttr("dispatch",text,app.noBackupFilesDir.absolutePath,semantic).toString()
            }
        }
    }

    private fun async(result:MethodChannel.Result, ai:Boolean=false, task:()->Any?){
        (if(ai)worker else io).execute {
            try {
                val value=task()
                ui.post{result.success(value)}
            }catch(e:Exception){
                val code=when{
                    ai && pack.cancel -> "cancel"
                    e is ZipException -> "integrity"
                    e is SecurityException -> "permission"
                    e.message in setOf("access","storage","missing") -> e.message!!
                    e is java.io.IOException -> "io"
                    else -> "operation"
                }
                ui.post{result.error(code,null,null)}
            }catch(e:LinkageError){ ui.post { result.error("runtime",null,null) } }
        }
    }
    private fun install(result:MethodChannel.Result,repo:String="",token:String="",uri:Uri?=null){
        pack.cancel=false
        async(result,true){
            pack.install(repo,token, if(uri!=null) ({ contentResolver.openInputStream(uri) }) else null){stage,done,total->
                ui.post{phone?.invokeMethod("progress",mapOf("stage" to stage,"done" to done,"total" to total))}
            }
            pack.status()
        }
    }
    @Suppress("DEPRECATION")
    private fun handle(call:MethodCall,result:MethodChannel.Result){
        try {
            when(call.method){
                "model" -> async(result,true){pack.status()}
                "download" -> install(result, call.argument<String>("repo")!!,call.argument<String>("token") ?: "")
                "cancelDownload" -> { pack.cancel=true;result.success(null) }
                "remove" -> async(result,true) {
                    embedding?.release();embedding=null
                    pack.remove();pack.status()
                }
                "import" -> {
                    check(selector==null)
                    selector=result
                    try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply{
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type="*/*"
                    },4101) } catch(e:Exception){selector=null;throw e}
                }
                "addGoogleAccount" -> {
                    startActivity(Intent(Settings.ACTION_ADD_ACCOUNT).apply {
                        putExtra(Settings.EXTRA_ACCOUNT_TYPES, arrayOf("com.google"))
                    })
                    result.success(null)
                }
                "syncSettings" -> {
                    startActivity(Intent(Settings.ACTION_SYNC_SETTINGS))
                    result.success(null)
                }
                "canWrite" -> result.success(checkSelfPermission(WRITE_CALENDAR)==PackageManager.PERMISSION_GRANTED)
                "permission" -> {
                    val permissions=when(call.arguments){
                        "mic"->arrayOf(RECORD_AUDIO)
                        "calendar"->arrayOf(READ_CALENDAR)
                        "write"->arrayOf(READ_CALENDAR,WRITE_CALENDAR)
                        else ->throw IllegalArgumentException()
                    }
                    if(permissions.all{ checkSelfPermission(it)==PackageManager.PERMISSION_GRANTED })result.success(true)
                    else if(request!=null)result.success(false)
                    else{request=result;requestPermissions(permissions,4102)}
                }
                "calendars","day","event","writeEvent" -> async(result){calendar.handle(call)}
                "storeImage" -> async(result){media.store(call.arguments as ByteArray)}
                "image" -> async(result){media.image(call.arguments as String)}
                "record","endRecord","play","stopPlay","dropMedia" -> result.success(media.command(call))
                "openRelease" -> {
                    startActivity(Intent(Intent.ACTION_VIEW,Uri.parse("https://github.com/Alesis124/LifeQuest/releases/tag/ia40-datos-v1")))
                    result.success(null)
                }
                "settings" -> {
                    startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+packageName)))
                    result.success(null)
                }
                else ->result.notImplemented()
            }
        } catch(e:Exception){result.error("operation",null,null)}
    }
    @Deprecated("Flutter activity result bridge")
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?){
        if(requestCode==4101){
            val result=selector ?:return
            selector=null
            val uri=data?.data
            if(resultCode!=RESULT_OK || uri==null) result.success(null) else install(result,uri=uri)
        }else super.onActivityResult(requestCode,resultCode,data)
    }
    override fun onRequestPermissionsResult(code:Int,permissions:Array<out String>,results:IntArray) {
        if(code==4102) {
            request?.success(results.isNotEmpty() && results.all{it==PackageManager.PERMISSION_GRANTED})
            request=null
        }else super.onRequestPermissionsResult(code,permissions,results)
    }
    override fun onPause(){ media.pause();super.onPause() }
    override fun cleanUpFlutterEngine(engine:FlutterEngine) {
        observe(false)
        updates?.setMethodCallHandler(null)
        updates=null
        phone?.setMethodCallHandler(null)
        phone=null
        media.close()
        MethodChannel(engine.dartExecutor.binaryMessenger, AI).setMethodCallHandler(null)
        super.cleanUpFlutterEngine(engine)
    }
}
