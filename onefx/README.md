# 一匯五 OneFX

輸入一種貨幣，另外五種立即換算。SwiftUI 原生 App（iPhone／iPad，iOS 17 以上），另附功能相同的網頁版。

| 位置 | 內容 |
|---|---|
| `ios/OneFX.xcodeproj` | 完整 Xcode 專案（Xcode 16 以上） |
| `ios/OneFX/Core` | 純計算：`Decimal` 換算、計算機、格式 |
| `ios/OneFX/Services`、`ViewModels`、`Views` | API／儲存／通知、MVVM 狀態、畫面 |
| `web/OneFX.html` | 單一檔案網頁版，用瀏覽器直接開啟即可連線取得最新匯率 |
| `shared/` | 149 種貨幣資料、換算驗證向量 |
| `tools/` | 產生資料、驗證向量、網頁單檔的腳本 |

## 匯率 API（不需要金鑰、不需要付費）

| 用途 | 來源 | 說明 |
|---|---|---|
| 最新匯率 | `https://open.er-api.com/v6/latest/USD` | ExchangeRate-API 開放端點，每日更新，**須標示來源**（畫面已附連結） |
| 備援 | `https://latest.currency-api.pages.dev/…`、jsDelivr | 社群維護的 Currency-API，主來源失敗時使用 |
| 走勢與漲跌 | `https://api.frankfurter.dev/v2/rates` | Frankfurter，各國央行每日參考匯率 |

- 這些是**每日參考匯率，不是逐秒報價**。要分鐘級更新需付費方案；屆時在 `RateService.sources` 加入新來源。金鑰不可放進 App（可被取出），請放在自己的伺服器轉發。
- 連線失敗時沿用最後一次成功取得的匯率並標示「離線」；從未成功過則顯示「—」，不會用假數字。
- 正式商業上架前，請自行確認各來源的最新使用條款。
- **銀行買入／賣出**：臺灣銀行牌告網站會擋下程式自動讀取，因此沒有內建自動牌價。使用者可在設定填入往來銀行公布的牌價，填入後才會出現「市場／買入／賣出」切換。

## 計算規則

- 市場匯率 A→B：`金額 × rate(B) ÷ rate(A)`，只除一次，顯示時才四捨五入。
- 手續費：`(金額 − 金額×手續費% − 固定手續費) × 匯率 × (1 − 匯差%)`。
- 只是點選另一種貨幣不會改變金額來源，開始輸入才切換，避免來回捨入造成誤差。
- 漲跌顏色採台灣慣例：漲紅、跌綠。

## 測試

```bash
node --test onefx/web/verify.cjs          # 網頁版核心
python3 onefx/tools/make_vectors.py       # 重新產生驗證向量（Python decimal 獨立計算）
```

Xcode 按 `⌘U` 執行 iOS 測試。兩個平台都要與同一份 400 組獨立計算結果逐位相符。`testLiveRates` 需要網路。Pull request 會在 GitHub Actions 的 macOS 上自動編譯、測試並截圖。

修改 `web/` 或 `shared/currencies.tsv` 後執行 `python3 tools/build_data.py && python3 tools/build_web.py`。

## 安裝到 iPhone／iPad

需要一台 Mac 與 Xcode。

1. 開啟 `ios/OneFX.xcodeproj`。
2. 上方選 iPhone 或 iPad 模擬器，按 `⌘R`。
3. 裝到實機：點專案 → **OneFX** target → **Signing & Capabilities** → 選你的 Team，並把 Bundle Identifier `com.onefx.app` 改成自己的（例如 `com.你的名稱.onefx`）。
4. 接上裝置，在 **設定 → 隱私權與安全性 → 開發者模式** 開啟後按 `⌘R`；第一次需到 **設定 → 一般 → VPN 與裝置管理** 信任開發者。

免費 Apple ID 可以裝到自己的裝置，但 7 天後要重裝。

若更改背景工作識別碼，`Info.plist` 與 `AlertService.taskID` 必須一致。

### 手動檢查清單

- 六種貨幣各點一次並輸入，其餘五種同步變動。
- 長按卡片拖曳排序、更換貨幣後關閉 App 再開，設定仍在。
- 開飛航模式按重新整理，顯示「離線」且仍可換算。
- 轉為橫向；iPad 橫向右側有走勢圖與鍵盤。
- 設定一個已達到的目標匯率，收到通知。
- 點「LINE 分享」開啟 LINE；長按可用其他方式分享。

## App Store 上架

需要 **Apple Developer Program（每年美金 99 元）**，本專案尚未送審。

1. 在 [App Store Connect](https://appstoreconnect.apple.com) 建立 App，使用你的 Bundle Identifier。先確認「一匯五」「OneFX」沒有名稱或商標衝突。
2. 準備隱私權政策網址與支援網址。App 不蒐集資料，隱私權問卷選「未蒐集資料」。
3. 使用 Apple 當時要求的 Xcode 版本，選 **Any iOS Device** → **Product → Archive** → **Distribute App**。
4. 先用 TestFlight 在實機測試，尤其是背景通知。
5. 上傳 iPhone 與 iPad 截圖，類別選「財經」，說明中寫明匯率為每日參考值、不構成交易報價。
6. 送出審查。

## 已知限制

- 到價通知由裝置在背景自行檢查，時間由 iOS 決定，不保證即時。要準時推播需另建伺服器與 APNs。
- 網頁版只在頁面開啟時檢查到價。
- Windows 內建字型沒有國旗符號，網頁版在該系統會顯示國家字母。
