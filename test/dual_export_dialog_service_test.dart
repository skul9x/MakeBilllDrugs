import 'dart:io';

import 'package:drugs_maker/services/dialog_service_impl.dart';
import 'package:drugs_maker/services/mock_dialog_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DialogServiceImpl.saveExcelAndImage tests', () {
    late Directory tempDir;
    late Uint8List sampleExcelBytes;
    late Uint8List sampleImageBytes;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('dual_export_dialog_test_');
      sampleExcelBytes = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 1, 2, 3]);
      sampleImageBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 4, 5, 0xFF, 0xD9]);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('Desktop single-dialog dual save writes .xlsx and sibling .jpg', () async {
      final rawPathWithoutExt =
          '${tempDir.path}${Platform.pathSeparator}nested${Platform.pathSeparator}Don_hang_01';
      final expectedExcelPath = '$rawPathWithoutExt.xlsx';
      final expectedImagePath = '$rawPathWithoutExt.jpg';

      var saveDialogCalls = 0;
      var androidMediaStoreCalls = 0;
      String? capturedDialogTitle;
      String? capturedFileName;
      Uint8List? capturedBytes;
      FileType? capturedType;
      List<String>? capturedExtensions;

      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => false,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          saveDialogCalls++;
          capturedDialogTitle = dialogTitle;
          capturedFileName = fileName;
          capturedBytes = bytes;
          capturedType = type;
          capturedExtensions = allowedExtensions;
          return rawPathWithoutExt;
        },
        saveAndroidImageHandler: ({
          required Uint8List bytes,
          required String fileName,
          String subFolder = 'DrugsMaker',
        }) async {
          androidMediaStoreCalls++;
          return null;
        },
      );

      final result = await service.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
        excelFileName: 'Don_hang_01',
      );

      expect(saveDialogCalls, equals(1));
      expect(androidMediaStoreCalls, equals(0));
      expect(capturedDialogTitle, equals('Save Drug List'));
      expect(capturedFileName, equals('Don_hang_01.xlsx'));
      expect(capturedBytes, equals(sampleExcelBytes));
      expect(capturedType, equals(FileType.custom));
      expect(capturedExtensions, equals(['xlsx']));

      expect(result, isNotNull);
      expect(result!.excelPath, equals(expectedExcelPath));
      expect(result.imagePath, equals(expectedImagePath));

      final excelFile = File(expectedExcelPath);
      final imageFile = File(expectedImagePath);
      expect(excelFile.existsSync(), isTrue);
      expect(imageFile.existsSync(), isTrue);
      expect(await excelFile.readAsBytes(), equals(sampleExcelBytes));
      expect(await imageFile.readAsBytes(), equals(sampleImageBytes));
    });

    test('Android SAF + injectable MediaStore handler derives filename and skips disk write', () async {
      const encodedSafUri =
          'content://com.android.externalstorage.documents/document/primary%3ADownload%2FDon_thuoc_A.xlsx';
      const opaqueSafUri =
          'content://com.android.providers.downloads.documents/document/1234';
      const expectedMediaUri = 'content://media/external/images/media/101';

      var diskWrites = 0;
      Uint8List? capturedImageBytes;
      String? capturedImageFileName;
      String? capturedSubFolder;

      final encodedUriService = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return encodedSafUri;
        },
        writeBytesHandler: (path, bytes) async {
          diskWrites++;
        },
        saveAndroidImageHandler: ({
          required Uint8List bytes,
          required String fileName,
          String subFolder = 'DrugsMaker',
        }) async {
          capturedImageBytes = bytes;
          capturedImageFileName = fileName;
          capturedSubFolder = subFolder;
          return expectedMediaUri;
        },
      );

      final encodedResult = await encodedUriService.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );

      expect(diskWrites, equals(0));
      expect(capturedImageBytes, equals(sampleImageBytes));
      expect(capturedImageFileName, equals('Don_thuoc_A.jpg'));
      expect(capturedSubFolder, equals('DrugsMaker'));
      expect(encodedResult, isNotNull);
      expect(encodedResult!.excelPath, equals(encodedSafUri));
      expect(encodedResult.imagePath, equals(expectedMediaUri));

      String? opaqueDerivedFileName;
      String? opaqueSubFolder;
      final opaqueUriService = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return opaqueSafUri;
        },
        writeBytesHandler: (path, bytes) async {
          diskWrites++;
        },
        saveAndroidImageHandler: ({
          required Uint8List bytes,
          required String fileName,
          String subFolder = 'DrugsMaker',
        }) async {
          opaqueDerivedFileName = fileName;
          opaqueSubFolder = subFolder;
          return expectedMediaUri;
        },
      );

      final opaqueResult = await opaqueUriService.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );

      expect(diskWrites, equals(0));
      expect(opaqueDerivedFileName, equals('Danh_sach_thuoc.jpg'));
      expect(opaqueSubFolder, equals('DrugsMaker'));
      expect(opaqueResult, isNotNull);
      expect(opaqueResult!.excelPath, equals(opaqueSafUri));
      expect(opaqueResult.imagePath, equals(expectedMediaUri));
    });

    test('Default Android MethodChannel bridge invokes saveJpegToGallery', () async {
      const channel = MethodChannel('com.skul9x.drugs_maker/media_store');
      const safUri =
          'content://com.android.externalstorage.documents/document/primary%3ADownload%2FExport_Channel.xlsx';
      const mockedMediaUri = 'content://media/external/images/media/42';

      String? invokedMethod;
      Map<Object?, Object?>? invokedArgs;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        invokedMethod = call.method;
        invokedArgs = call.arguments as Map<Object?, Object?>?;
        return mockedMediaUri;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final service = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return safUri;
        },
      );

      final result = await service.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );

      expect(invokedMethod, equals('saveJpegToGallery'));
      expect(invokedArgs, isNotNull);
      expect(invokedArgs!['bytes'], equals(sampleImageBytes));
      expect(invokedArgs!['fileName'], equals('Export_Channel.jpg'));
      expect(invokedArgs!['subFolder'], equals('DrugsMaker'));
      expect(result, isNotNull);
      expect(result!.excelPath, equals(safUri));
      expect(result.imagePath, equals(mockedMediaUri));
    });

    test('User cancellation returns null with 0 disk writes and 0 MediaStore calls', () async {
      var diskWrites = 0;
      var mediaStoreCalls = 0;

      final desktopService = DialogServiceImpl(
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
          diskWrites++;
        },
        saveAndroidImageHandler: ({
          required Uint8List bytes,
          required String fileName,
          String subFolder = 'DrugsMaker',
        }) async {
          mediaStoreCalls++;
          return null;
        },
      );

      final desktopResult = await desktopService.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );
      expect(desktopResult, isNull);
      expect(diskWrites, equals(0));
      expect(mediaStoreCalls, equals(0));

      final androidService = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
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
          diskWrites++;
        },
        saveAndroidImageHandler: ({
          required Uint8List bytes,
          required String fileName,
          String subFolder = 'DrugsMaker',
        }) async {
          mediaStoreCalls++;
          return null;
        },
      );

      final androidResult = await androidService.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );
      expect(androidResult, isNull);
      expect(diskWrites, equals(0));
      expect(mediaStoreCalls, equals(0));
    });

    test('Validation throws ArgumentError and SAF/MediaStore exceptions rethrow', () async {
      final safFailService = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          throw Exception('SAF picker failed');
        },
      );

      await expectLater(
        safFailService.saveExcelAndImage(
          excelBytes: Uint8List(0),
          imageBytes: sampleImageBytes,
        ),
        throwsA(isA<ArgumentError>()),
      );

      await expectLater(
        safFailService.saveExcelAndImage(
          excelBytes: sampleExcelBytes,
          imageBytes: Uint8List(0),
        ),
        throwsA(isA<ArgumentError>()),
      );

      await expectLater(
        safFailService.saveExcelAndImage(
          excelBytes: sampleExcelBytes,
          imageBytes: sampleImageBytes,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('SAF picker failed'),
          ),
        ),
      );

      final mediaStoreFailService = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return 'content://mock/doc/test.xlsx';
        },
        saveAndroidImageHandler: ({
          required Uint8List bytes,
          required String fileName,
          String subFolder = 'DrugsMaker',
        }) async {
          throw PlatformException(
            code: 'MEDIASTORE_ERROR',
            message: 'MediaStore insert failed',
          );
        },
      );

      await expectLater(
        mediaStoreFailService.saveExcelAndImage(
          excelBytes: sampleExcelBytes,
          imageBytes: sampleImageBytes,
        ),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            equals('MEDIASTORE_ERROR'),
          ),
        ),
      );
    });
  });

  group('MockDialogService.saveExcelAndImage tests', () {
    late Directory tempDir;
    late Uint8List sampleExcelBytes;
    late Uint8List sampleImageBytes;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('mock_dual_export_test_');
      sampleExcelBytes = Uint8List.fromList([1, 2, 3, 4]);
      sampleImageBytes = Uint8List.fromList([5, 6, 7, 8]);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('records bytes/filenames and supports custom mockSaveImagePath or cancel', () async {
      final mockService = MockDialogService(
        mockSavePath: '/mock/export/Bill.xlsx',
        mockSaveImagePath: 'content://media/external/images/media/99',
      );

      final result = await mockService.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
        excelFileName: 'Bill.xlsx',
      );

      expect(result, isNotNull);
      expect(result!.excelPath, equals('/mock/export/Bill.xlsx'));
      expect(result.imagePath, equals('content://media/external/images/media/99'));
      expect(mockService.lastSavedBytes, equals(sampleExcelBytes));
      expect(mockService.lastSavedFileName, equals('Bill.xlsx'));
      expect(mockService.lastSavedImageBytes, equals(sampleImageBytes));
      expect(mockService.lastSavedImageFileName, equals('Bill.jpg'));

      final cancelledMock = MockDialogService();
      final cancelledResult = await cancelledMock.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );
      expect(cancelledResult, isNull);
      expect(cancelledMock.lastSavedBytes, equals(sampleExcelBytes));
      expect(cancelledMock.lastSavedFileName, equals('Danh_sach_thuoc.xlsx'));
      expect(cancelledMock.lastSavedImageBytes, equals(sampleImageBytes));
      expect(cancelledMock.lastSavedImageFileName, equals('Danh_sach_thuoc.jpg'));
    });

    test('throws mockSaveError and writes both files when writeToDiskOnMockSave is true', () async {
      final failingMock = MockDialogService(
        mockSavePath: '/mock/export/Bill.xlsx',
        mockSaveError: StateError('Mock dual save failure'),
      );

      await expectLater(
        failingMock.saveExcelAndImage(
          excelBytes: sampleExcelBytes,
          imageBytes: sampleImageBytes,
        ),
        throwsA(isA<StateError>()),
      );

      final excelDiskPath = '${tempDir.path}${Platform.pathSeparator}dual_out.xlsx';
      final expectedImageDiskPath = '${tempDir.path}${Platform.pathSeparator}dual_out.jpg';
      final diskMock = MockDialogService(
        mockSavePath: excelDiskPath,
        writeToDiskOnMockSave: true,
      );

      final result = await diskMock.saveExcelAndImage(
        excelBytes: sampleExcelBytes,
        imageBytes: sampleImageBytes,
      );

      expect(result, isNotNull);
      expect(result!.excelPath, equals(excelDiskPath));
      expect(result.imagePath, equals(expectedImageDiskPath));
      expect(File(excelDiskPath).existsSync(), isTrue);
      expect(File(expectedImageDiskPath).existsSync(), isTrue);
      expect(await File(excelDiskPath).readAsBytes(), equals(sampleExcelBytes));
      expect(await File(expectedImageDiskPath).readAsBytes(), equals(sampleImageBytes));
    });
  });
}
