# 台中吃什麼 — 資料更新說明

台中火車站一帶 3km 內「有東西可吃」的店家地圖。本目錄只有兩個檔：`index.html`（純前端，Leaflet）與 `data.json`（由腳本產生，**不要手改**）。

## 範圍與定義

| 項目 | 值 |
|---|---|
| 中心點 | (24.1481, 120.6867)，台中火車站／一中街一帶 |
| 半徑 | 3,000m（直線距離，超出的卡片在爬蟲階段就丟掉） |
| 步行距離 | 直線距離 × 1.3（繞路係數）= `walk_m`；`walk_min = walk_m / 80` |
| 資料來源 | Google Maps 網頁版搜尋結果卡片 + 店家頁（Playwright 開本機 Chrome，不用 API） |
| 2026-12-13 狀態 | 原始 7,277 家 → 網頁 6,085 家（餐飲、未歇業）；6,515 家有營業時間 |

## 檔案與腳本（都在 `~/claude-assistant`）

所有腳本都吃環境變數 `FOOD_CITY`（預設 `taichung`，不帶就是台中）；`FOOD_CITY=taipei` 會改用台北中心點與 `data/taipei-food-spots.json`，見 `../taipei-food/README.md`。中心點表 `CENTERS` 在 `scrape.js` 檔頭，一個城市可以列多個中心（各畫 3km，`dist_m` 取離最近中心的距離）。

| 檔案 | 用途 |
|---|---|
| `data/taichung-food-spots.json` | **主資料庫**，dict，key = Google place id（`0x…:0x…`）。所有腳本都讀寫這一份 |
| `data/taichung-food-history.json` | 推薦歷史 `{place_id: 最後推薦日期}` |
| `script/taichung-food-scrape.js` | 爬搜尋結果卡片（店名、星數、評論數、類型、座標、href） |
| `script/taichung-food-enrich.js` | 開每家店頁補 7 天營業時間、歇業判斷、價位 |
| `script/taichung-food-classify.py` | 規則表：類型/店名 → 冷熱、飽足、青菜、湯、餐別、網美；`is_food()`、`group()` 也在這 |
| `script/taichung-food-export.py` | 產生本目錄的 `data.json` |
| `script/taichung-food-recommend.py` | 週五六日三餐 Slack 推薦（launchd `com.ben.taichung-food-recommend`） |
| `script/taichung-food-run.sh` | 一鍵：scrape → enrich → classify → export → git push → Slack 摘要 |
| `~/.claude/commands/auto-taichung-food.md` | `/auto-taichung-food [status|export|餐別]` |

## 排程

- `com.ben.taichung-food-refresh`：**每月 1 號 00:10** 先發 Slack 通知再跑 `run.sh 8 full`，跑完 run.sh 會發「跑完 + 前後差異」（wrapper 在 `script/launchd/[food][monthly 1st 00:10] 台中美食全區更新`，log `/tmp/taichung-food-run.log`）。
- `com.ben.taichung-food-recommend`：五六日三餐推薦。
- 網頁標題右邊的「更新 M/D HH:mm」取自 GitHub Pages 回的 `data.json` Last-Modified。

## 標準更新流程

```bash
cd ~/claude-assistant
# 全區重掃 + 補時間 + 分類 + 匯出 + push + Slack，上限 8 小時
nohup script/taichung-food-run.sh 8 full >> /tmp/taichung-food-run.log 2>&1 &
```

只想重新匯出網頁（例如改了分類規則）：

```bash
python3 script/taichung-food-export.py
cd yi-shan-food-map && git add taichung-food/data.json && git commit -m "taichung-food: 更新 data.json" && git push
```

### 1. 爬蟲 `scrape.js [--hours N] [--phase full|core1|core2|ring] [--resume]`

- `--resume`（`run.sh` 預設帶）：每搜完一次把 `phase|關鍵字|zoom|座標` 記到 `data/<city>-food-progress.json`，7 天內重跑會跳過已搜過的，拉長時數或被殺掉後重啟不用從頭；上次開始超過 7 天（例如每月排程）就自動從頭。要強制從頭就刪掉這個檔。

- 搜尋網址 `https://www.google.com/maps/search/<關鍵字>/@lat,lng,<zoom>z?hl=zh-TW`，捲動 `div[role="feed"]` 到底，每次最多約 120 張卡片。
- 三種 phase（可連跑：`run.sh 4 core1 core2`）：
  - `full`：中心 zoom 16 × 110 個關鍵字 → 3km 內每 300m 一格 zoom 20 × 餐廳/小吃/美食/吃的（由近到遠）→ ±1.5km 四個偏移點 zoom 17 × 全部關鍵字。約 1,780 次搜尋、7–8 小時。
  - `core1`：110 個關鍵字 × (中心 zoom 17 + 東西南北各 600m zoom 18)，560 次，只為了把 1km 內撈乾淨。
  - `core2`：1km 內每 200m 一格 zoom 20 × 餐廳/小吃/美食/吃的/早餐/宵夜，408 次、約 1.5 小時。
  - `ring`：1–3km 外圈同樣 200m 細格 × 6 個泛用詞，3,768 次、約 10 小時（由近到遠，時數到了就停）。
- 關鍵字清單在 `KEYWORDS`（餐廳、小吃、早餐、便當、麵、飯、火鍋、拉麵、壽司、咖哩、素食、甜點、咖啡廳、手搖飲、酒吧…）。要補新菜系就加這裡。
- 卡片層就丟掉的：`EXCLUDE` 店名/類型（超商、藥局、旅館、健身、寵物、市場、夜市…）、卡片寫 永久停業/永久歇業/暫時關閉/暫停營業、距中心 > 3km。
- 每次搜尋間隔 1–3 秒；連續 5 次抓不到 feed 視為被限速，睡 5 分鐘。每搜完一次就 merge 寫回主資料庫（tmp + rename），隨時可殺、可重跑，重跑會更新星數/評論數。
- 卡片的類型有時是港式用語（中菜館、扒房、烏冬、班戟、冬甩、沙律、三文治），分類規則已涵蓋。
- Google 台灣的卡片幾乎沒有價位（`price` 多為空），已放棄。

### 2. 補營業時間 `enrich.js [--limit N] [--force] [--redo] [--show]`

- 預設只處理沒有 `hours_checked` 的；`--redo` 連「查過但沒抓到時間」的一起重查；`--force` 全部重查。
- 預設 **headless**（2026-12-14 實測 12 家 11 家拿到 7 天表，沒拿到的是 Google 上本來就沒填），每家約 3 秒。關鍵是要帶一般桌面 UA：headless 預設 UA 含 `HeadlessChrome`，Google 會給只有今天時間的精簡版店頁，之前「一定要有視窗」的說法就是這個原因。`--show` 改開有視窗的 Chrome，驗證跳太頻繁時用。
- 店家當下**休息中**時，Google 把 7 天時間表收合，腳本會 JS click `[aria-label*="營業時間"]` 展開再讀 `table tr`（Playwright 座標點擊點不到，按鈕只有 24px）。
- 遇到 Google 人工驗證（網址含 `/sorry/` 或頁面有「非一般流量」）會印 `CAPTCHA`：headless 沒人能點，睡 5 分鐘再試；`--show` 模式每 15 秒重試，**要人在 Chrome 視窗點掉**。log 一直出現 CAPTCHA 就殺掉改 `--show` 跑。目前 `CONCURRENCY = 1`（2026-12-12 開 3 個驗證跳太頻繁）。
- 歇業判斷字樣：永久停業｜永久歇業｜暫時關閉｜暫停營業｜已歇業 → `permanently_closed: true`。
- 抓不到時間的多半是 Google 上本來就沒填的小店，約 10%。

### 3. 分類 `classify.py [--force] [--no-llm]`

- 規則表 `RULES`：**先比對 Google 類型、再比對店名**，由上而下第一個命中為準，所以具體的規則要排在泛用的前面（例如「涼麵|冷麵」要在「麵店」前面）。改完一定要跑 `python3 script/taichung-food-classify.py` 讓檔尾的 `assert` 自檢通過，否則 `run.sh` 的分類步驟會整個失敗。
- 規則判不出的會批次丟 `bridge-cli --model sonnet chat -p`（`source: llm`）。走 iKala Bridge 共用帳號，不吃本機 `claude` 的 OAuth 登入，所以不會再因登入過期整批拿到 0 筆。要跳過 LLM 用 `--no-llm`，退回 `GENERIC` 兜底（`source: generic/unknown`）。
- `is_food(v)`：是不是有東西可吃。類型有值 → 不在 `DENY_CAT`（茶葉店、食材行、供應商、加工廠、修眉吧…）且含食物字眼；類型空白 → 店名要有食物字眼。店名命中 `NAME_HARD_DENY`（檳榔、販賣機、美甲、攝影、營造、賓館…）一律排除。
  - 純喝的（手搖、果汁、酒吧）**要保留**，餐別歸點心/宵夜、飽足度留空（2026-12-12 Ben 指定）。
- `group(v)`：網頁 filter 與 Slack 推薦用的粗分類（27 組 + 其他）：拉麵、火鍋、牛排、海鮮、咖哩、日式、韓式、泰式、越南、東南亞、義式、美式、異國料理、港式、素食、沙拉輕食、早餐、便當自助餐、麵食、中式、小吃、飲料店、冰品、咖啡、甜點、酒吧、其他。Google 的「冰品飲料店」依店名分飲料店/冰品。
- 分類結果寫回主資料庫，但 `food` / `group` 在 export 與 recommend 時都是**動態重算**，所以改了 `is_food`/`group` 只要重跑 export 就生效，不必重跑 classify。

### 4. 匯出 `export.py` → `data.json`

- 只輸出 `is_food()` 為真且未歇業的，陣列、無縮排。每筆欄位：

| 欄位 | 說明 |
|---|---|
| `name`, `lat`, `lng` | 店名、座標 |
| `rating`, `reviews`, `price` | Google 星數、評論數、價位（多為空） |
| `category` | Google 原始類型（popup 與搜尋用） |
| `group` | 粗分類（filter 用） |
| `dist_m`, `walk_m`, `walk_min` | 距中心直線、步行距離、分鐘 |
| `temp` | hot / cold / both / unknown |
| `fullness` | full / medium / light，純飲料為空 |
| `veg` | yes / some / no |
| `soup` | yes / no（網頁已不用，推薦訊息仍顯示） |
| `meals` | breakfast / lunch / dinner / snack / late 的子集合 |
| `instagrammable` | bool |
| `hours` | `{mon:[["11:00","14:00"],["17:00","21:00"]], …}`，24 小時 = `["00:00","24:00"]`；沒抓到就沒有這個 key |
| `source` | rule / llm / generic / unknown |
| `gid` | `ChIJ…` place id，給 Google Maps 連結 `?api=1&query=<店名>&query_place_id=<gid>` |

### 5. 網頁 `index.html`

- 靜態讀 `data.json`（`cache: 'no-cache'`），Leaflet 1.9.4 + Esri 街道圖，點用 canvas circleMarker（紅=熱、藍=冷、紫=冷熱、灰=未知）。
- 篩選列是 `details/summary`（同 591 頁），summary 顯示「篩選 / N 家」。
- 定位鈕（右下角）定位後，距離篩選與列表距離改以使用者位置計算；「附近隨便」以**地圖中心** 500m 內隨機 3 家，拖動地圖會重挑。
- zoom ≥ 18 時畫面內的點顯示店名。

### 6. 推薦 `recommend.py --meal breakfast|lunch|dinner [--dry-run]`

- launchd 週五六日 08:00 / 11:30 / 16:30，用餐時間以 08:30 / 12:00 / 17:30 判斷營業中。
- 條件：未歇業、`is_food`、星數 ≥ 4.0、評論 ≥ 30、步行 ≤ 3km、餐別不只點心/宵夜、該時刻營業中（沒時間表的權重 ×0.5）。
- 權重 `rating³ × reviews^0.3 × walk_min^-0.5`，30 天內推過 ×0.2。主訊息 + thread，每家附 `[粗分類]店名`。

## 重跑前的注意事項

1. **不要同時跑兩個會寫主資料庫的程序**（scrape / enrich / classify 都是整檔寫回）。enrich 跑到一半要改旗標，先殺掉再改再重啟；export 只讀不寫，隨時可跑。
2. 用 `--show` 補時間時 Chrome 視窗**不要關**，看到驗證頁點掉即可；關掉會讓剩下的全部快速失敗（log 出現 `browser has been closed`）。預設 headless 沒有視窗，不用管。
3. `run.sh` 跑完會 `git push` data.json 並發 Slack；中途失敗會在 Slack 摘要看到 0 家，先看 `/tmp/taichung-food-run.log`。
4. 使用者回報「某店沒有」時先查主資料庫：`python3 -c "import json; d=json.load(open('data/taichung-food-spots.json')); print([v['name'] for v in d.values() if '關鍵字' in v['name']])"`，到目前為止回報的都是「在資料裡但地圖上難找」。
5. 使用者回報「某店已歇業」：開店頁確認字樣後，把該筆 `permanently_closed` 設 true 再 export（enrich 沒在跑時才能寫）。
6. 新增/修改分類規則後：跑 classify 的自檢 → `export.py` → 看 `group` 分佈有沒有異常（`其他` 以外小於 10 家的組通常是分錯）。

## 已知限制

- 沒有價位（Google 台灣不提供）。
- 一家店只抓到 Google 類型與店名，冷熱/青菜/湯是規則推估，`source: generic/unknown`（約 12%）準確度較低。
- Google 搜尋每次最多約 120 筆，評論很少的店可能永遠不出現在列表；1km 內用 200m 細格已逼近飽和，1–3km 外圈只掃過一次 full。
- 臨時公休、節日營業時間抓不到，以 Google 時間表為準。
