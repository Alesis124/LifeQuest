package es.alesis.lifequest

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Recibe los enlaces de amistad y el texto compartido desde otras apps y los
 * entrega a la única ventana de LifeQuest, sin abrir una segunda.
 */
class LinkActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        // Abrir desde «recientes» no debe repetir lo que ya se recibió.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) forward(intent)
        finish()
    }

    private fun forward(source: Intent) {
        val next = Intent(this, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (source.action == Intent.ACTION_SEND) {
            val text = source.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.take(20000) ?: return
            val title = source.getStringExtra(Intent.EXTRA_SUBJECT) ?: source.getStringExtra(Intent.EXTRA_TITLE)
            next.putExtra("lq_text", text)
            next.putExtra("lq_title", title.orEmpty().take(200))
        } else {
            val data = source.data ?: return
            if (data.scheme != "lifequest" || data.host != "amigo") return
            val friend = data.lastPathSegment?.takeIf { it.length <= 2200 } ?: return
            next.putExtra("lq_friend", friend)
        }
        startActivity(next)
    }
}
