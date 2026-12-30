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
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipException

class MainActivity : FlutterActivity() {
    companion object {
        const val AI = "es.alesis.lifequest/assistant40"
        const val PLATFORM = "es.alesis.lifequest/phone"
        private val worker = Executors.newSingleThreadExecutor()
        private val io = Executors.newSingleThreadExecutor()
        private val catalogs = Executors.newSingleThreadExecutor()
        private val ui = Handler(Looper.getMainLooper())
        private var embedding: Embedding40? = null
        /** La instalación en curso sobrevive aunque la pantalla se vuelva a crear. */
        private var sharedPack: ModelPack? = null
        @Volatile private var working: Map<String, Any>? = null
        /** Para no avisar de lo que ya se está mirando. */
        @Volatile var visible = false
            private set
    }
    private val pack: ModelPack
        get() = sharedPack ?: ModelPack(applicationContext.noBackupFilesDir).also { sharedPack = it }
    private val catalog = ModelHttp()
    private val language by lazy { LanguageStore(applicationContext.noBackupFilesDir, catalog) }
    @Volatile private var languageOffer: LanguageOffer? = null
    private var selectedLanguage: LanguageOffer? = null
    private fun installedStatus() = pack.status() + language.status()
    @Volatile private var offer: Offer? = null
    private var selectedPack: Offer? = null
    private val media by lazy { NoteMedia(applicationContext) }
    private val exchange=FriendExchange()
    @Volatile private var offerToken=0L
    private val identity by lazy { LocalIdentity(applicationContext) }
    private var googleChoice:MethodChannel.Result?=null
    private var recovery:MethodChannel.Result?=null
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
    private var appChannel:MethodChannel?=null
    private var sounds: Sounds? = null
    /** Lo que llega de fuera: un amigo, una nota o qué abrir desde un aviso. Una sola vez. */
    private fun takeIncoming(): Map<String, String>? {
        val source = intent ?: return null
        val found = listOf("lq_friend", "lq_text", "lq_title", "lq_open")
            .mapNotNull { key -> source.getStringExtra(key)?.let { key.removePrefix("lq_") to it } }
            .toMap()
        listOf("lq_friend", "lq_text", "lq_title", "lq_open").forEach(source::removeExtra)
        if (source.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return found.ifEmpty { null }
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }
    private var saving: Pair<MethodChannel.Result, ByteArray>? = null
    /** Copia completa que espera a que se elija dónde guardarla o cuál abrir. */
    private var zipping: Triple<MethodChannel.Result, ByteArray, List<String>>? = null
    private var unzipping: MethodChannel.Result? = null
    private val noteFiles by lazy { File(noBackupFilesDir, "noteMedia") }
    private val backupStage by lazy { File(noBackupFilesDir, "backupStage") }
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
        sounds = Sounds(app)
        phone=MethodChannel(engine.dartExecutor.binaryMessenger,PLATFORM).apply {setMethodCallHandler(::handle)}
        appChannel=MethodChannel(engine.dartExecutor.binaryMessenger,"$PLATFORM/app").apply {setMethodCallHandler(::handle)}
        MethodChannel(engine.dartExecutor.binaryMessenger, AI).setMethodCallHandler { call, result ->
            val text = call.arguments as? String
            if (call.method != "local" || text == null)result.notImplemented()
            else async(result,true) {
                if(!pack.ready())throw IllegalStateException("missing")
                if (!Python.isStarted()) Python.start(AndroidPlatform(app))
                val py=Python.getInstance()
                val words = language.current()
                py.getModule("boot_local").callAttr("configure", pack.folder.absolutePath,
                    words?.let { language.file(it).absolutePath } ?: "", words?.version ?: 0,
                    app.applicationInfo.nativeLibraryDir)
                val semantic = embedding ?: Embedding40(pack.folder).also { embedding = it }
                val bridge = py.getModule("mobile40")
                bridge.callAttr("dispatch",text,app.noBackupFilesDir.absolutePath,semantic).toString()
            }
        }
    }

    // A missing class or native dependency is a LinkageError, not an Exception.
    // Always return the failure to Flutter, including on the catalog executor.
    private fun reportLinkage(result: MethodChannel.Result, failure: LinkageError) {
        android.util.Log.e("LifeQuest", "No se pudo cargar un componente de Android", failure)
        ui.post { result.error("runtime", failure.javaClass.simpleName, null) }
    }

    private fun async(result:MethodChannel.Result, ai:Boolean=false, task:()->Any?){
        (if(ai)worker else io).execute {
            try {
                val value=task()
                ui.post{result.success(value)}
            }catch(e:Exception){
                val code=when{
                    ai && e is java.io.InterruptedIOException && e.message == "cancel" -> "cancel"
                    e is ZipException -> "integrity"
                    e is SecurityException -> "permission"
                    e.message in setOf("rate","access","storage","missing","lockscreen","older","recover","unpublished","changed") -> e.message!!
                    e is java.io.IOException -> "io"
                    else -> "operation"
                }
                ui.post{result.error(code,null,null)}
            }catch(e:LinkageError){ reportLinkage(result, e) }
        }
    }
    private fun checkModel(call: MethodCall, result: MethodChannel.Result) {
        val repo = call.argument<String>("repo") ?: MODEL_REPO
        val token = call.argument<String>("token") ?: ""
        catalogs.execute {
            try {
                var requiredEngine = 0
                val feed = LanguageFeed(repo)
                val found = catalog.forApp(repo, token, feed) { requiredEngine = maxOf(it, requiredEngine) }
                offer = found
                languageOffer = feed.best
                val info = if (found == null) mapOf("available" to false)
                    else found.pack.summary() + mapOf("available" to true, "skipped" to found.skipped, "legacy" to (found.repo == LEGACY_REPO && repo == MODEL_REPO))
                val languageInfo = feed.best?.spec?.summary() ?: mapOf("languageRevision" to 0)
                ui.post { result.success(info + languageInfo + mapOf(
                    "requiresEngine" to requiredEngine, "languageSkipped" to feed.skipped)) }
            } catch (e: LinkageError) {
                offer = null
                languageOffer = null
                reportLinkage(result, e)
            } catch (e: Exception) {
                offer = null
                languageOffer = null
                val code = when {
                    e is ZipException || e is org.json.JSONException -> "integrity"
                    e.message == "access" -> "access"
                    e.message == "rate" -> "rate"
                    else -> "io"
                }
                ui.post { result.error(code, null, null) }
            }
        }
    }

    private fun resetEngine() {
        embedding?.release()
        embedding = null
        if (Python.isStarted()) Python.getInstance().getModule("boot_local").callAttr("release_data")
    }

    private fun install(result: MethodChannel.Result, target: Offer?, token: String = "", uri: Uri? = null) {
        try {
            pack.cancel = false
        } catch (e: LinkageError) {
            reportLinkage(result, e)
            return
        }
        async(result, true) {
            try {
                pack.install(target, token, if (uri != null) ({ contentResolver.openInputStream(uri) }) else null,
                    ::resetEngine) { stage, done, total -> report(stage, done, total) }
                finishModel(true)
                installedStatus()
            } catch (e: Exception) {
                finishModel(e !is java.io.InterruptedIOException && !pack.cancel, failed = true)
                throw e
            } finally { pack.cancel = false }
        }
    }
    private fun installLanguage(result: MethodChannel.Result, target: LanguageOffer,
                                token: String = "", uri: Uri? = null) {
        pack.cancel = false
        async(result, true) {
            try {
                if (!pack.ready()) error("missing")
                language.install(target, token,
                    if (uri != null) ({ contentResolver.openInputStream(uri) }) else null,
                    validate = { file ->
                        if (!Python.isStarted()) Python.start(AndroidPlatform(applicationContext))
                        Python.getInstance().getModule("language_pack")
                            .callAttr("validate_file", file.absolutePath).toBoolean()
                    },
                    cancelled = { pack.cancel }) { stage, done, total -> report(stage, done, total) }
                finishModel(true)
                installedStatus()
            } catch (e: Exception) {
                finishModel(e !is java.io.InterruptedIOException && !pack.cancel, failed = true)
                throw e
            } finally { pack.cancel = false }
        }
    }

    /** Cuenta el avance a la pantalla y al aviso de Android. */
    private fun report(stage: String, done: Long, total: Long) {
        val progress = mapOf("stage" to stage, "done" to done, "total" to total)
        working = progress
        ui.post {
            phone?.invokeMethod("progress", progress)
            val text = when (stage) {
                "download" -> BackgroundWork.tr("Descargando", "Downloading")
                "language" -> BackgroundWork.tr("Descargando lenguaje", "Downloading language")
                "import" -> BackgroundWork.tr("Leyendo archivo", "Reading file")
                "verify" -> BackgroundWork.tr("Verificando", "Verifying")
                else -> BackgroundWork.tr("Instalando", "Installing")
            }
            val percent = if (stage == "verify" || total <= 0) -1 else (done * 100 / total).toInt()
            BackgroundWork.show(applicationContext, "model",
                BackgroundWork.tr("Asistente de LifeQuest", "LifeQuest assistant"),
                if (percent < 0) text else "$text · $percent %", percent, true)
        }
    }

    /** Si ya no estás mirando, deja un aviso con cómo ha terminado. */
    private fun finishModel(tell: Boolean, failed: Boolean = false) {
        working = null
        ui.post {
            val away = tell && !visible
            BackgroundWork.finish(applicationContext, "model",
                if (!away) null
                else if (failed) BackgroundWork.tr("La instalación de la IA no ha terminado",
                    "The AI installation did not finish")
                else BackgroundWork.tr("La IA ya está lista", "The AI is ready"),
                if (!away) null else BackgroundWork.tr("Toca para abrir LifeQuest.",
                    "Tap to open LifeQuest."))
        }
    }

    /** Escáner en directo de Google Play. Devuelve "" si se cierra sin leer nada. */
    private fun scanQr(result:MethodChannel.Result){
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
            .enableAutoZoom()
            .build()
        GmsBarcodeScanning.getClient(this, options).startScan()
            .addOnSuccessListener { code -> result.success(code.rawValue ?: "") }
            .addOnCanceledListener { result.success("") }
            .addOnFailureListener { e -> result.error("scanner", e.message, null) }
    }

    @Suppress("DEPRECATION")
    private fun handle(call:MethodCall,result:MethodChannel.Result){
        try {
            when(call.method){
                "sound" -> {
                    sounds?.play(call.arguments as? String)
                    result.success(null)
                }
                "saveFile" -> {
                    check(saving == null)
                    saving = result to call.argument<ByteArray>("bytes")!!
                    try { startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = call.argument<String>("type")
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    }, 4106) } catch (e: Exception) { saving = null; throw e }
                }
                "saveBackup" -> {
                    check(zipping == null)
                    zipping = Triple(result, call.argument<ByteArray>("json")!!,
                        call.argument<List<String>>("media")!!)
                    try { startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/zip"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    }, 4107) } catch (e: Exception) { zipping = null; throw e }
                }
                "openBackup" -> {
                    check(unzipping == null)
                    unzipping = result
                    try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }, 4108) } catch (e: Exception) { unzipping = null; throw e }
                }
                "adoptBackup" -> {
                    val ids = call.argument<List<String>>("media")!!
                    async(result) {
                        val (files, missing) = BackupZip.adopt(backupStage, noteFiles, ids)
                        mapOf("files" to files, "missing" to missing)
                    }
                }
                "discardBackup" -> async(result) { BackupZip.clear(backupStage); null }
                "appVersion" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    result.success(mapOf("name" to info.versionName,
                        "code" to if (android.os.Build.VERSION.SDK_INT >= 28) info.longVersionCode.toInt() else info.versionCode))
                }
                "installUpdate" -> async(result) {
                    val state = checkUpdate(applicationContext)
                    if (state == "ok") startActivity(Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(Uri.parse("content://$packageName.updates/lifequest.apk"),
                            "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                    })
                    state
                }
                "takeIncoming" -> result.success(takeIncoming())
                "language" -> {
                    BackgroundWork.english = call.arguments == "en"
                    result.success(null)
                }
                "work" -> {
                    BackgroundWork.show(applicationContext, call.argument<String>("id")!!,
                        call.argument<String>("title")!!, call.argument<String>("text") ?: "",
                        call.argument<Int>("percent") ?: -1, call.argument<Boolean>("now") != false)
                    result.success(null)
                }
                "workDone" -> {
                    BackgroundWork.finish(applicationContext, call.argument<String>("id")!!,
                        call.argument<String>("title"), call.argument<String>("text"))
                    result.success(null)
                }
                "welcome" -> welcome(result)
                "notices" -> result.success(FriendNotices.configure(applicationContext,
                    call.argument<String>("key"), call.argument<String>("url"),
                    call.argument<Boolean>("english") == true))
                "scanQr" -> scanQr(result)
                "allowInstalls" -> {
                    if (android.os.Build.VERSION.SDK_INT >= 26) startActivity(Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "googleSignature" -> async(result){SignInSupport.signature(applicationContext)}
                "googleSettings" -> result.success(SignInSupport.openSettings(this,call.arguments as? String))
                "model" -> async(result,true){installedStatus()}
                "working" -> result.success(working)
                "checkModel" -> checkModel(call, result)
                "download" -> {
                    val current = offer
                    val token = call.argument<String>("token") ?: ""
                    if (current == null || current.pack.hash != call.argument<String>("hash") ||
                        !current.matchesRequest(call.argument<String>("repo"), token))
                        result.error("changed", null, null)
                    else install(result, current, token)
                }
                "downloadLanguage" -> {
                    val current = languageOffer
                    val token = call.argument<String>("token") ?: ""
                    if (current == null || current.spec.hash != call.argument<String>("languageHash") ||
                        current.spec.version != call.argument<Int>("languageRevision") ||
                        current.repo != call.argument<String>("repo") || (token.isNotEmpty() && current.repo != MODEL_REPO))
                        result.error("changed", null, null)
                    else installLanguage(result, current, token)
                }
                "importLanguage" -> {
                    check(selector == null)
                    val hash = call.argument<String>("languageHash")
                    val target = if (hash == null) LanguageOffer(MODEL_REPO, firstLanguage, 0)
                        else languageOffer?.takeIf { it.spec.hash == hash && it.repo == call.argument<String>("repo") }
                    if (target == null) {
                        result.error("changed", null, null)
                        return
                    }
                    selectedLanguage = target
                    selector = result
                    try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    },4105) } catch (e: Exception) { selector = null; selectedLanguage = null; throw e }
                }
                "discardDownload" -> async(result, true) { pack.discard(); installedStatus() }
                "cancelDownload" -> { pack.cancel=true;result.success(null) }
                "remove" -> async(result,true) {
                    resetEngine()
                    pack.remove();language.remove();installedStatus()
                }
                "import" -> {
                    check(selector==null)
                    val hash = call.argument<String>("hash")
                    selectedPack = offer?.takeIf { it.pack.hash == hash }
                    if (hash != null && hash != initialPack.hash && selectedPack == null) {
                        result.error("changed", null, null)
                        return
                    }
                    selector=result
                    try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply{
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type="*/*"
                    },4101) } catch(e:Exception){selector=null;throw e}
                }
                "signCard","readCard","hasLock","unlock","setLock" -> async(result){identity.handle(call)}
                "resetLock" -> {
                    check(recovery == null)
                    val guard = getSystemService(android.app.KeyguardManager::class.java)
                    @Suppress("DEPRECATION")
                    val intent = guard.createConfirmDeviceCredentialIntent("LifeQuest", BackgroundWork.tr("Quitar la contraseña de apertura", "Remove the opening password"))
                    if(intent==null) result.success(false)
                    else {
                        recovery=result
                        try { startActivityForResult(intent,4103) }
                        catch(e:Exception) { recovery=null;throw e }
                    }
                }
                "offerFriend" -> {
                    val token=++offerToken
                    async(result){
                        check(offerToken==token)
                        exchange.offer(call.argument<String>("code")!!,call.argument<String>("card")!!)
                        if(offerToken!=token) exchange.stop()
                        offerToken==token
                    }
                }
                "findFriend" -> async(result){exchange.find(call.arguments as String)}
                "stopFriend" -> {offerToken++;exchange.stop();result.success(null)}
                "decodeFriendQr" -> async(result){FriendQr.read(call.arguments as ByteArray)}
                "timeZone" -> result.success(java.util.TimeZone.getDefault().id)
                "chooseGoogle" -> {
                    check(googleChoice == null)
                    val intent = android.accounts.AccountManager.newChooseAccountIntent(
                        null,null,arrayOf("com.google"),null,null,null,null)
                    googleChoice=result
                    try { startActivityForResult(intent,4104) }
                    catch(e:Exception) { googleChoice=null;throw e }
                }
                "addGoogleAccount" -> {
                    startActivity(Intent(Settings.ACTION_ADD_ACCOUNT).apply {
                        putExtra(Settings.EXTRA_ACCOUNT_TYPES, arrayOf("com.google"))
                    })
                    result.success(null)
                }
                "openEvent" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    val event = android.content.ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id)
                    startActivity(Intent(Intent.ACTION_VIEW, event).apply {
                        putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, call.argument<Number>("start")!!.toLong())
                        putExtra(CalendarContract.EXTRA_EVENT_END_TIME, call.argument<Number>("end")!!.toLong())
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
                        "camera"->arrayOf(CAMERA)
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
                    val repo = call.argument<String>("repo") ?: MODEL_REPO
                    require(validRepo(repo))
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/$repo/releases")))
                    result.success(null)
                }
                "openPrivacy" -> {
                    val lang = if (call.argument<String>("lang") == "en") "en" else "es"
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://lifequest.alesis.es/privacidad?lang=$lang")))
                    result.success(null)
                }
                "settings" -> {
                    startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+packageName)))
                    result.success(null)
                }
                else ->result.notImplemented()
            }
        } catch (e: LinkageError) {
            reportLinkage(result, e)
        } catch(e:Exception){result.error("operation",null,null)}
    }
    private fun canInstall() =
        android.os.Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()

    /** Pide de una vez los permisos que Android muestra como ventana. */
    private fun welcome(result: MethodChannel.Result) {
        val wanted = mutableListOf(CAMERA, RECORD_AUDIO, READ_CALENDAR, WRITE_CALENDAR)
        if (android.os.Build.VERSION.SDK_INT >= 33) wanted.add(0, "android.permission.POST_NOTIFICATIONS")
        val missing = wanted.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        when {
            missing.isEmpty() -> result.success(canInstall())
            request != null -> result.success(null)
            else -> { request = result; requestPermissions(missing.toTypedArray(), 4107) }
        }
    }
    @Deprecated("Flutter activity result bridge")
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?){
        if (requestCode == 4106) {
            val (result, bytes) = saving ?: return
            saving = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) result.success(false)
            else async(result) {
                contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
                true
            }
        } else if (requestCode == 4107) {
            val (result, json, ids) = zipping ?: return
            zipping = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) result.success(null)
            else async(result) {
                try {
                    val (files, missing) = contentResolver.openOutputStream(uri, "wt")!!.use {
                        BackupZip.write(it, json, noteFiles, ids)
                    }
                    mapOf("files" to files, "missing" to missing)
                } catch (e: Exception) {
                    // Mejor sin archivo que con una copia a medias.
                    runCatching { android.provider.DocumentsContract.deleteDocument(contentResolver, uri) }
                    throw e
                }
            }
        } else if (requestCode == 4108) {
            val result = unzipping ?: return
            unzipping = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) result.success(null)
            else async(result) {
                contentResolver.openInputStream(uri)!!.use { BackupZip.read(it, backupStage) }
            }
        } else if (requestCode==4104){
            val result=googleChoice ?: return
            googleChoice=null
            result.success(if(resultCode==RESULT_OK && data?.getStringExtra(android.accounts.AccountManager.KEY_ACCOUNT_TYPE)=="com.google")
                data.getStringExtra(android.accounts.AccountManager.KEY_ACCOUNT_NAME) else null)
        } else if(requestCode == 4103){
            val result = recovery ?: return
            recovery = null
            if (resultCode == RESULT_OK) async(result) { identity.clearLock() }
            else result.success(false)
        } else if(requestCode==4105){
            val result = selector ?: return
            selector = null
            val target = selectedLanguage
            selectedLanguage = null
            val uri = data?.data
            when {
                resultCode != RESULT_OK || uri == null -> result.success(null)
                target == null -> result.error("changed", null, null)
                else -> installLanguage(result, target, uri = uri)
            }
        } else if(requestCode==4101){
            val result=selector ?:return
            selector=null
            val uri=data?.data
            val target = selectedPack
            selectedPack = null
            if (resultCode != RESULT_OK || uri == null) result.success(null) else install(result, target, uri=uri)
        }else super.onActivityResult(requestCode,resultCode,data)
    }
    override fun onRequestPermissionsResult(code:Int,permissions:Array<out String>,results:IntArray) {
        if(code==4107) {
            request?.success(canInstall())
            request=null
        } else if(code==4102) {
            request?.success(results.isNotEmpty() && results.all{it==PackageManager.PERMISSION_GRANTED})
            request=null
        }else super.onRequestPermissionsResult(code,permissions,results)
    }
    override fun onPause(){ visible = false;offerToken++;exchange.stop();media.pause();super.onPause() }
    override fun onResume(){ super.onResume();visible = true }
    override fun cleanUpFlutterEngine(engine:FlutterEngine) {
        observe(false)
        updates?.setMethodCallHandler(null)
        updates=null
        phone?.setMethodCallHandler(null)
        appChannel?.setMethodCallHandler(null)
        appChannel=null
        phone=null
        media.close()
        sounds?.release()
        sounds = null
        MethodChannel(engine.dartExecutor.binaryMessenger, AI).setMethodCallHandler(null)
        super.cleanUpFlutterEngine(engine)
    }
}
