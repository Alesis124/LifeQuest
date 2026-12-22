package es.alesis.lifequest

import java.io.*
import java.net.HttpURLConnection
import java.net.URI
import java.util.zip.ZipException
import org.json.JSONArray
import org.json.JSONObject

// Host regression harness. All network traffic is simulated, archives are real.
private class Response(uri: URI, val status: Int = 200, val headers: Map<String, String> = emptyMap(),
                       val stream: () -> InputStream) : HttpURLConnection(uri.toURL()) {
    override fun connect() {}
    override fun usingProxy() = false
    override fun disconnect() {}
    override fun getResponseCode() = status
    override fun getInputStream() = stream()
    override fun getHeaderField(name: String) = headers[name]
}

private fun asset(id: Int, name: String, size: Long, hash: String? = null) =
    JSONObject().put("id",id).put("name",name).put("size",size).put("state","uploaded")
        .apply { if (hash != null) put("digest","sha256:$hash") }

private fun release(tag: String, vararg files: JSONObject) =
    JSONObject().put("tag_name",tag).put("assets",JSONArray(files.toList()))

fun main(args: Array<String>) {
    val directory = File(args[0]).apply { check(mkdirs()) }
    val first = File(args[1])
    val second = File(args[2])
    val manifest = File(second.parentFile, "paquete.json").readText()
    val next = PackSpec.parse(manifest)
    check(next.revision == 2 && next.hash != initialPack.hash)
    val version1 = release(initialPack.tag,asset(1,initialPack.name,first.length(),initialPack.hash))
    val version2 = release(next.tag,asset(2,next.name,second.length(),next.hash),
                           asset(3,"paquete.json",manifest.toByteArray().size.toLong()))
    val unpublished = release("ia41-datos-v50").put("draft",true)
    val beta = release("ia41-datos-v30").put("prerelease",true)
    val unrelated = release("app-309.11")
    val missing = release("ia41-datos-v11")
    val ten = manifest.replace("-datos-v2.zip", "-datos-v10.zip").replace("v2\"","v10\"")
        .replace("\"revision\": 2", "\"revision\": 10")
    val version10 = release("ia41-datos-v10",asset(4,"LifeQuest-IA41-datos-v10.zip",second.length(),next.hash),
                            asset(5,"paquete.json",ten.toByteArray().size.toLong()))
    var feed = JSONArray()
    var wrongRange = false
    val responses = mutableListOf<Response>()
    val http = ModelHttp { uri ->
        check(uri.host == "api.github.com")
        val response = when (uri.path.substringAfterLast('/')) {
            "releases" -> Response(uri) { feed.toString().byteInputStream() }
            "3" -> Response(uri) { manifest.byteInputStream() }
            "5" -> Response(uri) { ten.byteInputStream() }
            "1" -> Response(uri) { first.inputStream() }
            "2" -> {
                val n = File(directory,"ai-incomplete").length()
                val start = if (wrongRange) n + 1 else n
                Response(uri, if (n > 0) 206 else 200,
                    mapOf("Content-Range" to "bytes $start-${second.length()-1}/${second.length()}")) {
                    second.inputStream().apply { check(skip(n) == n) }
                }
            }
            else -> error("Unexpected URL")
        }
        responses.add(response)
        response
    }
    fun latest() = http.latest(MODEL_REPO, "")
    check(latest() == null)
    feed = JSONArray(listOf(unrelated, unpublished, beta, version1))
    val original = checkNotNull(latest())
    check(!original.skipped && original.pack == initialPack)
    feed.put(release("ia42-datos-v1",asset(9,"other.zip",1)))
    var required = 0
    check(http.latest(MODEL_REPO,"") { required = it }!!.pack.revision == 1 && required == 42)
    feed.put(version2).put(version10)
    check(latest()!!.pack.revision == 10)
    feed = JSONArray(listOf(unrelated, missing, version1, version2))
    val offer = checkNotNull(latest())
    check(offer.skipped && offer.pack.revision == 2)
    for (bad in listOf(manifest.replace("es40.sqlite","../sqlite"),manifest.replace("es40.sqlite","model2.npz"),
        manifest.replace("v2.zip","v3.zip"),manifest.replace("\"engine\": 41","\"engine\": 45"),
        manifest.replace(next.size.toString(),"100000000"),manifest.replace(next.disk.toString(),"1"))) {
        check(runCatching { PackSpec.parse(bad) }.exceptionOrNull() is ZipException)
    }
    val trace = mutableListOf<Response>()
    ModelHttp { uri ->
        val r = if (uri.host == "api.github.com")
            Response(uri,302,mapOf("Location" to "https://release-assets.githubusercontent.com/binary")) { error("redirect") }
        else Response(uri) { byteArrayOf().inputStream() }
        trace.add(r)
        r
    }.open(original.url(),"dummy",true).disconnect()
    check(trace.first().getRequestProperty("Authorization") == "Bearer dummy")
    check(trace.last().getRequestProperty("Authorization") == null)
    check(runCatching { http.open("https://other.invalid/example","",true) }.isFailure)
    println("OK releases, numeric ordering, beta/draft, invalid metadata, URL and token boundaries")
    val store = ModelPack(directory,http)
    fun revision() = store.status()["installedRevision"]
    check(revision() == 0)
    store.install(null, "", {first.inputStream()}, {}) { _,_,_ -> }
    check(revision() == 1 && store.ready() && store.folder.list()!!.size == 21)
    val old = File(directory,"ai-previous")
    check(store.folder.renameTo(old))
    check(ModelPack(directory).ready() && revision() == 1 && !old.exists())
    val corrupted = runCatching { store.install(offer, "", {first.inputStream()}, {}) { _,_,_ -> } }
    check(corrupted.exceptionOrNull() is ZipException && revision() == 1)
    println("OK real import, cold start, crash recovery, corrupted update preserves v1")
    val partial = File(directory, "ai-incomplete")
    fun stop() {
        val interrupted = runCatching {
            store.install(offer, "", null, {}) { _,n,_ -> if (n > 512000) store.cancel = true }
        }
        store.cancel = false
        check(interrupted.exceptionOrNull() is InterruptedIOException && revision() == 1)
        check(partial.length() in 1 until next.size)
    }
    stop()
    wrongRange = true
    check(runCatching { store.install(offer, "", null, {}) { _,_,_ -> } }.exceptionOrNull() is ZipException)
    check(revision() == 1 && !partial.exists())
    wrongRange = false
    stop()
    val offset = partial.length()
    val stages = mutableSetOf<String>()
    store.install(offer, "", null, { check(revision() == 1) }) { stage,_,_ -> stages.add(stage) }
    check(responses.last().getRequestProperty("Range") == "bytes=$offset-")
    check(stages == setOf("download","verify","install"))
    check(revision() == 2 && !old.exists() && !partial.exists())
    check(ModelPack(directory).status()["installedRevision"] == 2)
    check(runCatching { store.install(original, "", null, {}) { _,_,_ -> } }.exceptionOrNull()?.message == "older")
    check(revision() == 2)
    store.discard()
    check(revision() == 2)
    store.remove()
    check(revision() == 0)
    store.install(original, "", null, {}) { _,_,_ -> }
    check(revision() == 1)
    println("OK cancel, bad range, resume, v2 activation, restart, downgrade refusal, removal, first download")
}
