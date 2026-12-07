# Phase 03: Cross-Platform Dual-File Save & Android MediaStore Channel

**Status:** Completed  
**Dependencies:** Phase 02 (`Uint8List` JPEG output contract from `TableImageService.encodeTableToJpg`)

---

## Objective

Extend `DialogService`, `DialogServiceImpl`, `MockDialogService`, and Android `MainActivity.kt` to save both `.xlsx` and `.jpg` with a single user Save dialog across platforms — writing a sibling `.jpg` next to `.xlsx` on Desktop (Windows/Linux/macOS), and saving `.xlsx` via Android SAF plus automatically saving `.jpg` to Android Gallery (`Pictures/DrugsMaker`) via a native Kotlin `MediaStore` `MethodChannel` (Option 1 finalized in `docs/BRIEF.md`).

---

## Scope

- **In Scope:**
  - `lib/services/dialog_service.dart`: add `ExportSaveResult` and `saveExcelAndImage(...)` while keeping `saveExcelFile(...)` and `selectImportPath()` intact.
  - `lib/services/dialog_service_impl.dart`: single-dialog dual-save orchestration, Desktop sibling `.jpg` path derivation, SAF URI filename extraction, injectable `SaveAndroidImageHandler`, and default `MethodChannel('com.skul9x.drugs_maker/media_store')` caller.
  - `lib/services/mock_dialog_service.dart`: implement `saveExcelAndImage(...)` with byte/filename tracking and optional dual disk writes.
  - `android/app/src/main/kotlin/com/skul9x/drugs_maker/MainActivity.kt`: register `com.skul9x.drugs_maker/media_store` `MethodChannel` implementing `saveJpegToGallery` via Android `MediaStore` (API 29–36 `IS_PENDING` atomic write + orphan rollback, and API < 29 `MediaScannerConnection` fallback).
  - `test/dual_export_dialog_service_test.dart`: comprehensive phase verification test.
- **Out of Scope:**
  - Modifying `android/app/src/main/AndroidManifest.xml` (zero legacy storage permissions needed for MediaStore writes on Android 10–16 / API 29–36).
  - Adding third-party native gallery plugins (`gal`, `file_saver`, `permission_handler`) that could introduce Windows/Linux CI build complexity.
  - Updating `DashboardPage` (Phase 04).

---

## Dependencies

- **Upstream Phase Dependencies:** Phase 02 (valid `.jpg` `Uint8List` input for `saveExcelAndImage`).
- **Package Dependencies:** Existing `file_picker: ^8.0.0`, `flutter/services.dart` (`MethodChannel`), and standard Android SDK APIs (`MediaStore`, `ContentValues`, `Environment`, `MediaScannerConnection`, `java.util.concurrent.Executors`).

---

## Requirements

### Functional
1. **`ExportSaveResult` & `DialogService` (`lib/services/dialog_service.dart`):**
   - Add immutable value class:
     ```dart
     class ExportSaveResult {
       final String excelPath;
       final String? imagePath;

       const ExportSaveResult({
         required this.excelPath,
         this.imagePath,
       });
     }
     ```
   - Retain `selectImportPath()` and `saveExcelFile(...)` unchanged for backward compatibility.
   - Add:
     ```dart
     Future<ExportSaveResult?> saveExcelAndImage({
       required Uint8List excelBytes,
       required Uint8List imageBytes,
       String excelFileName = 'Danh_sach_thuoc.xlsx',
     });
     ```
2. **`DialogServiceImpl` (`lib/services/dialog_service_impl.dart`):**
   - Define `SaveAndroidImageHandler`:
     ```dart
     typedef SaveAndroidImageHandler = Future<String?> Function({
       required Uint8List bytes,
       required String fileName,
       String subFolder,
     });
     ```
   - Accept optional `SaveAndroidImageHandler? saveAndroidImageHandler` in `DialogServiceImpl` constructor, defaulting to `_defaultSaveAndroidImage` using:
     ```dart
     const MethodChannel('com.skul9x.drugs_maker/media_store')
         .invokeMethod<String>('saveJpegToGallery', {
       'bytes': bytes,
       'fileName': fileName,
       'subFolder': subFolder,
     });
     ```
   - Validate `excelBytes.isNotEmpty` and `imageBytes.isNotEmpty`; throw descriptive `ArgumentError` if either is empty.
   - Normalize `excelFileName` to `.xlsx`, invoke `_saveFileHandler` **once** with `bytes: excelBytes`, `type: FileType.custom`, `allowedExtensions: const ['xlsx']`.
   - If `_saveFileHandler` returns `null` (user cancelled), return `null` immediately — **never** write `.jpg` on cancel.
   - **Mobile / Web Branch (`_isMobileOrWebCheck()`):**
     - Do **not** call `_writeBytesHandler`.
     - Derive `jpgFileName` from `result` if it ends with `.xlsx` (case-insensitive after URL-decoding and splitting on `/` and `:`); otherwise fall back to replacing `.xlsx` with `.jpg` on `normalizedExcelName` (e.g., `'Danh_sach_thuoc.jpg'`).
     - Call `_saveAndroidImageHandler(bytes: imageBytes, fileName: jpgFileName, subFolder: 'DrugsMaker')`.
     - Return `ExportSaveResult(excelPath: result, imagePath: savedImageUri)`.
   - **Desktop Branch (`!_isMobileOrWebCheck()`):**
     - Ensure returned path ends with `.xlsx` (`excelPath`).
     - Derive sibling image path `jpgPath` by replacing trailing `.xlsx` (case-insensitive) with `.jpg`.
     - Write `excelBytes` to `excelPath` and `imageBytes` to `jpgPath` via `_writeBytesHandler`.
     - Return `ExportSaveResult(excelPath: excelPath, imagePath: jpgPath)`.
   - **Error Transparency:** Never swallow platform/IO/MediaStore exceptions as `null`.
3. **Android Native `MainActivity.kt` (`android/app/src/main/kotlin/com/skul9x/drugs_maker/MainActivity.kt`):**
   - Override `configureFlutterEngine(flutterEngine: FlutterEngine)` and register `MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.skul9x.drugs_maker/media_store")`.
   - Handle `"saveJpegToGallery"`:
     - Extract `bytes` (`ByteArray`), `fileName` (`String`), and `subFolder` (`String`, default `"DrugsMaker"`). Normalize `fileName` to end with `.jpg`.
     - Execute I/O on a single-thread `Executors.newSingleThreadExecutor()`, posting `result.success(...)` or `result.error(...)` back onto `Handler(Looper.getMainLooper())`.
     - **API 29–36 (`Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q`):**
       - Insert into `MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)` with `DISPLAY_NAME`, `MIME_TYPE = "image/jpeg"`, `RELATIVE_PATH = "${Environment.DIRECTORY_PICTURES}/$subFolder"`, `IS_PENDING = 1`.
       - Stream `bytes` via `contentResolver.openOutputStream(uri, "w")?.use { it.write(bytes); it.flush() }`.
       - Update `IS_PENDING = 0` so Gallery / Zalo / Messenger immediately index the completed file.
       - On any failure, delete the orphan `uri` via `contentResolver.delete(uri, null, null)` and return `MEDIASTORE_ERROR`.
     - **API < 29 fallback:** write to `Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)/$subFolder`, trigger `MediaScannerConnection.scanFile`, and return the file path/URI.
     - Shut down the executor in `onDestroy()`.
4. **`MockDialogService` (`lib/services/mock_dialog_service.dart`):**
   - Implement `saveExcelAndImage(...)`: record `lastSavedBytes`, `lastSavedFileName`, `lastSavedImageBytes`, and `lastSavedImageFileName`; support `mockSaveImagePath`, `mockSaveError`, and writing both `.xlsx` + sibling `.jpg` when `writeToDiskOnMockSave == true`.

### Non-Functional
- Zero new plugins in `pubspec.yaml` (keeps Windows, Linux, and Android CI jobs in `.github/workflows/release.yml` clean and unaffected).
- Zero legacy storage permissions added to `AndroidManifest.xml`.
- Compiles cleanly on Android `compileSdk = 36`, `targetSdk = 36`, `JavaVersion.VERSION_17` using standard JDK `ExecutorService` (no extra Gradle dependencies).

---

## How to Implement

1. Update `lib/services/dialog_service.dart` to add `ExportSaveResult` and `saveExcelAndImage(...)`.
2. Update `lib/services/dialog_service_impl.dart`:
   - Import `package:flutter/services.dart` (`MethodChannel`).
   - Add `SaveAndroidImageHandler` typedef and optional constructor parameter.
   - Add `_replaceExtensionWithJpg(String pathOrName)` and `_deriveJpgFileName(String savedExcelResult, String fallbackExcelName)` helpers.
   - Implement `saveExcelAndImage(...)` with empty-bytes guards, single `_saveFileHandler` call, cancel handling, and Mobile vs Desktop branching.
3. Update `lib/services/mock_dialog_service.dart` to implement `saveExcelAndImage(...)`.
4. Update `android/app/src/main/kotlin/com/skul9x/drugs_maker/MainActivity.kt` with the `MediaStore` `MethodChannel` handler and `onDestroy` cleanup.
5. Create `test/dual_export_dialog_service_test.dart`.

---

## Files to Create/Modify

- **Modify:** `lib/services/dialog_service.dart`
- **Modify:** `lib/services/dialog_service_impl.dart`
- **Modify:** `lib/services/mock_dialog_service.dart`
- **Modify:** `android/app/src/main/kotlin/com/skul9x/drugs_maker/MainActivity.kt`
- **Create:** `test/dual_export_dialog_service_test.dart`

---

## Constraints

- Must preserve `saveExcelFile` and `selectImportPath` behavior so `test/dialog_service_test.dart` and `test/android_excel_export_e2e_test.dart` continue passing unchanged.
- Never invoke `MethodChannel` on Desktop (`!_isMobileOrWebCheck()`), and never invoke `File.writeAsBytes` on Android/Mobile (`_isMobileOrWebCheck()`).
- Never modify `AndroidManifest.xml` to add `WRITE_EXTERNAL_STORAGE` or `MANAGE_EXTERNAL_STORAGE`.

---

## Acceptance Criteria

- `flutter analyze` passes with 0 errors and 0 warnings.
- `flutter test test/dual_export_dialog_service_test.dart` and `flutter test test/dialog_service_test.dart` pass 100%.
- `AndroidManifest.xml` remains free of legacy storage permissions.

---

## Comprehensive File-Based Test

- **Test File:** `test/dual_export_dialog_service_test.dart`
- **Required Test Cases:**
  1. **Desktop single-dialog dual save:** Invoke `saveExcelAndImage`, assert `_saveFileHandler` is called once, both `.xlsx` and sibling `.jpg` (same base name & directory) exist on disk with exact bytes, and `ExportSaveResult` returns both paths.
  2. **Android SAF + injectable MediaStore handler:** Simulate Android branch returning encoded SAF URI (`content://.../primary%3ADownload%2FDon_thuoc_A.xlsx`) and opaque SAF URI (`content://.../document/1234`), assert disk writer is called 0 times, `saveAndroidImageHandler` receives `imageBytes`, derived `fileName` (`'Don_thuoc_A.jpg'` / fallback `'Danh_sach_thuoc.jpg'`), and `subFolder: 'DrugsMaker'`, and `ExportSaveResult` returns both URIs.
  3. **Default Android `MethodChannel` bridge:** Register a mock binary messenger handler on `com.skul9x.drugs_maker/media_store`, invoke `saveExcelAndImage` on `DialogServiceImpl(isMobileOrWebCheck: () => true, saveFileHandler: ...)` without overriding `saveAndroidImageHandler`, verify `saveJpegToGallery` receives exact `bytes`, `fileName`, and `subFolder` arguments and returns the mocked `content://media/external/images/media/42` URI.
  4. **User cancellation:** `_saveFileHandler` returns `null` -> `saveExcelAndImage` returns `null` with 0 disk writes and 0 MediaStore calls.
  5. **Validation & error propagation:** Empty `excelBytes` or empty `imageBytes` throws `ArgumentError`; SAF exception and MediaStore exception rethrow transparently.
  6. **`MockDialogService.saveExcelAndImage`:** Verify byte/filename recording, cancel (`null`), `mockSaveError` throwing, and `writeToDiskOnMockSave: true` writing both `.xlsx` and sibling `.jpg`.
