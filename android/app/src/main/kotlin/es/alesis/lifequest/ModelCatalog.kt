package es.alesis.lifequest

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.util.zip.ZipException
import org.json.JSONArray
import org.json.JSONObject

internal const val MODEL_REPO = "Alesis124/LifeQuest-IA"
internal const val LEGACY_REPO = "Alesis124/LifeQuest"
internal const val ENGINE = 41
internal const val PACK_LIMIT = 100_000_000L
internal const val MANIFEST_LIMIT = 32_768
private val digest = Regex("[0-9a-f]{64}")
private val updateTag = Regex("ia([1-9][0-9]{0,5})-datos-v([1-9][0-9]{0,7})")

internal fun verifyPack(condition: Boolean) {
    if (!condition) throw ZipException("Invalid package")
}

internal data class PackSpec(
    val revision: Int, val size: Long, val hash: String,
    val entries: Map<String, DataInstaller.Spec>, val manifest: String? = null,
) {
    val disk = entries.values.sumOf { it.size }
    val tag get() = if (revision == 1) "ia40-datos-v1" else "ia41-datos-v$revision"
    val name get() = if (revision == 1) "LifeQuest-IA40-datos.zip" else "LifeQuest-IA41-datos-v$revision.zip"
    fun summary() = mapOf<String, Any>(
        "revision" to revision, "size" to size, "disk" to disk,
        "hash" to hash, "name" to name, "engine" to ENGINE,
    )

    companion object {
        // Only accept the existing data format. No scripts, URLs or paths from
        // a downloaded manifest are used to choose files or network locations.
        fun parse(text: String): PackSpec {
            try {
                verifyPack(text.length <= MANIFEST_LIMIT)
                val data = JSONObject(text)
                val rev = data.getInt("revision")
                verifyPack(rev in 2..99_999_999 && data.getInt("format") == 1 && data.getInt("engine") == ENGINE)
                val files = data.getJSONArray("files")
                verifyPack(files.length() == initialPack.entries.size)
                val entries = mutableMapOf<String, DataInstaller.Spec>()
                for (i in 0 until files.length()) {
                    val f = files.getJSONObject(i)
                    val key = f.getString("name")
                    val size = f.getLong("size")
                    val sha = f.getString("sha256")
                    verifyPack(key in initialPack.entries && key !in entries)
                    verifyPack(size in 1..220_000_000L && digest.matches(sha))
                    entries[key] = DataInstaller.Spec(size, sha)
                }
                val pack = PackSpec(rev, data.getLong("size"), data.getString("sha256"), entries, text)
                verifyPack(pack.size in 1 until PACK_LIMIT && digest.matches(pack.hash))
                verifyPack(pack.disk == data.getLong("installed") && pack.disk <= 240_000_000L)
                verifyPack(pack.name == data.getString("name") && pack.tag == data.getString("tag"))
                return pack
            } catch (e: org.json.JSONException) {
                throw ZipException("Invalid manifest")
            }
        }
    }
}

internal fun validRepo(repo: String) =
    Regex("[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+").matches(repo) && ".." !in repo

// The metadata and asset IDs come only from the selected repository over HTTPS.
// Credentials are supplied per operation and never follow a redirect to the CDN.
internal class ModelHttp(private val connect: (URI) -> HttpURLConnection = {
    it.toURL().openConnection() as HttpURLConnection
}) {
    fun open(url: String, token: String, binary: Boolean, offset: Long = 0): HttpURLConnection {
        var current = URI(url)
        repeat(5) {
            val host = current.host?.lowercase() ?: throw IOException("host")
            require(current.scheme == "https" && current.userInfo == null && current.port in listOf(-1,443) &&
                (host == "api.github.com" || host == "github.com" || host.endsWith(".githubusercontent.com")))
            val conn = connect(current)
            try {
                conn.connectTimeout = if (offset > 0) 16000 else 10000
                conn.readTimeout = if (binary) 25000 else 12000
                conn.instanceFollowRedirects = false
                conn.useCaches = false
                conn.setRequestProperty("User-Agent","LifeQuest-Android/1.0.0")
                conn.setRequestProperty("Accept-Encoding", "identity")
                conn.setRequestProperty("Accept", if (binary) "application/octet-stream" else "application/vnd.github+json")
                if (offset > 0) conn.setRequestProperty("Range", "bytes=$offset-")
                if (host == "api.github.com" && token.isNotBlank()) conn.setRequestProperty("Authorization","Bearer $token")
                when (conn.responseCode) {
                    200,206 -> return conn
                    301,302,303,307,308 -> {
                        val target = conn.getHeaderField("Location") ?: throw IOException("redirect")
                        current = current.resolve(target)
                    }
                    403 -> error(if (conn.getHeaderField("X-RateLimit-Remaining") == "0") "rate" else "access")
                    429 -> error("rate")
                    401,404 -> error("access")
                    else -> throw IOException("network")
                }
            } catch (e: Exception) { conn.disconnect(); throw e }
            conn.disconnect()
        }
        throw IOException("redirect")
    }

    private fun read(url: String, token: String, asset: Boolean, max: Int): ByteArray {
        val conn = open(url, token, asset)
        try {
            if (conn.responseCode != 200) throw IOException("response")
            val out = ByteArrayOutputStream()
            conn.inputStream.use { input ->
                val buf = ByteArray(8192)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    verifyPack(out.size() + n <= max)
                    out.write(buf, 0, n)
                }
            }
            return out.toByteArray()
        } finally { conn.disconnect() }
    }

    private fun matches(asset: JSONObject, size: Long, hash: String): Boolean {
        val d = asset.optString("digest", "")
        return asset.getLong("size") == size && (d.isEmpty() || d == "null" || d == "sha256:$hash")
    }

    /** Until the independent repository has its base, only the immutable
     * historical v1 can be borrowed. Never send a token to the legacy host. */
    fun forApp(repo: String, token: String, feed: LanguageFeed, requires: (Int) -> Unit): Offer? {
        val migrate = repo == MODEL_REPO && token.isBlank()
        val primary = try {
            latest(repo, token, feed, requires)
        } catch (e: IllegalStateException) {
            if (!migrate || e.message != "access") throw e
            null
        }
        if (primary != null || !migrate) return primary
        return try {
            latest(LEGACY_REPO, "")?.takeIf { it.pack == initialPack }
        } catch (e: Exception) {
            // Existing installations can still receive new language packs.
            if (feed.best == null) throw e
            null
        }
    }

    fun latest(repo: String, token: String, language: LanguageFeed? = null, requires: (Int) -> Unit = {}): Offer? {
        require(validRepo(repo) && (token.isBlank() || repo == MODEL_REPO))
        val base = "https://api.github.com/repos/$repo/releases"
        val releases = sortedMapOf<Int, JSONObject>(reverseOrder())
        // Don't confuse an application release, a beta, or v9 with the newest v10.
        var page = 1
        while (true) {
            val list = JSONArray(String(read("$base?per_page=50&page=$page", token, false, 4_000_000), Charsets.UTF_8))
            for (i in 0 until list.length()) {
                val r = list.getJSONObject(i)
                if (r.optBoolean("draft") || r.optBoolean("prerelease")) continue
                language?.accept(r)
                val tag = r.optString("tag_name")
                val n = if (tag == initialPack.tag) 1 else {
                    val match = updateTag.matchEntire(tag) ?: continue
                    val engine = match.groupValues[1].toInt()
                    if (engine > ENGINE && (r.optJSONArray("assets")?.length() ?: 0) > 0) requires(engine)
                    if (engine != ENGINE) continue
                    match.groupValues[2].toInt().takeIf { it > 1 } ?: continue
                }
                releases[n] = r
            }
            if (list.length() < 50) break
            if (page++ >= 10) throw IOException("catalog too large")
        }
        var invalid = false
        for ((rev, release) in releases) {
            try {
                val files = release.getJSONArray("assets")
                fun asset(name: String): JSONObject {
                    for (i in 0 until files.length()) {
                        val a = files.getJSONObject(i)
                        if (a.optString("name") == name && a.optString("state") == "uploaded" && a.getLong("id") > 0) return a
                    }
                    throw ZipException("Missing asset")
                }
                val pack = if (rev == 1) initialPack else {
                    val meta = asset("paquete.json")
                    verifyPack(meta.getLong("size") in 1..MANIFEST_LIMIT.toLong())
                    val bytes = read("$base/assets/" + meta.getLong("id"), token, true, MANIFEST_LIMIT)
                    val hash = DataInstaller.hex(java.security.MessageDigest.getInstance("SHA-256").digest(bytes))
                    verifyPack(matches(meta, bytes.size.toLong(), hash))
                    PackSpec.parse(String(bytes, Charsets.UTF_8).removePrefix("\uFEFF"))
                }
                verifyPack(pack.revision == rev)
                val zip = asset(pack.name)
                verifyPack(matches(zip, pack.size, pack.hash))
                return Offer(repo, pack, zip.getLong("id"), invalid)
            } catch (_: ZipException) { invalid = true }
              catch (_: org.json.JSONException) { invalid = true }
        }
        if (invalid) throw ZipException("No valid package")
        return null
    }
}

internal data class Offer(val repo: String, val pack: PackSpec, val assetId: Long, val skipped: Boolean) {
    fun matchesRequest(requested: String?, token: String): Boolean =
        (repo == requested && (token.isEmpty() || repo == MODEL_REPO)) ||
            (requested == MODEL_REPO && repo == LEGACY_REPO && token.isEmpty() && pack == initialPack)

    fun url() = "https://api.github.com/repos/$repo/releases/assets/$assetId"
}
