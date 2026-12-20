package es.alesis.lifequest

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import org.json.JSONObject

class QuestWidgetProvider: DashboardWidget("today","Racha")
class PendingWidgetProvider: DashboardWidget("pending","Hoy")
class NotesWidgetProvider: DashboardWidget("notes","Notas")

abstract class DashboardWidget(private val page:String,private val label:String):HomeWidgetProvider(){
    override fun onUpdate(context:Context,manager:AppWidgetManager,ids:IntArray,data:SharedPreferences){
        val all=runCatching{ JSONObject(requireNotNull(data.getString("lq_dashboard",null))) }.getOrNull()
        val key=SimpleDateFormat("yyyy-MM-dd",Locale.US).format(Date())
        val day=all?.optJSONObject("days")?.optJSONObject(key)
        var top="Abre LifeQuest"
        var detail=if(all==null)"Accede a tu perfil" else "Actualiza el resumen de hoy"
        if(all!=null && page=="notes"){
            val count=all.optInt("count")
            top=when(count){ 0->"Sin notas";1->"1 nota";else->"$count notas" }
            detail=all.optString("notes").ifBlank { "Toca para abrir Notas" }
        }else if(day!=null){
            val pending=day.optInt("pending")
            val total=day.optInt("total")
            val remaining=when(pending){0->"Nada pendiente";1->"1 pendiente";else->"$pending pendientes"}
            if(page=="pending"){
                top=remaining
                detail=day.optString("tasks").ifBlank{if(total>0&&pending==0)"¡Todo listo por hoy!" else "Toca para ver tus tareas"}
            }else{
                val streak=day.optInt("streak")
                top=if(streak==1)"1 día de racha" else "$streak días de racha"
                detail="${total-pending}/$total completadas · $remaining"
            }
        }
        for(id in ids){
            val view=RemoteViews(context.packageName,R.layout.quest_widget)
            view.setTextViewText(R.id.heading,"LifeQuest   /   $label")
            if(all!=null)view.setTextColor(R.id.heading,all.optLong("accent",0xffc4b0ffL).toInt())
            view.setTextViewText(R.id.summary,top)
            view.setTextViewText(R.id.pending,detail)
            view.setOnClickPendingIntent(R.id.root,HomeWidgetLaunchIntent.getActivity(context,MainActivity::class.java, Uri.parse("lifequest://widget/$page")))
            manager.updateAppWidget(id,view)
        }
    }
}
