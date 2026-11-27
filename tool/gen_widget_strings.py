# 小工具在「新增小工具」畫面的名稱與說明（系統顯示，跟著手機語言）：
# 由 tool/i18n/widget_strings.json 產生 iOS ios/TourLive/Localizable.xcstrings 與 Android res/values-*/widget_strings.xml
# 小工具上的其他文字由 App 用 tx() 翻好寫進快照（lib/tour/tour_widget.dart），不在這裡。
# 執行：python3 tool/gen_widget_strings.py
import json
from xml.sax.saxutils import escape
src = json.load(open('tool/i18n/widget_strings.json', encoding='utf-8'))
keys = ['widget.name', 'widget.desc']
cat = {'sourceLanguage': 'en', 'version': '1.0', 'strings': {}}
for i, k in enumerate(keys):
    cat['strings'][k] = {'extractionState': 'manual', 'localizations': {
        l: {'stringUnit': {'state': 'translated', 'value': v[i]}} for l, v in src.items()}}
open('ios/TourLive/Localizable.xcstrings', 'w', encoding='utf-8').write(json.dumps(cat, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
# Android 資料夾：values（英文預設）、values-zh（繁中）、values-zh-rCN（簡中）、values-in（印尼）
folder = {'en': 'values', 'zh-Hant': 'values-zh', 'zh-Hans': 'values-zh-rCN', 'id': 'values-in'}
for l, (name, desc) in src.items():
    d = folder.get(l, 'values-' + l)
    def a(s): return escape(s).replace("'", "\\'")
    open(f'android/app/src/main/res/{d}/widget_strings.xml', 'w', encoding='utf-8').write(
        '<?xml version="1.0" encoding="utf-8"?>\n<!-- 由 tool/gen_widget_strings.py 產生，請改 tool/i18n/widget_strings.json -->\n<resources>\n'
        f'    <string name="widget_gather_name">{a(name)}</string>\n    <string name="widget_gather_desc">{a(desc)}</string>\n</resources>\n')
print('ok', len(src))
