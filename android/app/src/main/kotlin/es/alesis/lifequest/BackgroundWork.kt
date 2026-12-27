package es.alesis.lifequest

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Mantiene viva la app mientras descarga, instala o piensa, y enseña cómo va.
 * Todo se llama desde el hilo principal.
 */
class BackgroundWork : Service() {
    private class Task(var title: String, var text: String, var percent: Int, var now: Boolean)

    companion object {
        private const val CHANNEL = "lifequest_work"
        private const val RUNNING = 7301
        private val tasks = LinkedHashMap<String, Task>()
        private var service: BackgroundWork? = null

        /** Idioma de la app, para los textos que pone Android. */
        var english = false
        fun tr(es: String, en: String) = if (english) en else es

        private fun manager(context: Context) =
            context.getSystemService(NotificationManager::class.java)

        private fun channel(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            manager(context).createNotificationChannel(NotificationChannel(
                CHANNEL, tr("Descargas y tareas en curso", "Downloads and running tasks"),
                NotificationManager.IMPORTANCE_LOW,
            ))
        }

        @Suppress("DEPRECATION")
        private fun builder(context: Context): Notification.Builder {
            channel(context)
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            val tap = PendingIntent.getActivity(context, 0, open ?: Intent(),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
                else Notification.Builder(context)
            return b.setSmallIcon(R.drawable.lifequest_icon_monochrome).setContentIntent(tap)
                .setOnlyAlertOnce(true)
        }

        private fun current(context: Context): Notification {
            val task = tasks.values.lastOrNull()
            val b = builder(context)
                .setContentTitle(task?.title ?: "LifeQuest")
                .setOngoing(true)
            if (task != null) {
                if (task.text.isNotEmpty()) b.setContentText(task.text)
                b.setProgress(100, task.percent.coerceIn(0, 100), task.percent < 0)
                // Lo corto (una respuesta) ni se llega a ver; las descargas, al momento.
                if (Build.VERSION.SDK_INT >= 31 && task.now)
                    b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            return b.build()
        }

        fun show(context: Context, id: String, title: String, text: String,
                 percent: Int, now: Boolean) {
            val known = tasks[id]
            if (known != null) {
                if (known.title == title && known.text == text && known.percent == percent) return
                known.title = title; known.text = text; known.percent = percent
                service?.refresh()
                return
            }
            clear(context, id) // el resultado anterior ya no vale
            tasks[id] = Task(title, text, percent, now)
            val running = service
            if (running != null) return running.refresh()
            val app = context.applicationContext
            try {
                val intent = Intent(app, BackgroundWork::class.java)
                if (Build.VERSION.SDK_INT >= 26) app.startForegroundService(intent)
                else app.startService(intent)
            } catch (e: Exception) {
                // Android no deja empezarlo desde segundo plano: se sigue sin aviso.
                android.util.Log.w("LifeQuest", "Sin servicio en primer plano", e)
            }
        }

        /** Termina una tarea y, si se pide, deja un aviso con el resultado. */
        fun finish(context: Context, id: String, title: String?, text: String?) {
            tasks.remove(id)
            service?.refresh()
            if (title == null) return
            try {
                val note = builder(context).setContentTitle(title).setAutoCancel(true)
                if (text != null) note.setContentText(text)
                manager(context).notify(RUNNING + 1 + (id.hashCode() and 0xff), note.build())
            } catch (e: SecurityException) {
                android.util.Log.w("LifeQuest", "Sin permiso de avisos", e)
            }
        }

        fun clear(context: Context, id: String) =
            manager(context).cancel(RUNNING + 1 + (id.hashCode() and 0xff))
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        service = this
        val note = current(this)
        try {
            if (Build.VERSION.SDK_INT >= 29)
                startForeground(RUNNING, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            else startForeground(RUNNING, note)
        } catch (e: Exception) {
            android.util.Log.w("LifeQuest", "Sin servicio en primer plano", e)
        }
        // La tarea pudo terminar antes de que el servicio llegara a arrancar.
        if (tasks.isEmpty()) end()
        return START_NOT_STICKY
    }

    private fun refresh() {
        if (tasks.isEmpty()) return end()
        try { manager(this).notify(RUNNING, current(this)) } catch (_: SecurityException) {}
    }

    @Suppress("DEPRECATION")
    private fun end() {
        if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE)
        else stopForeground(true)
        service = null
        stopSelf()
    }

    override fun onDestroy() {
        if (service === this) service = null
        super.onDestroy()
    }
}
