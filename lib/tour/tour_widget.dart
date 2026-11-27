import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../l10n.dart';
import '../screens/memory_card.dart' show MemoryStore;
import 'model.dart';
import 'weather.dart';
import 'zones.dart';

/// 主畫面／鎖定畫面的「下一個集合」小工具（規劃見 docs/widget_plan.md）。
/// App 端把要顯示的東西組成一份快照（文字已經翻譯好、時間已經換成集合點當地時間），
/// iOS 寫進 App Group（TourLive 擴充的 NextGatherWidget 讀）、Android 寫進 HomeWidgetPreferences（NextGatherWidget.kt 讀）。
/// 原生端不連網、不登入、不翻譯，只負責畫；倒數由系統自己跑。
///
/// 隱私：快照裡沒有任何人的名字、團號、房號、電話、邀請碼、座標；領隊只看到人數。
/// iOS 鎖住時集合地點會遮住（privacySensitive）。
class TourWidget {
  TourWidget._();
  static const appGroup = 'group.com.softchip.tourchip';
  static const _iosKind = 'NextGatherWidget';
  static const _androidName = 'NextGatherWidget';
  static const _key = 'snap';
  static String? _last;
  static bool _ready = false;
  /// 集合時間過了多久換下一個（和 Live Activity、自動點名的 30 分鐘一致）
  static const _hold = 30 * 60000;

  static Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    if (Platform.isIOS) await HomeWidget.setAppGroupId(appGroup);
  }

  /// 團的狀態有變（_apply）、換語言、回到前景時呼叫。內容沒變就不寫。
  static Future<void> sync(TourGroup? g) async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    try {
      await _init();
      final snap = g != null ? _groupSnap(g, await _weather(g)) : _idleSnap();
      final raw = jsonEncode(snap);
      if (raw == _last) return;
      _last = raw;
      await HomeWidget.saveWidgetData<String>(_key, raw);
      await HomeWidget.updateWidget(iOSName: _iosKind, androidName: _androidName);
      // Android：時間到了要換下一筆（iOS 用 timeline 自己換）
      if (Platform.isAndroid) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final times = <int>{
          for (final it in (snap['items'] as List? ?? const [])) ...[(it as Map)['at'] as int, it['until'] as int],
          if (snap['endsAt'] is int) snap['endsAt'] as int,
        }.where((t) => t > now).toList()..sort();
        await HomeWidget.cancelScheduledWidgetUpdates(androidName: _androidName);
        if (times.isNotEmpty) {
          await HomeWidget.scheduleWidgetUpdates([for (final t in times.take(12)) DateTime.fromMillisecondsSinceEpoch(t + 1000)], androidName: _androidName);
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('TourWidget.sync: $e');
    }
  }

  /// 換語言後一定重寫
  static Future<void> resync(TourGroup? g) {
    _last = null;
    _wKey = null;
    return sync(g);
  }

  // ───────── 快照 ─────────

  static Map<String, dynamic> _texts() => {
        'now': tx('現在集合', 'Gather now'),
        'none': tx('目前沒有集合', 'No gather call right now'),
        'place': tx('集合點', 'Meeting point'),
        'join': tx('掃描領隊的 QR code 入團', 'Scan your leader\'s QR code to join'),
        'app': tx('旅行團', 'TourChip'),
        'ended': tx('謝謝這幾天一起同行', 'Thanks for traveling together'),
        'memory': tx('旅程回憶卡', 'Trip memory card'),
        'gather': tx('集合', 'Gather'),
      };

  /// 沒在團裡：剛解散 14 天內顯示回憶卡，其他顯示「掃描入團」
  static Map<String, dynamic> _idleSnap() {
    final m = MemoryStore.latest.value;
    final until = m == null ? 0 : m.savedAt + 14 * 86400000;
    final ended = m != null && until > DateTime.now().millisecondsSinceEpoch;
    return {
      'v': 1,
      'state': ended ? 'ended' : 'none',
      if (ended) 'group': {'name': m.name, 'color': tourColor(m.color).toARGB32() & 0xFFFFFF},
      if (ended) 'endsAt': until,
      'link': ended ? 'memory' : 'scan',
      't': _texts(),
    };
  }

  static Map<String, dynamic> _groupSnap(TourGroup g, Map<String, dynamic>? weather) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = <Map<String, dynamic>>[];
    final c = g.call;
    // 集合呼叫只給那一組（伺服器已經過濾；領隊看全部）
    if (c != null && c.at + _hold > now) {
      items.add(_item(c.at, c.tz, c.place, g.subName(c.sub), 'call', status: g.isStaff ? _staffLine(g) : _myLine(c)));
    }
    final stops = [...g.stops]..sort((a, b) => a.at.compareTo(b.at));
    for (final s in stops) {
      if (items.length >= 6) break;
      if (s.at + _hold <= now) continue;
      if (!g.isStaff && s.sub != null && s.sub != g.mySub) continue;
      // 從行程表發出的集合：同一個時間的集合點不要重複
      if (c != null && (s.at - c.at).abs() < 60000) continue;
      items.add(_item(s.at, s.tz, s.place, g.subName(s.sub), 'stop'));
    }
    final alert = g.isStaff ? _alert(g) : null;
    return {
      'v': 1,
      'state': 'group',
      'role': g.isStaff ? 'staff' : 'member',
      'endsAt': g.endsAt,
      'group': {'name': g.name, 'color': g.tint.toARGB32() & 0xFFFFFF},
      'items': items,
      'alert': ?alert,
      'weather': ?weather,
      'link': 'itinerary',
      't': _texts(),
    };
  }

  static Map<String, dynamic> _item(int at, String tz, String place, String sub, String kind, {Map<String, dynamic>? status}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final zone = tz.isEmpty ? deviceTz : tz;
    final local = localAt(at, zone);
    final today = localAt(now, zone);
    final otherDay = local.year != today.year || local.month != today.month || local.day != today.day;
    // 集合點和手機不同時區：時間後面標城市，避免看錯
    final otherZone = localAt(at, zone).timeZoneOffset != localAt(at, deviceTz).timeZoneOffset;
    final time = hm(at, zone);
    return {
      'kind': kind,
      'at': at,
      'until': at + _hold,
      'time': time,
      'day': otherDay ? md(at, zone) : '',
      'zone': otherZone ? zoneName(zone) : '',
      'title': tx('$time 集合', 'Gather at $time'),
      'place': place.isNotEmpty ? place : tx('集合點', 'Meeting point'),
      'sub': sub,
      'link': kind == 'call' ? 'gather' : 'itinerary',
      'status': ?status,
    };
  }

  /// 團員自己的狀態：tone = ok（綠）／warn（黃）
  static Map<String, dynamic> _myLine(TourCall c) {
    if (c.here) return {'text': tx('已到', 'Here'), 'tone': 'ok'};
    if (c.late != null) return {'text': c.late!.label, 'tone': 'warn'};
    if (c.mine == 'ack') return {'text': tx('已收到', 'Got it'), 'tone': 'ok'};
    return {'text': tx('還沒按收到', 'Not confirmed yet'), 'tone': 'warn'};
  }

  /// 領隊：只有人數
  static Map<String, dynamic> _staffLine(TourGroup g) {
    final total = g.callTotal;
    final parts = [
      tx('收到 ${g.acked}/$total', 'Got it ${g.acked}/$total'),
      if (g.arrived > 0) tx('已到 ${g.arrived}', 'Arrived ${g.arrived}'),
      if (g.callLate > 0) tx('晚到 ${g.callLate}', 'Late ${g.callLate}'),
    ];
    return {
      'text': parts.join(' · '),
      'short': '${g.acked}/$total',
      'ratio': total > 0 ? (g.acked / total).clamp(0.0, 1.0) : 0.0,
      'tone': total > 0 && g.acked >= total ? 'ok' : 'none',
    };
  }

  /// 領隊的警示：迷路 > 需要幫忙 > 離隊伍太遠（只說人數，不說是誰）
  static Map<String, dynamic>? _alert(TourGroup g) {
    if (g.lost.isNotEmpty) return {'text': tx('${g.lost.length} 人迷路', '${g.lost.length} lost'), 'link': 'map'};
    if (g.rollId != null && g.help > 0) return {'text': tx('${g.help} 人需要幫忙', '${g.help} need help'), 'link': 'roll'};
    if (g.far.isNotEmpty) return {'text': tx('${g.far.length} 人離隊伍太遠', '${g.far.length} too far from the group'), 'link': 'map'};
    return null;
  }

  /// 下一個集合點那一天的天氣（查不到就不放）。每次同步都會呼叫，所以自己記住結果：
  /// 查到的 3 小時內不重查，沒查到（沒網路）10 分鐘後再試，不會每次輪詢都連網。
  static String? _wKey;
  static Map<String, dynamic>? _wVal;
  static DateTime _wAt = DateTime.fromMillisecondsSinceEpoch(0);
  static Future<Map<String, dynamic>?> _weather(TourGroup g) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = g.stops.where((s) => s.at + _hold > now && s.lat != null && s.lng != null).toList()..sort((a, b) => a.at.compareTo(b.at));
    final s = next.firstOrNull;
    if (s == null) return null;
    final day = localAt(s.at, s.tz.isEmpty ? deviceTz : s.tz);
    final date = '${day.year}-${two(day.month)}-${two(day.day)}';
    final key = '${s.lat!.toStringAsFixed(2)},${s.lng!.toStringAsFixed(2)},$date';
    final age = DateTime.now().difference(_wAt);
    if (key == _wKey && age < (_wVal != null ? const Duration(hours: 3) : const Duration(minutes: 10))) return _wVal;
    _wKey = key;
    _wAt = DateTime.now();
    try {
      final w = await Weather.of(s.lat!, s.lng!, date).timeout(const Duration(seconds: 6));
      _wVal = w == null ? null : {'icon': _weatherIcon(w.code), 'text': '${w.label} ${w.lo.round()}–${w.hi.round()}°'};
    } catch (_) {
      _wVal = null;
    }
    return _wVal;
  }

  /// WMO 天氣代碼 → 原生端的圖示代號（iOS 對到 SF Symbol、Android 對到 drawable）
  static String _weatherIcon(int code) => switch (code) {
        0 => 'sun',
        1 || 2 => 'partly',
        3 || 45 || 48 => 'cloud',
        >= 71 && <= 77 || 85 || 86 => 'snow',
        >= 95 => 'storm',
        >= 51 => 'rain',
        _ => 'cloud',
      };

  // ───────── 點了小工具 ─────────

  /// 小工具的連結：tourchip://widget/<目標>?homeWidget（iOS 的 home_widget 要有 homeWidget 參數才會轉給 App）
  static String? target(Uri? uri) {
    if (uri == null || uri.scheme != 'tourchip' || uri.host != 'widget') return null;
    final seg = uri.pathSegments.firstOrNull;
    return seg == null || seg.isEmpty ? 'home' : seg;
  }
}
