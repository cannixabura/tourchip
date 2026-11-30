# 旅行團 TourChip：ChatGPT App 試作計劃

> 狀態：2026-11-30 規劃完成，交給 Mac 上的 Claude Code 實作、build、部署。目的是**試作評估**：先用 ChatGPT「開發者模式」實測，不送 OpenAI 審核。
> 對應現況：App 版本 `1.1.1+23`；後端 `~/lbs_dating_app/geo-service`（Cloud Function `tourGroup`，asia-southeast1，尚有未部署的變更，部署前先確認）。

---

## 0. 一句話

領隊在 ChatGPT 裡排好行程 → 說「用旅行團開團」→ ChatGPT 呼叫我們的 MCP server，存一份**開團草稿**、在對話裡顯示團卡＋QR code → 領隊用手機打開連結 → 旅行團 App 帶入草稿開團。

ChatGPT 端**不能直接開團**：旅行團沒有帳號，團主一定要是手機上的 Firebase 匿名身分，所以只能「草稿 → App 認領」。

---

## 1. 不能動、不能破壞的東西

- 城市低語與低語團完全不受影響；Redis 新 key 一律 `tdraft` 開頭，不寫任何 `tgroup*`、`tvoucher*` 以外的既有資料（開團仍走現有 `create` 邏輯）。
- 只部署 `tourMcp`（新）與 `tourGroup`（有改），**不動其他 function**。
- ChatGPT 端不收、不存任何個人資料：不收團員姓名、電話、護照、分房表、任何人的位置。工具描述要寫明，伺服器也要擋（例如偵測到分房表／名單就回錯誤，請使用者改到 App 內用艾婭匯入）。
- ChatGPT 端不賣任何東西（ChatGPT app 只能賣實體商品）；`tour_pass_7d` 照舊只在 App 內購。
- 所有中文一律繁體中文。

---

## 2. 架構

```
ChatGPT ──MCP (Streamable HTTP)──▶ Cloud Function tourMcp  ──▶ Redis tdraft:*
                                        │ 回傳團卡 widget + 認領連結
領隊手機 ── https://tourchip.web.app/d/<代碼> ──▶ 旅行團 App ──▶ tourGroup action: draft_get / create(draft)
```

### 2.1 MCP server：`geo-service/tourmcp.js`，`exports.tourMcp`

- Node，官方 `@modelcontextprotocol/sdk`，Streamable HTTP、無狀態（stateless），路徑 `/mcp`；Firebase Functions v2 `onRequest`，region `asia-southeast1`。
- **動工前先讀最新文件**：https://developers.openai.com/apps-sdk （文件現在叫 plugins，也可用 llms-full.txt）。重點：
  - UI 資源用 `ui://` URI、MIME `text/html;profile=mcp-app`；顯示工具用 `_meta.ui.resourceUri`，同時加 `_meta["openai/outputTemplate"]` 相容別名。
  - URI 當快取鍵：`ui://widget/tour-draft-v1.html`，HTML 有破壞性修改就換 v2。
  - Widget 先用 MCP Apps bridge（`ui/initialize`、`ui/notifications/tool-result`、`tools/call`…），`window.openai` 只在標準沒有的功能才用，而且要 feature-detect，不要判斷主機名稱。
  - 工具加 annotations：`readOnlyHint`、`destructiveHint`、`openWorldHint`。
  - 呼叫中文字：`openai/toolInvocation/invoking`「正在整理行程…」、`invoked`「草稿好了」。
- 試作階段**匿名、不做 OAuth**（文件允許匿名 server；寫入動作「應該」驗證，正式送審前再評估）。
- 防濫用：每個 IP 每小時最多 20 份草稿（`tdraft_rl:<ip>`），單一請求大小上限 64 KB。

### 2.2 工具

| 工具 | 用途 | annotations | 有無 UI |
|---|---|---|---|
| `create_tour_draft` | 把行程轉成開團草稿，顯示團卡 | readOnly false、destructive false、openWorld false | 有（團卡） |
| `update_tour_draft` | 用代碼整份取代草稿內容（改日期、加集合點…），重新顯示團卡 | 同上 | 有 |
| `get_tour_draft` | 讀草稿內容 | readOnly true | 有 |

**輸入（create／update）**，欄位與上限沿用 `tourgroup.js` 的 `create`、`stop_add`、`day_set`、`ai_import` 驗證，能共用就直接共用：

```json
{
  "name": "東京賞楓五日團",          // 同 create 的團名規則
  "start": "2026-12-10",            // YYYY-MM-DD
  "days": 5,                         // 同 create 上限
  "subs": ["1 號車", "2 號車"],       // 同 create 上限
  "lang": "zh-Hant",                 // 團卡語言，App 支援的語言之一，預設依使用者語言
  "stops": [                         // 同 stop_add；伺服器把 date+time+tz 轉成 at（epoch 秒，跟 App 一樣）
    {"date": "2026-12-10", "time": "07:30", "tz": "Asia/Taipei", "place": "桃園機場第二航廈 3 號門", "lat": null, "lng": null, "sub": null}
  ],
  "day_cards": [                     // 同 day_set 的 note、hotel 欄位
    {"date": "2026-12-10", "note": "…", "hotel": {"name": "…", "address": "…", "wifi": "…", "breakfast": "…"}}
  ]
}
```

- `tz` 必須是有效的 IANA 時區；集合點日期要落在 start ~ start+days-1 之間；不合法就回清楚的錯誤訊息（給 ChatGPT 看，讓它自己修正重送）。
- 解散時間規則照舊（結束日 23:59，以最後一個集合點的時區為準），團卡上要顯示。

**工具描述（給模型看）重點**：給領隊、導遊、地陪把行程變成旅行團的團；行程中的每個集合點都要給當地時區；不要收集或傳送任何旅客個人資料；分房、名單請使用者開團後在 App 用艾婭匯入。

**輸出**：
- `structuredContent`：團名、日期、分組、集合點清單（含當地時間字串，用集合點時區）、每日資訊摘要、解散時間、認領連結、QR code（伺服器用 `qrcode` 套件產生 SVG 字串，widget 不連任何外部網址，CSP 不用開外部網域）、到期時間。
- `content`（給模型看的文字）：一兩句摘要＋「請使用者用手機打開連結在旅行團 App 開團」。

### 2.3 團卡 widget

設計已在 claude.ai 對話確認（夜光風格）：深色卡片 `#0d1230`、邊框 `rgba(196,170,255,.38)`、主文字 `#f3f0ff`、次要 `#b9b6d6`／`#8c89b0`、時間用 `#4fc3f7`、按鈕紫色。

- 標題：團名＋「草稿」標籤；副標：日期（含星期）· 分組
- 集合點清單：日期｜當地時間＋城市｜地點（只屬於某組的加「· 2 號車」）；超過 4 筆收合成「還有 N 個集合點、N 天飯店資訊」，點了展開
- 底部：QR code＋主按鈕「在旅行團 App 開團」（開認領連結）＋說明「用手機掃碼或點按鈕，確認後就會開團並產生入團 QR code。草稿 7 天後失效。」
- 介面文字依 `lang` 顯示；至少繁中、英、日、韓，其他語言沿用 `l10n_table.dart` 有的翻譯。
- 支援淺色主機背景（卡片本身固定深色即可）。

### 2.4 Redis

| Key | 內容 | 到期 |
|---|---|---|
| `tdraft:<代碼>` | 草稿 JSON（上面的輸入＋建立時間、lang、狀態 pending/claimed、claimed 的團 id） | 7 天 |
| `tdraft_rl:<ip>` | 建立次數 | 1 小時 |
| `tdraft_stats` | hash：created、updated、opened（App 呼叫 draft_get）、claimed | 不到期 |
| `tdraft_group:<團id>` | 從哪份草稿開的（評估用：之後看這團入團人數） | 跟團一起刪或 60 天 |

代碼：10 碼，用和團代碼相同、去掉易混字元的字母表。

### 2.5 `tourGroup` 新增／修改

- `draft_get {code}`：回傳草稿（給 App 預覽），`opened` +1；過期或不存在回 `draft_expired`。
- `create` 加選填 `draft`：開團成功後**在伺服器端**一次套用草稿的集合點與每日資訊（共用 `stop_add`、`day_set` 的內部函式），標記 claimed、`claimed` +1、寫 `tdraft_group`。同一份草稿只能認領一次（第二次回 `draft_claimed`）。
- 新錯誤碼加進 App 的 `tourError` 與翻譯表。
- 測試：`tourmcp.test.js`（驗證、時區轉換、上限、擋個資、到期）＋擴充 `tourgroup.flow.test.js`（create with draft）。整個 geo-service 現有測試必須全部通過。

### 2.6 官網（`hosting/`）

- 新增 `d.html`，`firebase.json` 加 rewrite `/d/** → /d.html`；樣式、行為比照 `g.html`：「在旅行團 App 開團」按鈕、商店下載、iPhone 先把連結複製到剪貼簿、Android Play referrer `td=<代碼>`。翻譯加進 `i18n.js`。
- AASA（`.well-known/apple-app-site-association`）與 `assetlinks.json`／Android intent-filter 加 `/d/*`。
- 隱私權政策加一段：ChatGPT 中的旅行團只儲存使用者提供的行程內容（不含個人資料），7 天後自動刪除。

### 2.7 App（Flutter）

- `main.dart` 連結處理加 `/d/<代碼>`；首次安裝的剪貼簿／Play referrer 也認 `td=`。
- 打開草稿 → `draft_get` → 開團畫面（`CreateScreen`）帶入團名、開始日、天數、分組，下方預覽集合點與每日資訊（可參考 `AiImportScreen` 的勾選清單樣式；試作版可以全部套用、不做逐項勾選）→ 按「開團，產生 QR code」時呼叫 `create` 帶 `draft` → 照原本流程打開 QR 畫面。
- 已在某團裡時打開草稿連結：提示「你已經在一個團裡」，比照現有入團連結的處理。
- 新字串用 `tx()` 並補 `l10n_table.dart` 全部語言。
- 版本：下一個 build（現在 `1.1.1+23`）。如果 build 23 已經送審或正在審，就放在之後的 build，先問我。

---

## 3. 實作順序（每步完成先 commit）

1. 讀最新 Apps SDK 文件，確認上面的 `_meta` 鍵與 bridge 寫法沒有變；有變就照新文件，並在本文件記下差異。
2. geo-service：`tourmcp.js`＋`draft_get`＋`create(draft)`＋測試，`npm test` 全過。
3. 本機測：`firebase emulators` 或直接本機跑 MCP server，用 MCP Inspector（`npx @modelcontextprotocol/inspector`）呼叫三個工具，確認團卡畫得出來。
4. 官網 `d.html`、AASA、assetlinks、隱私權。
5. App：連結處理、草稿開團；`flutter analyze` 乾淨，iPhone 實機跑。
6. **部署前停下來問我**：`firebase deploy --only functions:geo-service:tourMcp,functions:geo-service:tourGroup` 與 `firebase deploy --only hosting:tourchip`（注意 `tourGroup` 原本就有未部署的變更，部署會一起上線，先列出來給我確認）。
7. 教我在 ChatGPT 開「開發者模式」並加入連接器網址（`…/tourMcp/mcp`），一起跑下面的實測清單。
8. App 送審前先問我。

遇到需要我登入（Apple、Google、Firebase、OpenAI）或付款的地方就停下來告訴我要做什麼。

---

## 4. 實測清單

- [x] 在 ChatGPT 貼一份五日行程（台北出發、東京四天），說「用旅行團開團，分 1 號車、2 號車」→ 出現團卡，集合點時間標籤正確（台北、東京各自當地時間）
- [x] 說「第三天改成 9:30 集合」→ `update_tour_draft` → 團卡更新
- [x] 行程裡夾了旅客名單／電話 → ChatGPT 端被擋，提示改用 App 的艾婭匯入
- [x] 已裝 App 的手機掃團卡 QR → 開團畫面帶入草稿 → 開團 → 行程表、每日資訊都在 → QR 畫面
- [x]（iPhone）沒裝 App 的手機 → `/d/` 頁 → 下載 → 第一次打開自動帶入草稿（iPhone 剪貼簿、Android referrer）
- [ ] 同一份草稿第二次認領 → 顯示已使用；7 天後 → 顯示已失效
- [x] 英文、日文對話 → 團卡用對應語言
- [ ] 城市低語的低語團照常運作（開團、入團、集合）

2026-11-30 實測紀錄（tourMcp 已部署、iPhone 裝 1.1.1 (23) 開發版）：
- 第一次：「每天提醒大家帶護照」被誤擋，ChatGPT 也把工具說明標成「可疑指令」（命令句）→ 後端 b69e753 放寬關鍵字、說明改描述句，重新部署 tourMcp，連接器設定頁按「重新整理工具」後正常。
- 台北東京三日團：台灣／日本時間標籤、解散 12/22 23:59（日本時間）、QR 都對；iPhone 掃 QR → 帶入 → 開團成功，伺服器草稿變 claimed。
- 英文對話：團卡英文；夾 2 人姓名電話時 ChatGPT 自己沒送進草稿、提示用艾婭匯入（伺服器草稿確認沒有個資）；「Day 2 改 09:30」→ update_tour_draft → 團卡與伺服器都更新。
- 沒裝 App 的 iPhone：刪掉 App → Safari 開 /d/EJB2XBUNBQ（只顯示 App Store）→ 按 App Store（複製連結）→ 裝開發版代替下載 → 第一次打開允許貼上 → 自動帶出開團畫面（團名、日期、09:30 都對）。
- 日文對話（京都紅葉ツアー 4 日）：團卡全日文、每日資訊與飯店正確；時區標籤原本是「JST」（Intl shortGeneric 在日文給縮寫）→ 後端 83dcf96 改成縮寫時用完整名稱（日本標準時）。
- 還沒測：Android 的 Play referrer（要上架後）、第二次掃描的 App 提示、7 天失效、低語團回歸。

---

## 5. 評估（試作 2～4 週）

看 `tdraft_stats` 與 `tdraft_group`：建立草稿數 → App 打開數 → 認領開團數 → 這些團的平均入團人數、是否升級 7 天方案。再決定要不要做 OAuth、送 OpenAI 審核、上架 ChatGPT app 目錄。

---

## 附錄 A：2026-11-30 讀最新文件後的差異（第 1 步）

文件位置：`https://developers.openai.com/apps-sdk` 現在導向 **Plugins**（`/plugins/build/chatgpt-ui`、`/plugins/build/mcp-server`、`/plugins/deploy/connect-chatgpt`、`/plugins/reference`）。

沒變、照計劃做的：
- UI 資源：`ui://widget/tour-draft-v1.html`、MIME `text/html;profile=mcp-app`；資源 `_meta.ui.prefersBorder`、`_meta.ui.csp.{connectDomains,resourceDomains}`（我們不連外，留空）。
- 工具 `_meta.ui.resourceUri`＋相容別名 `_meta["openai/outputTemplate"]`；`openai/toolInvocation/invoking`／`invoked`（最多 64 字）。
- Bridge：MCP Apps JSON-RPC over `window.parent.postMessage`。`ui/initialize`（params：`appInfo`、`appCapabilities`、`protocolVersion: "2026-01-26"`）→ 送 `ui/notifications/initialized` → 收 `ui/notifications/tool-input`、`ui/notifications/tool-result`、`ui/notifications/host-context-changed`。開外部連結用 `ui/open-link {url}`（`hostCapabilities.openLinks` 有才用），否則 feature-detect `window.openai.openExternal({href})`，最後退回 `<a target=_blank>`。
- annotations：`readOnlyHint`、`destructiveHint`、`openWorldHint` 三個都寫。

新增／不同的地方：
1. 匿名 server 要在每個工具 `_meta.securitySchemes: [{type:"noauth"}]`（相容欄位，照寫）。
2. 回傳 `structuredContent` 時要宣告 `outputSchema`；`structuredContent` 模型會原文讀到，要精簡。**QR code SVG 等只給 widget 的資料放結果的 `_meta`**（模型看不到，widget 從 tool-result 的 `_meta` 或 `window.openai.toolResponseMetadata` 讀）。
3. 文件沒有再提「開發者模式」開關：在 ChatGPT 是 https://chatgpt.com/plugins →「＋」→「Add custom MCP server」→ 填名稱、說明、網址（含 `/mcp`）→ 驗證選無 → 勾風險確認 →「Create as a plugin」。之後新對話打 `@` 選它；改了工具或 UI 要按連線的 Refresh。（實際畫面第 7 步再確認。）
4. 官方 widget 套件 `@modelcontextprotocol/ext-apps` 已到 2.0.4，依賴新的 `@modelcontextprotocol/server` v2 系列；為了不增加打包工具與依賴，**widget 手寫最小 bridge（約 60 行 vanilla JS，鍵名與 ext-apps 2.0.4 原始碼核對過）**，server 端用 `@modelcontextprotocol/sdk` 1.32.x（CJS 可用）＋`zod`、stateless、`enableJsonResponse`。
5. `ui.visibility` 預設 `["model","app"]`，三個工具都維持預設。
