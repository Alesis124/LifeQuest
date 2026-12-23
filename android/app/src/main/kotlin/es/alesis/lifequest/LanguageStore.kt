package es.alesis.lifequest

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.InterruptedIOException
import org.json.JSONObject

internal const val LANGUAGE_MAX = 1_500_000L
internal val firstLanguage = LanguageSpec(
    44, 194450L, "0d5abcf512a7a323d133932a4f2492fda7b118e2bb139d029de9db01942250ed"
)
private val languageTag = Regex("ia-lenguaje-v([1-9][0-9]{0,7})")
private val languageName = Regex("LifeQuest-IA([1-9][0-9]{0,7})-([a-f0-9]{64})[.]json")

internal data class LanguageSpec(val version: Int, val size: Long, val hash: String) {
    val name get() = "LifeQuest-IA$version-$hash.json"
    fun summary() = mapOf<String, Any>(
        "languageRevision" to version, "languageSize" to size, "languageHash" to hash
    )
}

internal data class LanguageOffer(val repo: String, val spec: LanguageSpec, val assetId: Long) {
    fun url() = "https://api.github.com/repos/$repo/releases/assets/$assetId"
}

/** Consume the same stable feed as the weights, regardless of GitHub's Latest label. */
internal class LanguageFeed(private val repo: String) {
    var best: LanguageOffer? = null
        private set
    private var invalid = 0
    val skipped get() = invalid > (best?.spec?.version ?: 0)

    fun accept(release: JSONObject) {
        if (release.optBoolean("draft") || release.optBoolean("prerelease")) return
        val version = languageTag.matchEntire(release.optString("tag_name"))
            ?.groupValues?.get(1)?.toInt() ?: return
        if (version < 44 || version <= (best?.spec?.version ?: 0)) return
        val files = release.optJSONArray("assets")
        val item = if (files?.length() == 1) files.optJSONObject(0) else null
        val name = item?.let { languageName.matchEntire(it.optString("name")) }
        if (name != null) {
            val hash = name.groupValues[2]
            val id = item.optLong("id")
            val size = item.optLong("size")
            val digest = item.optString("digest", "")
            if (name.groupValues[1].toInt() == version && size in 1..LANGUAGE_MAX &&
                id > 0 && item.optString("state") == "uploaded" &&
                (digest.isEmpty() || digest == "null" || digest == "sha256:$hash")) {
                best = LanguageOffer(repo, LanguageSpec(version, size, hash), id)
                return
            }
        }
        invalid = maxOf(version, invalid)
    }
}

/** All operations run on the same worker as the local assistant. A partial
 * download never has a valid filename. Always keep the last known good file
 * until the new contents are flushed, validated and atomically renamed. */
internal class LanguageStore(root: File, private val http: ModelHttp) {
    private val dir = File(root, "ia-language-v1")
    private val part = File(dir, ".writing")
    private var cached: LanguageSpec? = null
    fun file(spec: LanguageSpec) = File(dir, spec.name)

    fun current(): LanguageSpec? {
        cached?.let { if (file(it).length() == it.size) return it }
        cached = null
        val files = dir.listFiles()?.mapNotNull { f ->
            val m = languageName.matchEntire(f.name) ?: return@mapNotNull null
            val v = m.groupValues[1].toInt()
            if (v < 44 || !f.isFile || f.length() !in 1..LANGUAGE_MAX) return@mapNotNull null
            LanguageSpec(v, f.length(), m.groupValues[2])
        }?.sortedByDescending { it.version } ?: return null
        for (spec in files) {
            try {
                file(spec).inputStream().use {
                    DataInstaller.verifiedCopy(it, null, DataInstaller.Spec(spec.size, spec.hash)) {}
                }
                cached = spec
                return spec
            } catch (_: IOException) { /* after a crash try the previous snapshot */ }
        }
        return null
    }

    fun status() = current()?.summary() ?: mapOf("languageRevision" to 0, "languageSize" to 0L)
    fun remove() {
        cached = null
        if (!dir.deleteRecursively()) throw IOException("remove")
    }

    fun install(
        offer: LanguageOffer, token: String, local: (() -> InputStream?)?,
        validate: (File) -> Boolean, cancelled: () -> Boolean,
        progress: (String, Long, Long) -> Unit,
    ) {
        val spec = offer.spec
        val live = current()
        if (live != null && live.version >= spec.version) {
            if (live == spec) return
            error("older")
        }
        require(validRepo(offer.repo) && (token.isBlank() || offer.repo == MODEL_REPO))
        verifyPack(spec.version in 44..99_999_999 && spec.size in 1..LANGUAGE_MAX &&
            languageName.matches(spec.name) && (local != null || offer.assetId > 0L))
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("language")
        if (dir.usableSpace < spec.size + 500_000L) error("storage")
        fun active() { if (cancelled()) throw InterruptedIOException("cancel") }
        val state = if (local == null) "language" else "import"
        progress(state, 0, spec.size)
        active()
        val conn = if (local == null) http.open(offer.url(), token, true) else null
        try {
            if (conn != null && conn.responseCode != 200) throw IOException("response")
            val source = local?.invoke() ?: conn?.inputStream ?: throw IOException("missing")
            var n = 0L
            source.use { input ->
                FileOutputStream(part).use { output ->
                    DataInstaller.verifiedCopy(input, output, DataInstaller.Spec(spec.size, spec.hash)) {
                        active()
                        n += it
                        progress(state, n, spec.size)
                    }
                    output.fd.sync()
                }
            }
            progress("verify", 0, spec.size)
            active()
            verifyPack(validate(part))
            active()
            if (!part.renameTo(file(spec))) throw IOException("switch")
            cached = spec
            // Retain a single fallback. No conversation or profile files live here.
            dir.listFiles()?.forEach {
                if (it.name != spec.name && it.name != live?.name &&
                    languageName.matches(it.name)) it.delete()
            }
        } finally {
            conn?.disconnect()
            part.delete()
        }
    }
}
