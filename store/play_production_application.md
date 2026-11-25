# Play 正式版權限申請：問卷草稿

用途：在 Play Console 按「申請發布正式版」後回答封閉測試問卷。
- 每題先列中文（給你確認），再列英文（建議貼英文，Google 審查人員比較好讀）。
- 【待確認】是我無法從紀錄得知、需要你補充或改正的地方。
- 數字來自 Play Console 與 git 紀錄（2026-11-25）：封閉測試從 2026-11-11 開始，Alpha 推出 build 8～21 共 13 版，裝置獲客數 25、每月活躍裝置 17。

---

## 第 1 部分：封閉測試

### 1. 你怎麼招募測試人員？

**中文**：【待確認】從認識的領隊、導遊、帶學校旅行的老師，以及親友中招募。我們用自己的 App 實際開團：一支手機當領隊，其他人用 QR code 入團，在真實的集合、點名情境下使用。

**English**: [To confirm] We recruited tour leaders, tour guides and teachers who run school trips from our own network, plus friends and family. Testers used the app in real group situations: one phone acted as the leader and the others joined by scanning the group QR code, then went through real meet-ups and roll calls.

### 2. 招募測試人員容不容易？

**中文**：【待確認】還算容易，因為一團本來就需要多人一起用，一次測試就能找到好幾位測試人員。

**English**: [To confirm] Fairly easy. The app is built for groups, so each test session naturally involved several testers at once.

### 3. 測試人員的參與度如何？

**中文**：測試期間共 25 台裝置安裝，每月活躍裝置 17 台。測試人員實際用過的功能包括：開團與 QR code 入團、發集合（集合點旗子、專屬提示音、倒數）、點名、我迷路了、3D 地圖上互相看到位置與私訊、投票、天氣、旅程回憶卡、講解廣播，以及 AI 助理艾婭（問行程、拍菜單翻譯、面對面口譯）。我們在兩支以上的實機（Pixel 9 Pro XL、iPhone）上反覆測試每一版。

**English**: During the test, the app was installed on 25 devices, with 17 monthly active devices. Testers used the core flows: creating a group and joining by QR code, sending meet-up calls (meeting-point flag, dedicated alert sound, countdown), roll call, "I'm lost", seeing each other on the 3D map and messaging, polls, weather, trip memory cards, the live audio guide broadcast, and the AI assistant AIYA (itinerary questions, menu translation from a photo, face-to-face interpreter). Every build was tested on at least two real devices (Pixel 9 Pro XL and iPhone).

### 4. 測試人員的意見摘要，以及你怎麼收集意見？

**中文**：【待確認收集方式】主要透過當面測試後的討論與訊息收集意見。重點意見：
- 開團後要再找一次 QR code 很麻煩 → 開團後直接顯示 QR code。
- 在團裡時 App 到背景就不更新位置，脫隊預警和到點自動點名沒用 → 在團裡時背景也繼續更新（Android 用前景服務常駐通知）。
- 地圖下方面板擋住地圖 → 面板變矮、可以收起來。
- 出國時跟當地人溝通困難 → 新增艾婭面對面口譯，後來擴充到約 60 種語言。
- 團員來自不同國家 → 介面語言從 9 種增加到 18 種。

**English**: [To confirm how feedback was collected] We collected feedback mainly through in-person discussions after each test session and through messages. Key feedback:
- Finding the QR code again after creating a group was inconvenient, so the QR code now appears right after the group is created.
- Location stopped updating when the app went to the background, so the drift-away alert and auto check-in did not work. Location now keeps updating in the background while you are in a group (Android uses a foreground service with a persistent notification).
- The bottom panel covered too much of the map, so it is now shorter and can be collapsed.
- Talking with locals abroad was hard, so we added AIYA's face-to-face interpreter, later expanded to about 60 languages.
- Group members come from different countries, so we expanded the interface from 9 to 18 languages.

---

## 第 2 部分：應用程式

### 5. 目標使用者是誰？

**中文**：帶團的人和他們的團員：旅行社領隊與導遊、帶校外教學與畢業旅行的老師、社團與公司旅遊的負責人。團員可以包含未成年人（學校旅行），分享位置與私訊前需要勾選「已滿 18 歲或已取得家長／監護人同意」。

**English**: People who lead groups and their members: tour leaders and guides at travel agencies, teachers running field trips and school trips, and organizers of club and company trips. Members can include minors (school trips); before sharing location or messaging, users must confirm they are 18+ or have a parent's or guardian's consent.

### 6. 你的 App 為使用者提供什麼價值？

**中文**：解決帶團最常見的問題：集合時找不到人、有人走散。領隊在地圖上放集合點，全團手機都響專屬提示音，並在 3D 地圖上看到集合點、倒數、距離和方向；點名一鍵完成，有人需要幫忙或迷路會立刻通知領隊。不需要帳號、電話或交換好友，掃 QR code 就能入團，解散後資料全部刪除。20 人以內免費，團員永遠免費。

**English**: It solves the most common problems of group travel: people missing at meet-up time and members getting separated. The leader drops a meeting point on the map, every phone in the group plays a dedicated alert, and members see the meeting point, countdown, distance and direction on a 3D map. Roll call takes one tap, and the leader is alerted immediately if someone needs help or is lost. No account, phone number or friend request is needed: members join by scanning a QR code, and all data is deleted when the group ends. Free for up to 20 people; always free for members.

### 7. 第一年預計安裝數？

**中文**：【待確認】建議選 10,000～50,000（或你預估的範圍）。

**English**: [To confirm] Suggested: 10,000–50,000 (or your own estimate).

---

## 第 3 部分：正式版準備

### 8. 根據封閉測試，你做了哪些修改？

**中文**：測試期間推出 13 個版本（1.0.0 到 1.0.9）：
- 開團後直接顯示 QR code；入團新增 8 位數邀請碼，沒裝 App 的人裝好打開就自動入團。
- 背景位置更新（前景服務）、到點自動點名、我會晚到、脫隊預警、鎖定畫面倒數。
- 投票與揪伴、每天天氣、旅程回憶卡、講解廣播。
- 艾婭：拍照問景點與菜單、靠近景點介紹、面對面口譯（約 60 種語言）。
- 省電與降溫（聊天時暫停地圖感測器、降低畫面更新頻率）。
- 介面語言從 9 種增加到 18 種。
- 修正入團畫面錯誤、背景定位與鎖定畫面倒數等問題。

**English**: We shipped 13 builds (1.0.0 to 1.0.9) during the test:
- The QR code now appears right after a group is created; members can also join with an 8-digit invite code, and people without the app join automatically after installing and opening it.
- Background location updates (foreground service), auto check-in at the meeting point, "I'll be late", drift-away alerts and a lock-screen countdown.
- Polls and meet-up invites, daily weather, trip memory cards, and a live audio guide broadcast.
- AIYA: ask about sights and menus from a photo, nearby sight introductions, and a face-to-face interpreter (about 60 languages).
- Battery and heat improvements (pausing map sensors during chat, lower frame rates).
- Interface languages expanded from 9 to 18.
- Fixed a join-screen error and issues with background location and the lock-screen countdown.

### 9. 你怎麼判斷 App 已經可以上正式版？

**中文**：核心流程（開團、入團、集合、點名、迷路、解散）都已在多支實機上完整測過，兩台手機實測清單全部通過；iOS 版已在 App Store 上架並通過 1.0.9 審查；最近幾版的測試沒有發現當機或阻礙使用的問題。

**English**: All core flows (create group, join, meet-up call, roll call, lost alert, end group) have been fully tested on multiple real devices, and our two-phone test checklist passes completely. The iOS version is live on the App Store and version 1.0.9 has passed App Review. Testing of the recent builds found no crashes or blocking issues.

---

## 實際填入 Play Console 的版本（每題上限 300 字，2026-11-25）

1. 招募方式：We invited tour leaders, tour guides and teachers who run school trips from our own network, plus friends and family. Testers used the app in real group situations: one phone acted as the leader and the others joined by scanning the group QR code.
2. 招募難易度：容易
3. 參與度：25 devices installed, 17 active monthly. Testers used the core flows: creating and joining groups, meet-up calls with alert sound and countdown, roll call, "I'm lost", the 3D map, messages, polls and the AI assistant (menu translation, interpreter). This matched how we expect real groups to use it.
4. 意見與收集方式：Collected in person after test sessions and by message. Main points: show the QR code right after creating a group; keep location updating in the background; make the map panel smaller; help talking with locals (we added an interpreter); support more languages (we went from 9 to 18).
5. 目標對象：People who lead groups and their members: tour leaders and guides, teachers on school trips, and organizers of club and company trips. Members can include minors; before sharing location or messaging, users confirm they are 18+ or have a parent's or guardian's consent.
6. 價值：It stops people going missing at meet-up time. The leader drops a meeting point; every phone plays an alert and shows countdown, distance and direction on a 3D map. One-tap roll call, instant alerts if someone is lost. No account needed, join by QR code, data deleted when the group ends.
7. 首年安裝數：1 萬到 10 萬
8. 調整：13 builds (1.0.0-1.0.9): QR code shown right after creating a group; 8-digit invite codes; background location (foreground service); auto check-in, "I'll be late", drift alerts, lock-screen countdown; polls, weather; interpreter (~60 languages); battery fixes; 9 to 18 languages; bug fixes.
9. 準備好的依據：All core flows (create, join, meet-up call, roll call, lost alert, end group) pass our two-phone checklist on real Android and iPhone devices. The iOS version is already live on the App Store, and version 1.0.9 has passed App Review.
