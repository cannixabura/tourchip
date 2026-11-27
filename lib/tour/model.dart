import 'package:flutter/material.dart';

import '../l10n.dart';
import '../ui/night.dart';

/// 旅行團的資料（伺服器 geo-service/tourgroup_api.js 的 statusView）

const tourColors = {
  'violet': Color(0xFFB44CFF), 'pink': Color(0xFFFF5FD2), 'blue': Color(0xFF4F8BFF), 'teal': Color(0xFF3FD8E0),
  'green': Color(0xFF4DE3A0), 'gold': Color(0xFFFFD166), 'orange': Color(0xFFFF9F45), 'red': Color(0xFFFF6B7A),
};
Color tourColor(String? c) => tourColors[c] ?? Night.auroraViolet;

int? _int(Object? v) => (v as num?)?.toInt();
double? _dbl(Object? v) => (v as num?)?.toDouble();
String _str(Object? v) => v == null ? '' : '$v';

class TourMember {
  final String uid, name, note;
  final int no;
  final int? sub;
  /// 集合：ack / seen / none；點名：here / 5min / help / none；名單：''
  final String state;
  /// 大頭貼網址（團員自己在設定裡上傳的；沒有就是空字串）
  final String avatar;
  /// 團員自己填的資料（只有團主與共同團主拿得到）
  final MemberData? data;
  /// 房號（領隊設定）
  final String room;
  /// 點名：領隊幫他按的「到了」
  final bool marked;
  /// 集合：到點自動點到；點名：因為集合時自動點到而算到了
  final bool arrived;
  /// 集合：團員說「我會晚到」
  final TourLate? late;
  TourMember(this.uid, this.no, this.name, this.note, this.sub, this.state,
      {this.avatar = '', this.data, this.room = '', this.marked = false, this.arrived = false, this.late});
  factory TourMember.fromJson(Map j, {String stateKey = ''}) =>
      TourMember(_str(j['uid']), _int(j['no']) ?? 0, _str(j['name']), _str(j['note']), _int(j['sub']), stateKey.isEmpty ? '' : _str(j[stateKey]),
          avatar: _str(j['avatar']), data: MemberData.fromJson(j['data']), room: _str(j['room']), marked: j['marked'] == true,
          arrived: j['arrived'] == true || j['auto'] == true, late: TourLate.fromJson(j['late']));
  /// 名單上顯示的稱呼：備註優先，其次暱稱
  String get label => note.isNotEmpty ? note : (name.isNotEmpty ? name : '');
}

class TourStaff {
  final String uid, name, role; // host / cohost
  final int no;
  final String avatar;
  TourStaff(this.uid, this.no, this.name, this.role, {this.avatar = ''});
  factory TourStaff.fromJson(Map s) => TourStaff(_str(s['uid']), _int(s['no']) ?? 0, _str(s['name']), _str(s['role']), avatar: _str(s['avatar']));
}

/// 剛解散的團（3 天內）：團員還能送花給領隊
class EndedGroup {
  final String code, name, color;
  final List<TourStaff> staff;
  final List<String> sent;
  EndedGroup.fromJson(Map j)
      : code = _str(j['code']), name = _str(j['name']), color = _str(j['color']),
        staff = [for (final s in (j['staff'] as List? ?? const [])) TourStaff.fromJson(s as Map)],
        sent = [for (final u in (j['sent'] as List? ?? const [])) '$u'];
  List<TourStaff> get unsent => staff.where((s) => !sent.contains(s.uid)).toList();
}

/// 領隊收到的感謝
class ThankNote {
  final String id, group, text;
  final int at;
  final bool pub;
  ThankNote.fromJson(Map j) : id = _str(j['id']), group = _str(j['group']), text = _str(j['text']), at = _int(j['at']) ?? 0, pub = j['pub'] == true;
}

/// 領隊名片：公開開關、一句介紹、公開網址、花的數量與感謝
class LeaderCard {
  final bool pub;
  final String intro;
  final String? link;
  final int flowers;
  final List<ThankNote> thanks;
  LeaderCard.fromJson(Map j)
      : pub = (j['card'] as Map?)?['pub'] == true, intro = _str((j['card'] as Map?)?['intro']), link = (j['card'] as Map?)?['link'] as String?,
        flowers = _int(j['flowers']) ?? 0, thanks = [for (final t in (j['thanks'] as List? ?? const [])) ThankNote.fromJson(t as Map)];
}

/// 我會晚到：晚幾分鐘、原因（toilet／pay／way，可以沒有）
class TourLate {
  final int mins;
  final String why;
  const TourLate(this.mins, this.why);
  static TourLate? fromJson(Object? j) => j is Map && _int(j['mins']) != null ? TourLate(_int(j['mins'])!, _str(j['why'])) : null;
  String get whyText => lateWhyText(why);
  /// 「會晚 5 分鐘 · 在排廁所」
  String get label => [tx('會晚 $mins 分鐘', '$mins min late'), if (why.isNotEmpty) whyText].join(' · ');
}

String lateWhyText(String why) => switch (why) {
      'toilet' => tx('在排廁所', 'In line for the restroom'),
      'pay' => tx('在結帳', 'Paying at the checkout'),
      'way' => tx('在路上了', 'On the way'),
      _ => '',
    };

/// 脫隊預警：離大家（領隊）太遠的團員
class TourFar {
  final String uid, name, note;
  final int no, d, since;
  const TourFar(this.uid, this.no, this.name, this.note, this.d, this.since);
  factory TourFar.fromJson(Map j) => TourFar(_str(j['uid']), _int(j['no']) ?? 0, _str(j['name']), _str(j['note']), _int(j['d']) ?? 0, _int(j['since']) ?? 0);
  String get label => note.isNotEmpty ? note : name;
}

class TourLost {
  final String uid, name, note;
  final int no, at;
  final double lat, lng;
  TourLost(this.uid, this.no, this.name, this.note, this.lat, this.lng, this.at);
}

class TourCall {
  final String id, place, tz;
  final int at;
  final double lat, lng;
  final int? sub;
  final String? mine; // seen / ack
  /// 我已經到集合點（自動點到）
  final bool here;
  /// 我說了會晚到
  final TourLate? late;
  TourCall(this.id, this.at, this.tz, this.place, this.lat, this.lng, this.sub, this.mine, {this.here = false, this.late});
}

/// 投票與調查：每個選項幾票、我選了什麼；團主與共同團主另外有誰選了什麼（who）
class TourPoll {
  final String id, q;
  final List<String> opts;
  final bool multi, closed;
  final int? sub;
  final int at, voters, total;
  final List<int> counts;
  final List<int>? mine;
  final List<List<String>> who;
  TourPoll.fromJson(Map j)
      : id = _str(j['id']), q = _str(j['q']),
        opts = [for (final o in (j['opts'] as List? ?? const [])) '$o'],
        multi = j['multi'] == true, closed = j['closed'] == true, sub = _int(j['sub']),
        at = _int(j['at']) ?? 0, voters = _int(j['voters']) ?? 0, total = _int(j['total']) ?? 0,
        counts = [for (final c in (j['counts'] as List? ?? const [])) _int(c) ?? 0],
        mine = j['mine'] is List ? [for (final c in j['mine'] as List) _int(c) ?? 0] : null,
        who = [for (final w in (j['who'] as List? ?? const [])) [for (final u in (w as List)) '$u']];
  int count(int i) => i < counts.length ? counts[i] : 0;
}

/// 團內揪伴：「誰要一起去…」，誰也要去（going 不含封鎖的人；count 是全部人數）
class TourJio {
  final String id, by, text;
  final int at, until, count;
  final List<String> going;
  final bool mine, joined;
  TourJio.fromJson(Map j)
      : id = _str(j['id']), by = _str(j['by']), text = _str(j['text']),
        at = _int(j['at']) ?? 0, until = _int(j['until']) ?? 0, count = _int(j['count']) ?? 0,
        going = [for (final u in (j['going'] as List? ?? const [])) '$u'],
        mine = j['mine'] == true, joined = j['joined'] == true;
}

/// 講解廣播：團主或共同團主在講（mine＝我在講）；同一團同時只有一場，最長 2 小時
class TourCastInfo {
  final String id, by, byName;
  final int? sub;
  final int at, until;
  final bool mine;
  TourCastInfo.fromJson(Map j)
      : id = _str(j['id']), by = _str(j['by']), byName = _str(j['byName']), sub = _int(j['sub']),
        at = _int(j['at']) ?? 0, until = _int(j['until']) ?? 0, mine = j['mine'] == true;
}

class TourAnnouncement {
  final String id, text;
  final int at;
  final int? sub;
  TourAnnouncement(this.id, this.text, this.at, this.sub);
}

class TourStop {
  final String id, place, tz;
  final int at;
  final double? lat, lng;
  final int? sub;
  TourStop(this.id, this.at, this.tz, this.place, this.lat, this.lng, this.sub);
  Map<String, dynamic> toJson() => {'id': id, 'at': at, 'tz': tz, 'place': place, 'lat': lat, 'lng': lng, 'sub': sub};
}

/// 3D 地圖上同團的人（同意並開著分享、10 分鐘內有位置）
class TourPerson {
  final String uid, name, avatar, role, bubble;
  final int no, at;
  final double lat, lng;
  /// false：超過 30 分鐘沒有回應（App 被關掉、手機關機）→ 地圖上畫成灰色，位置是最後一次的
  final bool online;
  TourPerson(this.uid, this.no, this.name, this.avatar, this.role, this.bubble, this.lat, this.lng, this.at, {this.online = true});
  factory TourPerson.fromJson(Map j) => TourPerson(_str(j['uid']), _int(j['no']) ?? 0, _str(j['name']), _str(j['avatar']), _str(j['role']), _str(j['bubble']),
      _dbl(j['lat']) ?? 0, _dbl(j['lng']) ?? 0, _int(j['at']) ?? 0, online: j['online'] != false);
  bool get isStaff => role == 'host' || role == 'cohost';
}

/// 團裡的私訊
class TourMsg {
  final String id, from, to, text;
  final int at;
  final bool mine;
  TourMsg(this.id, this.from, this.to, this.text, this.at, this.mine);
  factory TourMsg.fromJson(Map j) => TourMsg(_str(j['id']), _str(j['from']), _str(j['to']), _str(j['text']), _int(j['at']) ?? 0, j['mine'] == true);
  /// 對話的另一方
  String get other => mine ? to : from;
}

/// 團員的稱呼（私訊、名單用）：團號、暱稱、大頭貼、身分
class TourWho {
  final int no;
  final String name, avatar, role;
  const TourWho(this.no, this.name, this.avatar, this.role);
}

class TourVoucher {
  final String code, link;
  final int createdAt;
  final bool used;
  /// people：人數券；days：天數券
  final String kind;
  TourVoucher(this.code, this.link, this.createdAt, this.used, this.kind);
  factory TourVoucher.fromJson(Map j) =>
      TourVoucher(_str(j['code']), _str(j['link']), _int(j['createdAt']) ?? 0, j['used'] == true, j['kind'] == 'days' ? 'days' : 'people');
  bool get isDays => kind == 'days';
}

/// 團員資料：飲食禁忌、健康狀況、緊急聯絡人稱呼（團員自己填，只有團主與共同團主看得到；不收電話）
class MemberData {
  final String diet, health, contact;
  const MemberData(this.diet, this.health, this.contact);
  static MemberData? fromJson(Object? j) => j is Map ? MemberData(_str(j['diet']), _str(j['health']), _str(j['contact'])) : null;
  bool get isEmpty => diet.isEmpty && health.isEmpty && contact.isEmpty;
}

/// 每日資訊卡的飯店（Wi-Fi、早餐時間由領隊填）
class TourHotel {
  final String name, addr, phone, wifi, breakfast;
  final double? lat, lng;
  const TourHotel(this.name, this.addr, this.phone, this.lat, this.lng, {this.wifi = '', this.breakfast = ''});
  static TourHotel? fromJson(Object? j) => j is Map
      ? TourHotel(_str(j['name']), _str(j['addr']), _str(j['phone']), _dbl(j['lat']), _dbl(j['lng']), wifi: _str(j['wifi']), breakfast: _str(j['breakfast']))
      : null;
  Map<String, dynamic> toJson() => {'name': name, 'addr': addr, 'phone': phone, 'lat': lat, 'lng': lng, 'wifi': wifi, 'breakfast': breakfast};
  bool get hasCoord => lat != null && lng != null;
}

class GuideLink {
  final String title, url;
  const GuideLink(this.title, this.url);
  Map<String, dynamic> toJson() => {'title': title, 'url': url};
}

/// 每日資訊卡：日期（YYYY-MM-DD）、說明、今晚的飯店、攻略連結
class DayCard {
  final String date, note;
  final TourHotel? hotel;
  final List<GuideLink> links;
  const DayCard(this.date, this.note, this.hotel, this.links);
  factory DayCard.fromJson(Map j) => DayCard(_str(j['date']), _str(j['note']), TourHotel.fromJson(j['hotel']),
      [for (final l in (j['links'] as List? ?? const [])) GuideLink(_str(l['title']), _str(l['url']))]);
}

/// 車輛（全團或某一組）
class TourBus {
  final int? sub;
  final String plate, desc, driver, phone, note;
  const TourBus(this.sub, this.plate, this.desc, this.driver, this.phone, this.note);
  factory TourBus.fromJson(Map j) => TourBus(_int(j['sub']), _str(j['plate']), _str(j['desc']), _str(j['driver']), _str(j['phone']), _str(j['note']));
  Map<String, dynamic> toJson() => {'sub': sub, 'plate': plate, 'desc': desc, 'driver': driver, 'phone': phone, 'note': note};
}

/// 緊急聯絡：領隊電話、旅行社、旅行社 24 小時電話、其他說明
class TourEmergency {
  final String phone, agency, agencyPhone, note;
  const TourEmergency(this.phone, this.agency, this.agencyPhone, this.note);
  factory TourEmergency.fromJson(Object? j) => j is Map
      ? TourEmergency(_str(j['phone']), _str(j['agency']), _str(j['agencyPhone']), _str(j['note']))
      : const TourEmergency('', '', '', '');
  Map<String, dynamic> toJson() => {'phone': phone, 'agency': agency, 'agencyPhone': agencyPhone, 'note': note};
  bool get isEmpty => phone.isEmpty && agency.isEmpty && agencyPhone.isEmpty && note.isEmpty;
}

class TourGroup {
  final String code, name, color, role, hostName, tz, startDate, endDate;
  final int endsAt, limit, count;
  /// 想要的天數、目前能用的天數（免費 3 天＋天數券）、還要買幾張天數券
  final int days, allowedDays, daysNeeded;
  final List<DayCard> dayCards;
  final List<TourBus> buses;
  final TourEmergency emergency;
  final MemberData? myData;
  final int? myNo, mySub;
  final bool paid, lostSent;
  final String? qr;
  /// 8 位數邀請碼（只有團主與共同團主拿得到）
  final String? invite;
  final List<String> subs;
  final List<TourStaff> staff;
  final TourCall? call;
  final String? rollId, rollMine;
  final int? rollSub;
  final List<TourMember> members, callRoster, rollRoster;
  final int acked, callTotal, here, late, help, rollTotal;
  /// 集合：自動點到幾人、說會晚到幾人
  final int arrived, callLate;
  /// 脫隊預警（團主與共同團主）
  final List<TourFar> far;
  final List<TourLost> lost;
  final List<TourAnnouncement> announcements;
  final List<TourPoll> polls;
  final List<TourJio> jios;
  /// 講解廣播（沒有就是 null）
  final TourCastInfo? cast;
  final List<TourStop> stops;
  final List<TourPerson> people;
  final List<TourMsg> messages;
  final Map<String, TourWho> names;
  final List<String> blocked;
  final String myBubble;
  /// 分享位置：同意過（已滿 18 歲或家長同意）、開著
  final bool shareConsent, shareOn;
  /// 我的房號（領隊設定）
  final String myRoom;
  /// 送花感謝：現在可以送（最後一天起）、我已經送過的領隊 uid
  final bool thanksOpen;
  final List<String> thanksSent;
  /// 艾婭匯入還剩幾次（團主與共同團主）
  final int aiLeft;
  /// 團主、共同團主的房號（團主與共同團主看得到）
  final Map<String, String> staffRooms;
  /// 主畫面小工具按鈕用的憑證 {uid, code, exp, t}（伺服器簽章；只能按收到、我到了）
  final Map<String, dynamic>? wtoken;

  TourGroup.fromJson(Map<String, dynamic> j)
      : code = _str(j['code']), name = _str(j['name']), color = _str(j['color']), role = _str(j['role']), hostName = _str(j['hostName']),
        tz = _str(j['tz']), startDate = _str(j['startDate']), endDate = _str(j['endDate']),
        endsAt = _int(j['endsAt']) ?? 0, limit = _int(j['limit']) ?? 20, count = _int(j['count']) ?? 0,
        days = _int(j['days']) ?? 1, allowedDays = _int(j['allowedDays']) ?? 3, daysNeeded = _int(j['daysNeeded']) ?? 0,
        dayCards = [for (final d in (j['dayCards'] as List? ?? const [])) DayCard.fromJson(d)],
        buses = [for (final b in ((j['info'] as Map?)?['buses'] as List? ?? const [])) TourBus.fromJson(b)],
        emergency = TourEmergency.fromJson((j['info'] as Map?)?['emergency']),
        myData = MemberData.fromJson(j['myData']),
        myNo = _int(j['myNo']), mySub = _int(j['mySub']), paid = j['paid'] == true, lostSent = j['lostSent'] == true,
        qr = j['qr'] as String?,
        invite = j['invite'] as String?,
        subs = [for (final s in (j['subs'] as List? ?? const [])) '$s'],
        staff = [for (final s in (j['staff'] as List? ?? const [])) TourStaff(_str(s['uid']), _int(s['no']) ?? 0, _str(s['name']), _str(s['role']), avatar: _str(s['avatar']))],
        call = j['call'] is Map
            ? TourCall(_str(j['call']['id']), _int(j['call']['at']) ?? 0, _str(j['call']['tz']), _str(j['call']['place']),
                _dbl(j['call']['lat']) ?? 0, _dbl(j['call']['lng']) ?? 0, _int(j['call']['sub']), j['call']['mine'] as String?,
                here: j['call']['here'] == true, late: TourLate.fromJson(j['call']['late']))
            : null,
        rollId = j['roll'] is Map ? _str(j['roll']['id']) : null,
        rollMine = j['roll'] is Map ? j['roll']['mine'] as String? : null,
        rollSub = j['roll'] is Map ? _int(j['roll']['sub']) : null,
        members = [for (final m in (j['members'] as List? ?? const [])) TourMember.fromJson(m)],
        callRoster = [for (final m in ((j['callRoster'] as Map?)?['rows'] as List? ?? const [])) TourMember.fromJson(m, stateKey: 'state')],
        rollRoster = [for (final m in ((j['rollRoster'] as Map?)?['rows'] as List? ?? const [])) TourMember.fromJson(m, stateKey: 'answer')],
        acked = _int((j['callRoster'] as Map?)?['acked']) ?? 0,
        callTotal = _int((j['callRoster'] as Map?)?['total']) ?? 0,
        arrived = _int((j['callRoster'] as Map?)?['arrived']) ?? 0,
        callLate = _int((j['callRoster'] as Map?)?['late']) ?? 0,
        far = [for (final f in (j['far'] as List? ?? const [])) TourFar.fromJson(f as Map)],
        here = _int((j['rollRoster'] as Map?)?['here']) ?? 0,
        late = _int((j['rollRoster'] as Map?)?['late']) ?? 0,
        help = _int((j['rollRoster'] as Map?)?['help']) ?? 0,
        rollTotal = _int((j['rollRoster'] as Map?)?['total']) ?? 0,
        lost = [
          for (final m in (j['lost'] as List? ?? const []))
            TourLost(_str(m['uid']), _int(m['no']) ?? 0, _str(m['name']), _str(m['note']), _dbl(m['lat']) ?? 0, _dbl(m['lng']) ?? 0, _int(m['at']) ?? 0)
        ],
        announcements = [for (final a in (j['announcements'] as List? ?? const [])) TourAnnouncement(_str(a['id']), _str(a['text']), _int(a['at']) ?? 0, _int(a['sub']))],
        polls = [for (final p in (j['polls'] as List? ?? const [])) TourPoll.fromJson(p as Map)],
        jios = [for (final x in (j['jios'] as List? ?? const [])) TourJio.fromJson(x as Map)],
        cast = j['cast'] is Map ? TourCastInfo.fromJson(j['cast'] as Map) : null,
        stops = [
          for (final s in (j['stops'] as List? ?? const []))
            TourStop(_str(s['id']), _int(s['at']) ?? 0, _str(s['tz']), _str(s['place']), _dbl(s['lat']), _dbl(s['lng']), _int(s['sub']))
        ],
        people = [for (final p in (j['people'] as List? ?? const [])) TourPerson.fromJson(p)],
        messages = [for (final m in (j['messages'] as List? ?? const [])) TourMsg.fromJson(m)],
        names = {
          for (final e in ((j['names'] as Map?) ?? const {}).entries)
            '${e.key}': TourWho(_int(e.value['no']) ?? 0, _str(e.value['name']), _str(e.value['avatar']), _str(e.value['role']))
        },
        blocked = [for (final b in (j['blocked'] as List? ?? const [])) '$b'],
        myBubble = _str(j['myBubble']),
        shareConsent = (j['share'] as Map?)?['consent'] == true,
        shareOn = (j['share'] as Map?)?['on'] == true,
        myRoom = _str(j['myRoom']),
        thanksOpen = (j['thanks'] as Map?)?['open'] == true,
        thanksSent = [for (final u in ((j['thanks'] as Map?)?['sent'] as List? ?? const [])) '$u'],
        aiLeft = _int(j['aiLeft']) ?? 0,
        staffRooms = {for (final e in ((j['staffRooms'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        wtoken = j['wtoken'] is Map ? Map<String, dynamic>.from(j['wtoken'] as Map) : null;

  /// 還沒送過花的領隊（團主、共同團主，不含自己）
  List<TourStaff> thankable(String myUid) => staff.where((s) => s.uid != myUid && !thanksSent.contains(s.uid)).toList();

  /// 怎麼稱呼某個人：暱稱，沒有就「3 號」；團主、共同團主加身分
  String whoLabel(String uid) {
    final w = names[uid];
    if (w == null) return tx('已離團', 'Left the group');
    final base = w.name.isNotEmpty ? w.name : tx('${w.no} 號', 'No. ${w.no}');
    return switch (w.role) { 'host' => tx('團主 · $base', 'Leader · $base'), 'cohost' => tx('共同團主 · $base', 'Co-leader · $base'), _ => base };
  }

  /// 團員還沒投的投票（進行中、而且是給我的）
  List<TourPoll> get pollsToVote => isStaff ? const [] : polls.where((p) => !p.closed && p.mine == null).toList();

  bool get isHost => role == 'host';
  /// 團主或共同團主：可以集合、點名、公告、改行程
  bool get isStaff => role == 'host' || role == 'cohost';
  Color get tint => tourColor(color);
  String subName(int? i) => i == null || i < 0 || i >= subs.length ? '' : subs[i];
  DayCard? dayCard(String date) => dayCards.where((d) => d.date == date).firstOrNull;
  /// 我坐的車：自己那一組的車，沒有就用全團的車（團主、共同團主看全部）
  List<TourBus> get myBuses {
    if (isStaff) return buses;
    final mine = buses.where((b) => b.sub != null && b.sub == mySub).toList();
    return mine.isNotEmpty ? mine : buses.where((b) => b.sub == null).toList();
  }
}
