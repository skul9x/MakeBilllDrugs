# Plan: Android Excel Export Save Fix & 4-Column Excel Export

**Created:** 2026-12-07 19:08 ICT  
**Status:** Pending Review  
**Based On:** `docs/BRIEF.md`  
**Target Repository:** Drugs Maker (Flutter 3.x: Android / Windows / Linux · `file_picker: ^8.0.0` [resolved `8.3.7`] · `excel: ^4.0.6`)

---

## Overview

Fix the Android Excel export failure where `Danh_sach_thuoc.xlsx` cannot be saved, and remove the `"Thương hiệu"` column from exported Excel spreadsheets while preserving backward-compatible 4-column and legacy 5-column imports and keeping the UI `"Thương hiệu"` fields unchanged.

### Root Cause Summary
1. **Android SAF Save Failure:** `DialogServiceImpl.selectSavePath()` calls `FilePicker.platform.saveFile(...)` without passing `bytes`. In `file_picker` v8.x on Android (Scoped Storage / Storage Access Framework), `bytes` (`Uint8List`) is mandatory and omitting it throws an `ArgumentError`. Because `selectSavePath()` catches all exceptions and returns `null`, the UI misreports the failure as `"Export cancelled"`. Additionally, Android SAF URIs cannot be written directly via `dart:io` `File(path).writeAsBytes(...)`.
2. **Extra Column in Export:** `ExcelService.generateExcel()` currently outputs 5 columns (`['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng']`) instead of the requested 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`).

---

## Concrete Architecture Decisions

1. **Pure Bytes-First Excel Encoding (`ExcelService`):**
   - Introduce `Uint8List encodeExcel(List<DrugItem> items)` as a pure in-memory encoder with zero `dart:io` filesystem dependencies.
   - Keep `Future<void> generateExcel(List<DrugItem> items, String outputPath)` delegating to `encodeExcel(items)` for desktop/test callers.
2. **4-Column Export Schema & Hardened Backward-Compatible Import:**
   - Export headers strictly `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, preserving Times New Roman 12pt styling, borders, alignments, row heights, and UTF-8-aware column auto-fit.
   - Introduce `List<DrugItem> importExcelBytes(Uint8List bytes)` and delegate `importExcel(String filePath)` to it. Trim trailing empty cells from the header row before validation so both 4-column workbooks (with `brand: ''`) and legacy 5-column workbooks (preserving `brand` and An Thiên normalization) import cleanly.
3. **Cross-Platform `DialogService.saveExcelFile`:**
   - Replace `selectSavePath()` with `Future<String?> saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'});`.
   - Always pass `bytes`, normalized `.xlsx` `fileName`, `FileType.custom`, and `allowedExtensions: const ['xlsx']` to `FilePicker.platform.saveFile(...)`.
   - On Android / iOS / Web (`kIsWeb || Platform.isAndroid || Platform.isIOS`): rely on `file_picker` native SAF stream writing and return the result directly (**never** invoke `File(path).writeAsBytes` and **never** add legacy storage permissions to `AndroidManifest.xml`).
   - On Desktop (`!kIsWeb && !Platform.isAndroid && !Platform.isIOS`): normalize `.xlsx` extension on the returned path, create parent directories if needed, and write `bytes` with `flush: true`.
4. **Transparent Error Propagation:**
   - `DialogServiceImpl.saveExcelFile` returns `null` **only** on genuine user cancellation and rethrows platform/IO errors so `DashboardPage` shows accurate error toasts.
5. **Channel-Free Unit Testing via Constructor Injection:**
   - `DialogServiceImpl` accepts optional injectable callbacks (`saveFileHandler`, `writeBytesHandler`, `isMobileOrWebCheck`) with production defaults so unit and E2E tests deterministically exercise both Android SAF and Desktop branches without native platform channels.

---

## Phases

| Phase | Name | Scope Summary | File |
|-------|------|---------------|------|
| 01 | ExcelService 4-Column Schema & Pure Bytes Encoding/Import | Remove `'Thương hiệu'` from export; add `encodeExcel` & `importExcelBytes`; harden header trimming | [phase-01-excel-service-4col-and-bytes-encoding.md](./phase-01-excel-service-4col-and-bytes-encoding.md) |
| 02 | Cross-Platform DialogService & Android SAF File Saving | Replace `selectSavePath` with `saveExcelFile(bytes:)`; Android SAF vs Desktop disk write; transparent errors | [phase-02-cross-platform-dialog-service-and-android-saf.md](./phase-02-cross-platform-dialog-service-and-android-saf.md) |
| 03 | DashboardPage Bytes-First Export Integration | Update `_exportToExcel()` to encode bytes first and call `saveExcelFile` | [phase-03-dashboard-export-integration.md](./phase-03-dashboard-export-integration.md) |
| 04 | Regression Test Suite Alignment & Verification | Update 5 existing test files to 4-col schema + add full cross-platform E2E test & verification | [phase-04-regression-test-suite-alignment-and-verification.md](./phase-04-regression-test-suite-alignment-and-verification.md) |

---

## Quick Commands (After Plan Review)
- Start Phase 01: `/code phase-01`
- Run full analysis & tests after Phase 04: `flutter analyze && flutter test`
