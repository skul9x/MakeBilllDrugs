# Phase 01: ExcelService 4-Column Schema & Pure Bytes Encoding/Import

**Status:** Completed  
**Dependencies:** None

---

## Objective

Refactor `ExcelService` to produce 4-column exported `.xlsx` bytes (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, removing `'Thương hiệu'`) via a pure in-memory `Uint8List encodeExcel(List<DrugItem> items)` method, while keeping `generateExcel` and hardening `importExcel` / `importExcelBytes` to support both 4-column and legacy 5-column workbooks.

---

## Scope

- **In Scope:**
  - `lib/services/excel_service.dart`:
    - Pure `Uint8List encodeExcel(List<DrugItem> items)` encoding 4 columns.
    - `Future<void> generateExcel(List<DrugItem> items, String outputPath)` delegating to `encodeExcel`.
    - `List<DrugItem> importExcelBytes(Uint8List bytes)` with trailing empty header cell trimming and 4-column + legacy 5-column support.
    - `Future<List<DrugItem>> importExcel(String filePath)` delegating to `importExcelBytes`.
  - `test/excel_4col_bytes_test.dart`: comprehensive phase verification test.
- **Out of Scope:**
  - `DialogService` / `FilePicker` changes (Phase 02).
  - `DashboardPage` UI or `_exportToExcel` wiring (Phase 03).
  - Removing `DrugItem.brand` from models, parser, or UI.
  - Updating pre-existing 5-column test files (Phase 04).

---

## Requirements

### Functional
1. `Uint8List encodeExcel(List<DrugItem> items)`:
   - Sorts and reindexes items via `DrugItem.sortAndReindex(items)`.
   - Writes exactly 4 headers across column indices `0..3`: `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`.
   - `'Thương hiệu'` must not appear in any header or data column.
   - Maps each sorted `DrugItem` row to:
     - Col `0`: `IntCellValue(item.stt)` with `dataCenterStyle`
     - Col `1`: `TextCellValue(item.name)` with `dataLeftStyle`
     - Col `2`: `TextCellValue(item.quyCach)` with `dataLeftStyle`
     - Col `3`: `IntCellValue(item.quantity)` with `dataCenterStyle`
   - Preserves existing visual formatting:
     - Font `'Times New Roman'`, size `12` across header and data cells.
     - Header style: bold, `#FF1A202C` text, `#FFE2E8F0` background, `#FFCBD5E1` thin borders, center-aligned, row height `28.0`.
     - Data style: `#FFE2E8F0` thin borders, row height `24.0`.
     - UTF-8-aware column auto-fit (`* 1.25` multiplier when `valStr.length > valStr.runes.length || valStr.runes.any((r) => r > 127)`, `+ 5.0` padding, minimum `12.0`).
   - Encodes via `excel.save()` and returns `Uint8List.fromList(bytes)`, throwing `Exception('failed to encode excel file')` if `bytes == null`.
2. `Future<void> generateExcel(List<DrugItem> items, String outputPath)`:
   - Calls `encodeExcel(items)`, creates parent directories recursively (`await file.create(recursive: true)`), and writes bytes with `await file.writeAsBytes(bytes, flush: true)`.
3. `List<DrugItem> importExcelBytes(Uint8List bytes)`:
   - Decodes bytes via `Excel.decodeBytes(bytes)` and reads `Sheet1` (or first sheet).
   - Trims trailing empty cells from `rows[0]` before validating column count so spreadsheets saved by external tools with trailing blank columns still match.
   - Supports 4-column template (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`) setting `brand: ''`.
   - Supports legacy 5-column template (`['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng']`) preserving `brand` and normalizing `'Dược phẩm An Thiên (A.T PHARMA CORP)'` to `'An Thiên'`.
   - Throws descriptive `Exception`s for missing sheets, mismatched header templates, non-integer `STT`, or `quantity < 1`.
4. `Future<List<DrugItem>> importExcel(String filePath)`:
   - Reads bytes asynchronously via `await File(filePath).readAsBytes()` and delegates to `importExcelBytes(bytes)`.

### Non-Functional
- `encodeExcel` and `importExcelBytes` must have zero `dart:io` filesystem dependencies so they behave identically across Android, Windows, Linux, and unit test VMs.
- No extra dependencies added to `pubspec.yaml`.

---

## How to Implement

1. Add `import 'dart:typed_data';` to `lib/services/excel_service.dart`.
2. Extract the workbook construction logic from `generateExcel` into `Uint8List encodeExcel(List<DrugItem> items)`:
   - Update `headers` to `const ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`.
   - Remove the `cellBrand` block and shift `cellQuyCach` to `columnIndex: 2` and `cellQty` to `columnIndex: 3`.
   - Compute `final bytes = excel.save();`, throw if `null`, and return `Uint8List.fromList(bytes)`.
3. Refactor `generateExcel(List<DrugItem> items, String outputPath)` to:
   ```dart
   final bytes = encodeExcel(items);
   final file = File(outputPath);
   await file.create(recursive: true);
   await file.writeAsBytes(bytes, flush: true);
   ```
4. Add private helper `List<Data?> _trimTrailingEmptyCells(List<Data?> row)` that strips trailing `null` or whitespace-only cells from a row copy.
5. Extract parsing logic from `importExcel` into `List<DrugItem> importExcelBytes(Uint8List bytes)`:
   - Call `final header = _trimTrailingEmptyCells(rows[0]);`.
   - Validate `header.length == 4` (`isFourColumn = true`) or `header.length == 5` (`isFourColumn = false`, legacy 5-column check); throw `Exception('Excel file does not match the standard template')` otherwise.
   - Parse data rows accordingly (`brandVal = ''` for 4-column; `row[2]` for 5-column).
6. Update `importExcel(String filePath)` to read bytes with `await File(filePath).readAsBytes()` and return `importExcelBytes(bytes)`.

---

## Files to Create/Modify

- `[MODIFY]` `lib/services/excel_service.dart` — Add `encodeExcel` and `importExcelBytes`, drop `'Thương hiệu'` column from export, trim trailing empty header cells on import.
- `[NEW]` `test/excel_4col_bytes_test.dart` — Comprehensive unit test covering 4-column byte encoding, styling, disk generation, trailing-cell import, legacy 5-column import, and error validation.

---

## Dependencies

- **Phase Dependencies:** None.
- **Package Dependencies:** Existing `excel: ^4.0.6` and `dart:typed_data`.

---

## Constraints

- Do NOT modify `lib/models/drug_item.dart` or remove `DrugItem.brand`.
- Do NOT add new packages to `pubspec.yaml`.
- Preserve `generateExcel(List<DrugItem> items, String outputPath)` and `importExcel(String filePath)` method signatures so existing callers remain source-compatible.
- Preserve full backward compatibility for importing legacy 5-column `.xlsx` files.

---

## Acceptance Criteria

- [ ] `ExcelService.encodeExcel` returns a non-empty `Uint8List` representing a valid `.xlsx` workbook.
- [ ] Decoded `Sheet1` has `maxColumns == 4` and exact headers `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`.
- [ ] `'Thương hiệu'` does not appear anywhere in the exported workbook.
- [ ] Exported items are sorted alphabetically (Vietnamese diacritic order) and styled with Times New Roman 12pt, header height `28.0`, data height `24.0`, and column width `>= 12.0`.
- [ ] `importExcelBytes` and `importExcel` restore 4-column exports accurately (with `brand == ''`), handle trailing empty header cells, and still import legacy 5-column files with brand normalization.
- [ ] `flutter test test/excel_4col_bytes_test.dart` passes 100%.

---

## Comprehensive File-Based Test

- **Test File:** `test/excel_4col_bytes_test.dart`
- **Run Command:** `flutter test test/excel_4col_bytes_test.dart`
- **Test Cases:**
  1. **4-Column Schema, Sorting & Styling (`encodeExcel`):** Encode unsorted items containing Vietnamese diacritics and brands; decode returned `Uint8List` and verify `maxColumns == 4`, `maxRows == items.length + 1`, exact 4 headers, no `'Thương hiệu'` cell, A-Z sorted order with reindexed `STT`, `Times New Roman` 12pt on header/data cells, and non-zero auto-fitted widths/heights.
  2. **Disk Delegation (`generateExcel`):** Write to a temporary path, verify file exists, and verify decoded content matches `encodeExcel` output.
  3. **4-Column Round-Trip (`importExcelBytes` & `importExcel`):** Import both from bytes and from temp file; verify `stt`, `name`, `quyCach`, `quantity` match sorted items and `brand == ''`.
  4. **Trailing Empty Header Cells Tolerance:** Build a 4-column workbook with extra blank cells at column indices `4` and `5` in row `0`; verify `importExcelBytes` succeeds.
  5. **Legacy 5-Column Backward Compatibility:** Build a 5-column workbook (`['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng']`) including `'Dược phẩm An Thiên (A.T PHARMA CORP)'`; verify `importExcelBytes` succeeds, preserves `brand`, and normalizes An Thiên to `'An Thiên'`.
  6. **Validation Errors:** Verify `importExcelBytes` throws `Exception` on empty/missing sheet, invalid header names, non-integer `STT`, and `quantity < 1`.
