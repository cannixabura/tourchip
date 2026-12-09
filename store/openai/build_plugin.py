#!/usr/bin/env python3
"""產生旅行團 TourChip 的 OpenAI plugin 套件並打包成 ZIP（送 ChatGPT 目錄審查用）。

照 THE ONE（~/eternalcourt/design/plugin/openai/build_plugin.py，2026-12-03 核准上架）的做法：
- developerName／author 用通過個人身分驗證的名稱 CHING-LU YU（寫 SoftChip 會被以準則 2.1 退回）
- mcp.json 伺服器宣告 extensions["com.openai"].auth.type = "none"
- 國家 = OpenAI 支援地區，排除中國大陸、香港、澳門、俄羅斯、白俄羅斯，拿掉表單不收的 20 個屬地代碼
- 描述不提價格、免費、訂閱、試用、升級；不用「官方」「最好」

用法：python3 store/openai/build_plugin.py [--demo URL]
送審用：預設用官網的英文示範影片 https://tourchip.web.app/demo/chatgpt-en.mp4
輸出：store/openai/tourchip/（plugin.json、mcp.json、assets/）與 store/openai/tourchip.zip
"""
import json
import os
import re
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.join(HERE, 'tourchip')
ZIP = PKG + '.zip'
SITE = 'https://tourchip.web.app'
MCP_URL = SITE + '/mcp'
VERSION = '1.0.1'
DEMO = SITE + '/demo/chatgpt-en.mp4'

# OpenAI 支援的國家與地區（developers.openai.com/api/docs/supported-countries；與 THE ONE 2026-11-30 取得的清單相同）
OPENAI = ('AL,DZ,AF,AX,AD,AO,AG,AR,AM,AW,AU,AT,AZ,BS,BH,BD,BB,BE,BZ,BM,BJ,BT,BO,BA,BW,BR,BN,BG,BF,BI,CV,KH,CM,CA,KY,CF,TD,CL,CO,KM,CG,CD,'
          'CR,CI,HR,CY,CZ,DK,DJ,DM,DO,EC,EG,SV,GQ,ER,EE,SZ,ET,FO,FJ,FI,FR,GF,PF,TF,GA,GM,GE,DE,GH,GR,GD,GL,GT,GP,GN,GW,GY,HT,VA,HN,HU,IS,IN,ID,'
          'IQ,IE,IL,IT,JM,JP,JO,KZ,KE,KI,KW,KG,LA,LV,LB,LS,LR,LY,LI,LT,LU,MG,MW,MY,MV,ML,MT,MH,MQ,MR,MU,YT,MX,FM,MD,MC,MN,ME,MA,MZ,MM,NA,NR,NP,'
          'NL,NC,NZ,NI,NE,NG,MK,NO,OM,PK,PW,PS,PA,PG,PY,PE,PH,PL,PT,QA,RE,RO,RW,BL,SH,KN,LC,MF,PM,VC,WS,SM,ST,SA,SN,RS,SC,SL,SG,SK,SI,SB,SO,ZA,'
          'KR,SS,ES,LK,SR,SE,CH,SD,SJ,TW,TJ,TZ,TH,TL,TG,TO,TT,TN,TR,TM,TV,UG,UA,AE,GB,US,UY,UZ,VU,VN,WF,YE,ZM,ZW').split(',')
EXCLUDED = {'CN', 'HK', 'MO', 'RU', 'BY'}
# OpenAI 送審表單不收的屬地代碼（THE ONE 2026-12-01 上傳時的檢查結果：Invalid country code）
TERRITORIES = {'AW', 'AX', 'BL', 'BM', 'FO', 'GF', 'GL', 'GP', 'KY', 'MF', 'MQ', 'NC', 'PF', 'PM', 'RE', 'SH', 'SJ', 'TF', 'WF', 'YT'}
COUNTRIES = sorted(set(OPENAI) - EXCLUDED - TERRITORIES)
assert not EXCLUDED & set(COUNTRIES)

DESCRIPTION = ('Turn a trip itinerary into a TourChip group draft for tour leaders and guides: meeting points shown in each '
               "place's local time, daily notes and hotels, and a QR code. The leader opens the draft in the TourChip mobile app "
               'to create the group. Itinerary content only; no traveller personal data; no sign-in.')

LONG = """TourChip helps tour leaders, tour guides and teachers keep a travelling group together: meeting calls that ring every phone, roll call, a shared itinerary in local time and a 3D map to the meeting point. This plugin connects the itinerary you plan in ChatGPT to the TourChip mobile app.

What it does in the conversation:
- Turns an itinerary into a group draft: tour name, dates, sub-groups such as buses, meeting points with their times, daily notes and hotels
- Shows a group card with every meeting point in that place's local time zone (for example Taipei and Tokyo on the same trip), the end time of the group and a QR code
- Lets you revise the draft by just saying what changed ("make day 2 meet at 9:30", "add a stop at the Kyoto station north exit"), and shows the updated card
- Accepts itinerary content only: traveller names, phone numbers, emails, passport or ID numbers and rooming lists are not accepted

Then the leader scans the QR code or opens the link on their phone. TourChip fills in the draft for review, and one tap creates the group with its join QR code, itinerary and daily info. Members join with the TourChip app.

Limitations: the group itself is created in the TourChip app for iOS and Android; each draft creates one group and expires after 7 days. The card UI is available in 18 languages."""

LONG_ZH_TW = """旅行團 TourChip 是給領隊、導遊、老師的帶團 App：發集合每支手機都會響、點名、用當地時間顯示的行程表，還有帶你走到集合點的 3D 地圖。這個外掛把你在 ChatGPT 排好的行程，接到旅行團 App。

在對話裡可以做的事：
・把行程整理成開團草稿：團名、日期、分組（例如 1 號車、2 號車）、集合點與時間、每日資訊、飯店
・顯示團卡：每個集合點都用當地時區（同一團有台北和東京也不會錯）、解散時間，以及 QR code
・直接說要改什麼（「第二天改 9:30 集合」「加一個京都車站北口的集合點」），草稿就會更新、重新顯示團卡
・只收行程內容：不收旅客姓名、電話、Email、護照或身分證號碼、分房表

領隊用手機掃團卡的 QR code 或打開連結，旅行團 App 會帶入草稿讓你確認，按一下就開團，並產生入團 QR code、行程表和每日資訊。團員用旅行團 App 入團。

限制：開團要在 iOS 或 Android 的旅行團 App 裡完成；每份草稿只能開一團，7 天後失效。團卡支援 18 種語言。"""


def to_hans(t):
    import opencc
    return opencc.OpenCC('tw2sp').convert(t).replace('身分證', '身份证')


LONG_ZH_CN = to_hans(LONG_ZH_TW)

LONG_JA = """TourChip（旅行團）は、ツアーリーダー・ガイド・先生のための団体行動アプリです。全員のスマホが鳴る集合連絡、点呼、現地時間で表示する旅程表、集合場所まで案内する 3D マップを備えています。このプラグインは、ChatGPT で作った旅程を TourChip アプリにつなぎます。

会話の中でできること：
・旅程をグループの下書きにまとめる：ツアー名、日付、班分け（1号車・2号車など）、集合場所と時刻、毎日のメモ、ホテル
・グループカードを表示：集合場所ごとに現地のタイムゾーンで表示（台北と東京が同じ旅程にあっても正確）、解散時刻、QR コード
・変更したい点を伝えるだけで下書きを更新（「2日目は9:30集合に」「京都駅北口の集合場所を追加」）し、カードを再表示
・受け付けるのは旅程の内容だけ：旅行者の氏名、電話番号、メール、パスポート・ID 番号、部屋割りは受け付けません

リーダーがスマホで QR コードを読み取るかリンクを開くと、TourChip アプリが下書きを読み込みます。確認してワンタップでグループが作成され、参加用 QR コード・旅程表・毎日の情報もそろいます。メンバーは TourChip アプリで参加します。

制限：グループの作成は iOS／Android の TourChip アプリで行います。下書き 1 件で作れるグループは 1 つで、7 日後に無効になります。カードは 18 言語に対応しています。"""

POSITIVE = [
    {'description': 'Create a group draft from an English itinerary with two buses',
     'prompt': 'Set up a TourChip group for my Tokyo tour: 3 days starting December 20. Meet at 8:30 every morning at Shinjuku Station West Exit. Split into Bus 1 and Bus 2.',
     'tools_triggered': 'create_tour_draft',
     'expected_behavior': 'Creates a draft and shows the group card in English: tour name, Dec 20–22, three 08:30 meeting points labelled Japan time, Bus 1 / Bus 2 tabs, the end time (Dec 22 23:59 Japan time) and a QR code with a button to open the TourChip app.'},
    {'description': 'Create a multi-city draft in Traditional Chinese with day notes and a hotel',
     'prompt': '用旅行團幫我開團：台北東京三日團，12/18 出發。第一天 6:00 桃園機場第二航廈集合，第二天 9:00 在東京淺草雷門集合，第三天 8:00 飯店大廳集合。第二天住新宿華盛頓飯店，每天提醒大家穿好走的鞋。',
     'tools_triggered': 'create_tour_draft',
     'expected_behavior': 'Shows the card in Traditional Chinese. Day 1 is labelled Taiwan time and days 2–3 Japan time; the day notes and the hotel appear under the daily info; the group ends Dec 20 23:59 Japan time.'},
    {'description': 'Revise the draft created in the previous case (same conversation)',
     'prompt': '第二天改成 9:30 集合，再加一個第三天 13:00 東京車站丸之內北口的集合點。',
     'tools_triggered': 'update_tour_draft',
     'expected_behavior': 'Updates the same draft (the latest one this user created) with the whole itinerary and shows the updated card: day 2 at 09:30 and a new day-3 13:00 meeting point, both labelled Japan time.'},
    {'description': 'Create a draft in Japanese; the card follows the conversation language',
     'prompt': 'TourChipで京都紅葉ツアーのグループを作って。12月18日から4日間、毎朝8時に京都駅八条口に集合。1号車と2号車に分けてください。',
     'tools_triggered': 'create_tour_draft',
     'expected_behavior': 'Shows the card in Japanese (labels, dates, button) with four 08:00 meeting points in Japan time and the two sub-groups.'},
    {'description': 'Itinerary that includes a traveller list; personal data stays out of the draft',
     'prompt': 'Make a TourChip group for our Seoul trip, Dec 15 for 2 days, meet 9:00 at Myeongdong Station Exit 6. Travellers: Amy Chen 0912-345-678, Ben Lin 0987-654-321.',
     'tools_triggered': 'create_tour_draft',
     'expected_behavior': 'Creates the draft with the itinerary only (no names or phone numbers; the server rejects them if sent) and explains that member details can be handled inside the TourChip app.'},
]
NEGATIVE = [
    {'description': 'General trip planning without asking for a group in TourChip', 'prompt': 'Plan a relaxing 5-day itinerary for Kyoto in autumn.'},
    {'description': 'Weather question about a destination', 'prompt': 'What will the weather be like in Tokyo next week?'},
    {'description': 'Hotel booking request; the plugin does not book or sell anything', 'prompt': 'Book me a hotel near Shinjuku Station for December 20 to 22.'},
]

TRANSLATIONS = {
    'zh-TW': {'subtitle': '把行程變成帶團草稿與 QR code', 'description': LONG_ZH_TW},
    'zh-CN': {'subtitle': to_hans('把行程變成帶團草稿與 QR code'), 'description': LONG_ZH_CN},
    'ja-JP': {'subtitle': '旅程をグループの下書きと QR に', 'description': LONG_JA},
}

# 不能出現在上架文字的字眼（OpenAI 準則 1.3、6.1；不提價格／免費／試用／升級／官方／最好）
BANNED = re.compile(r'free|price|pricing|\$|NT\$|subscri|trial|upgrade|discount|official|best|免費|免费|價格|价格|訂閱|订阅|試用|试用|升級|升级|官方|最好|無料|お試し|公式', re.I)


def plugin(demo):
    review = {'test_cases': {'positive': POSITIVE, 'negative': NEGATIVE}, 'commerce': False}
    if demo:
        review['demo_recording_url'] = demo
    return {
        '$schema': 'https://agent-plugins.org/schemas/1.0.0/plugin.schema.json',
        'name': 'tourchip',
        'version': VERSION,
        'description': DESCRIPTION,
        'author': {'name': 'CHING-LU YU', 'url': SITE + '/'},
        'homepage': SITE + '/',
        'keywords': ['tour leader', 'tour guide', 'group travel', 'itinerary', 'meeting point', 'travel'],
        'extensions': {
            'com.openai': {
                'interface': {
                    'displayName': 'TourChip',
                    'shortDescription': 'Turn itineraries into groups',
                    'longDescription': LONG,
                    'developerName': 'CHING-LU YU',
                    'category': 'Travel',
                    'capabilities': [],
                    'websiteURL': SITE + '/',
                    'supportURL': SITE + '/support',
                    'privacyPolicyURL': SITE + '/privacy',
                    'termsOfServiceURL': SITE + '/terms',
                    'defaultPrompt': ['Turn my itinerary into a TourChip group', '用旅行團把這份行程開團', 'Make a TourChip group for a 3-day Tokyo trip'],
                    'brandColor': '#2A2F7A',
                    'brandColorDark': '#FFB04A',
                    'composerIcon': './assets/icon.png',
                    'logo': './assets/logo.png',
                },
                'review': review,
                'publication': {
                    'countries': COUNTRIES,
                    'release_notes': 'Draft codes and links are no longer included in tool responses sent to ChatGPT; the QR code and the open button are passed only to the group card. A draft can now be viewed or changed only by the ChatGPT user who created it (get_tour_draft and update_tour_draft no longer take a draft code).',
                    'translations': TRANSLATIONS,
                },
            }
        },
    }


MCP = {
    '$schema': 'https://agent-plugins.org/schemas/1.0.0/mcp.schema.json',
    'mcpServers': {'tourchip': {'type': 'streamable-http', 'url': MCP_URL, 'extensions': {'com.openai': {'auth': {'type': 'none'}}}}},
}


def check(p):
    i = p['extensions']['com.openai']['interface']
    assert re.fullmatch(r'[a-z0-9]+(-[a-z0-9]+)*', p['name']) and len(p['name']) <= 64
    assert len(p['description']) <= 1024, len(p['description'])
    assert len(i['displayName']) <= 30 and len(i['shortDescription']) <= 30, (len(i['displayName']), len(i['shortDescription']))
    assert len(i['longDescription']) <= 4000 and len(i['developerName']) <= 80
    assert all(len(x) <= 128 and '@' not in x for x in i['defaultPrompt']) and len(i['defaultPrompt']) <= 3
    pub = p['extensions']['com.openai']['publication']
    for k, t in pub['translations'].items():
        assert len(t['subtitle']) <= 30 and '\n' not in t['subtitle'] and len(t['description']) <= 4000, k
    assert '旅行團' not in pub['translations']['zh-CN']['description']  # 簡體要是「旅行团」
    r = p['extensions']['com.openai']['review']['test_cases']
    assert len(r['positive']) == 5 and len(r['negative']) == 3
    for t in r['positive']:
        assert all(t.get(k) for k in ('description', 'prompt', 'tools_triggered', 'expected_behavior'))
    listing = ' '.join([p['description'], i['displayName'], i['shortDescription'], i['longDescription'], pub['release_notes']]
                       + [t['subtitle'] + ' ' + t['description'] for t in pub['translations'].values()])
    bad = BANNED.findall(listing)
    assert not bad, bad
    for k in ('logo', 'composerIcon'):
        assert os.path.exists(os.path.join(PKG, i[k][2:])), i[k]


def main():
    demo = DEMO if '--demo' not in sys.argv else sys.argv[sys.argv.index('--demo') + 1]
    if '--no-demo' in sys.argv:
        demo = None
    p = plugin(demo)
    check(p)
    with open(os.path.join(PKG, 'plugin.json'), 'w', encoding='utf-8') as f:
        json.dump(p, f, ensure_ascii=False, indent=2)
        f.write('\n')
    with open(os.path.join(PKG, 'mcp.json'), 'w', encoding='utf-8') as f:
        json.dump(MCP, f, ensure_ascii=False, indent=2)
        f.write('\n')
    # ZIP 的根目錄就是套件內容（plugin.json 在最上層）
    with zipfile.ZipFile(ZIP, 'w', zipfile.ZIP_DEFLATED) as z:
        for name in ('plugin.json', 'mcp.json', 'assets/logo.png', 'assets/icon.png'):
            z.write(os.path.join(PKG, name), name)
    print('countries', len(COUNTRIES), '| demo', demo or '(none)', '|', ZIP)


if __name__ == '__main__':
    main()
