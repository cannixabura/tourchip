package com.softchip.tourchip

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/**
 * 「今天行程」小工具（4×4；iOS 版是 ios/TourLive/TourWidgets.swift 的 TodayWidget）：
 * 今天（今天的都過了就換明天）的集合點、下一個的倒數、天氣、我的車、新公告；團員可以直接按收到、我到了。
 */
class TodayWidget : HomeWidgetProvider() {
  private val rows = listOf(
    Triple(R.id.t_row0, R.id.t_time0, R.id.t_place0) to R.id.t_mark0,
    Triple(R.id.t_row1, R.id.t_time1, R.id.t_place1) to R.id.t_mark1,
    Triple(R.id.t_row2, R.id.t_time2, R.id.t_place2) to R.id.t_mark2,
    Triple(R.id.t_row3, R.id.t_time3, R.id.t_place3) to R.id.t_mark3,
    Triple(R.id.t_row4, R.id.t_time4, R.id.t_place4) to R.id.t_mark4,
    Triple(R.id.t_row5, R.id.t_time5, R.id.t_place5) to R.id.t_mark5,
  )

  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    val snap = TourWidgetKit.load(context)
    for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, view(context, snap))
  }

  private fun view(context: Context, snap: JSONObject?): RemoteViews {
    val v = RemoteViews(context.packageName, R.layout.widget_today)
    val now = System.currentTimeMillis()
    val state = TourWidgetKit.state(snap, now)
    val tint = TourWidgetKit.tint(snap, state)
    fun tx(k: String, f: String) = TourWidgetKit.tx(snap, k, f)
    v.setInt(R.id.w_flag, "setColorFilter", tint)
    v.setTextColor(R.id.w_count, tint)
    v.setTextColor(R.id.w_nowtext, tint)
    for (id in listOf(R.id.w_alert, R.id.w_weather, R.id.t_next, R.id.t_empty, R.id.t_bus, R.id.t_ann, R.id.w_count, R.id.w_nowtext, R.id.w_status, R.id.w_action)) {
      v.setViewVisibility(id, View.GONE)
    }
    for ((r, _) in rows) v.setViewVisibility(r.first, View.GONE)

    var link = "itinerary"
    when (state) {
      "group" -> {
        v.setTextViewText(R.id.w_group, snap?.optJSONObject("group")?.optString("name") ?: "")
        val today = snap?.optJSONObject("today")
        val w = today?.optJSONObject("weather")
        if (w != null) {
          v.setTextViewText(R.id.w_weather, TourWidgetKit.weatherEmoji(w.optString("icon")) + " " + w.optString("text") + (w.optString("rain").takeIf { it.isNotEmpty() }?.let { "  $it" } ?: ""))
          v.setViewVisibility(R.id.w_weather, View.VISIBLE)
        }
        // 今天還有沒過的就顯示今天；都過了而明天有，就顯示明天
        val days = today?.optJSONArray("days")
        var day: JSONObject? = days?.optJSONObject(0)
        val stopsOf = { d: JSONObject? -> d?.optJSONArray("stops") }
        val firstLeft = stopsOf(day)?.let { a -> (0 until a.length()).any { a.getJSONObject(it).optLong("until") > now } } ?: false
        if (!firstLeft && (stopsOf(days?.optJSONObject(1))?.length() ?: 0) > 0) day = days?.optJSONObject(1)
        v.setTextViewText(R.id.w_title, listOf(tx("today", "Today's plan"), day?.optString("date") ?: "").filter { it.isNotEmpty() }.joinToString("  "))

        val alert = snap?.optJSONObject("alert")
        if (alert != null) {
          v.setTextViewText(R.id.w_alert, "⚠ " + alert.optString("text"))
          v.setViewVisibility(R.id.w_alert, View.VISIBLE)
          link = alert.optString("link", "map")
        }

        // 醒目的那一格：進行中的集合（或點名）優先，其次是今天下一個集合點
        val cur = TourWidgetKit.current(snap, now)?.first
        val stops = stopsOf(day)
        val nextStop = stops?.let { a -> (0 until a.length()).map { a.getJSONObject(it) }.firstOrNull { it.optLong("until") > now } }
        val rolling = snap?.optJSONObject("roll") != null
        val focus: JSONObject? = if (cur != null && cur.optString("kind") == "call") cur else nextStop
        if (focus != null || rolling) {
          v.setViewVisibility(R.id.t_next, View.VISIBLE)
          v.setTextViewText(R.id.t_next_title, if (rolling) tx("rolling", "Roll call") else (focus?.optString("title")?.takeIf { it.isNotEmpty() } ?: "${focus?.optString("time")} ${focus?.optString("place")}"))
          val at = focus?.optLong("at") ?: 0L
          if (!rolling && focus != null) {
            if (at > now) {
              v.setChronometer(R.id.w_count, SystemClock.elapsedRealtime() + (at - now), null, true)
              v.setChronometerCountDown(R.id.w_count, true)
              v.setViewVisibility(R.id.w_count, View.VISIBLE)
            } else {
              v.setTextViewText(R.id.w_nowtext, tx("now", "Gather now"))
              v.setViewVisibility(R.id.w_nowtext, View.VISIBLE)
            }
          }
          val actionItem = if (focus != null && focus.optString("kind") == "call") focus else null
          val used = TourWidgetKit.bindAction(context, v, snap, actionItem, R.id.w_action, R.id.w_status)
          val status = actionItem?.optJSONObject("status")
          if (!used && status != null) {
            v.setTextViewText(R.id.w_status, status.optString("text"))
            v.setViewVisibility(R.id.w_status, View.VISIBLE)
          }
          if (rolling) link = "roll" else if (focus?.optString("kind") == "call" && alert == null) link = "gather"
        }

        if (stops == null || stops.length() == 0) {
          v.setTextViewText(R.id.t_empty, tx("noToday", "No meeting points today"))
          v.setViewVisibility(R.id.t_empty, View.VISIBLE)
        } else {
          for (i in 0 until minOf(stops.length(), rows.size)) {
            val s = stops.getJSONObject(i)
            val (r, mark) = rows[i]
            val passed = s.optLong("until") <= now
            val isNext = nextStop != null && s.optLong("at") == nextStop.optLong("at")
            v.setViewVisibility(r.first, View.VISIBLE)
            v.setTextViewText(r.second, s.optString("time"))
            v.setTextViewText(r.third, listOf(s.optString("place"), s.optString("sub")).filter { it.isNotEmpty() }.joinToString(" · "))
            val color = if (passed) 0xFF8C89B0.toInt() else 0xFFF2F0FF.toInt()
            v.setTextColor(r.second, if (isNext) tint else color)
            v.setTextColor(r.third, color)
            v.setTextViewText(mark, if (passed) "✓" else "")
          }
        }
        snap?.optString("bus")?.takeIf { it.isNotEmpty() }?.let {
          v.setTextViewText(R.id.t_bus, "🚌 $it")
          v.setViewVisibility(R.id.t_bus, View.VISIBLE)
        }
        snap?.optJSONObject("ann")?.let {
          v.setTextViewText(R.id.t_ann, "📣 " + it.optString("text"))
          v.setViewVisibility(R.id.t_ann, View.VISIBLE)
        }
      }
      "ended" -> {
        v.setTextViewText(R.id.w_group, snap?.optJSONObject("group")?.optString("name") ?: "")
        v.setTextViewText(R.id.w_title, tx("ended", "Thanks for traveling together"))
        v.setTextViewText(R.id.t_empty, tx("memory", "Trip memory card"))
        v.setViewVisibility(R.id.t_empty, View.VISIBLE)
        link = "memory"
      }
      else -> {
        v.setTextViewText(R.id.w_group, tx("app", "TourChip"))
        v.setTextViewText(R.id.w_title, tx("join", "Scan your leader's QR code to join"))
        link = "scan"
      }
    }
    v.setOnClickPendingIntent(R.id.w_root, TourWidgetKit.launch(context, link))
    return v
  }
}
