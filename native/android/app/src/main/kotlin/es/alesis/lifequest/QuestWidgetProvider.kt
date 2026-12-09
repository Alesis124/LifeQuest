package es.alesis.lifequest
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import es.antonborri.home_widget.HomeWidgetLaunchIntent
class QuestWidgetProvider: HomeWidgetProvider() {
 override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
  for(id in ids){val view=RemoteViews(context.packageName,R.layout.quest_widget)
   view.setTextViewText(R.id.summary,data.getString("summary","Abre LifeQuest"))
   view.setTextViewText(R.id.pending,data.getString("pending",""))
   view.setOnClickPendingIntent(R.id.root,HomeWidgetLaunchIntent.getActivity(context,MainActivity::class.java))
   manager.updateAppWidget(id,view)
  }
 }
}
