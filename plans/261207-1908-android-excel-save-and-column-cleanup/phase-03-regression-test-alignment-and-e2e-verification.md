# Phase 03: Regression Test Alignment & End-to-End Verification

Status: Pending  
Dependencies: Phase 01, Phase 02

## Objective
Align all existing unit, widget, and integration tests in `test/` with the new 4-column Excel export format and `DialogService.saveExcelFile` API, then validate the complete end-to-end application workflow (HTML scraping + manual input + deduplication + Vietnamese A-Z sorting + 4-column export + byte-based Android/Desktop save + backward-compatible import + Android manifest compliance) through a single comprehensive regression test suite.

## Scope
- **In Scope:**
  - Updating existing tests in `test/` that explicitly assert 5 export columns (`maxColumns == 5`, `'Thương hiệu'` header, or `imported[i].brand` round-tripping from newly exported 4-column workbooks).
  - Updating `test/dialog_service_test.dart` to test `saveExcelFile` instead of the removed `selectSavePath`.
  - Creating one comprehensive end-to-end verification test `test/export_e2e_regression_test.dart`.
  - Ensuring `flutter analyze` and the full `flutter test` suite pass cleanly with zero warnings/errors.
- **Out of Scope:**
  - Implementing new application features outside the brief (no UI redesign, no `share_plus`, no `Import Excel` refactor).
  - Modifying production logic unless an edge case surfaced during regression testing requires a minor fix.

## Requirements
### Functional
- Update the following existing test files to match the 4-column export contract and updated `DialogService` API:
  - `test/excel_formatting_test.dart`: Assert `maxColumns == 4`, headers `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, and verify imported items preserve `stt`, `name`, `quyCach`, `quantity` (with `brand == ''` after 4-column round-trip).
  - `test/core_logic_test.dart`: Remove assertions expecting `brand` to survive a 4-column export→import round-trip (verify `stt`, `name`, `quyCach`, `quantity` and `brand == ''`).
  - `test/manual_input_excel_test.dart`: Assert `stt`, `name`, `quyCach`, `quantity` round-trip cleanly and `brand == ''` after export→import.
  - `test/long_chau_integration_test.dart`: Update the post-export import assertions (`imported[i].brand`) to reflect the 4-column export (`''`), while continuing to verify parsing, deduplication, A-Z sorting, `name`, `quyCach`, and `quantity`.
  - `test/dialog_service_test.dart`: Replace `selectSavePath()` tests on `MockDialogService` with `saveExcelFile(bytes: ..., fileName: ...)` tests verifying return path, cancellation (`null`), and captured bytes.
- Create `test/export_e2e_regression_test.dart` covering the complete workflow end-to-end.
- Clean up any temporary `.xlsx` files created during tests in `tearDown` so the repository working tree stays clean.

### Non-Functional
- Zero analyzer errors or lint warnings (`flutter analyze`).
- 100% pass rate across all tests in `test/` (`flutter test`).
- Verify `android/app/src/main/AndroidManifest.xml` contains no legacy `WRITE_EXTERNAL_STORAGE` or `READ_EXTERNAL_STORAGE` permissions and `lib/services/dialog_service_impl.dart` passes `bytes` to `FilePicker.platform.saveFile`.

## How to Implement
1. Audit and update `test/dialog_service_test.dart` to call `mockService.saveExcelFile(bytes: Uint8List.fromList([1, 2, 3]), fileName: 'Danh_sach_thuoc.xlsx')` and assert both the returned path (or `null`) and `mockService.lastSavedBytes`.
2. Update `test/excel_formatting_test.dart` to assert `sheet.maxColumns == 4`, `headers = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, and `importedItems[i].brand == ''`.
3. Update `test/core_logic_test.dart`, `test/manual_input_excel_test.dart`, and `test/long_chau_integration_test.dart` to assert `brand == ''` after 4-column export→import round-trips (while verifying `DrugParser` unit tests continue to extract `brand` accurately for UI display).
4. Create `test/export_e2e_regression_test.dart` combining:
   - Parsing real local HTML fixture (`LongChau/123.html`) + adding manual entries in `DashboardPage`.
   - Triggering UI **Export Excel** via `MockDialogService` and validating the captured `Danh_sach_thuoc.xlsx` bytes (4 columns, no `"Thương hiệu"`, A-Z Vietnamese sorting, Times New Roman 12pt).
   - Importing both the newly exported 4-column bytes and a legacy 5-column fixture into `ExcelService.importExcelFromBytes`.
   - Verifying `android/app/src/main/AndroidManifest.xml` does not request legacy external storage permissions and `android/app/build.gradle.kts` targets SDK 36 cleanly with SAF.
5. During execution of this phase, run `flutter analyze` and `flutter test` to confirm all tests across the entire project pass.

## Files to Create/Modify
- `[MODIFY]` `test/dialog_service_test.dart` — Align tests with `saveExcelFile` API.
- `[MODIFY]` `test/excel_formatting_test.dart` — Align column count (`4`) and header assertions.
- `[MODIFY]` `test/core_logic_test.dart` — Align Excel round-trip `brand` expectation (`''`).
- `[MODIFY]` `test/manual_input_excel_test.dart` — Align manual export/import cycle `brand` expectation (`''`).
- `[MODIFY]` `test/long_chau_integration_test.dart` — Align E2E export/import `brand` expectation (`''`).
- `[NEW]` `test/export_e2e_regression_test.dart` — Comprehensive end-to-end verification test for Phase 03.

## Dependencies
- Phase 01 (`lib/services/excel_service.dart`)
- Phase 02 (`lib/services/dialog_service.dart`, `lib/services/dialog_service_impl.dart`, `lib/services/mock_dialog_service.dart`, `lib/views/dashboard_page.dart`)

## Constraints
- Do not weaken or skip assertions in existing UI, parser, sorting, or quantity tests.
- Ensure no leftover `.xlsx` artifacts remain in the repo root or `test/` after running tests.

## Acceptance Criteria
- All modified test files pass without skipped assertions.
- `test/export_e2e_regression_test.dart` passes end-to-end.
- `flutter analyze` exits with code 0 (no issues).
- `flutter test` passes 100% of test cases across the repository.

## Comprehensive File-Based Test
- **Test File:** `test/export_e2e_regression_test.dart`
- **What It Must Verify:**
  1. End-to-end UI flow in `DashboardPage`: Smart Import (`DrugParser` with `LongChau/123.html`) + Manual Input (with brand filled in UI) + deduplication + A-Z sorting.
  2. Tapping `'Export Excel'` invokes `MockDialogService.saveExcelFile` with `fileName: 'Danh_sach_thuoc.xlsx'` and non-empty `.xlsx` `bytes`.
  3. Decoding exported `bytes` confirms strictly 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`), zero `"Thương hiệu"` header/data, Times New Roman `12pt`, and correct A-Z sorted rows.
  4. Round-trip import of the 4-column exported bytes and backward-compatible import of a 5-column workbook both succeed in `ExcelService.importExcelFromBytes`.
  5. Static compliance assertion verifying `android/app/src/main/AndroidManifest.xml` omits `WRITE_EXTERNAL_STORAGE` / `READ_EXTERNAL_STORAGE` (relying strictly on Android SAF via `file_picker` `bytes`).
