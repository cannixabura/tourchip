import 'zones.dart';

/// ChatGPT 整理好的開團草稿（伺服器 tourGroup action: draft_get 回傳；7 天後失效、只能開一次團）。
/// 草稿只是行程：開團時伺服器把集合點、每日資訊一次套用到新開的團。
class TourDraft {
  final String code, name, start;
  final int days;
  final List<String> subs;
  final List<DraftStop> stops;
  final List<DraftDay> dayCards;
  TourDraft(this.code, this.name, this.start, this.days, this.subs, this.stops, this.dayCards);

  factory TourDraft.fromJson(Map j) => TourDraft(
        '${j['code'] ?? ''}', '${j['name'] ?? ''}', '${j['start'] ?? ''}', (j['days'] as num?)?.toInt() ?? 1,
        [for (final s in (j['subs'] as List? ?? const [])) '$s'],
        [for (final s in (j['stops'] as List? ?? const [])) if (s is Map) DraftStop.fromJson(s)],
        [for (final d in (j['day_cards'] as List? ?? const [])) if (d is Map) DraftDay.fromJson(d)],
      );

  DateTime? get startDate => parseYmd(start);

  /// 領隊改了出發日或天數：集合點與每日資訊依「第幾天」平移（跟伺服器 tourdraft.shiftDraft 一樣），超出天數的不帶入
  ({List<(DraftStop, DateTime)> stops, List<(DraftDay, DateTime)> days, int dropped}) shifted(DateTime newStart, int newDays) {
    final s0 = startDate ?? newStart;
    int off(String ymd) {
      final d = parseYmd(ymd);
      return d == null ? -1 : DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(s0.year, s0.month, s0.day)).inDays;
    }
    DateTime at(int o) => DateTime(newStart.year, newStart.month, newStart.day + o);
    final st = <(DraftStop, DateTime)>[], ds = <(DraftDay, DateTime)>[];
    var dropped = 0;
    for (final s in stops) {
      final o = off(s.date);
      if (o < 0 || o >= newDays) { dropped++; continue; }
      st.add((s, at(o)));
    }
    for (final d in dayCards) {
      final o = off(d.date);
      if (o < 0 || o >= newDays) { dropped++; continue; }
      ds.add((d, at(o)));
    }
    return (stops: st, days: ds, dropped: dropped);
  }
}

class DraftStop {
  final String date, time, tz, place;
  final String? sub;
  DraftStop(this.date, this.time, this.tz, this.place, this.sub);
  factory DraftStop.fromJson(Map j) => DraftStop('${j['date'] ?? ''}', '${j['time'] ?? ''}', '${j['tz'] ?? ''}', '${j['place'] ?? ''}', j['sub'] == null ? null : '${j['sub']}');

  /// 「台北」「東京」（行程表的時區名稱）
  String get zone => tz.isEmpty ? '' : zoneName(tz);
}

class DraftDay {
  final String date, note, hotel;
  DraftDay(this.date, this.note, this.hotel);
  factory DraftDay.fromJson(Map j) => DraftDay('${j['date'] ?? ''}', '${j['note'] ?? ''}', j['hotel'] is Map ? '${(j['hotel'] as Map)['name'] ?? ''}' : '');
}

DateTime? parseYmd(String s) {
  final x = s.split('-').map(int.tryParse).toList();
  return x.length == 3 && !x.contains(null) ? DateTime(x[0]!, x[1]!, x[2]!) : null;
}
