package com.softchip.tourchip

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/**
 * 「點名狀態」小工具（領隊用；iOS 版是 ios/TourLive/TourWidgets.swift 的 RollWidget）：
 * 點名人數、晚到、需要幫忙；中尺寸多顯示還沒回答的團號（不放名字）。沒有點名時顯示集合的收到人數。
 * 團員放了會顯示「這個小工具給領隊用」。
 */
class RollWidget : HomeWidgetProvider() {

  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    val snap = TourWidgetKit.load(context)
    for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context, snap, appWidgetManager.getAppWidgetOptions(id)))
  }

  override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
    super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    appWidgetManager.updateAppWidget(appWidgetId, build(context, TourWidgetKit.load(context), newOptions))
  }

  private fun build(context: Context, snap: JSONObject?, options: Bundle?): RemoteViews {
    if (Build.VERSION.SDK_INT >= 31) {
      return RemoteViews(mapOf(
        SizeF(110f, 110f) to view(context, snap, false),
        SizeF(250f, 110f) to view(context, snap, true),
      ))
    }
    return view(context, snap, (options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) ?: 0) >= 250)
  }

  private fun view(context: Context, snap: JSONObject?, medium: Boolean): RemoteViews {
    val v = RemoteViews(context.packageName, if (medium) R.layout.widget_roll_medium else R.layout.widget_roll_small)
    val now = System.currentTimeMillis()
    val state = TourWidgetKit.state(snap, now)
    val tint = TourWidgetKit.tint(snap, state)
    fun tx(k: String, f: String) = TourWidgetKit.tx(snap, k, f)
    v.setInt(R.id.w_flag, "setColorFilter", tint)
    for (id in listOf(R.id.w_alert, R.id.r_bar, R.id.r_detail, R.id.r_missing)) v.setViewVisibility(id, View.GONE)
    v.setTextViewText(R.id.r_title, "")

    var link = "roll"
    when {
      state == "group" && snap?.optString("role") == "staff" -> {
        v.setTextViewText(R.id.w_group, snap.optJSONObject("group")?.optString("name") ?: "")
        val alert = snap.optJSONObject("alert")
        // 需要幫忙已經寫在點名的人數下面，不重複顯示
        if (alert != null && !(snap.optJSONObject("rollStaff") != null && alert.optString("link") == "roll")) {
          v.setTextViewText(R.id.w_alert, "⚠ " + alert.optString("text"))
          v.setViewVisibility(R.id.w_alert, View.VISIBLE)
          link = alert.optString("link", "roll")
        }
        val r = snap.optJSONObject("rollStaff")
        val call = TourWidgetKit.current(snap, now)?.first?.takeIf { it.optString("kind") == "call" }
        when {
          r != null -> {
            v.setTextViewText(R.id.r_title, r.optString("title"))
            v.setTextViewText(R.id.w_title, r.optString("line"))
            bar(v, r.optDouble("ratio", 0.0), if (r.optInt("help") > 0) 0xFFFF6B7A.toInt() else tint)
            r.optString("detail").takeIf { it.isNotEmpty() }?.let {
              v.setTextViewText(R.id.r_detail, it)
              v.setTextColor(R.id.r_detail, if (r.optInt("help") > 0) 0xFFFF6B7A.toInt() else 0xFFFFB547.toInt())
              v.setViewVisibility(R.id.r_detail, View.VISIBLE)
            }
            if (medium) r.optString("missing").takeIf { it.isNotEmpty() }?.let {
              v.setTextViewText(R.id.r_missing, it)
              v.setViewVisibility(R.id.r_missing, View.VISIBLE)
            }
          }
          call != null -> {
            val st = call.optJSONObject("status")
            v.setTextViewText(R.id.r_title, call.optString("title"))
            v.setTextViewText(R.id.w_title, st?.optString("text") ?: "")
            bar(v, st?.optDouble("ratio", 0.0) ?: 0.0, tint)
            if (alert == null) link = "gather"
          }
          else -> v.setTextViewText(R.id.w_title, tx("noRoll", "No roll call right now"))
        }
      }
      state == "group" -> {
        v.setTextViewText(R.id.w_group, snap?.optJSONObject("group")?.optString("name") ?: "")
        v.setTextViewText(R.id.w_title, tx("staffOnly", "This widget is for leaders"))
        link = "home"
      }
      state == "ended" -> {
        v.setTextViewText(R.id.w_group, snap?.optJSONObject("group")?.optString("name") ?: "")
        v.setTextViewText(R.id.w_title, tx("ended", "Thanks for traveling together"))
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

  private fun bar(v: RemoteViews, ratio: Double, color: Int) {
    v.setProgressBar(R.id.r_bar, 100, (ratio * 100).toInt().coerceIn(0, 100), false)
    if (Build.VERSION.SDK_INT >= 31) v.setColorStateList(R.id.r_bar, "setProgressTintList", android.content.res.ColorStateList.valueOf(color))
    v.setViewVisibility(R.id.r_bar, View.VISIBLE)
  }
}
