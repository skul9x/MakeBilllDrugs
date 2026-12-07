import 'dart:io';
import 'dart:typed_data';

import 'package:drugs_maker/services/dialog_service.dart';
import 'package:drugs_maker/services/dialog_service_impl.dart';
import 'package:drugs_maker/services/mock_dialog_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DialogServiceImpl tests', () {
    late Directory tempDir;
    late Uint8List sampleBytes;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('dialog_service_test_');
      sampleBytes = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4]);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('can be instantiated and implements DialogService', () {
      final DialogService service = DialogServiceImpl();
      expect(service, isNotNull);
    });

    test('Android SAF branch passes bytes and skips disk write', () async {
      const expectedUri =
          'content://com.android.externalstorage.documents/document/primary:Download/Danh_sach_thuoc.xlsx';

      String? capturedDialogTitle;
      String? capturedFileName;
      Uint8List? capturedBytes;
      FileType? capturedType;
      List<String>? capturedExtensions;
      var writeCalls = 0;

      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          capturedDialogTitle = dialogTitle;
          capturedFileName = fileName;
          capturedBytes = bytes;
          capturedType = type;
          capturedExtensions = allowedExtensions;
          return expectedUri;
        },
        writeBytesHandler: (path, bytes) async {
          writeCalls++;
        },
      );

      final result = await service.saveExcelFile(bytes: sampleBytes);

      expect(result, equals(expectedUri));
      expect(capturedDialogTitle, equals('Save Drug List'));
      expect(capturedFileName, equals('Danh_sach_thuoc.xlsx'));
      expect(capturedBytes, equals(sampleBytes));
      expect(capturedType, equals(FileType.custom));
      expect(capturedExtensions, equals(['xlsx']));
      expect(writeCalls, equals(0));
    });

    test('normalizes fileName to .xlsx extension before calling picker', () async {
      String? capturedFileName;
      String? capturedUpperFileName;

      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          capturedFileName = fileName;
          return 'content://mock/uri';
        },
      );

      await service.saveExcelFile(
        bytes: sampleBytes,
        fileName: 'Danh_sach_thuoc',
      );
      expect(capturedFileName, equals('Danh_sach_thuoc.xlsx'));

      final serviceUpper = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          capturedUpperFileName = fileName;
          return 'content://mock/uri';
        },
      );

      await serviceUpper.saveExcelFile(
        bytes: sampleBytes,
        fileName: 'Danh_sach_thuoc.XLSX',
      );
      expect(capturedUpperFileName, equals('Danh_sach_thuoc.XLSX'));
    });

    test('Desktop branch appends .xlsx and writes bytes to disk', () async {
      final rawPathWithoutExt = '${tempDir.path}${Platform.pathSeparator}nested${Platform.pathSeparator}export_output';
      final expectedPath = '$rawPathWithoutExt.xlsx';

      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => false,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return rawPathWithoutExt;
        },
      );

      final result = await service.saveExcelFile(bytes: sampleBytes);

      expect(result, equals(expectedPath));
      final savedFile = File(expectedPath);
      expect(savedFile.existsSync(), isTrue);
      expect(await savedFile.readAsBytes(), equals(sampleBytes));
    });

    test('returns null on user cancellation without invoking disk write', () async {
      var writeCalls = 0;

      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => false,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return null;
        },
        writeBytesHandler: (path, bytes) async {
          writeCalls++;
        },
      );

      final result = await service.saveExcelFile(bytes: sampleBytes);

      expect(result, isNull);
      expect(writeCalls, equals(0));
    });

    test('throws ArgumentError on empty bytes and rethrows picker/IO failures', () async {
      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          throw Exception('SAF failure');
        },
      );

      await expectLater(
        service.saveExcelFile(bytes: Uint8List(0)),
        throwsA(isA<ArgumentError>()),
      );

      await expectLater(
        service.saveExcelFile(bytes: sampleBytes),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('SAF failure'),
          ),
        ),
      );

      final desktopFailService = DialogServiceImpl(
        isMobileOrWebCheck: () => false,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return '${tempDir.path}${Platform.pathSeparator}fail.xlsx';
        },
        writeBytesHandler: (path, bytes) async {
          throw const FileSystemException('Disk full');
        },
      );

      await expectLater(
        desktopFailService.saveExcelFile(bytes: sampleBytes),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('MockDialogService tests', () {
    late Directory tempDir;
    late Uint8List sampleBytes;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('mock_dialog_service_test_');
      sampleBytes = Uint8List.fromList([10, 20, 30, 40]);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('returns configured import path or null on cancellation', () async {
      final mockWithImport = MockDialogService(mockImportPath: '/path/to/import.xlsx');
      expect(await mockWithImport.selectImportPath(), equals('/path/to/import.xlsx'));

      final mockCancelled = MockDialogService();
      expect(await mockCancelled.selectImportPath(), isNull);
    });

    test('records lastSavedBytes/lastSavedFileName and returns mockSavePath or null', () async {
      final mockService = MockDialogService(mockSavePath: '/path/to/save.xlsx');
      final path = await mockService.saveExcelFile(
        bytes: sampleBytes,
        fileName: 'custom.xlsx',
      );

      expect(path, equals('/path/to/save.xlsx'));
      expect(mockService.lastSavedBytes, equals(sampleBytes));
      expect(mockService.lastSavedFileName, equals('custom.xlsx'));

      final cancelledMock = MockDialogService();
      final cancelledPath = await cancelledMock.saveExcelFile(bytes: sampleBytes);
      expect(cancelledPath, isNull);
      expect(cancelledMock.lastSavedBytes, equals(sampleBytes));
      expect(cancelledMock.lastSavedFileName, equals('Danh_sach_thuoc.xlsx'));
    });

    test('throws mockSaveError when configured and writes to disk when enabled', () async {
      final failingMock = MockDialogService(
        mockSavePath: '/path/to/save.xlsx',
        mockSaveError: StateError('Mock SAF error'),
      );

      await expectLater(
        failingMock.saveExcelFile(bytes: sampleBytes),
        throwsA(isA<StateError>()),
      );
      expect(failingMock.lastSavedBytes, equals(sampleBytes));
      expect(failingMock.lastSavedFileName, equals('Danh_sach_thuoc.xlsx'));

      final diskPath = '${tempDir.path}${Platform.pathSeparator}mock_out.xlsx';
      final diskMock = MockDialogService(
        mockSavePath: diskPath,
        writeToDiskOnMockSave: true,
      );

      final result = await diskMock.saveExcelFile(bytes: sampleBytes);
      expect(result, equals(diskPath));
      expect(File(diskPath).existsSync(), isTrue);
      expect(await File(diskPath).readAsBytes(), equals(sampleBytes));
    });
  });
}
