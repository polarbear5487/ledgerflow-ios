# LedgerFlow (Phase 1 - Native SwiftUI)

個人自用記帳與淨資產追蹤 App（iOS 18+ 原生 SwiftUI + SwiftData）。

## 快速編譯 .ipa（免 Mac）
1. 確保專案根目錄包含完整的 `project.yml`、`.github/workflows/build-ios-ipa.yml` 以及 `LedgerFlow/` 內的全部資料夾（`App/`、`Models/`、`Engine/`、`Views/`、`Assets.xcassets/`）。
2. 推送至 GitHub `main` 分支，進入 **Actions** 分頁等待 `Build Unsigned iOS IPA` 綠燈完成。
3. 下載 Artifacts 中的 `LedgerFlow-Phase1-IPA`，解壓取得 `LedgerFlow-Phase1.ipa`，透過 Sideloadly / SideStore 側載安裝至 iPhone。
