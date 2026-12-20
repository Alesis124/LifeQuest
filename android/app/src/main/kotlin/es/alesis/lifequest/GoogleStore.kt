package es.alesis.lifequest

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.provider.CalendarContract.Calendars as C
import android.provider.CalendarContract.Events as E
import android.provider.CalendarContract.Instances as I
import io.flutter.plugin.common.MethodCall
import java.util.TimeZone

/** Android's Google account sync adapter owns the network credentials. */
class GoogleStore(app:Context) {
    private val cr=app.contentResolver
    private fun calendars(): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        val columns = arrayOf(C._ID, C.CALENDAR_DISPLAY_NAME, C.ACCOUNT_NAME,
            C.CALENDAR_ACCESS_LEVEL, C.SYNC_EVENTS, C.VISIBLE)
        val rows = cr.query(C.CONTENT_URI, columns, C.ACCOUNT_TYPE + "=?",
            arrayOf("com.google"), C.ACCOUNT_NAME + " ASC, " + C.CALENDAR_DISPLAY_NAME + " ASC")
            ?: throw IllegalStateException("calendar")
        rows.use { c ->
            while (c.moveToNext()) {
                val access = c.getInt(3)
                val synced = c.getInt(4) == 1
                val visible = c.getInt(5) == 1
                out.add(mapOf(
                    "id" to c.getLong(0),
                    "label" to (c.getString(1) ?: "Agenda"),
                    "account" to (c.getString(2) ?: ""),
                    "write" to (access >= C.CAL_ACCESS_CONTRIBUTOR),
                    "sync" to synced, "visible" to visible,
                    "available" to (synced && visible && access >= C.CAL_ACCESS_READ)
                ))
            }
        }
        return out
    }
    private fun get(cal:Long,id:Long):Map<String,Any>? {
        cr.query(E.CONTENT_URI,arrayOf(E.TITLE,E.DTSTART,E.DTEND,E.ALL_DAY,E.RRULE,E.RDATE,E.HAS_ATTENDEE_DATA,E.ORGANIZER,E.OWNER_ACCOUNT,E.EVENT_TIMEZONE),
            E.CALENDAR_ID+"=? AND "+E._ID+"=? AND "+E.DELETED+"=0 AND ("+E.STATUS+" IS NULL OR "+E.STATUS+"!=2)",
            arrayOf(cal.toString(),id.toString()),null)?.use{c->
            if(c.moveToFirst())return mapOf("id" to id,"title" to (c.getString(0)?:""),
                "start" to c.getLong(1),"end" to c.getLong(2),"all" to (c.getInt(3)==1),
                "series" to (!c.getString(4).isNullOrEmpty() || !c.getString(5).isNullOrEmpty()),
                "other" to (!c.getString(7).isNullOrEmpty() && c.getString(7)!=c.getString(8)),
                "zone" to (c.getString(9)?:""))
        }
        return null
    }
    fun handle(call:MethodCall):Any? {
        val list=calendars()
        if(call.method=="calendars")return list
        fun num(name:String)=call.argument<Number>(name)!!.toLong()
        val cal=num("calendar")
        val item=list.singleOrNull { it["id"]==cal && it["account"]==call.argument<String>("account") && it["available"]==true } ?:throw SecurityException()
        if(call.method=="day"){
            val from=num("start")
            val until=num("end")
            val a=num("utc")
            val b=call.argument<Number>("utcEnd")?.toLong() ?: (a+86400000L)
            require(b>a && until>from && b-a<=65*86400000L && until-from<=66*86400000L)
            val uri=I.CONTENT_URI.buildUpon()
            ContentUris.appendId(uri,minOf(a,from))
            ContentUris.appendId(uri,maxOf(b,until))
            val out=mutableListOf<Map<String,Any>>()
            val rows=cr.query(uri.build(), arrayOf(I.EVENT_ID,I.TITLE,I.BEGIN,I.END,I.ALL_DAY,I.RRULE,I.RDATE,I.EVENT_LOCATION),
                I.CALENDAR_ID+"=? AND ("+I.STATUS+" IS NULL OR "+I.STATUS+"!=2)",arrayOf(cal.toString()),I.ALL_DAY+" DESC, "+I.BEGIN+" ASC") ?: throw IllegalStateException("calendar")
            rows.use { c ->
                while(c.moveToNext()) {
                    val start=c.getLong(2)
                    val end=c.getLong(3)
                    val all=c.getInt(4)==1
                    if(start >= (if(all)b else until) || maxOf(end,start+1) <= (if(all)a else from))continue
                    out.add(mapOf("id" to c.getLong(0),"title" to (c.getString(1)?:""),"start" to start,"end" to end,"all" to all,
                        "location" to (c.getString(7)?:""), "series" to (!c.getString(5).isNullOrEmpty() || !c.getString(6).isNullOrEmpty())))
                }
            }
            return out
        }
        if(call.method=="event")return get(cal,num("id"))
        if(item["write"]!=true)throw SecurityException()
        require(call.method=="writeEvent")
        val id=call.argument<Number>("id")?.toLong()
        val all=call.argument<Boolean>("all")!!
        val title=call.argument<String>("title")!!
        val start=num("start")
        val end=num("end")
        require(title.isNotBlank() && end>start)
        val data=ContentValues().apply{
            put(E.TITLE,title)
            put(E.DTSTART,start)
            put(E.DTEND,end)
            put(E.EVENT_TIMEZONE,if(all)"UTC" else TimeZone.getDefault().id)
            put(E.ALL_DAY,if(all)1 else 0)
        }
        if(id==null){
            call.argument<String>("location")?.let { data.put(E.EVENT_LOCATION,it) }
            call.argument<String>("description")?.let { data.put(E.DESCRIPTION,it) }
            data.put(E.CALENDAR_ID,cal)
            val u=cr.insert(E.CONTENT_URI,data) ?:throw IllegalStateException()
            return ContentUris.parseId(u)
        }
        val prev=get(cal,id) ?:throw IllegalStateException()
        require(prev["series"]==false && prev["other"]==false)
        val where=E._ID+"=? AND "+E.CALENDAR_ID+"=? AND "+E.DELETED+"=0 AND "+E.DTSTART+"=? AND "+E.DTEND+"=? AND "+E.TITLE+"=? AND "+E.ALL_DAY+"=?"
        val args=arrayOf(id.toString(),cal.toString(),num("wasStart").toString(),num("wasEnd").toString(),
            call.argument<String>("wasTitle")!!,if(call.argument<Boolean>("wasAll")==true)"1" else "0")
        check(cr.update(E.CONTENT_URI,data,where,args)==1)
        return id
    }
}
