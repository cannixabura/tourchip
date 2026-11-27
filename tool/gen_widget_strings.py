# 小工具、控制項在「新增小工具」「控制中心」畫面的名稱與說明（系統顯示，跟著手機語言）：
# 由 tool/i18n/widget_strings.json 產生 iOS ios/TourLive/Localizable.xcstrings（鍵 widget.<名稱>）
# 與 Android res/values-*/widget_strings.xml（widget_<名稱>）。
# 小工具上的其他文字由 App 用 tx() 翻好寫進快照（lib/tour/tour_widget.dart），不在這裡。
# 執行：python3 tool/gen_widget_strings.py
import json
from xml.sax.saxutils import escape
src = json.load(open('tool/i18n/widget_strings.json', encoding='utf-8'))
keys = list(next(iter(src.values())).keys())
cat = {'sourceLanguage': 'en', 'version': '1.0', 'strings': {}}
for k in keys:
    cat['strings']['widget.' + k.replace('_', '.')] = {'extractionState': 'manual', 'localizations': {
        l: {'stringUnit': {'state': 'translated', 'value': v[k]}} for l, v in src.items()}}
open('ios/TourLive/Localizable.xcstrings', 'w', encoding='utf-8').write(json.dumps(cat, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
# Android 資料夾：values（英文預設）、values-zh（繁中）、values-zh-rCN（簡中）、values-in（印尼）
folder = {'en': 'values', 'zh-Hant': 'values-zh', 'zh-Hans': 'values-zh-rCN', 'id': 'values-in'}
def a(s): return escape(s).replace("'", "\\'")
for l, v in src.items():
    d = folder.get(l, 'values-' + l)
    rows = ''.join(f'    <string name="widget_{k}">{a(v[k])}</string>\n' for k in keys)
    open(f'android/app/src/main/res/{d}/widget_strings.xml', 'w', encoding='utf-8').write(
        '<?xml version="1.0" encoding="utf-8"?>\n<!-- 由 tool/gen_widget_strings.py 產生，請改 tool/i18n/widget_strings.json -->\n<resources>\n' + rows + '</resources>\n')
print('ok', len(src), keys)
