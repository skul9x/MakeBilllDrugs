# Phase 04: DashboardPage Dual Export Integration & Full E2E Verification

**Status:** Completed  
**Dependencies:** Phases 01, 02, and 03 (requires All-Borders `ExcelService`, `TableImageService`, and `DialogService.saveExcelAndImage`)

---

## Objective

Integrate `TableImageService` and `DialogService.saveExcelAndImage` into `DashboardPage._exportToExcel()`, align existing dashboard export widget tests with dual `.xlsx` + `.jpg` output, and add a full cross-platform E2E test validating the entire pipeline from drug entry to thin-black All-Borders Excel and companion 4-column JPG table image export.

---

## Scope

- **In Scope:**
  - `lib/views/dashboard_page.dart`: optional `TableImageService` constructor DI and `_exportToExcel()` wiring.
  - `test/dashboard_export_flow_test.dart`: update assertions for dual export (`saveExcelAndImage`, `lastSavedBytes`, `lastSavedImageBytes`, and updated toast message).
  - `test/excel_all_borders_and_jpg_e2e_test.dart`: comprehensive cross-platform E2E verification test.
- **Out of Scope:**
  - Adding UI toggles, share buttons, or custom image titles/footers (Phase 2 backlog in `docs/BRIEF.md`).
  - Modifying `_importFromExcel()` or manual/smart input fields.

---

## Dependencies

- **Upstream Phase Dependencies:**
  - Phase 01 (`ExcelService.encodeExcel` with uniform thin black All Borders).
  - Phase 02 (`TableImageService.encodeTableToJpg` rendering 4-column table JPG).
  - Phase 03 (`DialogService.saveExcelAndImage` cross-platform dual-save + Android MediaStore).

---

## Requirements

### Functional
1. **`DashboardPage` Constructor Injection (`lib/views/dashboard_page.dart`):**
   - Add optional `final TableImageService? tableImageService;` parameter to `DashboardPage`.
   - Initialize `late final TableImageService _tableImageService;` in `initState()` as `widget.tableImageService ?? TableImageService()`.
2. **Dual Export in `DashboardPage._exportToExcel()`:**
   - Guard empty list: if `_items.isEmpty`, show warning toast `'No items to export'` and return immediately without encoding Excel, rendering JPG, or opening any dialog.
   - Encode Excel bytes synchronously: `final excelBytes = _excelService.encodeExcel(_items);`.
   - Render & encode JPG bytes asynchronously: `final imageBytes = await _tableImageService.encodeTableToJpg(_items);`.
   - Persist both files via:
     ```dart
     final result = await _dialogService.saveExcelAndImage(
       excelBytes: excelBytes,
       imageBytes: imageBytes,
       excelFileName: 'Danh_sach_thuoc.xlsx',
     );
     ```
   - If `result == null`, guard `if (mounted)` and show warning toast `'Export cancelled'`.
   - Otherwise, guard `if (mounted)` and show success toast `'Exported Excel & JPG image successfully!'`.
   - On any exception, guard `if (mounted)` and show error toast `'Export failed: ${e.toString()}'`.
3. **Update `test/dashboard_export_flow_test.dart`:**
   - Verify empty list guard triggers neither Excel nor JPG save.
   - Verify Desktop (`1280x800`) and Mobile (`390x800`, exporting directly from the `Input` tab without mounting the table tab) show `'Exported Excel & JPG image successfully!'`, capture valid 4-column All-Borders `.xlsx` in `lastSavedBytes`, and capture valid decodable `.jpg` in `lastSavedImageBytes`.
   - Verify cancellation shows `'Export cancelled'` and errors show `'Export failed: ...'`.

### Non-Functional
- Full repository passes `flutter analyze` (0 errors, 0 warnings) and `flutter test` (100% pass, zero leftover `.xlsx` or `.jpg` artifacts in the repository root).

---

## How to Implement

1. Update `lib/views/dashboard_page.dart`:
   - Import `../services/table_image_service.dart`.
   - Add `final TableImageService? tableImageService;` to `DashboardPage` and initialize `_tableImageService` in `initState()`.
   - Update `_exportToExcel()` to encode both `.xlsx` and `.jpg`, call `_dialogService.saveExcelAndImage(...)`, and handle null/success/error with `if (mounted)` guards.
2. Update `test/dashboard_export_flow_test.dart` to assert both `lastSavedBytes` (All-Borders `.xlsx`) and `lastSavedImageBytes` (decodable `.jpg`), and match `'Exported Excel & JPG image successfully!'`.
3. Create `test/excel_all_borders_and_jpg_e2e_test.dart`.
4. Execute full verification (`flutter analyze`, `flutter test`, and `flutter build apk --debug` if Android SDK is configured locally) and document manual device smoke test checklist.

---

## Files to Create/Modify

- **Modify:** `lib/views/dashboard_page.dart` — wire `TableImageService` and `saveExcelAndImage` into `_exportToExcel()`.
- **Modify:** `test/dashboard_export_flow_test.dart` — update widget tests for dual Excel + JPG export.
- **Create:** `test/excel_all_borders_and_jpg_e2e_test.dart` — comprehensive end-to-end verification test.

---

## Constraints

- Always guard `ToastOverlay.show(context, ...)` after async `await` gaps with `if (mounted)`.
- Keep all temporary files inside `Directory.systemTemp.createTempSync(...)` and delete them in `tearDown`.
- Must not break any existing repository tests (`test/android_excel_export_e2e_test.dart`, `test/excel_4col_bytes_test.dart`, `test/dialog_service_test.dart`, etc.).

---

## Acceptance Criteria

- `flutter analyze` passes with 0 errors and 0 warnings.
- `flutter test test/excel_all_borders_and_jpg_e2e_test.dart` passes 100%.
- `flutter test` passes 100% across the entire repository with zero leftover temporary `.xlsx` or `.jpg` files.
- Manual Android smoke test checklist passes on physical device/emulator: export bill -> 1 SAF dialog saves `Danh_sach_thuoc.xlsx` with visible thin black All Borders AND `Danh_sach_thuoc.jpg` automatically appears in Android Gallery (`Pictures/DrugsMaker`) depicting strictly the 4-column table with black All Borders.

---

## Comprehensive File-Based Test

- **Test File:** `test/excel_all_borders_and_jpg_e2e_test.dart`
- **Required Test Cases:**
  1. **Full Pipeline — Android SAF + MediaStore `MethodChannel` E2E:** Parse `LongChau/123.html` and `LongChau/456-aug.html` (including duplicate quantity aggregation), encode `.xlsx` via `ExcelService.encodeExcel` and `.jpg` via `TableImageService.encodeTableToJpg`, persist via `DialogServiceImpl` (Android branch + mocked `com.skul9x.drugs_maker/media_store` binary messenger), verify SAF receives a 4-column `.xlsx` where every cell `(0..2, 0..3)` has all 4 `BorderStyle.Thin` `'FF000000'` borders, and verify MediaStore receives a valid decodable `.jpg` (`img.decodeJpg != null`, white outer margin, header band, black border lines) with `fileName: 'Danh_sach_thuoc.jpg'` and `subFolder: 'DrugsMaker'`.
  2. **Full Pipeline — Desktop Single-Dialog Dual Disk Write E2E:** Use `DialogServiceImpl(isMobileOrWebCheck: () => false, ...)` targeting a temp directory, verify a single picker invocation writes both `bill_out.xlsx` and sibling `bill_out.jpg` to disk, decode both files from disk, and assert Excel All Borders + `importExcel` round-trip + valid JPEG dimensions/pixels.
  3. **Full Widget E2E (`DashboardPage` on Desktop `1280x800` & Mobile `390x800`):** Add Vietnamese drugs manually, tap `Export Excel` (on Mobile while remaining on the `Input` tab so the table widget is unmounted), verify `'Exported Excel & JPG image successfully!'` toast, and assert both captured `.xlsx` (4-col All Borders) and `.jpg` (decodable JPEG) bytes.
