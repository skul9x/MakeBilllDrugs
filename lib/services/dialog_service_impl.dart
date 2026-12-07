import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'dialog_service.dart';

typedef SaveFileHandler = Future<String?> Function({
  required String dialogTitle,
  required String fileName,
  required Uint8List bytes,
  required FileType type,
  required List<String> allowedExtensions,
});

typedef WriteBytesHandler = Future<void> Function(String path, Uint8List bytes);

typedef IsMobileOrWebCheck = bool Function();

typedef SaveAndroidImageHandler = Future<String?> Function({
  required Uint8List bytes,
  required String fileName,
  String subFolder,
});

class DialogServiceImpl implements DialogService {
  static const MethodChannel _mediaStoreChannel =
      MethodChannel('com.skul9x.drugs_maker/media_store');

  final SaveFileHandler _saveFileHandler;
  final WriteBytesHandler _writeBytesHandler;
  final IsMobileOrWebCheck _isMobileOrWebCheck;
  final SaveAndroidImageHandler _saveAndroidImageHandler;

  DialogServiceImpl({
    SaveFileHandler? saveFileHandler,
    WriteBytesHandler? writeBytesHandler,
    IsMobileOrWebCheck? isMobileOrWebCheck,
    SaveAndroidImageHandler? saveAndroidImageHandler,
  })  : _saveFileHandler = saveFileHandler ?? _defaultSaveFile,
        _writeBytesHandler = writeBytesHandler ?? _defaultWriteBytes,
        _isMobileOrWebCheck = isMobileOrWebCheck ?? _defaultIsMobileOrWeb,
        _saveAndroidImageHandler =
            saveAndroidImageHandler ?? _defaultSaveAndroidImage;

  static Future<String?> _defaultSaveFile({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
    required FileType type,
    required List<String> allowedExtensions,
  }) {
    return FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: bytes,
      type: type,
      allowedExtensions: allowedExtensions,
    );
  }

  static Future<void> _defaultWriteBytes(String path, Uint8List bytes) async {
    final file = File(path);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    await file.writeAsBytes(bytes, flush: true);
  }

  static bool _defaultIsMobileOrWeb() {
    return kIsWeb || Platform.isAndroid || Platform.isIOS;
  }

  static Future<String?> _defaultSaveAndroidImage({
    required Uint8List bytes,
    required String fileName,
    String subFolder = 'DrugsMaker',
  }) {
    return _mediaStoreChannel.invokeMethod<String>('saveJpegToGallery', {
      'bytes': bytes,
      'fileName': fileName,
      'subFolder': subFolder,
    });
  }

  static String _ensureXlsxExtension(String nameOrPath) {
    if (nameOrPath.toLowerCase().endsWith('.xlsx')) {
      return nameOrPath;
    }
    return '$nameOrPath.xlsx';
  }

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

  static String _deriveJpgFileName(
    String savedExcelResult,
    String fallbackExcelName,
  ) {
    var decoded = savedExcelResult;
    try {
      decoded = Uri.decodeFull(savedExcelResult);
    } catch (_) {
      // Keep raw string if URI decoding fails on a literal '%' character.
    }

    final segments =
        decoded.split(RegExp(r'[/:]')).where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty) {
      final last = segments.last;
      if (last.toLowerCase().endsWith('.xlsx') && last.length > 5) {
        return _replaceExtensionWithJpg(last);
      }
    }

    return _replaceExtensionWithJpg(fallbackExcelName);
  }

  @override
  Future<String?> selectImportPath() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      return result?.files.single.path;
    } catch (e) {
      return null;
    }
  }

  @override
  Future<String?> saveExcelFile({
    required Uint8List bytes,
    String fileName = 'Danh_sach_thuoc.xlsx',
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes, 'bytes', 'Excel file bytes cannot be empty');
    }

    final normalizedFileName = _ensureXlsxExtension(fileName);
    final result = await _saveFileHandler(
      dialogTitle: 'Save Drug List',
      fileName: normalizedFileName,
      bytes: bytes,
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );

    if (result == null) {
      return null;
    }

    if (_isMobileOrWebCheck()) {
      // Android SAF and iOS document exporter already write bytes natively.
      return result;
    }

    final targetPath = _ensureXlsxExtension(result);
    await _writeBytesHandler(targetPath, bytes);
    return targetPath;
  }

  @override
  Future<ExportSaveResult?> saveExcelAndImage({
    required Uint8List excelBytes,
    required Uint8List imageBytes,
    String excelFileName = 'Danh_sach_thuoc.xlsx',
  }) async {
    if (excelBytes.isEmpty) {
      throw ArgumentError.value(
        excelBytes,
        'excelBytes',
        'Excel file bytes cannot be empty',
      );
    }
    if (imageBytes.isEmpty) {
      throw ArgumentError.value(
        imageBytes,
        'imageBytes',
        'Image file bytes cannot be empty',
      );
    }

    final normalizedExcelName = _ensureXlsxExtension(excelFileName);
    final result = await _saveFileHandler(
      dialogTitle: 'Save Drug List',
      fileName: normalizedExcelName,
      bytes: excelBytes,
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );

    if (result == null) {
      return null;
    }

    if (_isMobileOrWebCheck()) {
      final jpgFileName = _deriveJpgFileName(result, normalizedExcelName);
      final savedImageUri = await _saveAndroidImageHandler(
        bytes: imageBytes,
        fileName: jpgFileName,
        subFolder: 'DrugsMaker',
      );
      return ExportSaveResult(
        excelPath: result,
        imagePath: savedImageUri,
      );
    }

    final excelPath = _ensureXlsxExtension(result);
    final jpgPath = _replaceExtensionWithJpg(excelPath);
    await _writeBytesHandler(excelPath, excelBytes);
    await _writeBytesHandler(jpgPath, imageBytes);
    return ExportSaveResult(
      excelPath: excelPath,
      imagePath: jpgPath,
    );
  }
}
