# Phase 02: Cross-Platform DialogService & Android SAF File Saving

**Status:** Completed  
**Dependencies:** Phase 01 (bytes-first `Uint8List` contract from `ExcelService.encodeExcel`)

---

## Objective

Refactor `DialogService`, `DialogServiceImpl`, and `MockDialogService` to save `.xlsx` files via a bytes-first cross-platform API using `FilePicker.platform.saveFile(bytes: ...)`, resolving the Android Scoped Storage (SAF) save failure while preserving desktop disk writing (Windows/Linux/macOS) and transparent error reporting.

---

## Scope

- **In Scope:**
  - `lib/services/dialog_service.dart` interface update.
  - `lib/services/dialog_service_impl.dart` cross-platform `saveExcelFile` implementation with injectable callbacks for deterministic testing.
  - `lib/services/mock_dialog_service.dart` update to implement `saveExcelFile` and capture saved bytes/filename/errors.
  - `test/dialog_service_test.dart` comprehensive unit test file.
- **Out of Scope:**
  - `DashboardPage` integration (Phase 03).
  - `ExcelService` encoding/decoding logic (Phase 01).
  - Modifying `android/app/src/main/AndroidManifest.xml` (SAF does not require legacy storage permissions).

---

## Requirements

### Functional
1. **`DialogService` Interface (`lib/services/dialog_service.dart`):**
   - Retain `Future<String?> selectImportPath();`.
   - Replace `Future<String?> selectSavePath();` with:
     ```dart
     Future<String?> saveExcelFile({
       required Uint8List bytes,
       String fileName = 'Danh_sach_thuoc.xlsx',
     });
     ```
2. **`DialogServiceImpl` (`lib/services/dialog_service_impl.dart`):**
   - Validate `bytes.isNotEmpty`; throw `ArgumentError.value(bytes, 'bytes', 'Excel file bytes cannot be empty')` if empty.
   - Normalize `fileName` so it always ends with `.xlsx` (case-insensitive check) before invoking the picker.
   - Call `FilePicker.platform.saveFile(...)` with:
     - `dialogTitle: 'Save Drug List'`
     - `fileName: normalizedFileName`
     - `bytes: bytes` (**mandatory** for Android & iOS in `file_picker` v8.x)
     - `type: FileType.custom`
     - `allowedExtensions: const ['xlsx']`
   - If the returned path/URI is `null`, return `null` (user cancelled).
   - **Mobile / Web Branch (`kIsWeb || Platform.isAndroid || Platform.isIOS`):**
     - Do **NOT** call `File(result).writeAsBytes(...)`; `file_picker` already streams `bytes` natively via Android SAF / iOS document exporter. Return `result` directly.
   - **Desktop Branch (`!kIsWeb && !Platform.isAndroid && !Platform.isIOS`):**
     - Ensure returned path ends with `.xlsx` (append `.xlsx` if omitted by user).
     - Create parent directories recursively if needed and write `bytes` via `File(targetPath).writeAsBytes(bytes, flush: true)`.
     - Return `targetPath`.
   - **Error Transparency:**
     - Remove `catch (e) { return null; }` from `saveExcelFile` so platform/IO failures bubble up to callers instead of masquerading as user cancellation.
   - **Testability via Constructor Injection:**
     - Accept optional callbacks (`saveFileHandler`, `writeBytesHandler`, `isMobileOrWebCheck`) defaulting to production `FilePicker.platform.saveFile`, `dart:io` `File.writeAsBytes(flush: true)`, and `_defaultIsMobileOrWeb`.
   - Keep `selectImportPath()` working via `FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx'])`.
3. **`MockDialogService` (`lib/services/mock_dialog_service.dart`):**
   - Implement `saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'})`.
   - Record `Uint8List? lastSavedBytes` and `String? lastSavedFileName` on every call.
   - Support optional `Object? mockSaveError` (throws when non-null) and `bool writeToDiskOnMockSave` (defaults `false`; writes `bytes` to `mockSavePath` when `true` and `mockSavePath != null`).

### Non-Functional
- Zero legacy storage permissions (`WRITE_EXTERNAL_STORAGE` / `READ_EXTERNAL_STORAGE` / `MANAGE_EXTERNAL_STORAGE`) added to `AndroidManifest.xml`, staying Google Play Scoped Storage compliant.
- Zero new pub dependencies (no `mockito`/`build_runner`).

---

## How to Implement

1. Update `lib/services/dialog_service.dart`:
   - Import `dart:typed_data`.
   - Replace `selectSavePath()` with `saveExcelFile({required Uint8List bytes, String fileName = 'Danh_sach_thuoc.xlsx'})`.
2. Update `lib/services/dialog_service_impl.dart`:
   - Import `dart:io`, `dart:typed_data`, `package:file_picker/file_picker.dart`, and `package:flutter/foundation.dart` (`kIsWeb`).
   - Define typedefs:
     ```dart
     typedef SaveFileHandler = Future<String?> Function({
       required String dialogTitle,
       required String fileName,
       required Uint8List bytes,
       required FileType type,
       required List<String> allowedExtensions,
     });
     typedef WriteBytesHandler = Future<void> Function(String path, Uint8List bytes);
     typedef IsMobileOrWebCheck = bool Function();
     ```
   - Implement `DialogServiceImpl({SaveFileHandler? saveFileHandler, WriteBytesHandler? writeBytesHandler, IsMobileOrWebCheck? isMobileOrWebCheck})`.
   - Implement `_ensureXlsxExtension(String nameOrPath)` helper.
   - Implement `saveExcelFile` executing: validate non-empty `bytes` -> normalize `fileName` -> invoke `_saveFileHandler` -> return `null` on cancel -> branch on `_isMobileOrWebCheck()` (return `result` immediately on Android/iOS/Web; ensure `.xlsx` and call `_writeBytesHandler` on Desktop).
3. Update `lib/services/mock_dialog_service.dart` to match the updated `DialogService` interface with `lastSavedBytes`, `lastSavedFileName`, `mockSaveError`, and `writeToDiskOnMockSave`.
4. Rewrite `test/dialog_service_test.dart` to comprehensively test `DialogServiceImpl` (Android SAF branch, Desktop branch, extension normalization, cancel, empty bytes, error propagation) and `MockDialogService`.

---

## Files to Create/Modify

- `[MODIFY]` `lib/services/dialog_service.dart` — Replace `selectSavePath()` with `saveExcelFile({required Uint8List bytes, String fileName})`.
- `[MODIFY]` `lib/services/dialog_service_impl.dart` — Implement Android SAF + Desktop bytes-first saving with injectable handlers and transparent error propagation.
- `[MODIFY]` `lib/services/mock_dialog_service.dart` — Implement `saveExcelFile` and capture saved bytes/metadata/errors for widget tests.
- `[MODIFY]` `test/dialog_service_test.dart` — Comprehensive unit tests for `DialogServiceImpl` and `MockDialogService`.

---

## Dependencies

- **Phase Dependencies:** Phase 01 (produces `Uint8List` bytes prior to saving).
- **Package Dependencies:** Existing `file_picker: ^8.0.0` (`8.3.7`).
- **Integration Note:** `DashboardPage` (updated in Phase 03) calls `selectSavePath()`; execute Phase 03 immediately after Phase 02 before running the full test suite or `flutter analyze` on the whole repo.

---

## Constraints

- **NEVER** call `File(result).writeAsBytes(...)` when running on Android or iOS (SAF returns `content://` URIs that fail with `PathNotFoundException` or permission errors in `dart:io`).
- **NEVER** swallow platform/IO exceptions inside `saveExcelFile` as `null`.
- **NEVER** add legacy storage permissions to `AndroidManifest.xml`.

---

## Acceptance Criteria

- [ ] `DialogService.saveExcelFile` accepts `required Uint8List bytes` and `String fileName = 'Danh_sach_thuoc.xlsx'`.
- [ ] In Android/mobile mode, `saveFileHandler` receives non-empty `bytes`, `FileType.custom`, `allowedExtensions: ['xlsx']`, and `writeBytesHandler` is never invoked.
- [ ] In Desktop mode, `bytes` are written to disk at the selected path (with `.xlsx` appended if missing).
- [ ] User cancellation (`null` from picker) returns `null` without writing files.
- [ ] Empty `bytes` throws `ArgumentError`, and exceptions thrown by `saveFileHandler` or `writeBytesHandler` propagate cleanly.
- [ ] `flutter test test/dialog_service_test.dart` passes 100%.

---

## Comprehensive File-Based Test

- **Test File:** `test/dialog_service_test.dart`
- **Run Command:** `flutter test test/dialog_service_test.dart`
- **Test Cases:**
  1. **Android SAF Branch (`isMobileOrWebCheck: () => true`):** Verify `saveFileHandler` is called with `bytes`, `fileName: 'Danh_sach_thuoc.xlsx'`, `FileType.custom`, `allowedExtensions: ['xlsx']`; returns `content://com.android.externalstorage.documents/document/primary:Download/Danh_sach_thuoc.xlsx`; assert `writeBytesHandler` is called `0` times.
  2. **Filename Normalization:** Passing `fileName: 'Danh_sach_thuoc'` (without extension) passes `'Danh_sach_thuoc.xlsx'` to `saveFileHandler`.
  3. **Desktop Disk Write Branch (`isMobileOrWebCheck: () => false`):** Return a temp path without `.xlsx` extension from `saveFileHandler`; use default disk writer; assert `<tempPath>.xlsx` exists on disk and its bytes equal input `Uint8List` byte-for-byte.
  4. **Cancellation:** `saveFileHandler` returning `null` yields `null` and does not invoke `writeBytesHandler`.
  5. **Error Propagation & Guard:** Empty `Uint8List(0)` throws `ArgumentError`; `saveFileHandler` throwing `Exception('SAF failure')` rethrows instead of returning `null`.
  6. **MockDialogService Contract:** Verify `selectImportPath()`, `saveExcelFile()` recording `lastSavedBytes`/`lastSavedFileName`, `null` on unset `mockSavePath`, and throwing `mockSaveError` when configured.
