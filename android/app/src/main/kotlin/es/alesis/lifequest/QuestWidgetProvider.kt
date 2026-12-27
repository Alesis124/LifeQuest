package es.alesis.lifequest

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import org.json.JSONObject

class QuestWidgetProvider: DashboardWidget("streak",R.layout.quest_widget)
class PendingWidgetProvider: DashboardWidget("pending",R.layout.pending_widget)
class NotesWidgetProvider: DashboardWidget("notes",R.layout.notes_widget)
class PassWidgetProvider: DashboardWidget("pass",R.layout.pass_widget)
class SummaryWidgetProvider: DashboardWidget("today",R.layout.summary_widget)

private val levels=intArrayOf(R.drawable.lq_crest_0,R.drawable.lq_crest_1,R.drawable.lq_crest_2,
    R.drawable.lq_crest_3,R.drawable.lq_crest_4,R.drawable.lq_crest_5,R.drawable.lq_crest_6,
    R.drawable.lq_crest_7,R.drawable.lq_crest_8)
private val taskRows=intArrayOf(R.id.row0,R.id.row1,R.id.row2,R.id.row3,
    R.id.row4,R.id.row5,R.id.row6,R.id.row7)
private val flames=intArrayOf(R.drawable.lq_lit_0,R.drawable.lq_lit_1,R.drawable.lq_lit_2,
    R.drawable.lq_lit_3,R.drawable.lq_lit_4,R.drawable.lq_lit_5)

// A small bitmap keeps the progress ring accurate at every percentage and launcher density.
private fun ring(total:Int, left:Int, accent:Int, known:Boolean):Bitmap {
    val result=Bitmap.createBitmap(160,160,Bitmap.Config.ARGB_8888)
    val c=Canvas(result)
    val p=Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style=Paint.Style.STROKE; strokeWidth=13f; strokeCap=Paint.Cap.ROUND; strokeJoin=Paint.Join.ROUND
        color=0xff383949.toInt()
    }
    c.drawCircle(80f,80f,69f,p)
    if(!known)return result
    val done=left==0
    p.color=if(done)0xff62e0bd.toInt() else accent
    val fraction=if(done)1f else ((total-left).toFloat()/total.coerceAtLeast(1)).coerceIn(0f,1f)
    if(fraction>0)c.drawArc(11f,11f,149f,149f,-90f,360f*fraction,false,p)
    if(done) {
        c.drawPath(Path().apply{moveTo(48f,81f);lineTo(70f,103f);lineTo(114f,56f)},p)
    }else{
        p.style=Paint.Style.FILL
        c.drawPath(Path().apply{moveTo(90f,32f);lineTo(48f,87f);lineTo(76f,87f)
            lineTo(69f,128f);lineTo(114f,70f);lineTo(86f,70f);close()},p)
    }
    return result
}

abstract class DashboardWidget(private val page:String,private val layout:Int):HomeWidgetProvider(){
    // Al cambiar de tamaño se vuelve a dibujar con más o menos información.
    override fun onAppWidgetOptionsChanged(context:Context,manager:AppWidgetManager,id:Int,options:Bundle){
        super.onAppWidgetOptionsChanged(context,manager,id,options)
        onUpdate(context,manager,intArrayOf(id))
    }
    override fun onUpdate(context:Context,manager:AppWidgetManager,ids:IntArray,data:SharedPreferences){
        val all=runCatching{ JSONObject(requireNotNull(data.getString("lq_dashboard",null))) }.getOrNull()
        val key=SimpleDateFormat("yyyy-MM-dd",Locale.US).format(Date())
        val day=all?.optJSONObject("days")?.optJSONObject(key)
        val accent=all?.optLong("accent",0xffc1acffL)?.toInt()?:0xffc1acff.toInt()
        // El idioma lo manda la app; sin datos todavía, el del teléfono.
        val english=if(all==null) Locale.getDefault().language !in setOf("es","ca","gl","eu")
            else all.optString("lang")=="en"
        fun tr(es:String,en:String)=if(english) en else es
        val action=if(all==null)tr("Accede a tu perfil","Sign in to your profile") else tr("Abre LifeQuest","Open LifeQuest")
        for(id in ids){
            val v=RemoteViews(context.packageName,layout)
            fun link(view:Int, target:String){
                v.setOnClickPendingIntent(view,HomeWidgetLaunchIntent.getActivity(context,MainActivity::class.java, Uri.parse("lifequest://widget/$target")))
            }
            fun show(view:Int,label:String)=v.setTextViewText(view,label)
            // En vertical, la altura real del widget es MAX_HEIGHT (en dp).
            val height=manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            fun rows(view:Int, taken:Int, limit:Int)=
                v.setInt(view,"setMaxLines",((height-taken)/19).coerceIn(3,limit))
            link(R.id.root,page)
            if(page=="streak"||page=="pass"||page=="today"){
                val n=day?.optInt("streak")?:0
                val lit=day?.optBoolean("lit")==true
                val flame=if(lit)flames[day!!.optInt("tier").coerceIn(flames.indices)] else R.drawable.lq_unlit
                v.setImageViewResource(R.id.flame,flame)
                v.setContentDescription(R.id.flame,when{
                    day==null->action
                    lit->tr("Objetivo de hoy cumplido","Today's goal met")
                    day.optBoolean("rest")->tr("Día de descanso","Rest day")
                    else->tr("Racha de hoy pendiente","Today's streak pending")
                })
                show(R.id.day_count,day?.let { n.toString() }?:"—")
                show(R.id.day_unit,if(day==null)tr("Abrir","Open") else if(n==1)tr("día","day") else tr("días","days"))
                link(R.id.fire_block,"streak")
            }
            if(page=="pass"||page=="today"){
                val level=day?.optInt("level")?:0
                v.setImageViewResource(R.id.shield,if(level>0)levels[day!!.optInt("rank").coerceIn(levels.indices)] else 0)
                show(R.id.pass_level,if(level>0)tr("Nv. $level","Lv. $level") else tr("Pase","Pass"))
                val left=day?.optInt("daysLeft")?:0
                show(R.id.pass_rank,if(level>0){
                    val shield=day!!.optString("shield")
                    if(left>0)"$left d · $shield" else shield
                } else tr("Abrir","Open"))
                link(R.id.pass_block,"pass")
            }
            if(page=="pending"||page=="today"){
                val total=day?.optInt("total")?:0
                val left=day?.optInt("pending")?:0
                val done=day!=null&&left==0
                v.setImageViewBitmap(R.id.charge,ring(total,left,accent,day!=null))
                v.setContentDescription(R.id.charge,if(day==null)action else tr("${total-left} de $total completadas","${total-left} of $total completed"))
                show(R.id.task_label,when{day==null->"LifeQuest";done->tr("Estás al día","All caught up");else->tr("Pendientes","Pending")})
                v.setTextColor(R.id.task_label,if(done)0xff62e0bd.toInt() else accent)
                show(R.id.task_count,when{day==null->tr("Abrir","Open");done&&total==0->tr("Día libre","Free day");done->tr("$total de $total","$total of $total");left==1->tr("1 tarea","1 task");else->tr("$left tareas","$left tasks")})
                show(R.id.task_titles,when{
                    day==null->action
                    done->tr("Nada pendiente para hoy","Nothing pending for today")
                    else->day.optString("tasks").ifBlank{tr("Toca para ver las pendientes","Tap to see pending tasks")}
                })
                link(R.id.task_block,if(done)"today" else "pending")
                link(R.id.task_titles,if(done)"today" else "pending")

                // Una fila por tarea, que se marca sin abrir la app.
                val items=day?.optJSONArray("items")
                val count=items?.length()?:0
                val fits=if(height<=0) 3 else ((height-(if(page=="today") 190 else 100))/30).coerceIn(if(page=="today") 0 else 1,taskRows.size)
                val shown=minOf(count,fits)
                for((i,row) in taskRows.withIndex()){
                    if(i>=shown){ v.setViewVisibility(row,View.GONE); continue }
                    val item=items!!.getJSONObject(i)
                    val marked=item.optBoolean("done")
                    val canMark=item.optBoolean("can")||marked
                    val hidden=count-shown
                    val more=if(i==shown-1&&hidden>0) tr("   +$hidden más","   +$hidden more") else ""
                    show(row,(if(marked) "●  " else "○  ")+item.optString("title")+more)
                    v.setTextColor(row,if(marked)0xff62e0bd.toInt() else 0xffe6e6f5.toInt())
                    v.setViewVisibility(row,View.VISIBLE)
                    if(canMark){
                        val uri=Uri.Builder().scheme("lifequest").authority("done")
                            .appendQueryParameter("id",item.optString("id"))
                            .appendQueryParameter("day",key).build()
                        v.setOnClickPendingIntent(row,HomeWidgetBackgroundIntent.getBroadcast(context,uri))
                    } else link(row,"pending")
                }
                v.setViewVisibility(R.id.task_rows,if(shown>0) View.VISIBLE else View.GONE)
                v.setViewVisibility(R.id.task_titles,if(shown>0) View.GONE else View.VISIBLE)
            }
            if(page=="notes"||page=="today"){
                val count=all?.optInt("count")?:0
                val label=when{all==null->tr("Notas","Notes");count==0->tr("Sin notas","No notes");count==1->tr("1 nota","1 note");else->tr("$count notas","$count notes")}
                val titles=all?.optString("notes").orEmpty()
                context.getDrawable(R.drawable.lq_memo)?.mutate()?.let { icon ->
                    val colored=Bitmap.createBitmap(112,112,Bitmap.Config.ARGB_8888)
                    icon.setBounds(0,0,112,112)
                    icon.setTint(accent)
                    icon.draw(Canvas(colored))
                    v.setImageViewBitmap(R.id.memo_icon,colored)
                }
                show(R.id.memo_label,if(page=="today"&&titles.isNotBlank())"$label  ·  ${titles.lineSequence().first()}" else label)
                if(page=="notes") show(R.id.memo_titles,titles.ifBlank{if(all==null) action else tr("Toca para abrir Notas","Tap to open Notes")})
                link(R.id.memo_block,"notes")
            }
            val more=mutableListOf<String>()
            val passLines=if(day==null) emptyList() else listOf(
                "${day.optString("remaining")} · ${day.optString("season")}".trim(' ','·'),
                day.optString("toNext"))
            when(page){
                "streak" -> if(day!=null && height>=100){
                    more+=day.optString("week")
                    if(height>=150){ more+=day.optString("career"); more+=day.optString("weekXp") }
                }
                "pass" -> if(day!=null && height>=100){
                    more+=passLines
                    if(height>=170){ more+=day.optString("weekXp"); more+=day.optString("career") }
                    if(height>=210) more+=day.optString("week")
                }
                "pending" -> {
                    rows(R.id.task_titles,90,12)
                    if(day!=null && height>=260){ more+=passLines.take(1); more+=day.optString("weekXp") }
                }
                "notes" -> rows(R.id.memo_titles,70,10)
                "today" -> {
                    rows(R.id.task_titles,if(height>=330) 260 else 170,12)
                    if(day!=null && height>=300){ more+=passLines; more+=day.optString("week") }
                    if(height>=380){
                        more+=all?.optString("notes").orEmpty().lineSequence().drop(1).take(3).map{"· $it"}
                            .filter{it.length>2}
                    }
                }
            }
            val text=more.filter{it.isNotBlank()}.joinToString("\n")
            v.setTextViewText(R.id.extra,text)
            v.setViewVisibility(R.id.extra,if(text.isEmpty()) View.GONE else View.VISIBLE)
            manager.updateAppWidget(id,v)
        }
    }
}
