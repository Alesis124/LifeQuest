package es.alesis.lifequest

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

/**
 * Sonidos cortos de recompensa. Se reproducen como sonidos del sistema,
 * así que Android los calla con el móvil en silencio o en vibración.
 */
class Sounds(context: Context) {
    private val pool = SoundPool.Builder()
        .setMaxStreams(2)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        )
        .build()
    private val ready = HashSet<Int>()
    private val ids: Map<String, Int>

    init {
        pool.setOnLoadCompleteListener { _, id, status -> if (status == 0) ready.add(id) }
        ids = mapOf(
            "done" to pool.load(context, R.raw.lq_done, 1),
            "streak" to pool.load(context, R.raw.lq_streak, 1),
            "trophy" to pool.load(context, R.raw.lq_trophy, 1),
        )
    }

    fun play(name: String?) {
        val id = ids[name] ?: return
        if (id in ready) pool.play(id, 1f, 1f, 1, 0, 1f)
    }

    fun release() = pool.release()
}
