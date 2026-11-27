import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../l10n.dart';
import '../screens/memory_card.dart' show MemoryStore;
import 'model.dart';
import 'service.dart' show tourUrl;
import 'weather.dart';
import 'zones.dart';

/// 主畫面／鎖定畫面小工具（規劃見 docs/widget_plan.md）：
/// 「下一個集合」（NextGatherWidget）、「今天行程」（TodayWidget）、「點名狀態」（RollWidget，領隊用），三個共用同一份快照。
/// App 端把要顯示的東西組成一份快照（文字已經翻譯好、時間已經換成集合點當地時間），
/// iOS 寫進 App Group（TourLive 擴充的 NextGatherWidget 讀）、Android 寫進 HomeWidgetPreferences（NextGatherWidget.kt 讀）。
/// 原生端不連網、不登入、不翻譯，只負責畫；倒數由系統自己跑。
///
/// 隱私：快照裡沒有任何人的名字、團號、房號、電話、邀請碼、座標；領隊只看到人數。
/// iOS 鎖住時集合地點會遮住（privacySensitive）。
class TourWidget {
  TourWidget._();
  static const appGroup = 'group.com.softchip.tourchip';
  static const _kinds = ['NextGatherWidget', 'TodayWidget', 'RollWidget'];
  /// 有沒有放任何一個小工具（每 10 分鐘問一次系統）；有的話 status 帶 w: 1，伺服器在集合、點名、解散時送無聲推播
  static bool installed = false;
  static DateTime _instAt = DateTime.fromMillisecondsSinceEpoch(0);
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
      for (final k in _kinds) {
        await HomeWidget.updateWidget(iOSName: k, androidName: k);
      }
      // Android：時間到了要換下一筆（iOS 用 timeline 自己換）
      if (Platform.isAndroid) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final times = <int>{
          for (final it in (snap['items'] as List? ?? const [])) ...[(it as Map)['at'] as int, it['until'] as int],
          for (final day in ((snap['today'] as Map?)?['days'] as List? ?? const []))
            for (final it in ((day as Map)['stops'] as List)) (it as Map)['until'] as int,
          if (snap['endsAt'] is int) snap['endsAt'] as int,
        }.where((t) => t > now).toList()..sort();
        for (final k in _kinds) {
          await HomeWidget.cancelScheduledWidgetUpdates(androidName: k);
          if (times.isNotEmpty) {
            await HomeWidget.scheduleWidgetUpdates([for (final t in times.take(12)) DateTime.fromMillisecondsSinceEpoch(t + 1000)], androidName: k);
          }
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('TourWidget.sync: $e');
    }
  }

  /// 有沒有放小工具（最多每 10 分鐘問一次系統）
  static Future<bool> checkInstalled() async {
    if (!Platform.isIOS && !Platform.isAndroid) return false;
    if (DateTime.now().difference(_instAt) < const Duration(minutes: 10)) return installed;
    _instAt = DateTime.now();
    try {
      await _init();
      installed = (await HomeWidget.getInstalledWidgets()).isNotEmpty;
    } catch (_) {}
    return installed;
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
        'ack': tx('收到', 'Got it'),
        'here': tx('我到了', 'I\'m here'),
        'acked': tx('已收到', 'Got it'),
        'answered': tx('已回覆', 'Answered'),
        'retry': tx('沒送出，打開 App 再試', 'Not sent. Open the app and try again.'),
        'roll': tx('點名', 'Roll call'),
        'rolling': tx('領隊在點名', 'Roll call'),
        'noRoll': tx('目前沒有點名', 'No roll call right now'),
        'staffOnly': tx('這個小工具給領隊用', 'This widget is for leaders'),
        'today': tx('今天行程', 'Today\'s plan'),
        'noToday': tx('今天沒有集合點', 'No meeting points today'),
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
    // 團員的「收到」按鈕：這次集合還沒收到、沒到、沒說晚到
    if (!g.isStaff && c != null && items.isNotEmpty && items.first['kind'] == 'call' && c.mine != 'ack' && !c.here && c.late == null) {
      items.first['ack'] = c.id;
    }
    final tok = g.wtoken;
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
      // 團員的小工具按鈕（收到、我到了）用的憑證：只綁定這個人在這一團（伺服器 tourgroup.widgetCheck）
      if (!g.isStaff && tok != null) 'act': {'url': tourUrl, ...tok},
      // 團員：領隊在點名、我還沒回答 →「我到了」按鈕
      if (!g.isStaff && g.rollId != null && g.rollMine == null) 'roll': {'id': g.rollId},
      if (g.isStaff) 'rollStaff': ?_rollStaff(g),
      'today': _today(g, weather),
      'ann': ?_ann(g),
      if (!g.isStaff) 'bus': ?_bus(g),
      't': _texts(),
    };
  }

  /// 領隊的點名狀態：人數＋還沒回答的團號（主畫面中尺寸才顯示；iOS 鎖住時遮住）。不放名字。
  static Map<String, dynamic>? _rollStaff(TourGroup g) {
    if (g.rollId == null) return null;
    final total = g.rollTotal;
    final missing = [for (final m in g.rollRoster) if (m.state == 'none' && !m.marked && !m.arrived) m.no]..sort();
    final nos = missing.take(12).join('、') + (missing.length > 12 ? '…' : '');
    final sub = g.subName(g.rollSub);
    return {
      'title': [tx('點名', 'Roll call'), if (sub.isNotEmpty) sub].join(' · '),
      'here': g.here,
      'total': total,
      'short': '${g.here}/$total',
      'ratio': total > 0 ? (g.here / total).clamp(0.0, 1.0) : 0.0,
      'line': tx('到了 ${g.here}/$total', 'Here ${g.here}/$total'),
      'detail': [
        if (g.late > 0) tx('晚到 ${g.late}', 'Late ${g.late}'),
        if (g.help > 0) tx('${g.help} 人需要幫忙', '${g.help} need help'),
      ].join(' · '),
      'help': g.help,
      if (missing.isNotEmpty) 'missing': tx('還沒回答：$nos 號', 'No answer: No. $nos'),
    };
  }

  /// 今天（和明天）的集合點：用團的時區算「今天」，時間是各集合點當地時間
  static Map<String, dynamic> _today(TourGroup g, Map<String, dynamic>? weather) {
    final zone = g.tz.isEmpty ? deviceTz : g.tz;
    final now = DateTime.now().millisecondsSinceEpoch;
    final stops = [...g.stops]..sort((a, b) => a.at.compareTo(b.at));
    final days = <Map<String, dynamic>>[];
    for (var i = 0; i < 2; i++) {
      final d = localAt(now + i * 86400000, zone);
      final mine = stops.where((s) {
        if (!g.isStaff && s.sub != null && s.sub != g.mySub) return false;
        final t = localAt(s.at, zone);
        return t.year == d.year && t.month == d.month && t.day == d.day;
      }).take(8);
      days.add({
        'date': md(now + i * 86400000, zone),
        'stops': [
          for (final s in mine)
            {'at': s.at, 'until': s.at + _hold, 'time': hm(s.at, s.tz.isEmpty ? zone : s.tz), 'place': s.place.isNotEmpty ? s.place : tx('集合點', 'Meeting point'), 'sub': g.subName(s.sub)},
        ],
      });
    }
    return {'days': days, 'weather': ?weather};
  }

  /// 24 小時內的新公告：只說有公告和時間，不放內容
  static Map<String, dynamic>? _ann(TourGroup g) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final a = g.announcements.where((x) => now - x.at < 86400000).fold<TourAnnouncement?>(null, (p, x) => p == null || x.at > p.at ? x : p);
    if (a == null) return null;
    final t = hm(a.at, g.tz.isEmpty ? deviceTz : g.tz);
    return {'text': tx('新公告 · $t', 'New announcement · $t'), 'at': a.at};
  }

  /// 團員坐的車（第一台）：組名、車牌、說明（iOS 鎖住時遮住）
  static String? _bus(TourGroup g) {
    final b = g.myBuses.firstOrNull;
    if (b == null) return null;
    final s = [g.subName(b.sub), b.plate, b.desc].where((x) => x.isNotEmpty).join(' · ');
    return s.isEmpty ? null : s;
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
      _wVal = w == null ? null : {'icon': _weatherIcon(w.code), 'text': '${w.label} ${w.lo.round()}–${w.hi.round()}°', 'rain': tx('降雨 ${w.rain}%', 'Rain ${w.rain}%')};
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

  // ───────── 背景更新 ─────────

  /// 收到伺服器的無聲推播（tgroup_wsync：集合、點名、解散；tgroup_ping：12 分鐘沒聯絡）時，在背景更新小工具。
  /// 背景執行時 App 的其他部分（位置、即時動態）沒有啟動，所以只拿團的狀態、只寫小工具，不套用到 App。
  static Future<void> backgroundSync(Future<Map<String, dynamic>> Function() fetch) async {
    try {
      final data = await fetch();
      if (data['success'] != true || !data.containsKey('group')) return;
      final g = data['group'];
      await sync(g is Map<String, dynamic> ? TourGroup.fromJson(g) : null);
    } catch (e) {
      if (kDebugMode) debugPrint('TourWidget.backgroundSync: $e');
    }
  }

  // ───────── 點了小工具 ─────────

  /// 小工具的連結：tourchip://widget/<目標>?homeWidget（iOS 的 home_widget 要有 homeWidget 參數才會轉給 App）
  static String? target(Uri? uri) {
    if (uri == null || uri.scheme != 'tourchip' || uri.host != 'widget') return null;
    final seg = uri.pathSegments.firstOrNull;
    return seg == null || seg.isEmpty ? 'home' : seg;
  }
}
