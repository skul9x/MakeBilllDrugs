# Phase 04: Regression Test Suite Alignment & Verification

**Status:** Completed  
**Dependencies:** Phases 01, 02, and 03

---

## Objective

Align all pre-existing unit and integration tests with the new 4-column exported Excel format, add a full end-to-end cross-platform export/import regression test, and verify the entire test suite and static analyzer pass cleanly.

---

## Scope

- **In Scope:**
  - Updating 4-column export/round-trip assertions in:
    - `test/excel_formatting_test.dart`
    - `test/core_logic_test.dart`
    - `test/manual_input_excel_test.dart`
    - `test/long_chau_integration_test.dart`
    - `test/e2e_excel_generation_test.dart`
  - Creating `test/android_excel_export_e2e_test.dart` for full cross-platform E2E verification.
  - Running `flutter analyze` and `flutter test` across the entire repository, plus documenting manual Android device/emulator verification steps.
- **Out of Scope:**
  - Modifying `DrugParser` brand extraction or `DrugItem.compareByName` sorting logic.
  - Modifying `.github/workflows/release.yml`.
  - Modifying production source files unless an unexpected defect is uncovered during regression testing.

---

## Requirements

### Functional
1. **`test/excel_formatting_test.dart`:**
   - Assert `sheet.maxColumns == 4`.
   - Assert headers equal `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`.
   - Verify column indices (`0: STT`, `1: Tên thuốc`, `2: Quy cách`, `3: Số lượng`).
   - Verify imported items have `brand == ''` alongside exact `name`, `quyCach`, and `quantity`.
2. **`test/core_logic_test.dart`:**
   - Keep all `DrugParser` brand extraction assertions completely untouched.
   - Update `Excel roundtrip generation and import works` to expect `importedItems[i].brand == ''` while asserting `stt`, `name`, `quyCach`, and `quantity` match.
   - Clean up `test/test_out.xlsx` using `addTearDown`.
3. **`test/manual_input_excel_test.dart`:**
   - Update lossless cycle assertion so `importedItems[i].brand == ''` while `stt`, `name`, `quyCach`, and `quantity` match `manualItems[i]`.
   - Clean up `manual_test_output.xlsx` using `addTearDown`.
4. **`test/long_chau_integration_test.dart`:**
   - Keep all pre-export `DrugParser` and deduplication assertions (including `brand`) untouched.
   - Update post-import assertions to expect `imported[i].brand == ''` while preserving `stt`, `name`, `quyCach`, and `quantity` checks.
   - Clean up `test/long_chau_test_out.xlsx` using `addTearDown`.
5. **`test/e2e_excel_generation_test.dart`:**
   - Decode `test_output.xlsx` and assert `maxColumns == 4`, headers `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, and zero `'Thương hiệu'` cells.
   - Clean up `test_output.xlsx` using `addTearDown`.
6. **`test/android_excel_export_e2e_test.dart`:**
   - Verify full parse -> sort -> encode -> Android SAF save / Desktop write -> import cycle and legacy 5-column -> 4-column re-export migration.

### Non-Functional
- `flutter analyze` exits with zero issues.
- `flutter test` passes 100% of test cases across all test files.
- No leftover `.xlsx` test artifacts remain in the repository root or `test/` directory after test execution.

---

## How to Implement

1. Update each of the 5 existing test files listed in Scope with 4-column assertions and `addTearDown` cleanup.
2. Create `test/android_excel_export_e2e_test.dart` implementing the 3 end-to-end test cases described below.
3. Run static analysis and the full test suite:
   ```bash
   flutter analyze
   flutter test
   ```
4. Check `git status` to ensure no stray `.xlsx` output files remain in the workspace.
5. **Manual Android Smoke Verification (on physical Android device or emulator):**
   - Build debug APK: `flutter build apk --debug`
   - Install on Android device/emulator: `flutter install` (or `adb install build/app/outputs/flutter-apk/app-debug.apk`)
   - Add 2+ drugs (via URL/HTML or Manual Input), switch to `Bảng thuốc`, tap `Export Excel`.
   - Save `Danh_sach_thuoc.xlsx` via Android's native file picker into `Downloads`.
   - Verify success toast (`Exported to Excel successfully!`), confirm file size > 0 bytes in `Downloads`, and open in Excel / Google Sheets to verify 4 columns (`STT`, `Tên thuốc`, `Quy cách`, `Số lượng`) without `Thương hiệu`.

---

## Files to Create/Modify

- `[MODIFY]` `test/excel_formatting_test.dart` — Assert 4-column schema and empty `brand` on round-trip.
- `[MODIFY]` `test/core_logic_test.dart` — Update Excel round-trip `brand` assertion and add `addTearDown` cleanup.
- `[MODIFY]` `test/manual_input_excel_test.dart` — Update `brand == ''` assertion and add `addTearDown` cleanup.
- `[MODIFY]` `test/long_chau_integration_test.dart` — Update post-import `brand == ''` assertions and add `addTearDown` cleanup.
- `[MODIFY]` `test/e2e_excel_generation_test.dart` — Add 4-column schema verification and `addTearDown` cleanup.
- `[NEW]` `test/android_excel_export_e2e_test.dart` — Comprehensive E2E test for Android SAF + Desktop saving and 5-column-to-4-column migration.

---

## Dependencies

- **Phase Dependencies:** Phases 01, 02, and 03 completed.

---

## Constraints

- Do NOT weaken or remove `DrugParser` brand assertions in `test/core_logic_test.dart` or `test/long_chau_integration_test.dart`.
- Do NOT edit production code in `lib/` unless a verified bug surfaces during testing.
- Every test that writes a `.xlsx` file must clean it up in `tearDown` or `addTearDown`.

---

## Acceptance Criteria

- [ ] `flutter analyze` reports `No issues found!`.
- [ ] `flutter test` passes every test file in `test/` with 0 failures and 0 skipped tests.
- [ ] `flutter test test/android_excel_export_e2e_test.dart` passes 100%.
- [ ] `git status` shows zero leftover temporary `.xlsx` files.

---

## Comprehensive File-Based Test

- **Test File:** `test/android_excel_export_e2e_test.dart`
- **Run Command:** `flutter test test/android_excel_export_e2e_test.dart`
- **Test Cases:**
  1. **Full Pipeline — Android SAF Simulation:** Parse Long Chau HTML fixtures (`LongChau/123.html`, `LongChau/456-aug.html`) -> aggregate/deduplicate `DrugItem`s -> `ExcelService.encodeExcel` -> `DialogServiceImpl.saveExcelFile` (`isMobileOrWebCheck: () => true`) -> capture `bytes` passed into `saveFileHandler`, assert `writeBytesHandler` is NOT called -> decode captured `bytes` to verify 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`), zero `'Thương hiệu'`, Times New Roman 12pt -> `ExcelService.importExcelBytes` restores sorted items with `brand == ''`.
  2. **Full Pipeline — Desktop Write & Import:** Pass encoded bytes through `DialogServiceImpl.saveExcelFile` (`isMobileOrWebCheck: () => false`) to a temp path missing `.xlsx` -> verify `.xlsx` suffix auto-appended, file created on disk, and `ExcelService.importExcel(savedPath)` restores items losslessly (4 columns).
  3. **Legacy 5-Column Import to 4-Column Export Migration:** Construct a 5-column legacy `.xlsx` workbook (with `'Thương hiệu'` at col 2) -> import via `ExcelService.importExcelBytes` (verifying `brand` is preserved) -> re-export via `ExcelService.encodeExcel` -> decode and verify `'Thương hiệu'` is dropped and `maxColumns == 4`.
