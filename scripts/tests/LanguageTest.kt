package es.alesis.lifequest

import java.io.*
import java.net.HttpURLConnection
import java.security.MessageDigest
import java.util.zip.ZipException
import org.json.JSONArray
import org.json.JSONObject

/** Classpath: same as ModelPackTest. Arguments: temporary directory and the
 * compact first language pack, created by publicar_lenguaje.py --salida. */
fun main(args: Array<String>) {
    val root = File(args[0]).apply { check(mkdirs()) }
    val raw = File(args[1]).readBytes()
    fun spec(v: Int, bytes: ByteArray) = LanguageSpec(
        v, bytes.size.toLong(), DataInstaller.hex(MessageDigest.getInstance("SHA-256").digest(bytes))
    )
    val first = spec(44, raw)
    check(first == firstLanguage)
    val rawNext = raw + "\n".toByteArray()
    val next = spec(45,rawNext)
    fun release(s: LanguageSpec, name: String = s.name) = JSONObject()
        .put("tag_name","ia-lenguaje-v${s.version}").put("assets",JSONArray().put(
            JSONObject().put("name", name).put("state", "uploaded").put("id", s.version)
                .put("size",s.size).put("digest","sha256:${s.hash}")))
    val feed = JSONArray().put(release(first))
        .put(release(next.copy(version=101)).put("draft",true))
        .put(release(next.copy(version=100)).put("prerelease",true))
        .put(release(next.copy(version=99), "../script.py"))
        .put(release(next.copy(version=98, size=LANGUAGE_MAX+1)))
        .put(release(next.copy(version=97), first.name))
        .put(release(next)).put(release(first))
        .put(JSONObject().put("tag_name",initialPack.tag).put("assets",JSONArray().put(
                JSONObject().put("id",1).put("size",initialPack.size).put("name",initialPack.name).put("state","uploaded"))))
    var legacyHits = 0
    val fallback = ModelHttp { uri ->
        val old = uri.path.startsWith("/repos/$LEGACY_REPO/")
        if (old) legacyHits++
        object : HttpURLConnection(uri.toURL()) {
            override fun connect() {}
            override fun usingProxy() = false
            override fun disconnect() {}
            override fun getResponseCode() = if (old) 200 else 404
            override fun getInputStream() = feed.toString().byteInputStream()
        }
    }
    val startFeed = LanguageFeed(MODEL_REPO)
    val borrowed = checkNotNull(fallback.forApp(MODEL_REPO,"",startFeed) {})
    check(legacyHits == 1 && startFeed.best == null && borrowed.repo == LEGACY_REPO)
    check(borrowed.matchesRequest(MODEL_REPO,"") && !borrowed.matchesRequest(MODEL_REPO,"token"))
    check(runCatching { fallback.forApp(MODEL_REPO,"private",startFeed) {} }.isFailure && legacyHits == 1)
    var downloads = 0
    var broken = false
    val http = ModelHttp { uri ->
        object: HttpURLConnection(uri.toURL()) {
            override fun connect() {}
            override fun usingProxy() = false
            override fun disconnect() {}
            override fun getResponseCode() = 200
            override fun getInputStream(): InputStream {
                if(uri.path.endsWith("/releases")) return feed.toString().byteInputStream()
                check(uri.path.endsWith("/assets/45"))
                downloads++
                return (if (broken) raw else rawNext).inputStream()
            }
        }
    }
    val catalog = LanguageFeed(MODEL_REPO)
    val weights = checkNotNull(http.latest(MODEL_REPO, "", catalog))
    check(weights.pack == initialPack && catalog.skipped)
    val offer = checkNotNull(catalog.best)
    check(offer.spec == next && downloads == 0)
    val store=LanguageStore(root,http)
    val initial=LanguageOffer(MODEL_REPO,first,0)
    val db = File(root,"conversacion40.sqlite").apply { writeText("unchanged") }
    val base = File(root,"ai-data-v1").apply { mkdir() }
    check(store.current() == null)
    store.install(initial,"",{raw.inputStream()},{ it.readBytes().contentEquals(raw) },{false}) {_,_,_->}
    check(store.current()==first)
    fun update(validate: Boolean, cancel: Boolean = false) = runCatching {
        var received=0L
        store.install(offer,"",null,{validate},{cancel && received>0}) {_,n,_-> received=n }
    }.exceptionOrNull()
    check(update(true,true) is InterruptedIOException && store.current()==first)
    broken=true
    check(update(true) is ZipException && store.current()==first)
    broken=false
    check(update(false) is ZipException && LanguageStore(root,http).current()==first)
    check(update(true)==null && LanguageStore(root,http).current()==next)
    check(downloads == 4 && update(true)==null && downloads == 4)
    check(runCatching { store.install(initial,"",{raw.inputStream()},{true},{false}) {_,_,_->}
        }.exceptionOrNull()?.message=="older")
    // Corruption of the latest snapshot on disk reverts to the verified one.
    store.file(next).writeBytes(ByteArray(rawNext.size))
    check(LanguageStore(root,http).current()==first)
    store.remove()
    check(store.current()==null && base.exists() && db.readText()=="unchanged")
    println("OK independent feed, offline v44, language-only v45, cancellation, validation, no downgrade, recovery, removal")
}
