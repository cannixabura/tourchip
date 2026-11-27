package com.softchip.tourchip

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/**
 * 三個主畫面小工具（下一個集合、今天行程、點名狀態）共用：讀快照、文字、連結、按鈕。
 * 快照由 App（lib/tour/tour_widget.dart）寫進 HomeWidgetPreferences 的 "snap"。
 */
object TourWidgetKit {
  const val ACTION = "com.softchip.tourchip.WIDGET_ACTION"
  private const val MARKS = "TourWidgetMarks"

  fun load(context: Context): JSONObject? = try {
    context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE).getString("snap", null)?.let { JSONObject(it) }
  } catch (_: Exception) { null }

  /** 這一刻的狀態：過了解散時間（或回憶卡期限）就當作未入團 */
  fun state(snap: JSONObject?, now: Long = System.currentTimeMillis()): String {
    val s = snap?.optString("state")?.takeIf { it.isNotEmpty() } ?: "none"
    val endsAt = snap?.optLong("endsAt") ?: 0L
    return if (s != "none" && endsAt in 1..now) "none" else s
  }

  fun tx(snap: JSONObject?, k: String, fallback: String) =
    snap?.optJSONObject("t")?.optString(k)?.takeIf { it.isNotEmpty() } ?: fallback

  fun tint(snap: JSONObject?, state: String): Int {
    val g = snap?.optJSONObject("group")
    return if (g != null && state != "none") (0xFF000000.toInt() or g.optInt("color")) else 0xFFB44CFF.toInt()
  }

  /** 點了打開 App 的哪個畫面：tourchip://widget/<目標>?homeWidget */
  fun launch(context: Context, link: String): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("tourchip://widget/$link?homeWidget"))

  /** 這一刻的下一個集合（集合時間過了 30 分鐘換下一個） */
  fun current(snap: JSONObject?, now: Long = System.currentTimeMillis()): Pair<JSONObject, Int>? {
    val items = snap?.optJSONArray("items") ?: return null
    for (i in 0 until items.length()) {
      val it = items.getJSONObject(i)
      if (it.optLong("until") > now) return it to i
    }
    return null
  }

  // ───────── 按鈕：收到、我到了 ─────────

  /** 團員現在可以按的按鈕：(op, id, 按鈕文字, 按完的文字)；沒有就是 null */
  fun memberAction(snap: JSONObject?, item: JSONObject?): Array<String>? {
    if (snap == null || snap.optString("role") == "staff" || snap.optJSONObject("act") == null) return null
    val roll = snap.optJSONObject("roll")
    if (roll != null) return arrayOf("here", roll.optString("id"), tx(snap, "here", "I'm here"), tx(snap, "answered", "Answered"))
    val ack = item?.optString("ack")?.takeIf { it.isNotEmpty() } ?: return null
    if (item.optLong("until") <= System.currentTimeMillis()) return null
    return arrayOf("ack", ack, tx(snap, "ack", "Got it"), tx(snap, "acked", "Got it"))
  }

  fun actionIntent(context: Context, op: String, id: String): PendingIntent {
    val intent = Intent(context, WidgetActionReceiver::class.java).apply {
      action = ACTION
      data = Uri.parse("tourchip://widget-action/$op/$id")
      putExtra("op", op)
      putExtra("id", id)
    }
    var flags = PendingIntent.FLAG_UPDATE_CURRENT
    if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
    return PendingIntent.getBroadcast(context, 0, intent, flags)
  }

  private fun marks(context: Context) = context.getSharedPreferences(MARKS, Context.MODE_PRIVATE)
  fun mark(context: Context, key: String) = marks(context).edit().putLong(key, System.currentTimeMillis()).apply()
  private fun has(context: Context, key: String, within: Long) = System.currentTimeMillis() - marks(context).getLong(key, 0L) < within
  fun done(context: Context, op: String, id: String) = has(context, "done:$op:$id", 86_400_000L)
  fun failed(context: Context, op: String, id: String) = !done(context, op, id) && has(context, "fail:$op:$id", 600_000L)

  /**
   * 在 RemoteViews 上放按鈕（buttonId）：可以按就顯示按鈕；按過就把 statusId 換成「已收到」。
   * 回傳 true 表示這一列已經被按鈕／結果用掉（呼叫端不用再顯示一般狀態）。
   */
  fun bindAction(context: Context, v: RemoteViews, snap: JSONObject?, item: JSONObject?, buttonId: Int, statusId: Int): Boolean {
    v.setViewVisibility(buttonId, android.view.View.GONE)
    val a = memberAction(snap, item) ?: return false
    val (op, id, label, doneText) = a
    if (done(context, op, id)) {
      v.setTextViewText(statusId, "● $doneText")
      v.setTextColor(statusId, 0xFF4DE3A0.toInt())
      v.setViewVisibility(statusId, android.view.View.VISIBLE)
      return true
    }
    v.setTextViewText(buttonId, if (failed(context, op, id)) "$label · ${tx(snap, "retry", "Not sent")}" else label)
    v.setOnClickPendingIntent(buttonId, actionIntent(context, op, id))
    v.setViewVisibility(buttonId, android.view.View.VISIBLE)
    return true
  }

  /** 三個小工具都重畫 */
  fun updateAll(context: Context) {
    val mgr = AppWidgetManager.getInstance(context)
    for (cls in listOf(NextGatherWidget::class.java, TodayWidget::class.java, RollWidget::class.java)) {
      val ids = mgr.getAppWidgetIds(ComponentName(context, cls))
      if (ids.isEmpty()) continue
      context.sendBroadcast(Intent(context, cls).apply {
        action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
        putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
      })
    }
  }

  fun weatherEmoji(icon: String) = when (icon) {
    "sun" -> "☀️"
    "partly" -> "⛅"
    "snow" -> "❄️"
    "storm" -> "⛈️"
    "rain" -> "🌧️"
    else -> "☁️"
  }
}

/**
 * 小工具的「收到」「我到了」：用快照裡伺服器簽章的憑證直接呼叫 tourGroup（action: widget），不必打開 App。
 * 結果先記在手機上（小工具馬上顯示「已收到」或「沒送出」），App 下次更新快照時再以伺服器為準。
 */
class WidgetActionReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != TourWidgetKit.ACTION) return
    val op = intent.getStringExtra("op") ?: return
    val id = intent.getStringExtra("id") ?: return
    val pending = goAsync()
    thread {
      var ok = false
      try {
        val act = TourWidgetKit.load(context)?.optJSONObject("act")
        if (act != null) {
          val conn = URL(act.getString("url")).openConnection() as HttpURLConnection
          conn.requestMethod = "POST"
          conn.connectTimeout = 10_000
          conn.readTimeout = 10_000
          conn.doOutput = true
          conn.setRequestProperty("Content-Type", "application/json")
          val body = JSONObject().apply {
            put("action", "widget"); put("op", op); put("id", id)
            put("uid", act.getString("uid")); put("code", act.getString("code"))
            put("exp", act.getLong("exp")); put("t", act.getString("t"))
          }
          conn.outputStream.use { it.write(body.toString().toByteArray()) }
          if (conn.responseCode == 200) {
            val res = conn.inputStream.bufferedReader().use { it.readText() }
            ok = JSONObject(res).optBoolean("success")
          }
          conn.disconnect()
        }
      } catch (_: Exception) {
      }
      TourWidgetKit.mark(context, "${if (ok) "done" else "fail"}:$op:$id")
      TourWidgetKit.updateAll(context)
      pending.finish()
    }
  }
}
