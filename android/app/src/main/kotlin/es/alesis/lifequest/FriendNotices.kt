package es.alesis.lifequest

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONArray
import org.json.JSONObject

/**
 * Cada media hora, más o menos, pregunta al servidor si hay solicitudes o retos
 * nuevos y lo dice con una notificación. No guarda la sesión: usa una clave que
 * solo sirve para leer esos avisos.
 */
class FriendNotices : JobService() {
    companion object {
        private const val PREFS = "lifequest_notices"
        private const val CHANNEL = "lifequest_friends"
        private const val REPEAT = 7401
        private const val SOON = 7402
        private const val INTERVAL = 30 * 60 * 1000L
        private const val REQUESTS = 7411
        private const val ACCEPTED = 7412
        private const val CHALLENGES = 7413

        private fun prefs(context: Context) =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        private fun jobs(context: Context) =
            context.getSystemService(JobScheduler::class.java)

        private fun manager(context: Context) =
            context.getSystemService(NotificationManager::class.java)

        private fun stopJobs(context: Context) {
            jobs(context).cancel(REPEAT)
            jobs(context).cancel(SOON)
        }

        /**
         * Empieza a mirar con [key], o deja de hacerlo si es `null`. Devuelve
         * `false` si el servidor ya rechazó esa clave y hace falta otra.
         */
        fun configure(context: Context, key: String?, url: String?, english: Boolean): Boolean {
            val app = context.applicationContext
            val prefs = prefs(app)
            synchronized(FriendNotices::class.java) {
                if (key == null) {
                    stopJobs(app)
                    prefs.edit().clear().apply()
                    listOf(REQUESTS, ACCEPTED, CHALLENGES).forEach(manager(app)::cancel)
                    return true
                }
                require(url != null && url.startsWith("https://"))
                if (key == prefs.getString("rejected", null)) return false
                val edit = prefs.edit()
                // Otra clave puede ser otra cuenta: lo ya avisado no vale.
                if (key != prefs.getString("key", null)) edit.remove("seen").remove("rejected")
                edit.putString("key", key).putString("url", url)
                    .putBoolean("english", english).apply()
            }
            val service = ComponentName(app, FriendNotices::class.java)
            val jobs = jobs(app)
            if (jobs.getPendingJob(REPEAT) == null) {
                jobs.schedule(JobInfo.Builder(REPEAT, service)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPeriodic(INTERVAL).setPersisted(true).build())
            }
            // La primera vez hay que anotar qué había ya, sin esperar media hora.
            if (!prefs.contains("seen")) {
                jobs.schedule(JobInfo.Builder(SOON, service)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setMinimumLatency(2000L).build())
            }
            return true
        }

        private fun list(data: JSONObject, name: String): JSONArray =
            data.optJSONArray(name) ?: JSONArray()
    }

    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            try {
                check()
            } catch (e: Exception) {
                // Sin conexión o respuesta rara: se vuelve a probar en la siguiente.
                android.util.Log.w("LifeQuest", "No se pudieron mirar los avisos: ${e.javaClass.simpleName}")
            }
            jobFinished(params, false)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    private fun check() {
        val prefs = prefs(this)
        val key = prefs.getString("key", null) ?: return
        val url = prefs.getString("url", null) ?: return
        val connection = URL("$url/notices").openConnection() as HttpURLConnection
        val body = try {
            connection.connectTimeout = 15000
            connection.readTimeout = 15000
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("Authorization", "Notice $key")
            when (connection.responseCode) {
                200 -> connection.inputStream.bufferedReader().use { it.readText() }
                401 -> return reject(key)
                else -> return
            }
        } finally {
            connection.disconnect()
        }
        tell(key, JSONObject(body))
    }

    private fun reject(key: String) = synchronized(FriendNotices::class.java) {
        if (key == prefs(this).getString("key", null)) {
            prefs(this).edit().putString("rejected", key).apply()
            stopJobs(this)
        }
    }

    private fun tell(key: String, data: JSONObject) = synchronized(FriendNotices::class.java) {
        val prefs = prefs(this)
        // Mientras se preguntaba se pudo cerrar la sesión o cambiar de cuenta.
        if (key != prefs.getString("key", null)) return@synchronized
        val english = prefs.getBoolean("english", false)
        fun tr(es: String, en: String) = if (english) en else es

        val requests = list(data, "requests")
        val accepted = list(data, "accepted")
        val challenges = list(data, "challenges")
        val asked = (0 until requests.length()).associate { "r:${requests.getString(it)}" to requests.getString(it) }
        val yes = (0 until accepted.length()).associate { "a:${accepted.getString(it)}" to accepted.getString(it) }
        val duels = (0 until challenges.length()).map(challenges::getJSONObject)
            .associateBy { "c:${it.getLong("id")}" }

        val current = asked.keys + yes.keys + duels.keys
        val before = prefs.getStringSet("seen", null)
        // Quien ya era amigo antes de activar los avisos no se anuncia.
        val known = (before ?: yes.keys).filter { it in current }.toMutableSet()

        // Con la app a la vista no se avisa: se hará luego si sigue pendiente.
        if (!MainActivity.visible && manager(this).areNotificationsEnabled()) {
            val newAsked = asked.filterKeys { it !in known }
            if (newAsked.isNotEmpty()) {
                notify(REQUESTS, "amigos",
                    tr("Solicitud de amistad", "Friend request"),
                    newAsked.values.singleOrNull()?.let { tr("@$it quiere ser tu amigo", "@$it wants to be your friend") }
                        ?: tr("Tienes ${newAsked.size} solicitudes de amistad", "You have ${newAsked.size} friend requests"))
                known.addAll(newAsked.keys)
            }
            val newYes = yes.filterKeys { it !in known }
            if (newYes.isNotEmpty()) {
                notify(ACCEPTED, "amigos",
                    tr("Nuevo amigo", "New friend"),
                    newYes.values.singleOrNull()?.let { tr("@$it ha aceptado tu solicitud", "@$it accepted your request") }
                        ?: tr("${newYes.size} personas han aceptado tu solicitud", "${newYes.size} people accepted your request"))
                known.addAll(newYes.keys)
            }
            val newDuels = duels.filterKeys { it !in known }
            if (newDuels.isNotEmpty()) {
                val one = newDuels.values.singleOrNull()
                val text = if (one == null)
                    tr("Tienes ${newDuels.size} retos nuevos", "You have ${newDuels.size} new challenges")
                else {
                    val name = one.getString("name")
                    val days = one.getInt("days")
                    val length = if (days == 1) tr("1 día", "1 day") else tr("$days días", "$days days")
                    val goal = if (one.optString("kind") == "habit") one.optString("title")
                        else tr("sumar más XP", "earn more XP")
                    tr("@$name te ha retado: $goal, $length", "@$name challenged you: $goal, $length")
                }
                notify(CHALLENGES, "retos", tr("Nuevo reto", "New challenge"), text)
                known.addAll(newDuels.keys)
            }
        }
        prefs.edit().putStringSet("seen", known).apply()
    }

    @Suppress("DEPRECATION")
    private fun notify(id: Int, open: String, title: String, text: String) {
        val english = prefs(this).getBoolean("english", false)
        if (Build.VERSION.SDK_INT >= 26) manager(this).createNotificationChannel(NotificationChannel(
            CHANNEL, if (english) "Friends" else "Amigos", NotificationManager.IMPORTANCE_DEFAULT))
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("lq_open", open)
        val tap = PendingIntent.getActivity(this, id, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
            else Notification.Builder(this)
        builder.setSmallIcon(R.drawable.lifequest_icon_monochrome)
            .setContentTitle(title).setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(tap).setAutoCancel(true)
        try {
            manager(this).notify(id, builder.build())
        } catch (e: SecurityException) {
            android.util.Log.w("LifeQuest", "Sin permiso de avisos", e)
        }
    }
}
