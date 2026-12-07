# 💡 BRIEF: Kẻ Khung All Borders cho Bảng Excel & Xuất Kèm Ảnh JPG Bảng Thuốc

**Ngày tạo:** 2026-12-07  
**Dự án:** Drugs Maker (Flutter Cross-Platform: Android / Windows / Linux)  
**Trạng thái:** Brainstorm Complete → Sẵn sàng cho `/plan`

---

## 1. VẤN ĐỀ CẦN GIẢI QUYẾT

### 1.1. Bảng nội dung thuốc trong file Excel chưa có khung "All Borders" rõ nét
Qua kiểm tra mã nguồn hiện tại ([`lib/services/excel_service.dart`](file:///home/skul9x/Desktop/Code/MakeBilllDrugs-main/lib/services/excel_service.dart)):
- `headerStyle` hiện đang dùng viền `#FFCBD5E1` và `dataLeftStyle` / `dataCenterStyle` dùng viền `#FFE2E8F0` — màu xám quá nhạt, khi mở trong LibreOffice Calc hoặc Microsoft Excel dễ bị chìm vào đường lưới mặc định (gridlines), không nổi bật thành bảng kẻ khung **All Borders**.

### 1.2. Chưa hỗ trợ xuất ảnh `.jpg` của bảng thuốc kèm theo khi xuất Excel
- Hiện tại `DashboardPage._exportToExcel()` mới chỉ xuất ra 1 file `Danh_sach_thuoc.xlsx`.
- Người dùng cần xuất kèm thêm file ảnh `.jpg` chứa toàn bộ bảng nội dung thuốc (4 cột) ngay khi xuất Excel để xem nhanh hoặc gửi trực tiếp qua Zalo/Messenger mà không phải mở Excel rồi chụp ảnh màn hình thủ công.

---

## 2. GIẢI PHÁP ĐỀ XUẤT & BEST PRACTICES (TỪ NGHIÊN CỨU ONLINE)

### 2.1. Kẻ khung "All Borders" chuẩn cho `excel` (`^4.0.6`) trên Excel, LibreOffice Calc & Google Sheets
- **Định nghĩa tường minh cả 4 cạnh:** Trong chuẩn OOXML và package `excel`, không có thuộc tính shorthand "All Borders". Cần gán đầy đủ `leftBorder`, `rightBorder`, `topBorder`, `bottomBorder` bằng `Border(borderStyle: BorderStyle.Thin, borderColorHex: ExcelColor.black)` (`#FF000000`).
- **Áp dụng đồng bộ toàn vùng bảng:** Kẻ khung đều nhau (`BorderStyle.Thin`, `#FF000000` — không làm dày viền bao ngoài) cho toàn bộ vùng bảng thuốc gồm hàng tiêu đề (row `0`, cột `0..3`) và tất cả các hàng dữ liệu (row `1..N`, cột `0..3`).
- **Tối ưu hiệu năng & file size:** Khởi tạo và tái sử dụng 1 instance `Border` cùng các `CellStyle` (`headerStyle`, `dataLeftStyle`, `dataCenterStyle`) bên ngoài vòng lặp `for` để tránh tăng RAM và tránh phình `xl/styles.xml`.
- **Giữ nguyên chuẩn định dạng hiện tại:** Schema 4 cột (`STT`, `Tên thuốc`, `Quy cách`, `Số lượng`), font `Times New Roman` 12pt, nền header `#FFE2E8F0`, căn giữa `STT` & `Số lượng`, auto-fit độ rộng cột hỗ trợ tiếng Việt UTF-8.

### 2.2. Render bảng thuốc sang ảnh `.jpg` offscreen (`dart:ui` Canvas + Background Isolate)
So sánh 2 phương án kỹ thuật phổ biến trong Flutter:
- **Cách A — `dart:ui` (`PictureRecorder` + `Canvas` + `TextPainter`) [Khuyến nghị]:**
  - Vẽ trực tiếp từ `List<DrugItem>` (đã qua `DrugItem.sortAndReindex`) hoàn toàn offscreen, **không phụ thuộc `BuildContext`**.
  - Không bị cắt dòng bởi `ListView` virtualization hay kích thước màn hình (hoạt động ổn định kể cả khi user đang ở tab Input trên mobile).
  - Rất nhẹ, dễ viết unit/widget test tự động và không cần thêm thư viện capture widget.
- **Cách B — `RepaintBoundary` / package `screenshot` (`captureFromLongWidget`):**
  - Dễ tái dùng widget UI nhưng phải dựng một cây widget ẩn sáng màu (tách biệt với dark glassmorphism theme của app), tốn RAM hơn với bảng dài và dễ gặp lỗi timing frame.

**Pipeline mã hóa `.jpg` tối ưu:**
1. **Nền trắng đặc (`#FFFFFF`):** Vẽ phủ nền trắng trước khi vẽ bảng vì định dạng JPEG không hỗ trợ kênh trong suốt (alpha).
2. **Chất lượng hiển thị & All Borders:** Chỉ vẽ đúng bảng 4 cột giống hệt Excel (`STT | Tên thuốc | Quy cách | Số lượng`, không thêm tiêu đề, ngày tạo hay dòng tổng). Render ở `pixelRatio: 2.0–3.0`, nền header `#FFE2E8F0`, tự động đo độ rộng cột và bọc dòng (word-wrap) bằng `TextPainter` để hiển thị tiếng Việt đầy đủ, kẻ khung **All Borders** nét mảnh đen đều (`#000000`) đồng nhất với file Excel.
3. **Mã hóa JPEG bằng `package:image` trong background isolate:** Flutter `ui.Image.toByteData()` chỉ xuất raw pixel/PNG và không hỗ trợ JPEG native. Cần trích xuất raw bytes qua `ui.ImageByteFormat.rawRgba` (tránh encode/decode PNG 2 lần), sau đó chạy `img.encodeJpg(..., quality: 92–95)` trong `compute()` (isolate nền) để giữ chữ và nét kẻ sắc nét, không làm đơ UI.
4. **Quản lý bộ nhớ an toàn:** Luôn gọi `uiImage.dispose()` trong khối `finally` để tránh rò rỉ bộ nhớ GPU/Skia; kiểm soát trần chiều cao ảnh (ví dụ tự giảm `pixelRatio` nếu vượt giới hạn texture GPU ~`8192px`).

### 2.3. Chiến lược lưu đồng thời `.xlsx` + `.jpg` đa nền tảng (Desktop vs Android Scoped Storage)
- **Desktop (Windows / Linux / macOS):** Người dùng chỉ chọn đường dẫn lưu `.xlsx` **1 lần** (ví dụ `Danh_sach_thuoc.xlsx`), app tự động ghi kèm file `Danh_sach_thuoc.jpg` cùng thư mục và cùng tên gốc.
- **Android (API 29+ Scoped Storage / SAF — Phương án đã chốt):** `FilePicker.platform.saveFile()` chỉ cấp quyền ghi cho 1 URI duy nhất mỗi lần gọi; không được dùng quyền legacy `WRITE_EXTERNAL_STORAGE` hay `MANAGE_EXTERNAL_STORAGE` theo chính sách Google Play. Do đó áp dụng **Phương án 1 (MediaStore)**: người dùng chỉ thấy **1 hộp thoại SAF** để lưu `.xlsx` như hiện tại, đồng thời app tự động lưu kèm `.jpg` vào Thư viện ảnh (**Pictures/Gallery**) hoặc **Downloads** thông qua MediaStore (ví dụ `gal` hoặc `file_saver`) — thao tác mượt, không hiện hộp thoại lần 2, gửi Zalo/Messenger ngay.

---

## 3. ĐỐI TƯỢNG SỬ DỤNG
- **Primary:** Người dùng app **Drugs Maker** trên Android và Desktop (Windows/Linux) cần lưu file Excel bảng thuốc có khung kẻ rõ ràng để lưu trữ/in ấn, đồng thời có ngay file ảnh `.jpg` đi kèm để xem nhanh hoặc chia sẻ qua chat (Zalo/Messenger).

---

## 4. PHÂN LOẠI TÍNH NĂNG (SCOPE)

### 🚀 MVP (Bắt buộc có):
- [ ] Cập nhật `ExcelService.encodeExcel()` kẻ khung **All Borders** nét mảnh đen đều (`BorderStyle.Thin`, `#FF000000`) cho toàn bộ hàng header và dữ liệu bảng 4 cột.
- [ ] Tạo service mới (ví dụ `TableImageService`) render `List<DrugItem>` thành ảnh bảng 4 cột thuần túy giống Excel (`STT | Tên thuốc | Quy cách | Số lượng`, không thêm tiêu đề/footer) trên nền trắng với **All Borders** đen rõ nét bằng `dart:ui` (`PictureRecorder` + `Canvas` + `TextPainter`) và mã hóa sang `Uint8List` `.jpg` (`quality: 92–95`) qua `package:image` trong `compute()`.
- [ ] Mở rộng `DialogService` / `DialogServiceImpl` và `DashboardPage._exportToExcel()` để xuất đồng thời cả `.xlsx` và `.jpg` (1 hộp thoại lưu `.xlsx` + tự động ghi `.jpg` cùng thư mục trên Desktop; 1 hộp thoại SAF lưu `.xlsx` + tự động lưu `.jpg` vào Gallery/Downloads qua MediaStore trên Android), giữ nguyên xử lý lỗi minh bạch & không nuốt exception.
- [ ] Cập nhật và bổ sung unit/integration tests kiểm tra thuộc tính border (4 cạnh `BorderStyle.Thin` `#FF000000` trên mọi ô), kiểm tra bytes JPEG hợp lệ (magic bytes `FF D8 FF`, kích thước > 0, giải mã được), và kiểm tra luồng lưu cả 2 file.

### 🎁 Phase 2 (Làm sau nếu cần):
- [ ] Thêm tùy chọn bật/tắt *"Xuất kèm ảnh JPG"* hoặc nút *"Xuất riêng ảnh JPG"*.
- [ ] Thêm nút chia sẻ nhanh (`share_plus`) sau khi xuất trên Android.
- [ ] Tự động chia nhiều ảnh nếu danh sách thuốc cực dài (> 100–150 dòng).
- [ ] Tùy chọn thêm tiêu đề đơn thuốc, ngày xuất hoặc dòng tổng số lượng trên ảnh.

### ✅ Quyết định đã chốt:
1. **Lưu `.jpg` trên Android:** Chọn **Phương án 1** — chỉ hiện 1 hộp thoại SAF cho `.xlsx`, tự động lưu kèm `.jpg` vào Gallery/Downloads qua MediaStore.
2. **Nội dung ảnh `.jpg`:** Chỉ vẽ đúng bảng 4 cột giống hệt Excel (`STT | Tên thuốc | Quy cách | Số lượng`), không thêm tiêu đề, ngày tạo hay dòng tổng.
3. **Độ đậm viền Excel:** Dùng nét mảnh đen đều (`BorderStyle.Thin`, `#000000`) cho toàn bộ bảng (header + tất cả các dòng dữ liệu).

---

## 5. ĐÁNH GIÁ KỸ THUẬT & RỦI RO
- **Độ phức tạp:** 🟡 Trung bình (phần All Borders trong Excel rất gọn 🟢; phần render bảng Canvas → JPEG isolate và lưu 2 file cross-platform cần thiết kế kỹ phần font tiếng Việt, text wrapping và Android Scoped Storage).
- **Rủi ro & Lưu ý:**
  - Cần kiểm tra hiển thị font tiếng Việt (dấu đầy đủ) trên cả Linux và Android khi vẽ bằng `TextPainter`.
  - Bảng quá dài có thể chạm trần texture GPU (~`8192px`) hoặc tốn RAM nếu không kiểm soát `pixelRatio` và gọi `uiImage.dispose()`.
  - Nếu nén JPEG ở `quality` thấp (< 90), chữ nhỏ và đường viền mảnh dễ bị nhiễu/nhòe.
  - Cần phân biệt rõ luồng ghi 2 file giữa Desktop (1 dialog, ghi cả 2 file) và Android SAF (bắt buộc tuân thủ Scoped Storage).

---

## 6. BƯỚC TIẾP THEO
→ Brief đã chốt đầy đủ. Chạy `/plan` để lên thiết kế kỹ thuật chi tiết từng phase.
