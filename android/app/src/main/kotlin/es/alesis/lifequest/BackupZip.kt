package es.alesis.lifequest

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipException
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/**
 * La copia completa: un ZIP con los datos (`lifequest.json`) y las fotos y
 * audios de las notas (`media/…`). Solo se aceptan esos nombres, así que un
 * ZIP ajeno no puede escribir en ningún otro sitio.
 */
object BackupZip {
    const val DATA = "lifequest.json"
    private const val MEDIA_FOLDER = "media/"
    private const val DATA_LIMIT = 4_000_000L
    private const val FILE_LIMIT = 200_000_000L
    private const val TOTAL_LIMIT = 2_000_000_000L
    private const val ENTRY_LIMIT = 20_000
    private const val SPARE = 50_000_000L
    private val NAME = Regex("[a-f0-9-]{36}[.](jpg|m4a)")

    /** Guarda [json] y los archivos de [ids] que existan. Devuelve cuántos y cuántos faltaban. */
    fun write(out: OutputStream, json: ByteArray, media: File, ids: List<String>): Pair<Int, Int> {
        require(json.size.toLong() <= DATA_LIMIT)
        var written = 0
        var missing = 0
        ZipOutputStream(out.buffered()).use { zip ->
            zip.putNextEntry(ZipEntry(DATA))
            zip.write(json)
            zip.closeEntry()
            for (id in ids.distinct()) {
                val file = File(media, id)
                if (!NAME.matches(id) || !file.isFile) {
                    missing++
                    continue
                }
                zip.putNextEntry(ZipEntry(MEDIA_FOLDER + id))
                file.inputStream().use { it.copyTo(zip) }
                zip.closeEntry()
                written++
            }
        }
        return written to missing
    }

    private fun copy(from: InputStream, to: OutputStream, limit: Long): Long {
        val buffer = ByteArray(65536)
        var total = 0L
        while (true) {
            val n = from.read(buffer)
            if (n < 0) return total
            total += n
            if (total > limit) throw ZipException("Too big")
            to.write(buffer, 0, n)
        }
    }

    /** Deja los archivos en [stage] y devuelve el texto de los datos. */
    fun read(input: InputStream, stage: File): String {
        clear(stage)
        if (!stage.mkdirs()) throw IOException("stage")
        try {
            var json: String? = null
            var total = 0L
            var count = 0
            ZipInputStream(input.buffered()).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    if (++count > ENTRY_LIMIT) throw ZipException("Too many files")
                    val name = entry.name
                    if (name == DATA && json == null) {
                        val bytes = ByteArrayOutputStream()
                        copy(zip, bytes, DATA_LIMIT)
                        json = bytes.toByteArray().toString(Charsets.UTF_8).removePrefix("\uFEFF")
                    } else if (name.startsWith(MEDIA_FOLDER)) {
                        val id = name.removePrefix(MEDIA_FOLDER)
                        val file = File(stage, id)
                        if (!NAME.matches(id) || file.exists()) continue
                        if (stage.usableSpace < SPARE) error("storage")
                        total += FileOutputStream(file).use { copy(zip, it, FILE_LIMIT) }
                        if (total > TOTAL_LIMIT) throw ZipException("Too big")
                    }
                }
            }
            return json ?: throw ZipException("Not a LifeQuest backup")
        } catch (e: Exception) {
            clear(stage)
            throw e
        }
    }

    /**
     * Pasa a [media] los archivos de [ids] que venían en la copia, sin pisar los
     * que ya estén. Devuelve cuántos quedan disponibles y cuántos faltan.
     */
    fun adopt(stage: File, media: File, ids: List<String>): Pair<Int, Int> {
        var present = 0
        var missing = 0
        if (!media.isDirectory && !media.mkdirs()) throw IOException("media")
        for (id in ids.distinct()) {
            if (!NAME.matches(id)) {
                missing++
                continue
            }
            val target = File(media, id)
            val source = File(stage, id)
            if (target.isFile || (source.isFile && source.renameTo(target))) present++
            else missing++
        }
        clear(stage)
        return present to missing
    }

    fun clear(stage: File) {
        if (stage.exists() && !stage.deleteRecursively()) throw IOException("stage")
    }
}
