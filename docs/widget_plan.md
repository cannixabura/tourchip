# 旅行團 TourChip：主畫面／鎖定畫面 Widget 規劃

> 狀態：第一版、第二版、第三版都已實作（2026-11-27，未送審；後端 tourGroup 未部署）；決定照 §9 的建議。對應現況：iOS 1.0.9 (21) 已上架、下一個 build 22；iOS 部署目標 18.0；Android `compileSdk 37`、minSdk 24。

---

## 0. 一句話結論

- **第一版只做一個「下一個集合」Widget**（團員／領隊同一個，依身分換內容），iOS 主畫面小／中＋鎖定畫面三種、Android 2×2／4×2 可調大小；點了打開對應畫面，**不做互動按鈕**。
- iOS 直接加進現有的 **`ios/TourLive` 擴充**（同一個 `WidgetBundle`），不用新的 App ID；只要多開一個 **App Group**。
- Flutter 端用 **`home_widget`** 套件寫一份「已經翻譯好、已經排好版」的 JSON 快照；原生端只負責畫，**不連網、不登入、不翻譯**（和現在 Live Activity 的做法一樣：文字由 App 端 `tx()` 翻好再傳）。
- 倒數一律用系統自己跑的計時元件（iOS `Text(timerInterval:)`、Android `Chronometer`），不必每分鐘更新。
- 時間一律用**集合點當地時區**，由 App 端用 `hm(at, tz)` 算好字串寫進快照。

---

## 1. Widget 種類與內容

### 1.1 總覽

| Widget | 團員 | 領隊／共同團主 | 第幾版 |
|---|---|---|---|
| **下一個集合**（主力） | 下一個集合時間、地點、倒數、我的狀態（未收到／已收到／已到／會晚到） | 同左＋收到人數、已到人數、晚到人數；有人迷路／需要幫忙時整個變紅色警示 | 第一版 |
| **今天行程** | 今天的集合點清單（當地時間）＋今天天氣 | 同左 | 第二版 |
| **點名狀態**（只給領隊） | —（團員加了會顯示「這個小工具給領隊用」，點了打開 App） | 點名進度 15/22、晚到、需要幫忙、迷路、脫隊預警人數 | 第二版 |
| **我迷路了捷徑** | 一個按鈕：打開 App 的「我迷路了」確認畫面（**不會一按就送出**） | 不顯示（領隊用不到；可改成「發集合」捷徑） | 第三版（iOS 18 控制中心／鎖定畫面控制項） |
| 天氣 | 不單獨做，併入「今天行程」與「下一個集合」中尺寸 | 同左 | 第二版 |

> 為什麼「下一個集合」先做：它是 App 最核心的動作，而且現有 Live Activity 只在**集合發出後**才出現；Widget 可以補上「行程表裡的下一個集合點」（還沒發集合時也看得到），兩者不重複。

### 1.2 「下一個集合」要顯示哪一筆（優先順序）

1. **進行中的集合呼叫**（`TourGroup.call`，且我屬於那一組）：顯示它，倒數到 `call.at`。
2. 沒有呼叫時：**行程表下一個集合點**（`stops` 中 `at > now`、`sub` 是全團或我的組；領隊看全部）。
3. 都沒有：顯示「今天沒有集合」＋解散日期（`endDate`）。

快照裡會放「接下來 24 小時內最多 6 筆集合點」，讓 Widget 在 App 沒開的時候，**時間一到就自己換到下一筆**（iOS 用 timeline 的多個 entry；Android 用排程更新，見 §3.3）。

### 1.3 各種狀態

| 狀態 | 顯示 |
|---|---|
| 未入團（剛裝好／已退團） | 團員視角：「掃描領隊的 QR code 入團」＋掃描圖示，點了打開掃描畫面；領隊不分身分，所以同一畫面下方小字「或開一團」，點了打開開團畫面 |
| 讀取中（App 還沒寫過快照） | 用 placeholder（灰色骨架），不顯示假資料 |
| 團解散後 14 天內 | 「謝謝這幾天一起同行」＋「打開回憶卡」（點了打開回憶卡）；14 天後回到未入團 |
| 快照過期（超過解散時間 `endsAt` 仍沒更新） | Widget 自己判斷 → 當作未入團（避免 App 被刪資料殘留） |
| 第 21 人被擋、等待入團 | 「等待領隊升級後就能入團」 |

### 1.4 領隊／共同團主的警示優先順序

迷路（`lost`） > 需要幫忙（`help`） > 脫隊預警（`far`） > 一般集合進度。
有前三種時 Widget 底色換成警示紅、標題「有 1 人迷路」，點了直接打開地圖（迷路紅點）／點名畫面。**鎖定畫面只顯示人數，不顯示名字或團號**（見 §4）。

---

## 2. 尺寸與版面草圖

圖例：`[ ]` 一列、`▸` 圖示、`⏱` 系統倒數元件、`🔒` 鎖住時遮住（`privacySensitive`）。

### 2.1 iOS 主畫面

**small（2×2）— 下一個集合**
```
┌──────────────┐
│ ▸旗  團名(小) │   團色旗子＋團名（一行，截斷）
│ 14:30 集合   │   集合點當地時間（大字）
│ ⏱ 23:41      │   倒數（到點後顯示「現在集合」）
│ 淺草寺雷門 🔒 │   地點（一行）
│ ● 已收到     │   我的狀態（領隊：收到 18/22）
└──────────────┘
```
- 集合點時區和手機時區不同時，時間後面加小字「東京」（`zoneName(tz)`），避免誤會。

**medium（4×2）— 下一個集合＋接下來**
```
┌───────────────────────────────┐
│ ▸旗 團名              ☀ 18°/11° │  右上：下一個集合點的天氣（第二版起）
│ 14:30 集合  東京       ⏱ 23:41 │
│ 淺草寺雷門 🔒                    │
│ ─────────────────────────────  │
│ 16:00 晴空塔   ·  18:30 飯店大廳 │  接下來兩個集合點
│ ● 已收到   （領隊：收到 18/22 · 已到 12 · 晚到 2）│
└───────────────────────────────┘
```

**large（4×4）— 今天行程（第二版）**
```
┌───────────────────────────────┐
│ ▸旗 團名   11/28（五）  ☀ 18°/11° 降雨 10% │
│ ┌ 現在 ─────────────────────┐ │
│ │ 14:30 淺草寺雷門   ⏱ 23:41 │ │  下一個（醒目）
│ └───────────────────────────┘ │
│ 09:00 飯店大廳        ✓ 已過    │
│ 11:30 築地場外市場    ✓ 已過    │
│ 16:00 晴空塔                    │
│ 18:30 飯店大廳                  │
│ 2 號車 · ABC-1234 🔒            │  我的車（第二版，可選）
└───────────────────────────────┘
```

**領隊「點名狀態」small／medium（第二版）**
```
small                       medium
┌──────────────┐           ┌───────────────────────────────┐
│ 點名          │           │ 點名 · 2 號車           14:32 發出 │
│ 15/22 到了    │           │ ████████████░░░░  15/22       │
│ 晚到 2        │           │ 晚到 2 · 需要幫忙 1 · 迷路 0     │
│ ⚠ 需要幫忙 1  │           │ 未回答：3、7、12、19 號 🔒       │
└──────────────┘           └───────────────────────────────┘
```

### 2.2 iOS 鎖定畫面（accessory）

| 家族 | 版面 |
|---|---|
| `accessoryRectangular` | 第 1 行「▸旗 14:30 集合」、第 2 行 ⏱ 倒數、第 3 行地點 🔒（鎖住時變成「集合點」三個字）。領隊第 3 行改「收到 18/22」 |
| `accessoryCircular` | 圓形進度環（離集合時間還剩多少，以 60 分鐘為一圈）＋中間「14:30」；領隊改成收到比例 |
| `accessoryInline`（時間上方那一行） | 「▸ 14:30 集合 · 23 分」（inline 不能放計時器，用 timeline 每分鐘一個 entry，最多排 60 個） |

> StandBy（橫放充電）會自動使用 small 版面，不需額外做。
> Apple Watch 智慧疊放、iPad 不在範圍內。

### 2.3 Android 對應尺寸

| Android | 對應 iOS | 說明 |
|---|---|---|
| 2×2（`targetCellWidth=2, targetCellHeight=2`） | small | 同 small 版面 |
| 4×2 | medium | 同 medium 版面 |
| 4×4 | large | 第二版「今天行程」 |
| 2×1 / 4×1 | （近似 accessoryRectangular） | 一行「14:30 集合 · ⏱ 23:41」，給喜歡窄條的人 |

- 用 **一個 provider ＋ responsive layouts**（Android 12+ `RemoteViews(Map<SizeF, RemoteViews>)`；Android 11 以下用 `onAppWidgetOptionsChanged` 自己挑版面），`resizeMode="horizontal|vertical"`，使用者拉大拉小自動換版面。
- Android 手機沒有鎖定畫面 Widget（Android 16 的鎖屏 Widget 只在平板／Hub 模式），鎖屏仍靠現有的**常駐通知倒數**。

---

## 3. 技術方案

### 3.1 資料流

```
伺服器 status ──► TourService._apply(group)
                       │（已經有：LiveCountdown.sync、TourCast.sync）
                       ▼
                 TourWidget.sync(group)   ← 新增 lib/tour/tour_widget.dart
                       │ 1. 組出快照（翻譯好、排好版、時區算好）
                       │ 2. 和上次的雜湊比較，沒變就不寫
                       ▼
             HomeWidget.saveWidgetData('snap', json)
             HomeWidget.updateWidget(iOSName: 'NextGather', androidName: 'NextGatherWidget')
                       │
        ┌──────────────┴──────────────┐
        ▼                             ▼
 iOS：App Group UserDefaults      Android：SharedPreferences（HomeWidgetPreferences）
 group.com.softchip.tourchip       ↓
        ↓                        AppWidgetProvider 讀 JSON → RemoteViews
 TourLive 擴充 TimelineProvider
 讀 JSON → SwiftUI
```

### 3.2 快照格式（範例）

```json
{
  "v": 1,
  "state": "group",            // none | group | ended | waiting
  "role": "member",            // member | staff
  "writtenAt": 1764300000000,
  "endsAt": 1764518340000,     // 過了就當未入團
  "lang": "zh-Hant",
  "group": { "name": "東京五日", "color": 11816191 },
  "items": [                   // 接下來 24 小時、最多 6 筆，已排序
    { "kind": "call", "at": 1764311400000, "time": "14:30", "zone": "東京",
      "title": "14:30 集合", "place": "淺草寺雷門", "sub": "2 號車" },
    { "kind": "stop", "at": 1764316800000, "time": "16:00", "zone": "東京", "title": "16:00 集合", "place": "晴空塔" }
  ],
  "me": { "status": "ack", "label": "已收到" },          // 團員
  "staff": { "acked": 18, "total": 22, "arrived": 12, "late": 2,
             "alert": "lost", "alertText": "有 1 人迷路" },  // 領隊
  "weather": { "icon": "sun", "label": "晴", "hi": 18, "lo": 11, "rain": 10 },
  "t": { "now": "現在集合", "none": "今天沒有集合", "place": "集合點",
         "join": "掃描領隊的 QR code 入團", "staffOnly": "這個小工具給領隊用" },
  "links": { "tap": "tourchip://widget/gather" }
}
```

- 所有要顯示的字都在快照裡（含 `t` 表的固定字串），**原生端不需要翻譯**。
- `at` 是 epoch 毫秒（倒數用）；`time` 是集合點當地時間字串（顯示用）。原生端**不做任何時區換算**。
- 天氣：App 端已經有 `DayWeather`（Open-Meteo、3 小時快取），把結果放進快照；Widget 擴充**不自己連網**。`icon` 用抽象代號，iOS 對到 SF Symbol、Android 對到 drawable。
- 不放：uid、名字、團號清單（第二版領隊 medium 例外，見 §4）、房號、電話、邀請碼、QR、私訊、公告全文。

### 3.3 什麼時候更新

| 時機 | iOS | Android |
|---|---|---|
| App 在前景，`_apply` 有變化 | `reloadTimelines`（前景不算預算） | `updateAppWidget`（沒有預算限制） |
| 在團裡、背景位置持續中（現有 `_bgTick` 每 60 秒 `refresh()`） | 同上；只在雜湊改變時 reload（收到集合、點名、狀態改變），一天幾十次以內 | 同上（前景服務常駐，Dart 還活著） |
| 收到集合推播（App 在背景、沒在追蹤位置） | 現在的 `tgroup_call` 是一般提醒推播，iOS **不會**叫醒 Dart。第一版接受「打開 App 或下一次背景更新才更新」；第三版考慮伺服器加 `content-available`（或 iOS 26 的 Widget 推播更新，需確認） | FCM 背景 handler（`_onBackgroundMessage`）收到 `tgroup_*` → `TourService.call('status')` → 更新 Widget（需實測帶 notification 的訊息在背景是否觸發） |
| 時間到了換下一筆集合點 | timeline 一次排好多個 entry（每筆集合時間＋30 分鐘後換下一筆），`policy: .atEnd` | 寫快照時用 `AlarmManager.setWindow`（不需精確鬧鐘權限）排在下一個切換時間；再加 `updatePeriodMillis = 30 分鐘` 保底 |
| 改行程（領隊自己改） | 改完 `_apply` 自然觸發 | 同左 |
| 切換語言（`setLang`） | 重寫快照 | 同左 |
| 退團／被移出／解散（`current` 變 `null`） | **立刻寫 `state: none`（或 `ended`）並 reload** | 同左 |

### 3.4 iOS：WidgetKit

- **放在現有 `ios/TourLive` 擴充裡**：`TourLiveBundle` 的 `body` 加上 `NextGatherWidget()`（之後 `TodayWidget()`、`RollWidget()`）。好處：不用新的 bundle id／描述檔；Live Activity 的顏色、字型、`Countdown` 元件可直接共用。
- 新增檔案：`ios/TourLive/WidgetSnapshot.swift`（Codable 解析＋過期判斷）、`NextGatherWidget.swift`（`TimelineProvider` ＋ 各尺寸 View）。
- App Group：Runner 與 TourLive 都加 `com.apple.security.application-groups = group.com.softchip.tourchip`。TourLive 目前**沒有 entitlements 檔**，要新增 `ios/TourLive/TourLive.entitlements` 並在 build settings 設 `CODE_SIGN_ENTITLEMENTS`。
- Dart 端：`HomeWidget.setAppGroupId('group.com.softchip.tourchip')`。
- 背景：用 `containerBackground(for: .widget)`（iOS 17+ 必要），夜光底色；鎖定畫面版面用 `.widgetAccentable()`、遵守 vibrant 模式。
- `privacySensitive()`：標在地點、團號清單、車牌上，鎖住時系統自動遮住。

### 3.5 Android：App Widget

- **建議 RemoteViews（XML 版面）**，不用 Glance：
  - 倒數要用 `Chronometer`（`setChronometerCountDown`，API 24+，系統自己跑），Glance 沒有對應元件；
  - 專案目前沒用 Compose，加 Glance 會多拉 Compose 執行環境與編譯外掛；
  - `home_widget` 對 RemoteViews 支援最完整。
- 新增：`NextGatherWidget.kt`（繼承 `HomeWidgetProvider`）、`res/layout/widget_gather_small.xml`／`_medium.xml`／`_strip.xml`、`res/xml/widget_gather_info.xml`、預覽圖 `res/drawable/widget_gather_preview.png`（Android 12+ 可用 `previewLayout`）。
- 時間到切換：寫快照時算出下一個切換時間，用 `AlarmManager.setWindow(RTC, t, 60s, pendingIntent)` 發一個 `APPWIDGET_UPDATE` 給自己；provider 收到後從快照挑「現在該顯示哪一筆」重畫。

### 3.6 Flutter 端

- 套件：`home_widget`（照 pub 最新穩定版）。
- 新檔 `lib/tour/tour_widget.dart`：
  ```dart
  class TourWidget {
    static Future<void> sync(TourGroup? g, {EndedGroup? ended}) async { ... }  // 組快照、比雜湊、寫入、更新
    static Future<void> clear() async { ... }                                  // 退團、解散
  }
  ```
- 呼叫點：`TourService._apply()` 裡 `LiveCountdown.sync(after)` 旁邊加一行；`setLang()` 之後加一行；`_onBackgroundMessage`（Android）收到 `tgroup_*` 後 `call('status')` 會走 `_apply` 自動更新（背景 isolate 需先 `initLang()`、`initZones()`，翻譯與時區才正確）。
- 天氣：沿用 `weather.dart` 的快取；Widget 同步時若快取沒有，就先不放，等天氣查好後再寫一次。

### 3.7 點了打開哪裡（深層連結）

新增自訂 scheme `tourchip://`（iOS `CFBundleURLTypes`、Android `<intent-filter>` 的 `<data android:scheme="tourchip"/>`；現在兩邊都沒有）。用 `HomeWidget.widgetClicked`／`initiallyLaunchedFromHomeWidget()` 接收，交給 `lib/tour/nav.dart` 導頁。

| 點哪裡 | 連結 | 打開 |
|---|---|---|
| 下一個集合（有呼叫） | `tourchip://widget/gather` | 集合卡（距離、方向、收到按鈕） |
| 下一個集合（行程表的點） | `tourchip://widget/itinerary` | 行程表，捲到那一天 |
| 領隊：收到人數 | `tourchip://widget/gather-roster` | 集合名單 |
| 領隊：警示（迷路／需要幫忙） | `tourchip://widget/alert` | 地圖迷路紅點／點名畫面 |
| 點名狀態 Widget | `tourchip://widget/roll` | 點名畫面 |
| 未入團 | `tourchip://widget/scan` | 掃描 QR code |
| 解散後 | `tourchip://widget/memory` | 回憶卡 |
| 我迷路了捷徑 | `tourchip://widget/lost` | 「我迷路了」**確認**畫面 |

### 3.8 互動按鈕（iOS 17+ 「收到」「我到了」）

**可行，但不放第一版。** 原因與做法：

- iOS 17+ 互動 Widget 的 `Button(intent:)` 會在 **Widget 擴充的行程**裡執行 `AppIntent`，那裡沒有 Firebase 登入，拿不到 ID token。
- 建議做法（iOS、Android 共用）：伺服器在 `status` 回傳時，給團員一個**只對這次集合／點名有效的動作憑證**（例如 HMAC(uid, callId, "ack", 到期時間)），App 寫進快照；按鈕直接 POST 到 `tourGroup`，新的 action `widgetAck`／`widgetHere` 驗證憑證即可。憑證外洩最多只能幫那個人按「收到」，風險很低。
  - 需要改後端並部署 `tourGroup`（geo-service）。
- 按完 Widget 先樂觀顯示「已收到」，再 `reloadTimelines`；失敗就退回原狀並顯示「打開 App 再試」。
- 鎖定畫面上的 accessory Widget **不可互動**（點了只會打開 App，且要先解鎖），互動按鈕只放在主畫面 small／medium。
- Android：`home_widget` 的背景互動回呼（Dart 背景 isolate）或原生 `PendingIntent` → `BroadcastReceiver` 用同一個憑證打 API，二擇一；建議原生 Kotlin（少一個 isolate 啟動時間）。
- 「我迷路了」**不做一按就送出**：會在口袋裡誤觸並把位置傳給全團領隊，只做「打開確認畫面」的捷徑。

### 3.9 之後可擴充

- **iOS 18 控制項**（控制中心、鎖定畫面左右下角、動作按鈕）：「我迷路了」（打開確認畫面）、「打開集合卡」；領隊「發集合」。`ControlWidget` 同樣放在 TourLive 擴充。
- **集合推播即時更新 Widget**：伺服器對 iOS 的 `tgroup_call` 加 `content-available: 1`，或使用 iOS 26 的 Widget 推播更新（需確認 API 與審查要求）。

---

## 4. 隱私與限制

鎖定畫面、主畫面、StandBy 都可能被旁人看到；而且開放未成年團員（例如學校畢業旅行）。原則：**鎖屏只顯示「時間」與「人數」，不顯示「誰」與「在哪」**。

| 資訊 | 主畫面（解鎖後） | 鎖定畫面／鎖住時 | 說明 |
|---|---|---|---|
| 集合時間、倒數 | ✅ | ✅ | 核心資訊 |
| 團名 | ✅ | ✅（建議；可討論） | 團名通常是「東京五日」之類 |
| 集合地點名稱 | ✅ | 🔒 遮住，顯示「集合點」 | 一群人（可能是孩子）幾點會在哪裡，屬於敏感資訊 → **待決定** |
| 收到／已到／晚到人數（領隊） | ✅ | ✅ | 只有數字 |
| 未回答者團號（領隊 medium） | ✅（只有團號，不放名字） | 🔒 | 第二版 |
| 迷路／需要幫忙的**人是誰** | ❌ 只說「有 1 人迷路」 | ❌ | 點進 App 才看 |
| 團員名字、大頭貼、房號、飲食／健康資料、緊急聯絡、電話 | ❌ | ❌ | 永遠不放進快照 |
| 邀請碼、入團 QR、團購券 | ❌ | ❌ | 拿到就能入團 |
| 私訊、氣泡、揪伴、公告全文 | ❌ | ❌ | 公告第二版最多放「有 1 則新公告」 |
| 車牌 | ✅（可選） | 🔒 | 第二版 |
| 任何人的座標 | ❌ | ❌ | Widget 不需要 |

其他限制：
- **解散／退團／被移出**：`current` 變 `null` 的那一刻清掉快照並重畫；另外快照帶 `endsAt`，就算 App 沒機會執行（例如被強制關閉），過了解散時間 Widget 也自己顯示未入團。
- App 被刪除時 App Group 資料會一起刪；Android 解除安裝也會清掉 Widget。
- **iOS 更新預算**：背景 `reloadTimelines` 每天約 40–70 次。快照有雜湊比對、只有內容真的變了才 reload；時間到的切換靠預排的 timeline，不耗預算。需實測「背景位置進行中」時是否不受預算限制，不要假設。
- Widget 擴充記憶體約 30 MB 上限：不放圖片（大頭貼、地圖截圖）。
- 隱私權政策：資料只存在手機上、不新增收集項目，**App Store 隱私標籤與 Play 資料安全表單不用改**；建議在 `hosting/privacy` 補一句「主畫面小工具只在你的手機上顯示下一個集合時間，鎖住時會遮住集合地點」。

---

## 5. 18 種語言

**現況**：介面文字是 `tx('中文', 'English')`（`lib/l10n.dart`），簡中由 OpenCC 轉換，其他 15 種查 `lib/l10n_table.dart`（由 `tool/i18n/ui.tsv` 經 `tool/gen_l10n.py` 產生），找不到就用英文。使用者可以在 App 內選和手機不同的語言（`appLang`）。

**Widget 的做法分兩類**：

1. **動態內容（快照裡的所有字）**：App 端用 `tx()` 翻好再寫入，和 Live Activity 一樣。好處：跟著 App 內選的語言，不必在原生端維護翻譯。新字串照現在流程加進 `ui.tsv`（約 15–20 句：「今天沒有集合」「已收到」「未收到」「會晚到」「收到 {0}/{1}」「有 {0} 人迷路」「有 {0} 人需要幫忙」「掃描領隊的 QR code 入團」「這個小工具給領隊用」「打開回憶卡」等）。
2. **系統要顯示、App 來不及寫的字**：
   - 新增 Widget 時的名稱與說明（iOS `configurationDisplayName`／`description`、Android `android:description`／`label`）。
   - placeholder／快照還沒寫入時的字。
   - 這些用**原生本地化**：
     - iOS：TourLive target 加 `Localizable.xcstrings`（或 18 個 `.lproj/Localizable.strings`），沿用 Runner 現有的 18 個 lproj 對應（`zh-Hant`、`zh-Hans`…）。
     - Android：`res/values-xx/strings.xml`，沿用現有的 `values-zh`（繁中）、`values-zh-rCN`、`values-in`（印尼）等資料夾。
     - 產生方式：仿照 `tool/gen_infoplist.py`＋`tool/i18n/infoplist_extra.json`，新增 `tool/gen_widget_strings.py`，從 `ui.tsv` 抽出這幾句產生兩邊的檔案，維持「`ui.tsv` 是唯一來源」。
   - 這些字跟**手機系統語言**走（系統畫面的限制），和 App 內選的語言可能不同，可接受。
- 數字、星期：用現有 `weekdayShort()`、`md()` 在 App 端組好字串。
- 泰文、印地文等字形較高：small 版面要實測不截斷（`minimumScaleFactor(0.7)`／Android `autoSizeTextType`）。

---

## 6. 分階段實作計畫

### 第一版（建議跟 build 22 或 23）：「下一個集合」

範圍：
- iOS：small、medium、accessoryRectangular、accessoryCircular、accessoryInline。
- Android：2×2、4×2、4×1（responsive），一個 provider。
- 團員／領隊依身分換內容；領隊顯示收到／已到／晚到人數與警示（只有人數）。
- 未入團、解散後、過期、等待入團四種狀態。
- 點了打開對應畫面（`tourchip://` 深層連結）。
- 退團／解散即清除；語言切換重寫。
- 天氣：medium 右上角（若天氣已快取）。
- **不做**：互動按鈕、今天行程大尺寸、點名 Widget、控制項、推播即時更新。

工作量預估（含 18 語言與兩台手機實測）：

| 項目 | 天數 |
|---|---|
| Flutter：`tour_widget.dart`（快照、雜湊、清除）、深層連結導頁、新增字串進 `ui.tsv` | 1 |
| iOS：App Group／entitlements、TimelineProvider、5 種版面、本地化 | 1.5–2 |
| Android：provider、3 種版面、AlarmManager 切換、本地化、預覽圖 | 1.5–2 |
| 實測與修版面（18 語言抽查、深淺色、StandBy） | 1 |
| **合計** | **約 5–6 個工作天** |

### 第二版：「今天行程」＋「點名狀態」

- iOS large、Android 4×4「今天行程」（含天氣、我的車）。
- 領隊專用「點名狀態」small／medium（未回答團號 🔒）。
- 「有新公告」提示。
- 約 3–4 天。

### 第三版：互動與即時

- 互動「收到」「我到了」（後端動作憑證＋`widgetAck`／`widgetHere`，需部署 `tourGroup`）。
- iOS 18 控制項：「我迷路了（確認畫面）」「打開集合卡」、領隊「發集合」。
- 集合推播即時更新 iOS Widget（`content-available` 或 iOS 26 Widget 推播）。
- 約 4–5 天（含後端與測試）。

---

## 7. 需要的商店／平台設定

### iOS（Apple Developer／Xcode）
- [ ] Developer 網站建立 App Group `group.com.softchip.tourchip`。
- [ ] App ID `com.softchip.tourchip` 與 `com.softchip.tourchip.TourLive` 都勾 **App Groups** 並選這個 group，重新產生描述檔（自動簽署會處理；Xcode 帳號用 ccabura@icloud.com）。
- [ ] `ios/Runner/Runner.entitlements` 加 `com.apple.security.application-groups`。
- [ ] 新增 `ios/TourLive/TourLive.entitlements`（同上），在 TourLive target 設 `CODE_SIGN_ENTITLEMENTS`。
- [ ] `ios/Runner/Info.plist` 加 `CFBundleURLTypes`（scheme `tourchip`）。
- [ ] TourLive 部署目標維持 18.0（已支援互動 Widget 與控制項）。
- [ ] App Store Connect：不需要新的審查設定；新功能說明（18 種語言）、可選擇加一張 Widget 截圖。

### Android
- [ ] `AndroidManifest.xml`：
  ```xml
  <receiver android:name=".NextGatherWidget" android:exported="false">
      <intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE"/></intent-filter>
      <meta-data android:name="android.appwidget.provider" android:resource="@xml/widget_gather_info"/>
  </receiver>
  ```
  以及 MainActivity 加 `<data android:scheme="tourchip"/>` 的 intent-filter。
- [ ] 不需要新權限（`AlarmManager.setWindow` 不需要 `SCHEDULE_EXACT_ALARM`）。
- [ ] Play Console：不需要新的聲明；資料安全表單不用改；版本說明 18 種語言。

### 後端
- 第一版、第二版：**不用改後端、不用部署**。
- 第三版：`tourgroup_api.js` 新增動作憑證與 `widgetAck`／`widgetHere`；推播視需要加 `content-available`。

---

## 8. 測試清單（兩台手機）

**基本**
- [ ] 未入團：Widget 顯示「掃描領隊的 QR code 入團」，點了打開掃描畫面。
- [ ] B 入團後 10 秒內（App 在前景）Widget 換成團名與下一個集合點。
- [ ] 行程表有台北、東京的點：時間標籤都是集合點當地時間；集合點和手機時區不同時有「東京」小字。
- [ ] 時間過了（App 沒開）：Widget 自動換到下一個集合點（iOS timeline、Android AlarmManager）。
- [ ] A 發集合：B 的 Widget 顯示集合時間與倒數，倒數自己跑；到點顯示「現在集合」。
- [ ] B 按收到 → Widget 顯示「已收到」；B 到集合點自動點到 → 「已到」；B 說會晚到 → 「會晚 5 分鐘」。
- [ ] 只叫 2 號車：1 號車的 Widget 不顯示那次集合（仍顯示行程表的點）。

**領隊**
- [ ] A 的 Widget 顯示收到 x/y、已到、晚到；B 按收到後數字更新。
- [ ] B 按「我迷路了」：A 的 Widget 變紅「有 1 人迷路」，**不顯示名字／團號**；點了打開地圖紅點；「找到了」後恢復。
- [ ] 需要幫忙、脫隊預警同上。

**清除與狀態**
- [ ] B 退團／被移出：Widget 立刻回到未入團。
- [ ] A 解散：雙方 Widget 顯示「謝謝這幾天一起同行」＋回憶卡；14 天後回到未入團。
- [ ] 強制關閉 App 後超過解散時間：Widget 自己變成未入團。
- [ ] 換新 QR code、交棒（B 變團主 → B 的 Widget 換成領隊版）。

**隱私**
- [ ] iOS 鎖住時：鎖定畫面 Widget 的地點顯示「集合點」；Face ID 解鎖後顯示真的地點。
- [ ] StandBy 模式在鎖住狀態下同樣遮住。
- [ ] 快照 JSON 中確認沒有 uid、名字、房號、電話、邀請碼（用 Xcode 讀 App Group plist／`adb shell run-as` 讀 SharedPreferences）。

**語言與顯示**
- [ ] App 內切換語言 → Widget 文字立刻換。
- [ ] 抽查繁中、簡中、英、日、泰、印地、烏克蘭：small 不截斷。
- [ ] 新增 Widget 的畫面（名稱、說明）跟著手機系統語言。
- [ ] iOS 深色／淺色、鎖定畫面 tinted 模式；Android 深色模式、Material You 動態色（不強制套用，維持夜光風格）。

**更新與耗電**
- [ ] 在團裡、App 在背景 1 小時：Widget 有跟著集合／點名更新；記錄 iOS 實際 reload 次數。
- [ ] Android 收到集合推播（App 在背景、沒開分享）：Widget 是否更新（驗證 FCM 背景 handler）。
- [ ] 一天帶團下來電量和沒有 Widget 時相比沒有明顯差異。

---

## 9. 已決定（2026-11-27，照建議）

1. 鎖定畫面：鎖住時遮住集合地點（`privacySensitive`），解鎖後才顯示。
2. 領隊未回答團號：第二版只在主畫面中尺寸顯示團號（不顯示名字），鎖住時遮住；鎖定畫面只顯示人數。
3. 互動「收到」按鈕：放第三版；第一版點了打開集合卡。
4. 「我迷路了」：只做打開確認畫面的捷徑（第三版），不做一按就送出。
5. 跟哪個 build：還沒定（程式不改版本號）。

## 10. 第一版實作紀錄（2026-11-27）

| 檔案 | 內容 |
|---|---|
| `lib/tour/tour_widget.dart` | 組快照（翻譯、集合點當地時間、只有人數）、內容沒變不寫、Android 排程換下一筆、天氣自己快取（3 小時／失敗 10 分鐘） |
| `lib/tour/service.dart` | `_apply` 呼叫 `TourWidget.sync` |
| `lib/main.dart` | 點小工具 `tourchip://widget/<目標>?homeWidget` → 集合卡（團員）／集合名單（領隊）／行程表／點名／掃描／回憶卡；從小工具打開不先看導覽；不在團裡時讀完回憶卡更新一次 |
| `lib/screens/settings_screen.dart` | 換語言後重寫快照 |
| `tool/i18n/ui.tsv`、`lib/l10n_table.dart` | 新字串 9 句 × 15 種語言 |
| `tool/i18n/widget_strings.json`、`tool/gen_widget_strings.py` | 「新增小工具」畫面的名稱、說明 18 種語言 → `ios/TourLive/Localizable.xcstrings`、`res/values-*/widget_strings.xml` |
| `ios/TourLive/NextGatherWidget.swift`、`TourLiveBundle.swift` | small、medium、鎖定畫面長方形／圓形／一行；timeline 自己換下一筆 |
| `ios/TourLive/TourLive.entitlements`、`ios/Runner/Runner.entitlements` | App Group `group.com.softchip.tourchip` |
| `ios/Runner/Info.plist` | `CFBundleURLTypes` scheme `tourchip` |
| `android/.../NextGatherWidget.kt`、`res/layout/widget_gather_*.xml`、`res/xml/widget_gather_info.xml`、`AndroidManifest.xml` | 2×2、4×2、一列（Android 12+ 依大小自動換版面） |

和規劃不同的地方：
- 「等待入團（第 21 人）」狀態沒有做（App 端沒有這個狀態），顯示成未入團。
- 解散後的文字用「謝謝這幾天一起同行」（自己退團的人也適用），不寫「已經解散」。
- Android 收到推播在背景更新小工具（FCM 背景 handler）沒有做：背景 isolate 執行 `_apply` 會連帶啟動位置、Live Activity 等，風險較高；在團裡開著分享時已經有每分鐘的背景更新。

上架前要做：
- Apple Developer 網站建立 App Group `group.com.softchip.tourchip`，並在 `com.softchip.tourchip`、`com.softchip.tourchip.TourLive` 兩個 App ID 勾選（Xcode 自動簽署通常會自己處理，第一次在實機上 build 時確認）。

## 11. 第二版＋第三版實作紀錄（2026-11-27）

### 第二版
- **今天行程**（iOS 大尺寸 `TodayWidget`、Android 4×4 `TodayWidget.kt`）：今天的集合點（都過了就換明天）、已過打勾、下一個醒目＋倒數、天氣（含降雨）、我的車（iOS 鎖住時遮住）、新公告。
- **點名狀態**（領隊用；iOS 小／中／鎖定畫面長方形／圓形 `RollWidget`、Android 2×2／4×2 `RollWidget.kt`）：點名人數、進度條、晚到、需要幫忙；中尺寸多顯示還沒回答的團號（不放名字，iOS 鎖住時遮住）。沒有點名時顯示集合的收到人數。團員放了顯示「這個小工具給領隊用」。
- **新公告**：24 小時內有公告就顯示「新公告 · 13:05」（不放內容），在下一個集合（中）與今天行程。

### 第三版
- **互動按鈕「收到」「我到了」**：
  - 後端（`geo-service/tourgroup.js`、`tourgroup_api.js`）：`status` 回傳 `wtoken`（HMAC 簽章，綁定這個人在這一團，解散後一天失效；金鑰存在 Redis `tgroup_wsecret`）；新動作 `action: 'widget'`（不需要 Firebase 登入），只能做 `ack`、`here`，團主與共同團主不能用、退團後失效。測試 `tourgroup.widget.test.js`（geo-service 全部 240 個通過）。
  - iOS：`WidgetActionIntent`（iOS 17+ 互動小工具），按了直接呼叫伺服器，先顯示「已收到／已回覆」或「沒送出，打開 App 再試」。
  - Android：`WidgetActionReceiver`（廣播＋背景執行緒呼叫伺服器）。
  - 鎖定畫面上的小工具不能按（系統限制），按鈕只在主畫面。
- **控制中心（iOS 18）**：「我迷路了」（打開 App 的確認畫面，不會直接送出）、「集合」（領隊打開發集合，團員打開集合卡）。
- **背景更新小工具**：
  - App 每 10 分鐘問系統有沒有放小工具，有的話 `status` 帶 `w: 1`，伺服器記在 Redis `tgroup_wuser`。
  - 發集合、點名、結束集合、解散時，伺服器對有放小工具的人送無聲推播 `tgroup_wsync`；App 在背景只拿團的狀態、只寫小工具（`TourWidget.backgroundSync`），不啟動位置、即時動態。
  - 12 分鐘沒聯絡的無聲推播 `tgroup_ping` 也順便更新小工具（有放小工具才做）。

### 實測（iOS 模擬器）
- 下一個集合（小、中）：「收到」按鈕 → 送出內容正確（本機假伺服器收到 `{action:'widget', op:'ack', id, uid, code, exp, t}`）→ 兩個小工具都變「已收到」。
- 今天行程（大）：版面正確；「我到了」→ 送出 `op:'here'` → 變「已回覆」。
- 點名狀態：領隊版（警示、人數、進度條、未回答團號）、團員版（給領隊用）都正確。
- 沒有實測：控制中心兩個控制項、鎖定畫面、Android 桌面上的實際畫面、正式伺服器上的按鈕（要先部署）、背景無聲推播更新。

### 上線前要做
1. 部署後端（只部署這個 function）：
   ```
   cd ~/lbs_dating_app/geo-service && npm test
   cd ~/lbs_dating_app && firebase deploy --only functions:geo-service:tourGroup
   ```
   注意：`geo-service/index.js` 目前有別的工作階段未提交的改動（城市低語 widget），部署 `tourGroup` 會一起打包整個 geo-service 的程式碼，部署前先確認那些改動可以上線。
2. 沒部署前，新版 App 也能用：拿不到 `wtoken` 就不顯示按鈕，其他小工具照常。
3. Apple Developer 的 App Group（見 §10）。
