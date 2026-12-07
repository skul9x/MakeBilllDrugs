# Plan: Android Excel Save Fix & 4-Column Export Cleanup

Created: 2026-12-07 19:08
Status: Pending Review

## Overview
This plan resolves two issues in **Drugs Maker** (`Tạo bill thuốc`) based on the current codebase and cross-platform Flutter best practices for `file_picker` v8.3.7 and Android Scoped Storage (SAF):
1. **Fix Android Excel Save Failure**: Eliminate the `ArgumentError` caused by calling `FilePicker.platform.saveFile()` without `bytes` on Android, stop silently swallowing exceptions into `"Export cancelled"`, and cleanly separate pure in-memory `.xlsx` byte encoding from platform-specific file saving (Android/iOS native SAF write vs. Desktop `dart:io` write).
2. **Remove "Thương hiệu" Column from Exported Excel**: Update `Danh_sach_thuoc.xlsx` export output from 5 columns to 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`), while preserving all Times New Roman 12pt styling, Vietnamese A-Z sorting, UI fields, and backward-compatible 4-column/5-column Excel import.

## Architecture Decisions
- **Pure Byte Encoding in `ExcelService`**: Extract `Uint8List encodeExcel(List<DrugItem> items)` (zero filesystem I/O) and `List<DrugItem> importExcelFromBytes(Uint8List bytes)`, keeping `generateExcel(items, outputPath)` and `importExcel(filePath)` as thin disk wrappers for backward compatibility.
- **Byte-First Save Flow in `DialogService`**: Replace `selectSavePath()` with `Future<String?> saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'})` so `bytes` are always supplied to `FilePicker.platform.saveFile()`. On Android/iOS (`Platform.isAndroid || Platform.isIOS`), rely solely on SAF's native write without calling `File(path).writeAsBytes()`. On Desktop (`!kIsWeb && !Platform.isAndroid && !Platform.isIOS`), write bytes explicitly with `flush: true` and normalize the `.xlsx` extension.
- **Testable Dependency Injection**: Inject optional delegates in `DialogServiceImpl` (matching the repo's lightweight DI style without adding `mockito`) and an optional `ExcelService` parameter on `DashboardPage` alongside `DialogService` and `DrugParser`.

## Tech Stack
- **Framework**: Flutter (Dart `^3.12.1`) — Android (compileSdk 36 / targetSdk 36), Windows (x64), Linux (amd64)
- **Key Packages**: `excel: ^4.0.6`, `file_picker: ^8.0.0` (locked `8.3.7`)
- **Testing**: `flutter_test`

## Phases

| Phase | Name | Status | Comprehensive File-Based Test |
|-------|------|--------|-------------------------------|
| 01 | [Phase 01: ExcelService 4-Column Export & Pure Bytes Encoding](./phase-01-excel-service-4col-and-bytes-encoding.md) | Pending | `test/excel_service_4col_bytes_test.dart` |
| 02 | [Phase 02: Cross-Platform Save Dialog & Android SAF Fix](./phase-02-cross-platform-save-dialog-and-android-fix.md) | Pending | `test/android_desktop_excel_save_test.dart` |
| 03 | [Phase 03: Regression Test Alignment & End-to-End Verification](./phase-03-regression-test-alignment-and-e2e-verification.md) | Pending | `test/export_e2e_regression_test.dart` |

## Quick Commands
- Start Phase 1: `/code phase-01`
- Start Phase 2: `/code phase-02`
- Start Phase 3: `/code phase-03`
