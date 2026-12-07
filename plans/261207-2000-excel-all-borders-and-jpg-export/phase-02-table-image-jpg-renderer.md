# Phase 02: Offscreen 4-Column Drug Table JPG Renderer (`TableImageService`)

**Status:** Completed  
**Dependencies:** Phase 01 (matches the finalized 4-column All-Borders table visual specification)

---

## Objective

Add pure-Dart `image: ^4.3.0` to `pubspec.yaml` and implement `TableImageService` (`lib/services/table_image_service.dart`) to render `List<DrugItem>` offscreen via `dart:ui` (`PictureRecorder` + `Canvas` + `TextPainter`) into a crisp, high-DPI `.jpg` (`Uint8List`) depicting strictly the 4-column drug table (`STT | Tên thuốc | Quy cách | Số lượng`) on a white background with `#E2E8F0` header fill and uniform thin black All Borders.

---

## Scope

- **In Scope:**
  - `pubspec.yaml`: add `image: ^4.3.0` under `dependencies`.
  - `lib/services/table_image_service.dart`: pure offscreen table layout, `Canvas` drawing, `rawRgba` extraction, and background-isolate JPEG encoding.
  - `test/table_image_service_test.dart`: comprehensive phase verification test.
- **Out of Scope:**
  - Saving `.jpg` files to disk or Android MediaStore (Phase 03).
  - Integrating into `DashboardPage` (Phase 04).
  - Adding extra titles, dates, summary rows, or multi-page image splitting (deferred to Phase 2 backlog in `docs/BRIEF.md`).

---

## Dependencies

- **Upstream Phase Dependencies:** Phase 01 (visual parity with 4-column thin black All Borders Excel table).
- **Package Dependencies:** Add `image: ^4.3.0` (pure Dart image encoder/decoder, compatible with Dart `>=3.0.0` / Flutter 3.12+ and all targets: Android, Windows, Linux).

---

## Requirements

### Functional
1. **Public API (`lib/services/table_image_service.dart`):**
   ```dart
   class TableImageService {
     static const int maxImageDimensionPx = 8192;

     Future<Uint8List> encodeTableToJpg(
       List<DrugItem> items, {
       double pixelRatio = 2.0,
       int quality = 94,
     });
   }
   ```
2. **Input Validation:**
   - Throw `ArgumentError` if `items.isEmpty`.
   - Throw `ArgumentError` if `pixelRatio <= 0`.
   - Throw `ArgumentError` if `quality < 1 || quality > 100`.
3. **Deterministic Sorting & Data Mapping:**
   - Sort and reindex items via `DrugItem.sortAndReindex(items)` so row order and `STT` numbers match `ExcelService.encodeExcel(items)` identically.
   - Render **strictly** 4 columns: `['STT', 'Tên thuốc', 'Quy cách', 'Số lượng']` — **no** title banner, date, or summary footer.
4. **Visual Layout & Styling:**
   - Solid white (`Color(0xFFFFFFFF)`) canvas background with `16.0` logical px outer margin on all 4 sides.
   - Header row fill: `Color(0xFFE2E8F0)`, bold text `Color(0xFF1A202C)`, font size `15.0` logical px, center-aligned.
   - Data rows fill: `Color(0xFFFFFFFF)`, regular text `Color(0xFF000000)`, font size `14.0` logical px; `STT` and `Số lượng` center-aligned; `Tên thuốc` and `Quy cách` left-aligned.
   - Dynamic column width sizing (logical px) measured via `TextPainter` and clamped per column:
     - Col `0` (`STT`): min `64.0`, max `96.0`
     - Col `1` (`Tên thuốc`): min `200.0`, max `420.0` (multi-line word-wrap when text exceeds width)
     - Col `2` (`Quy cách`): min `140.0`, max `260.0` (multi-line word-wrap when text exceeds width)
     - Col `3` (`Số lượng`): min `96.0`, max `130.0`
   - Cell padding: `12.0` horizontal, `10.0` vertical; minimum header height `40.0`, minimum data row height `36.0`; each row grows vertically to `max(minHeight, maxWrappedTextHeight + 2 * verticalPadding)`.
   - Uniform All Borders: draw crisp `1.0` logical px solid black (`Color(0xFF000000)`, `PaintingStyle.stroke`, `isAntiAlias = false`) borders around the outer table rectangle and along every internal horizontal row divider and vertical column divider so every cell is completely boxed.
5. **GPU Texture Dimension Safeguard:**
   - Clamp effective pixel scaling against `maxImageDimensionPx` (`8192`): compute `effectiveScale` using both `maxImageDimensionPx / logicalWidth` and `maxImageDimensionPx / logicalHeight`, clamped to `<= pixelRatio`, ensuring `pixelWidth <= 8192` and `pixelHeight <= 8192` so tall tables never crash GPU/Skia texture allocation.
6. **Rasterization & Background Isolate Encoding:**
   - Record drawing commands with `ui.PictureRecorder` + `Canvas`, call `picture.toImage(pixelWidth, pixelHeight)`, extract raw RGBA bytes with `uiImage.toByteData(format: ui.ImageByteFormat.rawRgba)`, and always dispose `uiImage` and `picture` in `finally` blocks (plus dispose `TextPainter` instances after painting).
   - Offload JPEG compression to a background isolate via `compute(_encodeRgbaToJpg, _JpgEncodePayload(...))` using `package:image`:
     ```dart
     final decoded = img.Image.fromBytes(
       width: payload.width,
       height: payload.height,
       bytes: payload.rgbaBytes.buffer,
       bytesOffset: payload.rgbaBytes.offsetInBytes,
       numChannels: 4,
       order: img.ChannelOrder.rgba,
     );
     return Uint8List.fromList(img.encodeJpg(decoded, quality: payload.quality));
     ```

### Non-Functional
- Pure-Dart `image: ^4.3.0` dependency only — zero native C++/Linux/Gradle build impact across Windows, Linux, and Android CI jobs.
- Headless execution with zero `BuildContext` or mounted widget tree required (works even on mobile `Input` tab and in `flutter test`).
- Zero `ui.Image` or `ui.Picture` resource leaks.

---

## How to Implement

1. Add `image: ^4.3.0` under `dependencies:` in `pubspec.yaml` (run `flutter pub get` when implementing Phase 02).
2. Create `lib/services/table_image_service.dart`:
   - Define top-level `_JpgEncodePayload` and top-level `Uint8List _encodeRgbaToJpg(_JpgEncodePayload payload)` for `compute()`.
   - Implement `TableImageService` with focused helpers:
     - `_measureColumnWidths(List<List<String>> rows)`: computes clamped column widths from header and cell text widths.
     - `_layoutCellGrid(List<List<String>> rows, List<double> colWidths)`: lays out `TextPainter` objects per cell with `maxWidth = colWidth - 2 * horizontalPadding` and calculates per-row heights.
     - `_paintTable(Canvas canvas, ...)`: paints opaque white background, `#E2E8F0` header row rectangle, vertically centered text inside each cell, and uniform 1px `#000000` outer + internal gridlines.
     - `encodeTableToJpg(...)`: orchestrates sorting, layout, scale clamping, `PictureRecorder` -> `ui.Image` -> `rawRgba` extraction -> `finally` disposal -> `compute(_encodeRgbaToJpg, ...)`.
3. Create `test/table_image_service_test.dart`.

---

## Files to Create/Modify

- **Modify:** `pubspec.yaml` — add `image: ^4.3.0` under `dependencies`.
- **Create:** `lib/services/table_image_service.dart` — offscreen `dart:ui` table renderer and background-isolate JPEG encoder.
- **Create:** `test/table_image_service_test.dart` — comprehensive verification test for table layout, pixel regions, GPU cap, and JPEG validity.

---

## Constraints

- Never use `RepaintBoundary` or `BuildContext` — keep `TableImageService` 100% pure offscreen `dart:ui` + `package:image`.
- Never encode PNG as an intermediate step before JPEG — extract `ui.ImageByteFormat.rawRgba` directly.
- Note on Flutter headless test fonts: `flutter test` defaults to the Ahem monospace block font, so tests must assert JPEG binary markers, decoded image dimensions, pixel colors (white outer margin, `#E2E8F0` header band, dark border lines), and proportional height growth rather than brittle golden-file hashes.

---

## Acceptance Criteria

- `flutter analyze` passes with 0 errors and 0 warnings.
- `flutter test test/table_image_service_test.dart` passes 100%.
- Output `Uint8List` starts with JPEG SOI (`0xFF 0xD8 0xFF`), ends with EOI (`0xFF 0xD9`), and decodes cleanly via `img.decodeJpg`.

---

## Comprehensive File-Based Test

- **Test File:** `test/table_image_service_test.dart`
- **Required Test Cases:**
  1. **Valid JPEG encoding, white background, header band & black All Borders:** Render unsorted Vietnamese `DrugItem` entries (including diacritics and long names), verify JPEG SOI (`FF D8 FF`) and EOI (`FF D9`) markers, decode via `img.decodeJpg`, assert non-zero width/height, sample outer margin pixels (`R,G,B >= 250`), sample header background band near `#E2E8F0`, and assert dark border pixels (`R,G,B < 60`) along the outer border and internal row/column gridlines.
  2. **Dynamic vertical growth & multi-line word wrapping:** Assert a 6-row table produces a strictly taller JPEG than a 2-row table, and a single row with a very long `Tên thuốc` produces a strictly taller JPEG than a single row with a short name.
  3. **Tall table GPU dimension safeguard:** Render 250 rows with `pixelRatio: 2.0`, verify it completes without throwing and decoded image `height <= TableImageService.maxImageDimensionPx` (`8192`).
  4. **Validation guards:** Assert `ArgumentError` when `items` is empty, `pixelRatio <= 0`, `quality < 1`, or `quality > 100`.
