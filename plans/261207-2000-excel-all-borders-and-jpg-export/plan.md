# Plan: Excel All Borders Styling & Companion JPG Table Image Export

**Created:** 2026-12-07 20:00 ICT  
**Status:** Pending Review  
**Based On:** `docs/BRIEF.md`  
**Target Repository:** Drugs Maker (Flutter 3.x: Android API 24–36 / Windows / Linux · `excel: ^4.0.6` · `file_picker: ^8.0.0` · `image: ^4.3.0` [to be added in Phase 02])

---

## Overview

Implement two coordinated export enhancements finalized in `docs/BRIEF.md`:
1. **Uniform Thin Black All Borders in Excel:** Update `ExcelService.encodeExcel` to apply `BorderStyle.Thin` with `ExcelColor.black` (`#FF000000`) across all four edges (`leftBorder`, `rightBorder`, `topBorder`, `bottomBorder`) of every header and drug data cell (`row 0..N, col 0..3`), replacing the faint `#FFCBD5E1` / `#FFE2E8F0` borders that blend into default gridlines in LibreOffice Calc and Microsoft Excel.
2. **Automatic Companion JPG Table Image Export:** Render strictly the 4-column drug table (`STT | Tên thuốc | Quy cách | Số lượng` — no extra title, date, or summary row) offscreen into a crisp `.jpg` image and save it automatically alongside the exported `.xlsx` file using a single Save dialog on both Desktop (sibling `.jpg` file in the chosen folder) and Android (SAF `.xlsx` + native MediaStore `.jpg` into `Pictures/DrugsMaker`).

---

## Concrete Architecture Decisions

1. **Excel Uniform Thin Black All Borders (`ExcelService`):**
   - Instantiate a single shared `Border(borderStyle: BorderStyle.Thin, borderColorHex: ExcelColor.black)` outside row loops and assign it to `leftBorder`, `rightBorder`, `topBorder`, and `bottomBorder` on `headerStyle`, `dataLeftStyle`, and `dataCenterStyle`.
   - Reuse the `CellStyle` instances across all rows to keep `xl/styles.xml` compact while guaranteeing consistent black All Borders across Microsoft Excel, LibreOffice Calc, and Google Sheets.
2. **Pure Offscreen Table-to-JPG Renderer (`TableImageService`):**
   - Render directly from `List<DrugItem>` (sorted via `DrugItem.sortAndReindex`) using `dart:ui` (`PictureRecorder`, `Canvas`, `TextPainter`) — zero `BuildContext` or `ListView` virtualization dependency, ensuring every row exports cleanly even when the mobile UI is on the Input tab.
   - Paint an opaque `#FFFFFF` background, `#E2E8F0` header fill, crisp 1px `#000000` All Borders, and Vietnamese-safe multi-line word wrapping at `pixelRatio = 2.0` (clamped so dimensions never exceed `8192` px).
   - Extract `ui.ImageByteFormat.rawRgba`, dispose `ui.Image` and `ui.Picture` in `finally`, and offload JPEG encoding (`quality: 94`) to a background isolate via `compute()` using pure-Dart `image: ^4.3.0` (`img.Image.fromBytes(..., numChannels: 4, order: img.ChannelOrder.rgba)` + `img.encodeJpg`).
3. **Zero-Plugin-Risk Android MediaStore `MethodChannel` + Desktop Sibling Save:**
   - Because `.github/workflows/release.yml` builds Windows (`windows-latest`), Linux (`ubuntu-24.04`), and Android (`compileSdk = 36`, `targetSdk = 36`), avoid third-party gallery plugins (such as `gal`, which pulls unused Windows C++20 WinRT / community Linux layers).
   - Add a lightweight Kotlin `MethodChannel` (`com.skul9x.drugs_maker/media_store`) in `MainActivity.kt` using Android's official Scoped Storage `MediaStore.Images.Media` (`VOLUME_EXTERNAL_PRIMARY`, `RELATIVE_PATH = Pictures/DrugsMaker`, atomic `IS_PENDING = 1 -> 0`, orphan delete rollback on failure, background `ExecutorService` thread, and zero `AndroidManifest.xml` storage permissions).
   - On Desktop, automatically write the sibling `<base>.jpg` beside `<base>.xlsx` after a single `FilePicker.platform.saveFile` dialog.
4. **Backward-Compatible `DialogService` Contract & Constructor Injection:**
   - Add `ExportSaveResult` and `saveExcelAndImage(...)` to `DialogService` while preserving `saveExcelFile(...)` and `selectImportPath()`.
   - Inject `SaveAndroidImageHandler` in `DialogServiceImpl` for channel-free unit tests alongside `MethodChannel` binary messenger verification.

---

## Phases

| Phase | Name | Scope Summary | File |
|-------|------|---------------|------|
| 01 | ExcelService Uniform Black All Borders | Apply thin black All Borders (`#FF000000`) to all header and data cells | [phase-01-excel-all-borders-styling.md](./phase-01-excel-all-borders-styling.md) |
| 02 | Offscreen 4-Column Drug Table JPG Renderer | Add `image: ^4.3.0` and build pure `dart:ui` + isolate `TableImageService` | [phase-02-table-image-jpg-renderer.md](./phase-02-table-image-jpg-renderer.md) |
| 03 | Cross-Platform Dual-File Save & Android MediaStore | Add `saveExcelAndImage`, Desktop sibling `.jpg` write, and Kotlin MediaStore channel | [phase-03-cross-platform-dual-file-save-and-mediastore.md](./phase-03-cross-platform-dual-file-save-and-mediastore.md) |
| 04 | DashboardPage Dual Export Integration & E2E Verification | Wire `TableImageService` + `saveExcelAndImage` into `DashboardPage` and add full E2E tests | [phase-04-dashboard-integration-and-e2e-verification.md](./phase-04-dashboard-integration-and-e2e-verification.md) |

---

## Quick Commands (After Plan Review)
- Fetch new dependency after Phase 02 edits: `flutter pub get`
- Static analysis: `flutter analyze`
- Run full test suite: `flutter test`
