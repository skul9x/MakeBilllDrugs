# Phase 02: Cross-Platform Save Dialog & Android SAF Fix

Status: Pending  
Dependencies: Phase 01 (`ExcelService.encodeExcel`)

## Objective
Fix the Android failure to save `Danh_sach_thuoc.xlsx` by refactoring the save pipeline so `.xlsx` bytes are encoded in memory first and passed directly into `FilePicker.platform.saveFile(bytes: ...)`, handling Android/iOS (SAF native write) and Desktop (explicit `dart:io` write) cleanly without swallowing platform errors.

## Scope
- **In Scope:**
  - Updating `DialogService` interface (`lib/services/dialog_service.dart`) to expose a byte-aware save method `saveExcelFile`.
  - Updating `DialogServiceImpl` (`lib/services/dialog_service_impl.dart`) to pass `bytes` to `FilePicker.platform.saveFile(...)`, normalize `.xlsx` file extensions, write via `File` only on Desktop platforms, and surface real exceptions instead of returning `null`.
  - Updating `MockDialogService` (`lib/services/mock_dialog_service.dart`) to implement `saveExcelFile` and record captured `bytes` and `fileName` for test assertions.
  - Updating `DashboardPage` (`lib/views/dashboard_page.dart`) to accept an optional `ExcelService?` for testability and update `_exportToExcel()` to encode bytes via `_excelService.encodeExcel(_items)` before invoking `_dialogService.saveExcelFile(...)`.
- **Out of Scope:**
  - Changing `AndroidManifest.xml` permissions (Android SAF via `file_picker` requires no `WRITE_EXTERNAL_STORAGE` permission, compliant with `targetSdk = 36`).
  - Changing `Import Excel` (`selectImportPath`) behavior or adding `share_plus`.
  - Updating unrelated legacy test files (covered in Phase 03).

## Requirements
### Functional
- `DialogService` must define:
  - `Future<String?> selectImportPath();`
  - `Future<String?> saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'});`
- `DialogServiceImpl.saveExcelFile` must:
  - Ensure `fileName` ends with `.xlsx` (case-insensitive check; append `.xlsx` if missing).
  - Invoke `FilePicker.platform.saveFile(...)` with `dialogTitle: 'Save Drug List'`, `fileName: normalizedFileName`, `bytes: bytes`, `type: FileType.custom`, and `allowedExtensions: ['xlsx']`.
  - Return `null` immediately when the user cancels the save dialog (`outputPath == null`).
  - On Desktop (`!kIsWeb && !isMobile`), ensure the returned `outputPath` ends with `.xlsx` if the user omitted the extension, create parent directories if needed, and write `bytes` via `File(finalPath).writeAsBytes(bytes, flush: true)`.
  - On Android and iOS (`isMobile`), **never** call `File(outputPath).writeAsBytes(...)` because `file_picker` writes `bytes` directly to the Android Storage Access Framework (SAF) output stream.
  - Propagate exceptions from `FilePicker.platform.saveFile` or `File.writeAsBytes` rather than catching and returning `null`.
- `DialogServiceImpl` must support optional `@visibleForTesting` / constructor-injected `saveFileDelegate` and `isMobileOverride` parameters (defaulting to `FilePicker.platform.saveFile` and `!kIsWeb && (Platform.isAndroid || Platform.isIOS)`) so unit tests can deterministically exercise both Android SAF and Desktop branches without adding `mockito`.
- `DashboardPage._exportToExcel()` must:
  - Show `'No items to export'` warning toast when `_items.isEmpty`.
  - Encode bytes via `_excelService.encodeExcel(_items)`.
  - Call `_dialogService.saveExcelFile(bytes: bytes, fileName: 'Danh_sach_thuoc.xlsx')`.
  - Show `'Export cancelled'` warning toast only when `saveExcelFile` returns `null`.
  - Show `'Exported to Excel successfully!'` success toast when `saveExcelFile` returns a non-null path/URI.
  - Show `'Export failed: ...'` error toast when any exception is thrown.

### Non-Functional
- Follow Google Play Scoped Storage best practices: no legacy `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` permissions added.
- Keep `DashboardPage` UI layout, `"Thương hiệu"` input/table columns, and Glassmorphism styling completely unchanged.

## How to Implement
1. Update `lib/services/dialog_service.dart`:
   - Import `dart:typed_data`.
   - Replace `Future<String?> selectSavePath();` with `Future<String?> saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'});`.
2. Update `lib/services/dialog_service_impl.dart`:
   - Import `dart:io`, `dart:typed_data`, `package:flutter/foundation.dart`, and `package:file_picker/file_picker.dart`.
   - Define a typedef `SaveFileDelegate` matching `FilePicker.platform.saveFile` parameters (`dialogTitle`, `fileName`, `bytes`, `type`, `allowedExtensions`).
   - Add constructor `DialogServiceImpl({SaveFileDelegate? saveFileDelegate, bool? isMobileOverride})` with safe defaults.
   - Implement `saveExcelFile`:
     - Normalize `fileName` to end with `.xlsx`.
     - Call `_saveFileDelegate(...)` passing `bytes: bytes`.
     - If `outputPath == null`, return `null`.
     - Check `final isMobile = _isMobileOverride ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS));`.
     - If `!kIsWeb && !isMobile`, normalize `finalPath` to ensure `.xlsx` extension, create parent directory if missing, and `await File(finalPath).writeAsBytes(bytes, flush: true);` returning `finalPath`.
     - On mobile, return `outputPath`.
     - Remove the exception-swallowing `try/catch` around `saveFile` (keep `selectImportPath` clean or unchanged).
3. Update `lib/services/mock_dialog_service.dart`:
   - Import `dart:typed_data`.
   - Add `Uint8List? lastSavedBytes;`, `String? lastSavedFileName;`, and `Exception? mockSaveError;` fields alongside `mockSavePath`.
   - Implement `saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'})` to throw `mockSaveError!` if set, store `lastSavedBytes = bytes` and `lastSavedFileName = fileName`, and return `mockSavePath`.
4. Update `lib/views/dashboard_page.dart`:
   - Add `final ExcelService? excelService;` to `DashboardPage` constructor and initialize `late final ExcelService _excelService;` in `initState()` (`widget.excelService ?? ExcelService()`).
   - Rewrite `_exportToExcel()` to encode `_items` via `_excelService.encodeExcel(_items)` and pass the bytes to `_dialogService.saveExcelFile(bytes: bytes, fileName: 'Danh_sach_thuoc.xlsx')`.

## Files to Create/Modify
- `[MODIFY]` `lib/services/dialog_service.dart` — Replace `selectSavePath()` with `saveExcelFile({required Uint8List bytes, String fileName})`.
- `[MODIFY]` `lib/services/dialog_service_impl.dart` — Pass `bytes` to `FilePicker.platform.saveFile`, branch cleanly between Android/iOS SAF and Desktop `File.writeAsBytes`, propagate errors, and expose testable constructor delegates.
- `[MODIFY]` `lib/services/mock_dialog_service.dart` — Implement `saveExcelFile` and capture saved bytes/filename/errors for tests.
- `[MODIFY]` `lib/views/dashboard_page.dart` — Inject optional `ExcelService` and update `_exportToExcel()` to use the byte-first save flow.
- `[NEW]` `test/android_desktop_excel_save_test.dart` — Comprehensive unit & widget test suite for Phase 02.

## Dependencies
- Phase 01 (`ExcelService.encodeExcel`)
- `file_picker: ^8.0.0` (locked `8.3.7` in `pubspec.lock`)

## Constraints
- Never call `File(outputPath).writeAsBytes(...)` when `isMobile` is true (`Platform.isAndroid || Platform.isIOS`), because Android SAF may return a `content://` URI or document name that is not writable via `dart:io`.
- Do not add new third-party dependencies to `pubspec.yaml`.
- Do not modify `android/app/src/main/AndroidManifest.xml`.

## Acceptance Criteria
- `DialogServiceImpl.saveExcelFile` always forwards non-empty `bytes` and `.xlsx`-suffixed `fileName` to `FilePicker.platform.saveFile`.
- On Android (`isMobileOverride: true`), `saveExcelFile` returns the SAF path/URI without invoking `dart:io` file writes.
- On Desktop (`isMobileOverride: false`), `saveExcelFile` writes exact `bytes` to disk at the selected path (appending `.xlsx` if omitted) with `flush: true`.
- User cancellation returns `null` and shows `'Export cancelled'`; thrown errors propagate to show `'Export failed: ...'`.
- Tapping **Export Excel** in `DashboardPage` passes valid 4-column `Danh_sach_thuoc.xlsx` bytes (without `"Thương hiệu"`) to `DialogService.saveExcelFile`.

## Comprehensive File-Based Test
- **Test File:** `test/android_desktop_excel_save_test.dart`
- **What It Must Verify:**
  1. **Android SAF Branch (`isMobileOverride: true`)**: Calls `saveFileDelegate` with `fileName: 'Danh_sach_thuoc.xlsx'`, `type: FileType.custom`, `allowedExtensions: ['xlsx']`, and exact `Uint8List` `bytes`; returns the simulated Android `content://` URI without attempting any `dart:io` file creation at that URI.
  2. **Desktop Branch (`isMobileOverride: false`)**: Normalizes filenames missing `.xlsx`, writes exact `bytes` to a temporary file path via `File.writeAsBytes`, and verifies file existence and byte equality.
  3. **Cancellation & Error Propagation**: Returning `null` from `saveFileDelegate` returns `null` without writing files; throwing an exception from `saveFileDelegate` rethrows instead of returning `null`.
  4. **DashboardPage Widget Integration**: Adds a drug item via Manual Input on `DashboardPage`, taps `'Export Excel'`, verifies `MockDialogService.lastSavedFileName == 'Danh_sach_thuoc.xlsx'`, decodes `MockDialogService.lastSavedBytes!` to confirm 4 columns (`['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']`) with no `"Thương hiệu"` column, and verifies success toast, cancellation toast (`mockSavePath: null`), and error toast (`mockSaveError` set).
