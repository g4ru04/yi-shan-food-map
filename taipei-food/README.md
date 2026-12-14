# 台北吃什麼 — 資料更新說明

松江南京、新莊體育園區兩個點各 3km 內「有東西可吃」的店家地圖（同一張圖、兩個圈）。本目錄只有兩個檔：`index.html`（純前端，Leaflet）與 `data.json`（由腳本產生，**不要手改**）。

**流程、腳本、欄位、注意事項全部與 [`../taichung-food/README.md`](../taichung-food/README.md) 相同**，差別只有：所有腳本前面加 `FOOD_CITY=taipei`。

## 範圍與定義

| 項目 | 值 |
|---|---|
| 中心點 | 兩個：(25.052480, 121.536267) 松江南京／南京東路二段、(25.0476, 121.4504) 新莊體育園區。表在 `scrape.js` 的 `CENTERS.taipei` |
| 半徑 | 每個中心各 3,000m；`dist_m` = 離**較近**中心的直線距離，超出所有圈的卡片在爬蟲階段就丟掉 |
| 步行距離 | 直線距離 × 1.3 = `walk_m`；`walk_min = walk_m / 80` |
| 資料來源 | Google Maps 網頁版搜尋結果卡片 + 店家頁（Playwright 開本機 Chrome，不用 API） |
| 2026-12-14 狀態 | 首次全區掃描中（`run.sh 36 full`，兩中心共 3,560 次搜尋、約 115 次/小時），結束會發 Slack |

## 檔案（都在 `~/claude-assistant`）

| 檔案 | 用途 |
|---|---|
| `data/taipei-food-spots.json` | **主資料庫**，dict，key = Google place id。所有腳本帶 `FOOD_CITY=taipei` 時讀寫這一份 |
| `script/taichung-food-scrape.js` | 爬搜尋結果卡片；中心點表 `CENTERS` 在檔頭，`FOOD_CITY` 選哪一組。`--resume` 接著 `data/taipei-food-progress.json` 的進度跑（run.sh 預設帶） |
| `script/taichung-food-enrich.js` | 開每家店頁補 7 天營業時間、歇業判斷 |
| `script/taichung-food-classify.py` | 分類規則（兩城共用同一份規則） |
| `script/taichung-food-export.py` | 產生本目錄 `data.json` |
| `script/taichung-food-run.sh` | 一鍵：scrape → enrich → classify → export → git push → Slack；log 在 `/tmp/taipei-food-run.log` |

沒有台北版的三餐推薦（`recommend.py`）與每月 launchd 排程；要更新就手動跑。

## 標準更新流程

```bash
cd ~/claude-assistant
# 全區重掃 + 補時間 + 分類 + 匯出 + push + Slack，掃描上限 36 小時（兩個中心約需 30 小時）
# 7 天內重跑會從上次進度接著搜；要整個從頭就先刪 data/taipei-food-progress.json
FOOD_CITY=taipei nohup script/taichung-food-run.sh 36 full >> /tmp/taipei-food-run.log 2>&1 &
```

只想重新匯出網頁：

```bash
FOOD_CITY=taipei python3 script/taichung-food-export.py
cd yi-shan-food-map && git add taipei-food/data.json && git commit -m "taipei-food: 更新 data.json" && git push
```

## 注意事項

- 台北市中心密度遠高於台中火車站一帶：每次搜尋上限約 120 筆，`full` 的 300m 格點在這裡較容易飽和，覆蓋不足時補跑 `core2`（1km 內 200m 細格）或 `ring`（1–3km）。
- 兩個中心的格點是依「離自己中心的距離」交錯排的，所以兩邊 1km 內都會先做完，再一起往外圈推。
- 店家數量多 → enrich（headless、每家約 3 秒、1 個 worker）1 萬家約 8–10 小時。跳人工驗證時 log 出現 `CAPTCHA` 並睡 5 分鐘再試，一直出現就殺掉改 `--show` 跑。
- 台中與台北的 pipeline 各寫各的資料檔，可以同時跑，但兩個都開 Chrome 打 Google，被限速／驗證的機率會變高。
