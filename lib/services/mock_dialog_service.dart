import 'dart:io';
import 'dart:typed_data';

import 'dialog_service.dart';

class MockDialogService implements DialogService {
  String? mockImportPath;
  String? mockSavePath;
  String? mockSaveImagePath;
  Object? mockSaveError;
  bool writeToDiskOnMockSave;

  Uint8List? lastSavedBytes;
  String? lastSavedFileName;
  Uint8List? lastSavedImageBytes;
  String? lastSavedImageFileName;

  MockDialogService({
    this.mockImportPath,
    this.mockSavePath,
    this.mockSaveImagePath,
    this.mockSaveError,
    this.writeToDiskOnMockSave = false,
  });

  static String _replaceExtensionWithJpg(String pathOrName) {
    final lower = pathOrName.toLowerCase();
    if (lower.endsWith('.xlsx')) {
      return '${pathOrName.substring(0, pathOrName.length - 5)}.jpg';
    }
    if (lower.endsWith('.jpg')) {
      return pathOrName;
    }
    return '$pathOrName.jpg';
  }

  static Future<void> _writeBytesToDisk(String path, Uint8List bytes) async {
    final file = File(path);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<String?> selectImportPath() async {
    return mockImportPath;
  }

  @override
  Future<String?> saveExcelFile({
    required Uint8List bytes,
    String fileName = 'Danh_sach_thuoc.xlsx',
  }) async {
    lastSavedBytes = bytes;
    lastSavedFileName = fileName;

    if (mockSaveError != null) {
      throw mockSaveError!;
    }

    final path = mockSavePath;
    if (path == null) {
      return null;
    }

    if (writeToDiskOnMockSave) {
      await _writeBytesToDisk(path, bytes);
    }

    return path;
  }

  @override
  Future<ExportSaveResult?> saveExcelAndImage({
    required Uint8List excelBytes,
    required Uint8List imageBytes,
    String excelFileName = 'Danh_sach_thuoc.xlsx',
  }) async {
    lastSavedBytes = excelBytes;
    lastSavedFileName = excelFileName;
    lastSavedImageBytes = imageBytes;
    lastSavedImageFileName = _replaceExtensionWithJpg(excelFileName);

    if (mockSaveError != null) {
      throw mockSaveError!;
    }

    final excelPath = mockSavePath;
    if (excelPath == null) {
      return null;
    }

    final imagePath = mockSaveImagePath ?? _replaceExtensionWithJpg(excelPath);

    if (writeToDiskOnMockSave) {
      await _writeBytesToDisk(excelPath, excelBytes);
      await _writeBytesToDisk(imagePath, imageBytes);
    }

    return ExportSaveResult(
      excelPath: excelPath,
      imagePath: imagePath,
    );
  }
}
