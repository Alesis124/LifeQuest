package es.alesis.lifequest

import java.io.*
import java.util.zip.ZipException

/** All mutations run on the same worker as inference. No network calls in status(). */
internal class ModelPack(private val root: File, private val http: ModelHttp = ModelHttp()) {
    val folder = File(root, "ai-data-v1")
    private val stage = File(root, "ai-stage")
    private val backup = File(root, "ai-previous")
    private val part = File(root, "ai-incomplete")
    private val marker = File(root, "ai-incomplete.sha256")
    private val importing = File(root, "ai-import")
    @Volatile var cancel = false

    private fun read(dir: File): PackSpec? {
        val pin = File(dir, ".verified")
        if (!pin.isFile || pin.length() != 64L) return null
        return try {
            val hash = pin.readText()
            val meta = File(dir, ".manifest")
            val spec = if (meta.isFile) {
                if (meta.length() > MANIFEST_LIMIT) return null
                PackSpec.parse(meta.readText())
            } else initialPack // also accepts the existing installation from 0.9.12
            spec.takeIf { it.hash == hash && it.entries.all { (key, entry) ->
                val f = File(dir, key)
                f.isFile && f.length() == entry.size
            } }
        } catch (_: IOException) { null }
    }

    private fun current(): PackSpec? {
        val live = read(folder)
        // Recover even if Android killed the process between the two renames.
        if (backup.exists()) {
            if (live == null && read(backup) != null) {
                if (!folder.deleteRecursively() || !backup.renameTo(folder)) error("recover")
                return read(folder)
            }
            if (live != null) backup.deleteRecursively()
        }
        return live
    }

    fun ready() = current() != null
    private fun partialHash(): String = when {
        !marker.exists() -> initialPack.hash
        marker.length() != 64L -> ""
        else -> runCatching { marker.readText() }.getOrDefault("")
    }

    fun status(): Map<String, Any> {
        val live = current()
        return (live ?: initialPack).summary() + mapOf(
            "installed" to (live != null), "installedRevision" to (live?.revision ?: 0),
            "partial" to part.length(), "partialHash" to partialHash(),
        )
    }

    fun discard() {
        for (f in listOf(part, marker, importing, stage)) if (!f.deleteRecursively()) throw IOException("partial")
    }

    fun remove() {
        discard()
        if (!backup.deleteRecursively() || !folder.deleteRecursively()) throw IOException("remove")
    }

    private fun active() { if (cancel) throw InterruptedIOException("cancel") }

    private fun commit(pack: PackSpec, beforeSwitch: () -> Unit) {
        pack.manifest?.let { File(stage, ".manifest").writeText(it) }
        File(stage, ".verified").writeText(pack.hash)
        verifyPack(read(stage)?.hash == pack.hash)
        active()
        if (!backup.deleteRecursively()) throw IOException("previous")
        beforeSwitch()
        if (folder.exists() && !folder.renameTo(backup)) throw IOException("backup")
        if (!stage.renameTo(folder)) {
            if (backup.exists() && !backup.renameTo(folder)) error("recover")
            throw IOException("switch")
        }
        // The freshly verified directory is live. Cleanup is safe to retry.
        backup.deleteRecursively()
    }

    fun install(
        offer: Offer?, token: String, local: (() -> InputStream?)?,
        beforeSwitch: () -> Unit, notify: (String, Long, Long) -> Unit,
    ) {
        val pack = offer?.pack ?: if (local != null) initialPack else error("unpublished")
        val live = current()
        if (live != null && live.revision >= pack.revision) {
            if (live.hash == pack.hash) return
            error("older")
        }
        if (!stage.deleteRecursively() || !importing.deleteRecursively()) throw IOException("stage")
        val file = if (local == null) part else importing
        if (local == null) {
            if (part.length() > pack.size || partialHash() != pack.hash) {
                if (!part.deleteRecursively()) throw IOException("partial")
            }
            marker.writeText(pack.hash)
        }
        if (root.usableSpace < pack.size - file.length() + pack.disk + 8_000_000L) error("storage")
        var received = file.length()
        var last = -1L
        fun emit(state: String, n: Long, total: Long) {
            active()
            if (n == total || n == 0L || n - last >= 256000L || n < last) {
                notify(state, n, total)
                last = n
            }
        }
        try {
            if (received < pack.size) {
                val state = if (local != null) "import" else "download"
                emit(state, received, pack.size)
                val conn = if (local != null) null else http.open(offer!!.url(), token, true, received)
                try {
                    if (conn?.responseCode == 206) {
                        val range = conn.getHeaderField("Content-Range") ?: ""
                        verifyPack(range == "bytes $received-${pack.size - 1}/${pack.size}")
                    } else received = 0L
                    val input = local?.invoke() ?: conn?.inputStream ?: throw IOException("missing")
                    input.use { stream ->
                        FileOutputStream(file, received > 0).buffered().use { out ->
                            val buf = ByteArray(65536)
                            while (true) {
                                active()
                                val n = stream.read(buf)
                                if (n < 0) break
                                received += n
                                verifyPack(received <= pack.size)
                                out.write(buf, 0, n)
                                emit(state, received, pack.size)
                            }
                        }
                    }
                    if (local != null) verifyPack(received == pack.size)
                    if (received != pack.size) throw EOFException()
                } finally { conn?.disconnect() }
            }
            emit("verify", 0, pack.size)
            var done = 0L
            DataInstaller.extract(file, stage, DataInstaller.Spec(pack.size, pack.hash), pack.entries) { bytes ->
                if (bytes == 0L) active() else {
                    done += bytes
                    emit("install", done, pack.disk)
                }
            }
            commit(pack, beforeSwitch)
            part.delete()
            marker.delete()
        } catch (e: Exception) {
            if (e is ZipException || local != null || file.length() >= pack.size) file.delete()
            throw e
        } finally {
            stage.deleteRecursively()
            importing.delete()
        }
    }
}
