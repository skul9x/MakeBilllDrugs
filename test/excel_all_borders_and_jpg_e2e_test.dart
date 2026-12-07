import 'dart:async';
import 'dart:io';

import 'package:drugs_maker/models/drug_info.dart';
import 'package:drugs_maker/models/drug_item.dart';
import 'package:drugs_maker/services/dialog_service_impl.dart';
import 'package:drugs_maker/services/drug_parser.dart';
import 'package:drugs_maker/services/excel_service.dart';
import 'package:drugs_maker/services/mock_dialog_service.dart';
import 'package:drugs_maker/services/table_image_service.dart';
import 'package:drugs_maker/views/dashboard_page.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide BorderStyle;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;

void _addOrUpdateDrug(List<DrugItem> items, DrugInfo info, int quantity) {
  final existingIdx = DrugItem.findDuplicateIndex(
    items,
    name: info.name,
    brand: info.brand,
    quyCach: info.quyCach,
  );

  if (existingIdx != -1) {
    final existing = items[existingIdx];
    items[existingIdx] = DrugItem(
      stt: existing.stt,
      name: existing.name,
      brand: existing.brand,
      quyCach: existing.quyCach,
      quantity: existing.quantity + quantity,
    );
  } else {
    items.add(
      DrugItem(
        stt: items.length + 1,
        name: info.name,
        brand: info.brand,
        quyCach: info.quyCach,
        quantity: quantity,
      ),
    );
  }
}

void _expectUniformThinBlackBorders(Sheet sheet, {required int rowCount}) {
  expect(sheet.maxColumns, equals(4));
  expect(sheet.maxRows, equals(rowCount));
  for (int row = 0; row < rowCount; row++) {
    for (int col = 0; col < 4; col++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
      );
      final style = cell.cellStyle;
      expect(style, isNotNull, reason: 'Cell ($row, $col) should have CellStyle');
      for (final border in [
        style!.leftBorder,
        style.rightBorder,
        style.topBorder,
        style.bottomBorder,
      ]) {
        expect(border.borderStyle, equals(BorderStyle.Thin));
        expect(border.borderColorHex, equals('FF000000'));
      }
    }
  }
}

bool _isDarkPixel(img.Pixel pixel) =>
    pixel.r < 60 && pixel.g < 60 && pixel.b < 60;

int _countDarkRunsAlongHorizontalLine(
  img.Image image, {
  required int y,
  required int startX,
  required int endX,
}) {
  int runs = 0;
  bool inDarkRun = false;
  for (int x = startX; x <= endX; x++) {
    final isDark = _isDarkPixel(image.getPixel(x, y));
    if (isDark && !inDarkRun) {
      runs++;
      inDarkRun = true;
    } else if (!isDark) {
      inDarkRun = false;
    }
  }
  return runs;
}

int _countDarkRunsAlongVerticalLine(
  img.Image image, {
  required int x,
  required int startY,
  required int endY,
}) {
  int runs = 0;
  bool inDarkRun = false;
  for (int y = startY; y <= endY; y++) {
    final isDark = _isDarkPixel(image.getPixel(x, y));
    if (isDark && !inDarkRun) {
      runs++;
      inDarkRun = true;
    } else if (!isDark) {
      inDarkRun = false;
    }
  }
  return runs;
}

void _expectValidTableJpg(
  Uint8List jpgBytes, {
  required int dataRowCount,
}) {
  final decoded = img.decodeJpg(jpgBytes);
  expect(decoded, isNotNull);
  expect(decoded!.width, greaterThan(400));
  expect(decoded.height, greaterThan(100));

  // White outer margin (pixelRatio 2.0 => 32px margin)
  for (final point in [
    (8, 8),
    (decoded.width - 8, 8),
    (8, decoded.height - 8),
    (decoded.width - 8, decoded.height - 8),
  ]) {
    final p = decoded.getPixel(point.$1, point.$2);
    expect(p.r, greaterThanOrEqualTo(250));
    expect(p.g, greaterThanOrEqualTo(250));
    expect(p.b, greaterThanOrEqualTo(250));
  }

  // Header band (#E2E8F0)
  final headerPixel = decoded.getPixel(40, 40);
  expect(headerPixel.r, inInclusiveRange(215, 240));
  expect(headerPixel.g, inInclusiveRange(220, 245));
  expect(headerPixel.b, inInclusiveRange(228, 250));

  // 5 vertical border lines (left outer + 3 internal + right outer)
  final verticalCrossings = _countDarkRunsAlongHorizontalLine(
    decoded,
    y: 40,
    startX: 28,
    endX: decoded.width - 29,
  );
  expect(verticalCrossings, equals(5));

  // dataRowCount + 2 horizontal border lines (top + header/row1 + ... + bottom)
  final horizontalCrossings = _countDarkRunsAlongVerticalLine(
    decoded,
    x: 40,
    startY: 28,
    endY: decoded.height - 29,
  );
  expect(horizontalCrossings, equals(dataRowCount + 2));
}

void _configureSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _addManualItem(
  WidgetTester tester, {
  required String name,
  String brand = '',
  String quyCach = '',
}) async {
  final manualTabFinder = find.byKey(const ValueKey('tabManualInput'));
  await tester.ensureVisible(manualTabFinder);
  await tester.tap(manualTabFinder);
  await tester.pumpAndSettle();

  await tester.enterText(find.byKey(const ValueKey('nameField')), name);
  if (brand.isNotEmpty) {
    await tester.enterText(find.byKey(const ValueKey('brandField')), brand);
  }
  if (quyCach.isNotEmpty) {
    await tester.enterText(find.byKey(const ValueKey('quyCachField')), quyCach);
  }

  final addButtonFinder = find.byKey(const ValueKey('addManuallyButton'));
  await tester.ensureVisible(addButtonFinder);
  await tester.tap(addButtonFinder);
  await tester.pumpAndSettle();
}

Future<void> _tapExportAndWait(
  WidgetTester tester,
  MockDialogService mockDialogService,
) async {
  final exportFinder = find.text('Export Excel');
  await tester.ensureVisible(exportFinder);
  await tester.tap(exportFinder);
  await tester.pump();

  for (int i = 0;
      i < 100 && mockDialogService.lastSavedImageBytes == null;
      i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Excel All-Borders & Companion JPG Export E2E Tests', () {
    late DrugParser parser;
    late ExcelService excelService;
    late TableImageService tableImageService;
    late Directory tempDir;

    setUp(() {
      parser = DrugParser();
      excelService = ExcelService();
      tableImageService = TableImageService();
      tempDir = Directory.systemTemp.createTempSync('excel_jpg_e2e_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      '1. Full Pipeline — Android SAF + MediaStore MethodChannel E2E',
      () async {
        final items = <DrugItem>[];

        final info123 = await parser.fetchAndParse('LongChau/123.html');
        _addOrUpdateDrug(items, info123, 2);

        final info456 = await parser.fetchAndParse('LongChau/456-aug.html');
        _addOrUpdateDrug(items, info456, 4);

        // Duplicate add of 123.html to verify quantity aggregation
        final dup123 = await parser.fetchAndParse('LongChau/123.html');
        _addOrUpdateDrug(items, dup123, 3);

        expect(items.length, equals(2));
        expect(items[0].quantity, equals(5));

        final excelBytes = excelService.encodeExcel(items);
        final jpgBytes = await tableImageService.encodeTableToJpg(items);
        expect(excelBytes, isNotEmpty);
        expect(jpgBytes, isNotEmpty);

        const safUri =
            'content://com.android.externalstorage.documents/document/primary%3ADownload%2FDanh_sach_thuoc.xlsx';
        const mediaUri = 'content://media/external/images/media/777';
        const channel = MethodChannel('com.skul9x.drugs_maker/media_store');

        Uint8List? safCapturedExcelBytes;
        String? safCapturedFileName;
        var diskWrites = 0;

        String? channelMethod;
        Map<Object?, Object?>? channelArgs;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (MethodCall call) async {
          channelMethod = call.method;
          channelArgs = call.arguments as Map<Object?, Object?>?;
          return mediaUri;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final dialogService = DialogServiceImpl(
          isMobileOrWebCheck: () => true,
          saveFileHandler: ({
            required String dialogTitle,
            required String fileName,
            required Uint8List bytes,
            required FileType type,
            required List<String> allowedExtensions,
          }) async {
            safCapturedFileName = fileName;
            safCapturedExcelBytes = bytes;
            return safUri;
          },
          writeBytesHandler: (path, bytes) async {
            diskWrites++;
          },
        );

        final result = await dialogService.saveExcelAndImage(
          excelBytes: excelBytes,
          imageBytes: jpgBytes,
          excelFileName: 'Danh_sach_thuoc.xlsx',
        );

        expect(result, isNotNull);
        expect(result!.excelPath, equals(safUri));
        expect(result.imagePath, equals(mediaUri));
        expect(safCapturedFileName, equals('Danh_sach_thuoc.xlsx'));
        expect(safCapturedExcelBytes, isNotNull);
        expect(diskWrites, equals(0));

        // Verify 4-column All-Borders Excel
        final decodedExcel = Excel.decodeBytes(safCapturedExcelBytes!);
        final sheet = decodedExcel.tables['Sheet1']!;
        _expectUniformThinBlackBorders(sheet, rowCount: 3);

        // Verify MediaStore MethodChannel payload & decodable JPG with borders
        expect(channelMethod, equals('saveJpegToGallery'));
        expect(channelArgs, isNotNull);
        expect(channelArgs!['fileName'], equals('Danh_sach_thuoc.jpg'));
        expect(channelArgs!['subFolder'], equals('DrugsMaker'));
        final mediaBytes = channelArgs!['bytes'] as Uint8List;
        _expectValidTableJpg(mediaBytes, dataRowCount: 2);
      },
    );

    test(
      '2. Full Pipeline — Desktop Single-Dialog Dual Disk Write E2E',
      () async {
        final items = <DrugItem>[];
        final info123 = await parser.fetchAndParse('LongChau/123.html');
        _addOrUpdateDrug(items, info123, 2);
        final info456 = await parser.fetchAndParse('LongChau/456-aug.html');
        _addOrUpdateDrug(items, info456, 4);

        final excelBytes = excelService.encodeExcel(items);
        final jpgBytes = await tableImageService.encodeTableToJpg(items);

        final baseOutPath =
            '${tempDir.path}${Platform.pathSeparator}bill_out.xlsx';
        final expectedJpgPath =
            '${tempDir.path}${Platform.pathSeparator}bill_out.jpg';

        var pickerInvocations = 0;
        final dialogService = DialogServiceImpl(
          isMobileOrWebCheck: () => false,
          saveFileHandler: ({
            required String dialogTitle,
            required String fileName,
            required Uint8List bytes,
            required FileType type,
            required List<String> allowedExtensions,
          }) async {
            pickerInvocations++;
            return baseOutPath;
          },
        );

        final result = await dialogService.saveExcelAndImage(
          excelBytes: excelBytes,
          imageBytes: jpgBytes,
          excelFileName: 'Danh_sach_thuoc.xlsx',
        );

        expect(pickerInvocations, equals(1));
        expect(result, isNotNull);
        expect(result!.excelPath, equals(baseOutPath));
        expect(result.imagePath, equals(expectedJpgPath));

        final excelFile = File(baseOutPath);
        final jpgFile = File(expectedJpgPath);
        expect(excelFile.existsSync(), isTrue);
        expect(jpgFile.existsSync(), isTrue);

        // Decode Excel from disk & verify All Borders + importExcel round-trip
        final diskExcelBytes = await excelFile.readAsBytes();
        final decodedExcel = Excel.decodeBytes(diskExcelBytes);
        _expectUniformThinBlackBorders(
          decodedExcel.tables['Sheet1']!,
          rowCount: 3,
        );

        final roundTripped = await excelService.importExcel(baseOutPath);
        expect(roundTripped.length, equals(2));
        expect(roundTripped[0].stt, equals(1));
        expect(roundTripped[1].stt, equals(2));

        // Decode JPG from disk & verify dimensions/pixels
        final diskJpgBytes = await jpgFile.readAsBytes();
        _expectValidTableJpg(diskJpgBytes, dataRowCount: 2);
      },
    );

    testWidgets(
      '3a. Full Widget E2E — DashboardPage on Desktop (1280x800)',
      (WidgetTester tester) async {
        await runZonedGuarded(() async {
          _configureSurface(tester, const Size(1280, 800));
          final mockDialogService = MockDialogService(
            mockSavePath:
                '${tempDir.path}${Platform.pathSeparator}desktop_e2e.xlsx',
          );

          await tester.pumpWidget(
            MaterialApp(
              home: DashboardPage(dialogService: mockDialogService),
            ),
          );
          await tester.pumpAndSettle();

          await _addManualItem(
            tester,
            name: 'Paracetamol 500mg Dược Hậu Giang',
            brand: 'DHG Pharma',
            quyCach: 'Hộp 10 vỉ x 10 viên',
          );
          await _addManualItem(
            tester,
            name: 'Amoxicillin 500mg Imexpharm',
            brand: 'Imexpharm',
            quyCach: 'Lọ 100 viên',
          );

          await _tapExportAndWait(tester, mockDialogService);

          expect(
            find.text('Exported Excel & JPG image successfully!'),
            findsOneWidget,
          );
          expect(mockDialogService.lastSavedBytes, isNotNull);
          expect(mockDialogService.lastSavedImageBytes, isNotNull);

          final decodedExcel = Excel.decodeBytes(mockDialogService.lastSavedBytes!);
          _expectUniformThinBlackBorders(
            decodedExcel.tables['Sheet1']!,
            rowCount: 3,
          );
          _expectValidTableJpg(
            mockDialogService.lastSavedImageBytes!,
            dataRowCount: 2,
          );
        }, (error, stack) {
          if (error.toString().contains('GoogleFonts.config.allowRuntimeFetching')) {
            return;
          }
          Error.throwWithStackTrace(error, stack);
        });
      },
    );

    testWidgets(
      '3b. Full Widget E2E — DashboardPage on Mobile (390x800) from Input tab',
      (WidgetTester tester) async {
        await runZonedGuarded(() async {
          _configureSurface(tester, const Size(390, 800));
          final mockDialogService = MockDialogService(
            mockSavePath:
                'content://com.android.externalstorage.documents/document/primary%3ADownload%2FDanh_sach_thuoc.xlsx',
          );

          await tester.pumpWidget(
            MaterialApp(
              home: DashboardPage(dialogService: mockDialogService),
            ),
          );
          await tester.pumpAndSettle();

          await _addManualItem(
            tester,
            name: 'Đông trùng hạ thảo Thiên Phúc',
            brand: 'Thiên Phúc',
            quyCach: 'Hộp 60 viên nang cứng',
          );

          // Remain on Input tab (table widget unmounted) and tap Export Excel
          await _tapExportAndWait(tester, mockDialogService);

          expect(
            find.text('Exported Excel & JPG image successfully!'),
            findsOneWidget,
          );
          expect(mockDialogService.lastSavedBytes, isNotNull);
          expect(mockDialogService.lastSavedImageBytes, isNotNull);

          final decodedExcel = Excel.decodeBytes(mockDialogService.lastSavedBytes!);
          _expectUniformThinBlackBorders(
            decodedExcel.tables['Sheet1']!,
            rowCount: 2,
          );
          _expectValidTableJpg(
            mockDialogService.lastSavedImageBytes!,
            dataRowCount: 1,
          );
        }, (error, stack) {
          if (error.toString().contains('GoogleFonts.config.allowRuntimeFetching')) {
            return;
          }
          Error.throwWithStackTrace(error, stack);
        });
      },
    );
  });
}
