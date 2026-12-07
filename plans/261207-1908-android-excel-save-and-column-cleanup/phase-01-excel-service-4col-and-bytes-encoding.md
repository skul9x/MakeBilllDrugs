# Phase 01: ExcelService 4-Column Export & Pure Bytes Encoding

Status: Pending  
Dependencies: None

## Objective
Refactor `ExcelService` to produce pure in-memory `.xlsx` bytes (`Uint8List`) without requiring direct filesystem access during encoding, remove the `"Thương hiệu"` column from exported `Danh_sach_thuoc.xlsx` files (leaving 4 columns: `STT`, `Tên thuốc`, `Quy cách`, `Số lượng`), and harden `ExcelService` import logic to seamlessly support both the new 4-column format and legacy 5-column files.

## Scope
- **In Scope:**
  - Adding `Uint8List encodeExcel(List<DrugItem> items)` to `lib/services/excel_service.dart`.
  - Adding `List<DrugItem> importExcelFromBytes(Uint8List bytes)` to `lib/services/excel_service.dart` for pure in-memory parsing.
  - Updating exported Excel columns from 5 columns (`['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng']`) to 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`).
  - Trimming trailing empty cells from the header row during import validation so 4-column spreadsheets edited in external spreadsheet tools (e.g., LibreOffice/Excel leaving trailing empty columns) import cleanly.
  - Refactoring `generateExcel` and `importExcel` to delegate to `encodeExcel` and `importExcelFromBytes`.
- **Out of Scope:**
  - Modifying `DialogService`, `DialogServiceImpl`, `MockDialogService`, or `DashboardPage` (covered in Phase 02).
  - Removing `"Thương hiệu"` from the in-app UI form or on-screen table (kept intact per project requirements).
  - Updating legacy 5-column regression test files (covered in Phase 03).

## Requirements
### Functional
- `encodeExcel(List<DrugItem> items)` must sort items via `DrugItem.sortAndReindex(items)` and return a non-empty `Uint8List` representing a valid `.xlsx` workbook with sheet `'Sheet1'`.
- Exported sheet `'Sheet1'` must contain exactly 4 columns with headers in order: `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`.
- Column mapping for data rows must be:
  - Column `0`: `STT` (`IntCellValue`, center-aligned)
  - Column `1`: `Tên thuốc` (`TextCellValue`, left-aligned)
  - Column `2`: `Quy cách` (`TextCellValue`, left-aligned)
  - Column `3`: `Số lượng` (`IntCellValue`, center-aligned)
- Must preserve existing Excel styling: `'Times New Roman'` font family, `fontSize: 12`, `#FFE2E8F0` header background, thin borders, header height `28.0`, data row height `24.0`, and UTF-8 rune-aware auto-fit column widths (`width = maxLen + 5.0`, minimum `12.0`).
- `importExcelFromBytes(Uint8List bytes)` must:
  - Trim trailing empty cells on the header row before validating column count.
  - Accept 4-column headers `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']` (setting `brand: ''`).
  - Accept legacy 5-column headers `['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng']` (preserving `brand` and normalizing `'Dược phẩm An Thiên (A.T PHARMA CORP)'` to `'An Thiên'`).
  - Throw a descriptive `Exception` for invalid headers, missing sheets, invalid `STT`, or invalid/non-positive `quantity`.
- `generateExcel(List<DrugItem> items, String outputPath)` must call `encodeExcel(items)` and write the returned bytes to `outputPath`.
- `importExcel(String filePath)` must read bytes via `File(filePath).readAsBytes()` (async) and delegate to `importExcelFromBytes(bytes)`.

### Non-Functional
- Zero `dart:io` filesystem dependencies inside `encodeExcel` and `importExcelFromBytes` so they are safe on all platforms (Android SAF, Desktop, Web).
- Maintain clean, single-responsibility helper functions without duplicating cell styling or parsing logic.

## How to Implement
1. Open `lib/services/excel_service.dart` and add `import 'dart:typed_data';`.
2. Rename/refactor the workbook building body of `generateExcel` into `Uint8List encodeExcel(List<DrugItem> items)`:
   - Change `headers` to `const ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`.
   - Write 4 cells per row (`0`: `stt`, `1`: `name`, `2`: `quyCach`, `3`: `quantity`), removing the `cellBrand` column write.
   - Keep the 4-column auto-fit loop iterating `0 .. headers.length - 1`.
   - Call `final rawBytes = excel.save();`, throw `Exception('failed to encode excel file')` if `rawBytes == null`, and return `Uint8List.fromList(rawBytes)`.
3. Update `Future<void> generateExcel(List<DrugItem> items, String outputPath)` to call `final bytes = encodeExcel(items);`, create `File(outputPath)` recursively, and `await file.writeAsBytes(bytes, flush: true);`.
4. Extract the decoding logic of `importExcel` into `List<DrugItem> importExcelFromBytes(Uint8List bytes)`:
   - Compute `effectiveHeaderLength` by scanning `rows[0]` backwards to skip trailing empty cells (`_getCellString(cell).trim().isEmpty`).
   - Treat `effectiveHeaderLength == 4` as the 4-column format (`isFourColumn = true`) and `effectiveHeaderLength == 5` as the legacy 5-column format, validating exact Vietnamese header strings in both branches and throwing `Exception('Excel file does not match the standard template')` otherwise.
   - Parse data rows accordingly into `List<DrugItem>`.
5. Update `Future<List<DrugItem>> importExcel(String filePath)` to read `final bytes = await File(filePath).readAsBytes();` and return `importExcelFromBytes(bytes)`.

## Files to Create/Modify
- `[MODIFY]` `lib/services/excel_service.dart` — Add `encodeExcel` and `importExcelFromBytes`, remove `"Thương hiệu"` from export columns, trim trailing empty header cells on import, and delegate disk methods cleanly.
- `[NEW]` `test/excel_service_4col_bytes_test.dart` — Comprehensive unit test suite for Phase 01.

## Dependencies
- `excel: ^4.0.6` (already in `pubspec.yaml`)
- `dart:typed_data` / `dart:io` (Dart SDK)

## Constraints
- Do not change the `DrugItem` model (`brand` field remains on `DrugItem` for UI display and scraping).
- Do not alter font metrics (`Times New Roman`, `12pt`), row heights (`28.0` / `24.0`), or color hex codes.
- Do not modify `DialogService` or `DashboardPage` in this phase.

## Acceptance Criteria
- `ExcelService().encodeExcel(items)` returns a valid `Uint8List` without touching disk.
- Decoded `.xlsx` output has `maxColumns == 4` and headers strictly `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`; `"Thương hiệu"` does not appear anywhere in the exported workbook.
- All formatting rules (Times New Roman 12pt, alignments, row heights, auto-fit column widths) and Vietnamese A-Z sorting remain intact.
- `importExcelFromBytes` successfully parses both newly exported 4-column files (including sheets with trailing empty header cells) and legacy 5-column files.

## Comprehensive File-Based Test
- **Test File:** `test/excel_service_4col_bytes_test.dart`
- **What It Must Verify:**
  1. `encodeExcel` generates non-empty `Uint8List` bytes sorted A-Z by Vietnamese drug name with re-indexed `STT` starting at `1`.
  2. Decoding the bytes via `Excel.decodeBytes` confirms sheet `'Sheet1'` has `maxColumns == 4`, headers `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, no `"Thương hiệu"` column/cell, Times New Roman `12pt` styles, row heights `28.0` (header) and `24.0` (rows), and column widths `>= 12.0`.
  3. `importExcelFromBytes` round-trips the 4-column bytes accurately (`stt`, `name`, `quyCach`, `quantity`, and empty `brand`).
  4. `importExcelFromBytes` parses a 4-column sheet that has an extra trailing empty header cell and rejects invalid headers.
  5. `importExcelFromBytes` parses a legacy 5-column `.xlsx` byte payload preserving `brand` and normalizing `'Dược phẩm An Thiên (A.T PHARMA CORP)'` to `'An Thiên'`.
  6. `generateExcel` + `importExcel` disk round-trip writes and reads back the 4-column file cleanly in `Directory.systemTemp`.
