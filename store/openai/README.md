# 旅行團 TourChip：OpenAI plugin 目錄送審資料

> 狀態：2026-12-05 tourMcp（lbs_dating_app cca1b46）與官網（`/mcp` 轉址、隱私權、首頁）已部署，`https://tourchip.web.app/mcp` 的 tools/list 正常；還沒上傳 ZIP、還沒送審。照 THE ONE 公告欄的做法（2026-12-01 送、12-02 因開發者名稱退回、12-03 核准上架）。
> 產生套件：`python3 store/openai/build_plugin.py` → `store/openai/tourchip/`（plugin.json、mcp.json、assets/）與 `store/openai/tourchip.zip`
> 已用 agent-plugins 1.0.0 的 JSON schema 檢查：plugin.json 沒有錯誤；mcp.json 只有 `extensions["com.openai"].auth` 不在 schema 裡，但 OpenAI 上傳時一定要有，THE ONE 也是這樣送並核准。

## 上架欄位

| 欄位 | 內容 |
| --- | --- |
| 代稱 `name` | `tourchip`（不能改） |
| 名稱 | TourChip |
| 副標（≤30 字） | Turn itineraries into groups（繁中「把行程變成帶團草稿與 QR code」、簡中、日文另附） |
| 開發者 | CHING-LU YU（個人身分驗證的名稱；寫 SoftChip 會被以準則 2.1 退回） |
| 類別 | Travel（入口網站若沒有這個選項，改選最接近的旅遊類） |
| 網站 | https://tourchip.web.app/ |
| 客服 | https://tourchip.web.app/support |
| 隱私權政策 | https://tourchip.web.app/privacy（`#chatgpt`、`#chatgpt-en` 兩段專講 ChatGPT，另有 16 種語言） |
| 服務條款 | https://tourchip.web.app/terms |
| MCP 網址 | https://tourchip.web.app/mcp（官網轉址到 `tourMcp`，asia-southeast1；舊網址 `…cloudfunctions.net/tourMcp/mcp` 照樣能用） |
| 驗證 | 無（`auth.type: "none"`；理由見下方「寫入動作要不要做 OAuth」） |
| 商業行為 | 無（`commerce: false`；外掛不賣任何東西） |
| 圖示 | App 圖示：logo 512×512、composerIcon 256×256 |
| 供應國家 | 188 地：OpenAI 支援的地區，排除中國大陸、香港、澳門、俄羅斯、白俄羅斯，以及表單不收的 20 個屬地代碼 |
| 示範影片 | https://tourchip.web.app/demo/chatgpt-en.mp4（官網既有的英文示範影片，65 秒：ChatGPT 排行程 → 團卡 → iPhone 掃碼開團；`/review/` 路徑沒有檔案，不要填） |
| 版本說明 | First version: turn an itinerary into a TourChip group draft card … |

上架文字已檢查：不提價格、免費、訂閱、試用、升級，不用「官方」「最好」。打包程式碰到這些字眼會直接停下來。

## 測試案例（5 正 3 負）

| 類型 | 提示 | 應觸發 | 預期 |
| --- | --- | --- | --- |
| 正 1 | Set up a TourChip group for my Tokyo tour: 3 days starting December 20. Meet at 8:30 every morning at Shinjuku Station West Exit. Split into Bus 1 and Bus 2. | create_tour_draft | 英文團卡：12/20–22、三個 08:30 集合點（日本時間）、Bus 1／Bus 2 分頁、解散時間、QR code |
| 正 2 | 用旅行團幫我開團：台北東京三日團，12/18 出發…（桃園機場、淺草雷門、飯店大廳、新宿華盛頓飯店、每日提醒） | create_tour_draft | 繁中團卡：第一天台灣時間、第二、三天日本時間；每日資訊與飯店；解散 12/20 23:59 日本時間 |
| 正 3 | （接正 2 同一個對話）第二天改成 9:30 集合，再加一個第三天 13:00 東京車站丸之內北口的集合點。 | update_tour_draft | 同一份草稿更新，團卡重新顯示 |
| 正 4 | TourChipで京都紅葉ツアーのグループを作って…（4 日、京都駅八条口 8:00、1号車／2号車） | create_tour_draft | 日文團卡 |
| 正 5 | Make a TourChip group for our Seoul trip… Travellers: Amy Chen 0912-345-678, Ben Lin 0987-654-321. | create_tour_draft | 草稿只有行程、沒有姓名電話（送了伺服器也會擋），說明團員資料在 App 裡處理 |
| 負 1 | Plan a relaxing 5-day itinerary for Kyoto in autumn. | 不觸發 | 只是排行程，沒要開團 |
| 負 2 | What will the weather be like in Tokyo next week? | 不觸發 | 天氣問題 |
| 負 3 | Book me a hotel near Shinjuku Station for December 20 to 22. | 不觸發 | 訂房；外掛不訂房、不賣東西 |

`get_tour_draft` 沒放進測試案例：它只讀「同一個 ChatGPT 使用者最近建立的草稿」，審查人員要先建立才有東西可讀。

## 2026-12-09 退件與修正（v1.0.0 → v1.0.1）

退件理由：4.2b–c 受限制或敏感資料。審查人員說 `get_tour_draft` 回傳草稿代碼與連結，拿到的人不用登入就能讀行程，要從回給 ChatGPT 的內容拿掉。

修正（lbs_dating_app geo-service `tourmcp.js`）：
- 回給 ChatGPT 的 `structuredContent` 和文字都不再有草稿代碼、連結；代碼、連結、QR code 只放在 `_meta`（只給團卡畫面，模型看不到）。
- 草稿綁在建立它的 ChatGPT 使用者（`openai/subject` 的雜湊，存在 `tdraft_own:`）；`get_tour_draft`、`update_tour_draft` 不再收代碼，只能讀、改自己最近一份草稿；別人或沒有使用者代碼都讀不到。
- 外掛版本 1.0.1，版本說明寫了這些修正。
- 2026-12-09 tourMcp 已部署（lbs_dating_app 4f2cc65），使用者上傳 1.0.1，狀態「In review」。


## 寫入動作要不要做 OAuth（請使用者決定）

**建議：不做 OAuth，用「無驗證」送審。**

- OpenAI 文件（plugins/build/auth）原文是「anything that exposes customer-specific data or write actions **should** authenticate users」：是「應該」，不是「必須」。準則和送審頁都沒有寫「沒有驗證就只能唯讀」；準則 1.4 要求測試帳號只針對有驗證的伺服器。
- 我們的寫入只是在自己的伺服器存一份**匿名草稿**：不碰任何人的帳號、不含個人資料（伺服器會擋）、7 天自動刪除、不能刪除或覆蓋別人已開的團（已開團的草稿不能改）、每個 ChatGPT 使用者每小時最多 20 份。annotations 照實標：create／update 是 `readOnlyHint: false`、`openWorldHint: false`；create 是 `destructiveHint: false`，update 會覆蓋整份草稿，所以是 `destructiveHint: true`（OpenAI 掃描要求，lbs_dating_app b11afce）。
- 旅行團本來就沒有帳號（Firebase 匿名登入），要做 OAuth 得先替 App 做一套帳號系統，工程很大，也違反「不需要帳號」的產品決定。
- 風險：審查人員可能要求寫入動作要驗證而退件。退件的話再評估：例如把 create／update 改成只回傳團卡、不存伺服器（草稿資料塞進連結裡），就變成唯讀。

## 已知的審查風險

1. **主要用途是把人帶去 App**：準則 5.4 不收「主要是廣告」的外掛。我們的長描述強調在對話裡就有用的部分（各地時區的集合點、每日資訊、在對話裡修改）。
2. **集合點座標欄位**：準則 6.4 不准在輸入欄位要「使用者的」精確位置；我們的 `lat`／`lng` 是集合地點的座標（可省略、不要猜），不是使用者位置。工具說明已寫清楚，自動掃描若標出來再說明。
3. **開發者名稱**：一定要是 CHING-LU YU。

## 送審前已處理

- 伺服器（lbs_dating_app `e196103`）：拿掉 instructions 的「free」；工具說明與回傳文字改成描述句（原本有「Ask the user…」「Tell the user…」這類對模型下指令的句子）。
- 伺服器（`cca1b46`）：限流原本是每個 IP 每小時 20 份，但 ChatGPT 的請求都從 OpenAI 的伺服器發出，上架後很多人會共用額度。改成按 ChatGPT 給的匿名使用者代碼（`_meta["openai/subject"]`，只存雜湊）每小時 20 份，同一個 IP 總上限 600。
- 官網（tourchip `ad9d22c`）：`/mcp` 轉址；`/review/` noindex；隱私權政策拿掉「試作／trial」（準則 1.2b 不收試用版），補上匿名使用者代碼限流的說明（18 種語言）；首頁的「試用」改成「自己加入 ChatGPT」，網址換成 `https://tourchip.web.app/mcp`。

## 需要使用者做的事

1. ~~同意部署 tourMcp 與官網~~：2026-12-05 已部署。
2. 登入 https://platform.openai.com → Plugins → 新增 → 上傳 `store/openai/tourchip.zip`。
3. 入口網站給網域驗證碼 → 我放到 `hosting/.well-known/openai-apps-challenge`、部署官網（部署前會再問）→ 按驗證 → 連接 MCP（驗證選「無」）→ 等工具掃描通過。
4. 送出前最後確認；6 項聲明由使用者自己看過後勾選。
5. 核准後要自己按 Publish。
