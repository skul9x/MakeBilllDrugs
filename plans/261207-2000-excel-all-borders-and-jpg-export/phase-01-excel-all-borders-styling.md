# Phase 01: ExcelService Uniform Black All Borders

**Status:** Completed  
**Dependencies:** None (builds directly on existing 4-column `ExcelService` in `lib/services/excel_service.dart`)

---

## Objective

Update `ExcelService.encodeExcel` to render crisp, uniform thin black All Borders (`BorderStyle.Thin`, `ExcelColor.black` / `'FF000000'`) around every cell of the 4-column drug table (header row `0` and all drug data rows `1..N`, columns `0..3`), replacing the faint `#FFCBD5E1` and `#FFE2E8F0` border colors that blend into LibreOffice Calc and Microsoft Excel gridlines.

---

## Scope

- **In Scope:**
  - `lib/services/excel_service.dart`: reuse a single thin black `Border` across all four edges of `headerStyle`, `dataLeftStyle`, and `dataCenterStyle`.
  - `test/excel_all_borders_test.dart`: comprehensive phase verification test.
- **Out of Scope:**
  - Changing the 4-column schema (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`), font family/size, header fill `#FFE2E8F0`, alignments, row heights, UTF-8 column auto-fit, or `importExcelBytes` logic.
  - JPG table image rendering (Phase 02).
  - `DialogService` or `DashboardPage` UI wiring (Phases 03–04).

---

## Dependencies

- **Upstream Phase Dependencies:** None.
- **Package Dependencies:** Existing `excel: ^4.0.6` in `pubspec.yaml` (no new packages required).

---

## Requirements

### Functional
1. Inside `ExcelService.encodeExcel(List<DrugItem> items)`, define a single shared `Border`:
   ```dart
   final allBorder = Border(
     borderStyle: BorderStyle.Thin,
     borderColorHex: ExcelColor.black,
   );
   ```
2. Apply `allBorder` to all 4 edges (`leftBorder`, `rightBorder`, `topBorder`, `bottomBorder`) of `headerStyle`, `dataLeftStyle`, and `dataCenterStyle`.
3. Every cell in `(row 0..sortedItems.length, col 0..3)` must decode via `Excel.decodeBytes` with `borderStyle == BorderStyle.Thin` and `borderColorHex == 'FF000000'` on `leftBorder`, `rightBorder`, `topBorder`, and `bottomBorder`.
4. Do **not** apply thicker outer borders (`BorderStyle.Medium` or `BorderStyle.Thick`) — keep uniform `BorderStyle.Thin` `#FF000000` across the entire table.
5. Preserve all existing visual & functional behavior:
   - Font `'Times New Roman'`, size `12` across header and data cells.
   - Header: bold, `#FF1A202C` font color, `#FFE2E8F0` background color, center-aligned, row height `28.0`.
   - Data rows: row height `24.0`, `STT` & `Số lượng` center-aligned, `Tên thuốc` & `Quy cách` left-aligned.
   - UTF-8-aware column auto-fit widths (`>= 12.0`).
   - Backward-compatible 4-column and legacy 5-column `importExcelBytes` / `importExcel`.

### Non-Functional
- Zero new pub dependencies.
- Reuse the single `Border` and `CellStyle` instances outside the cell loops so `xl/styles.xml` stays minimal and memory overhead stays low.
- Zero analyzer errors or warnings.

---

## How to Implement

1. Open `lib/services/excel_service.dart` and locate `encodeExcel(List<DrugItem> items)`.
2. Before instantiating `headerStyle`, create:
   ```dart
   final allBorder = Border(
     borderStyle: BorderStyle.Thin,
     borderColorHex: ExcelColor.black,
   );
   ```
3. Update `headerStyle`, `dataLeftStyle`, and `dataCenterStyle` to assign:
   ```dart
   leftBorder: allBorder,
   rightBorder: allBorder,
   topBorder: allBorder,
   bottomBorder: allBorder,
   ```
   replacing the previous `#FFCBD5E1` and `#FFE2E8F0` `Border(...)` instances.
4. Keep all cell writing loops, row height calls, column width auto-fit calculations, and `excel.save()` unchanged.
5. Create `test/excel_all_borders_test.dart` to verify uniform black All Borders across multi-row, empty-list, and disk round-trip scenarios.

---

## Files to Create/Modify

- **Modify:** `lib/services/excel_service.dart` — update `headerStyle`, `dataLeftStyle`, and `dataCenterStyle` borders to uniform `BorderStyle.Thin` `ExcelColor.black`.
- **Create:** `test/excel_all_borders_test.dart` — comprehensive verification test for Excel All Borders styling.

---

## Constraints

- Must not break any pre-existing tests (`test/excel_4col_bytes_test.dart`, `test/excel_formatting_test.dart`, `test/core_logic_test.dart`, `test/e2e_excel_generation_test.dart`, `test/manual_input_excel_test.dart`, `test/long_chau_integration_test.dart`).
- Use `ExcelColor.black` (which resolves to `'FF000000'` in `excel: ^4.0.6`).
- Keep `encodeExcel` purely in-memory with zero `dart:io` filesystem side effects.

---

## Acceptance Criteria

- `flutter analyze` passes with 0 errors and 0 warnings.
- `flutter test test/excel_all_borders_test.dart` passes 100%.
- All pre-existing Excel tests pass without modification.
- Decoded workbooks inspect every header and data cell `(0..N, 0..3)` as having `BorderStyle.Thin` and `'FF000000'` on all four sides.

---

## Comprehensive File-Based Test

- **Test File:** `test/excel_all_borders_test.dart`
- **Required Test Cases:**
  1. **Multi-row Vietnamese drug list:** Encode unsorted Vietnamese `DrugItem` entries via `encodeExcel`, decode via `Excel.decodeBytes`, iterate every cell in `row 0..N, col 0..3`, and assert all 4 borders (`leftBorder`, `rightBorder`, `topBorder`, `bottomBorder`) have `borderStyle == BorderStyle.Thin` and `borderColorHex == 'FF000000'`. Verify no cell retains `#FFE2E8F0` or `#FFCBD5E1` border hex, while header background `#FFE2E8F0` and font `'Times New Roman'` size `12` remain intact.
  2. **Empty drug list:** Encode an empty `List<DrugItem>`, assert `maxRows == 1` and `maxColumns == 4`, and verify all 4 header cells (`row 0, col 0..3`) have `BorderStyle.Thin` `'FF000000'` on all 4 sides.
  3. **Disk round-trip (`generateExcel` + `importExcel`):** Write to a temporary directory cleaned up in `tearDown`, read back raw bytes to verify thin black All Borders persist on disk, and run `importExcel` to confirm sorted `DrugItem` values round-trip accurately.
