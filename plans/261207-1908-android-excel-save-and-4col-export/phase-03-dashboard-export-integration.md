# Phase 03: DashboardPage Bytes-First Export Integration

**Status:** Completed  
**Dependencies:** Phase 01 (`ExcelService.encodeExcel`) & Phase 02 (`DialogService.saveExcelFile`, `MockDialogService`)

---

## Objective

Wire `DashboardPage._exportToExcel()` to the bytes-first cross-platform export pipeline (`ExcelService.encodeExcel` -> `DialogService.saveExcelFile`) so exporting `Danh_sach_thuoc.xlsx` works reliably on Android and Desktop with accurate user toast feedback.

---

## Scope

- **In Scope:**
  - `lib/views/dashboard_page.dart`: refactor `_exportToExcel()`.
  - `test/dashboard_export_flow_test.dart`: widget integration test verifying Desktop & Mobile export flows, 4-column bytes payload, cancellation, and error feedback.
- **Out of Scope:**
  - Removing `"Thương hiệu"` input field or table column from `DashboardPage` UI (stays visible in app UI per plan).
  - Modifying `_importFromExcel()`.
  - Modifying `LayoutBuilder` breakpoints or responsive tab layout.

---

## Requirements

### Functional
1. When `_items.isEmpty`, `_exportToExcel()` shows `ToastOverlay.show(context, 'No items to export', type: ToastType.warning)` and returns without calling `encodeExcel` or `saveExcelFile`.
2. When `_items.isNotEmpty`:
   - First generates Excel bytes synchronously via `final bytes = _excelService.encodeExcel(_items);`.
   - Next invokes `final savedPath = await _dialogService.saveExcelFile(bytes: bytes, fileName: 'Danh_sach_thuoc.xlsx');`.
   - If `savedPath == null`: shows `'Export cancelled'` (`ToastType.warning`) when `mounted`.
   - If `savedPath != null`: shows `'Exported to Excel successfully!'` (`ToastType.success`) when `mounted`.
   - If any exception is thrown by `encodeExcel` or `saveExcelFile`: shows `'Export failed: ${e.toString()}'` (`ToastType.error`) when `mounted`.

### Non-Functional
- Preserves identical behavior across Desktop (`>= 768px`) and Mobile (`< 768px`) viewports.
- All `ToastOverlay.show(context, ...)` calls after `await` remain guarded with `if (mounted)`.
- Existing widget `ValueKey`s and button labels remain unchanged so existing UI tests stay green.

---

## How to Implement

1. Open `lib/views/dashboard_page.dart` and locate `_exportToExcel()` (around lines 451–475).
2. Replace the existing implementation with:
   ```dart
   Future<void> _exportToExcel() async {
     if (_items.isEmpty) {
       ToastOverlay.show(context, 'No items to export', type: ToastType.warning);
       return;
     }

     try {
       final bytes = _excelService.encodeExcel(_items);
       final savedPath = await _dialogService.saveExcelFile(
         bytes: bytes,
         fileName: 'Danh_sach_thuoc.xlsx',
       );
       if (savedPath == null) {
         if (mounted) {
           ToastOverlay.show(context, 'Export cancelled', type: ToastType.warning);
         }
         return;
       }

       if (mounted) {
         ToastOverlay.show(context, 'Exported to Excel successfully!', type: ToastType.success);
       }
     } catch (e) {
       if (mounted) {
         ToastOverlay.show(context, 'Export failed: ${e.toString()}', type: ToastType.error);
       }
     }
   }
   ```
3. Create `test/dashboard_export_flow_test.dart` to exercise the full `DashboardPage` -> `ExcelService.encodeExcel` -> `MockDialogService.saveExcelFile` widget flow on both Desktop and Mobile viewports.

---

## Files to Create/Modify

- `[MODIFY]` `lib/views/dashboard_page.dart` — Update `_exportToExcel()` to encode Excel bytes first and pass them to `_dialogService.saveExcelFile`.
- `[NEW]` `test/dashboard_export_flow_test.dart` — Widget test covering empty state, 4-column exported bytes payload, cancellation, error toast, and mobile tab flow.

---

## Dependencies

- **Phase Dependencies:** Phase 01 (`ExcelService.encodeExcel`) and Phase 02 (`DialogService.saveExcelFile`, `MockDialogService`).

---

## Constraints

- Do NOT remove or alter the `"Thương hiệu"` text field or table column in `DashboardPage` UI.
- Do NOT change any existing widget `ValueKey`s (`urlField`, `mobileTabInput`, `mobileTabTable`, etc.) or button labels (`'Export Excel'`, `'Manual Input'`, etc.).
- Do NOT use `BuildContext` across async gaps without `if (mounted)` checks.

---

## Acceptance Criteria

- [ ] `_exportToExcel()` calls `_excelService.encodeExcel(_items)` before `_dialogService.saveExcelFile(...)`.
- [ ] `saveExcelFile` receives non-empty `bytes` and `fileName: 'Danh_sach_thuoc.xlsx'`.
- [ ] Empty item list shows `'No items to export'` and never opens the save dialog.
- [ ] User cancel (`null`) shows `'Export cancelled'`.
- [ ] Thrown errors show `'Export failed: ...'`.
- [ ] Decoded `bytes` from the UI export action contain strictly 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`) with zero `'Thương hiệu'` data.
- [ ] `flutter test test/dashboard_export_flow_test.dart` passes 100%.

---

## Comprehensive File-Based Test

- **Test File:** `test/dashboard_export_flow_test.dart`
- **Run Command:** `flutter test test/dashboard_export_flow_test.dart`
- **Test Cases:**
  1. **Empty List Guard:** Tap `'Export Excel'` with empty `_items`; verify `'No items to export'` toast appears and `mockDialogService.lastSavedBytes` stays `null`.
  2. **Successful Export & 4-Column Verification (Desktop 1280x800):** Enter a manual item with brand `'DHG Pharma'`, tap `'Export Excel'` with `mockSavePath: 'content://.../Danh_sach_thuoc.xlsx'`; verify `lastSavedFileName == 'Danh_sach_thuoc.xlsx'`, decode `lastSavedBytes!` via `Excel.decodeBytes`, assert `maxColumns == 4`, headers `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`, no `'Thương hiệu'` or `'DHG Pharma'` cell, and `'Exported to Excel successfully!'` toast appears.
  3. **Cancellation Handling:** Configure `MockDialogService(mockSavePath: null)`, add an item, tap `'Export Excel'`; verify `lastSavedBytes != null` (dialog was invoked with bytes) and `'Export cancelled'` toast appears.
  4. **Error Handling:** Configure `MockDialogService(mockSaveError: Exception('SAF write failed'))`, add an item, tap `'Export Excel'`; verify `'Export failed: Exception: SAF write failed'` toast appears.
  5. **Mobile Layout Flow (390x800):** Add an item on the Input tab, tap `mobileTabTable` to switch to the Table tab, tap `'Export Excel'`, verify `lastSavedBytes` is captured and `'Exported to Excel successfully!'` toast appears.
