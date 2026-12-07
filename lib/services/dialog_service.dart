import 'dart:typed_data';

class ExportSaveResult {
  final String excelPath;
  final String? imagePath;

  const ExportSaveResult({
    required this.excelPath,
    this.imagePath,
  });
}

abstract class DialogService {
  Future<String?> saveExcelFile({
    required Uint8List bytes,
    String fileName = 'Danh_sach_thuoc.xlsx',
  });

  Future<ExportSaveResult?> saveExcelAndImage({
    required Uint8List excelBytes,
    required Uint8List imageBytes,
    String excelFileName = 'Danh_sach_thuoc.xlsx',
  });

  Future<String?> selectImportPath();
}
