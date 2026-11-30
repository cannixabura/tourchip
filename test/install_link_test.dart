import 'package:flutter_test/flutter_test.dart';
import 'package:tourchip/tour/draft.dart';
import 'package:tourchip/tour/install_link.dart';
import 'package:tourchip/tour/service.dart';

void main() {
  test('Google Play 安裝來源：tg=團代碼&v=版本', () {
    final l = joinLinkFromReferrer('tg=abcdefgh&v=3');
    expect(l?.code, 'ABCDEFGH');
    expect(l?.version, 3);
  });

  test('沒有版本就當成 1；整個入團連結也接受', () {
    expect(joinLinkFromReferrer('tg=ABCDEFGH')?.version, 1);
    final l = joinLinkFromReferrer('https://tourchip.web.app/g/ABCDEFGH?v=2&i=01234567');
    expect(l?.code, 'ABCDEFGH');
    expect(l?.version, 2);
  });

  test('不是入團的來源就忽略', () {
    expect(joinLinkFromReferrer(null), isNull);
    expect(joinLinkFromReferrer(''), isNull);
    expect(joinLinkFromReferrer('utm_source=google-play&utm_medium=organic'), isNull);
    expect(joinLinkFromReferrer('tg=ABC'), isNull);
    expect(joinLinkFromReferrer('tg=ABCDEFG1'), isNull); // 1 不在團代碼字元裡
  });

  test('入團連結帶邀請碼也照樣解析', () {
    final l = parseTourLink('https://tourchip.web.app/g/ABCDEFGH?v=4&i=12345678');
    expect(l, isA<JoinLink>());
    expect((l as JoinLink).version, 4);
  });

  test('ChatGPT 開團草稿：/d/<10 碼> 連結、Play 安裝來源 td=', () {
    final l = parseTourLink('https://tourchip.web.app/d/r4m76p2pbd');
    expect(l, isA<DraftLink>());
    expect((l as DraftLink).code, 'R4M76P2PBD');
    expect(parseTourLink('https://tourchip.web.app/d/ABC'), isNull);
    expect(parseTourLink('https://evil.example.com/d/R4M76P2PBD'), isNull);
    expect((linkFromReferrer('td=r4m76p2pbd') as DraftLink).code, 'R4M76P2PBD');
    expect(linkFromReferrer('https://tourchip.web.app/d/R4M76P2PBD'), isA<DraftLink>());
    expect(linkFromReferrer('tg=ABCDEFGH&v=2'), isA<JoinLink>());
    expect(linkFromReferrer('td=ABC'), isNull);
    expect(linkFromReferrer('utm_source=google-play'), isNull);
  });

  test('草稿依新的出發日、天數平移；超出天數的不帶入', () {
    final d = TourDraft.fromJson({
      'code': 'R4M76P2PBD', 'name': '東京', 'start': '2026-12-10', 'days': 3, 'subs': ['1 號車'],
      'stops': [
        {'date': '2026-12-10', 'time': '07:30', 'tz': 'Asia/Taipei', 'place': '桃園機場', 'sub': null},
        {'date': '2026-12-12', 'time': '09:00', 'tz': 'Asia/Tokyo', 'place': '淺草', 'sub': '1 號車'},
      ],
      'day_cards': [{'date': '2026-12-11', 'note': '自由活動', 'hotel': {'name': '新宿王子飯店'}}],
    });
    expect(d.stops[1].sub, '1 號車');
    expect(d.dayCards[0].hotel, '新宿王子飯店');
    final a = d.shifted(DateTime(2026, 12, 20), 3);
    expect(a.stops.map((x) => x.$2), [DateTime(2026, 12, 20), DateTime(2026, 12, 22)]);
    expect(a.days.single.$2, DateTime(2026, 12, 21));
    expect(a.dropped, 0);
    final b = d.shifted(DateTime(2026, 12, 10), 2);
    expect(b.stops.length, 1);
    expect(b.dropped, 1);
  });
}
