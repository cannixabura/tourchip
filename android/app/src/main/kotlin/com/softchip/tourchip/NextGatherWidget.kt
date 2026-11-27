package com.softchip.tourchip

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/**
 * 主畫面的「下一個集合」小工具（規劃：docs/widget_plan.md；iOS 版是 ios/TourLive/NextGatherWidget.swift）。
 * 資料由 App（lib/tour/tour_widget.dart）寫進 HomeWidgetPreferences 的 "snap"：文字已經翻譯好、時間已經是集合點當地時間。
 * 這裡不連網、不翻譯，只負責畫；倒數用 Chronometer 由系統自己跑。時間到了換下一筆，靠 App 排好的
 * HomeWidget.scheduleWidgetUpdates（每個集合時間、換下一筆的時間、解散時間）。
 * 隱私：快照裡沒有任何人的名字、團號、房號、電話；領隊只看到人數。
 */
class NextGatherWidget : HomeWidgetProvider() {

  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    val snap = parse(widgetData.getString("snap", null))
    for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context, snap, appWidgetManager.getAppWidgetOptions(id)))
  }

  // Android 11 以下：拉大拉小時自己挑版面
  override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
    super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    val snap = parse(context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE).getString("snap", null))
    appWidgetManager.updateAppWidget(appWidgetId, build(context, snap, newOptions))
  }

  private fun parse(raw: String?): JSONObject? = try { raw?.let { JSONObject(it) } } catch (_: Exception) { null }

  private fun build(context: Context, snap: JSONObject?, options: Bundle?): RemoteViews {
    if (Build.VERSION.SDK_INT >= 31) {
      // 依大小換版面：一列、2×2、4×2
      return RemoteViews(mapOf(
        SizeF(110f, 40f) to view(context, snap, R.layout.widget_gather_strip),
        SizeF(110f, 110f) to view(context, snap, R.layout.widget_gather_small),
        SizeF(250f, 110f) to view(context, snap, R.layout.widget_gather_medium),
      ))
    }
    val w = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) ?: 0
    val h = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT) ?: 0
    val layout = when {
      h in 1..99 -> R.layout.widget_gather_strip
      w >= 250 -> R.layout.widget_gather_medium
      else -> R.layout.widget_gather_small
    }
    return view(context, snap, layout)
  }

  private fun view(context: Context, snap: JSONObject?, layout: Int): RemoteViews {
    val v = RemoteViews(context.packageName, layout)
    val now = System.currentTimeMillis()
    val t = snap?.optJSONObject("t")
    fun tx(k: String, fallback: String) = t?.optString(k)?.takeIf { it.isNotEmpty() } ?: fallback
    val strip = layout == R.layout.widget_gather_strip
    val medium = layout == R.layout.widget_gather_medium

    // 過了解散時間（或回憶卡期限）就當作未入團
    var state = snap?.optString("state") ?: "none"
    val endsAt = snap?.optLong("endsAt") ?: 0L
    if (state != "none" && endsAt in 1..now) state = "none"

    val group = snap?.optJSONObject("group")
    val tint = if (group != null && state != "none") (0xFF000000.toInt() or group.optInt("color")) else 0xFFB44CFF.toInt()
    v.setInt(R.id.w_flag, "setColorFilter", tint)
    v.setTextColor(R.id.w_count, tint)
    v.setTextColor(R.id.w_nowtext, tint)
    if (!strip) v.setTextViewText(R.id.w_group, if (state == "none") tx("app", "TourChip") else group?.optString("name") ?: "")

    // 共同：先全部收起來，再依狀態打開
    for (id in listOf(R.id.w_count, R.id.w_nowtext)) v.setViewVisibility(id, View.GONE)
    if (!strip) for (id in listOf(R.id.w_alert, R.id.w_meta, R.id.w_status, R.id.w_action)) v.setViewVisibility(id, View.GONE)
    if (medium) for (id in listOf(R.id.w_weather, R.id.w_next)) v.setViewVisibility(id, View.GONE)

    var link = "scan"
    when (state) {
      "group" -> {
        val items = snap?.optJSONArray("items")
        var cur: JSONObject? = null
        var idx = -1
        if (items != null) for (i in 0 until items.length()) {
          val it = items.getJSONObject(i)
          if (it.optLong("until") > now) { cur = it; idx = i; break }
        }
        val alert = snap?.optJSONObject("alert")
        if (alert != null && !strip) {
          v.setTextViewText(R.id.w_alert, "⚠ " + alert.optString("text"))
          v.setViewVisibility(R.id.w_alert, View.VISIBLE)
        }
        val weather = snap?.optJSONObject("weather")
        val ann = snap?.optJSONObject("ann")
        if (medium && ann != null) {
          v.setTextViewText(R.id.w_weather, "📣 " + ann.optString("text"))
          v.setViewVisibility(R.id.w_weather, View.VISIBLE)
        } else if (medium && weather != null) {
          v.setTextViewText(R.id.w_weather, weatherEmoji(weather.optString("icon")) + " " + weather.optString("text"))
          v.setViewVisibility(R.id.w_weather, View.VISIBLE)
        }
        if (cur == null) {
          val rolling = snap?.optJSONObject("roll") != null && snap.optString("role") != "staff"
          v.setTextViewText(R.id.w_title, if (rolling) tx("rolling", "Roll call") else tx("none", "No gather call right now"))
          if (!strip) TourWidgetKit.bindAction(context, v, snap, null, R.id.w_action, R.id.w_status)
          v.setTextViewText(R.id.w_place, if (strip) (alert?.optString("text") ?: "") else "")
          link = alert?.optString("link") ?: if (rolling) "roll" else snap?.optString("link") ?: "itinerary"
        } else {
          val meta = listOf(cur.optString("day"), cur.optString("zone")).filter { it.isNotEmpty() }.joinToString(" · ")
          if (!strip && meta.isNotEmpty()) {
            v.setTextViewText(R.id.w_meta, meta)
            v.setViewVisibility(R.id.w_meta, View.VISIBLE)
          }
          v.setTextViewText(R.id.w_title, if (strip && meta.isNotEmpty()) "${cur.optString("title")} · $meta" else cur.optString("title"))
          val at = cur.optLong("at")
          if (at > now) {
            v.setChronometer(R.id.w_count, SystemClock.elapsedRealtime() + (at - now), null, true)
            v.setChronometerCountDown(R.id.w_count, true)
            v.setViewVisibility(R.id.w_count, View.VISIBLE)
          } else {
            v.setTextViewText(R.id.w_nowtext, tx("now", "Gather now"))
            v.setViewVisibility(R.id.w_nowtext, View.VISIBLE)
          }
          v.setTextViewText(R.id.w_place, if (strip && alert != null) alert.optString("text") else cur.optString("place"))
          val status = cur.optJSONObject("status")
          // 團員：有按鈕（收到、我到了）就顯示按鈕；按過就顯示「已收到」
          val usedByAction = !strip && TourWidgetKit.bindAction(context, v, snap, cur, R.id.w_action, R.id.w_status)
          if (status != null && !strip && !usedByAction) {
            val color = when (status.optString("tone")) { "ok" -> 0xFF4DE3A0.toInt(); "warn" -> 0xFFFFB547.toInt(); else -> 0xFFBAB5D6.toInt() }
            v.setTextViewText(R.id.w_status, "● " + status.optString("text"))
            v.setTextColor(R.id.w_status, color)
            v.setViewVisibility(R.id.w_status, View.VISIBLE)
          }
          if (medium && items != null) {
            val next = (idx + 1 until minOf(items.length(), idx + 3)).map { items.getJSONObject(it) }
              .joinToString("   ·   ") { "${it.optString("time")} ${it.optString("place")}" }
            if (next.isNotEmpty()) {
              v.setTextViewText(R.id.w_next, next)
              v.setViewVisibility(R.id.w_next, View.VISIBLE)
            }
          }
          link = alert?.optString("link") ?: if (snap?.optJSONObject("roll") != null) "roll" else cur.optString("link", "itinerary")
        }
      }
      "ended" -> {
        v.setTextViewText(R.id.w_title, tx("ended", "Thanks for traveling together"))
        v.setTextViewText(R.id.w_place, tx("memory", "Trip memory card"))
        link = "memory"
      }
      else -> {
        v.setTextViewText(R.id.w_title, tx("join", "Scan your leader's QR code to join"))
        v.setTextViewText(R.id.w_place, "")
        link = "scan"
      }
    }

    val uri = Uri.parse("tourchip://widget/$link?homeWidget")
    v.setOnClickPendingIntent(R.id.w_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri))
    return v
  }

  private fun weatherEmoji(icon: String) = when (icon) {
    "sun" -> "☀️"
    "partly" -> "⛅"
    "snow" -> "❄️"
    "storm" -> "⛈️"
    "rain" -> "🌧️"
    else -> "☁️"
  }
}
