import 'dart:async';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart' hide BorderStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:drugs_maker/services/mock_dialog_service.dart';
import 'package:drugs_maker/views/dashboard_page.dart';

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

Future<void> _tapExportExcel(
  WidgetTester tester, {
  MockDialogService? waitForMockSave,
}) async {
  final exportFinder = find.text('Export Excel');
  await tester.ensureVisible(exportFinder);
  await tester.tap(exportFinder);
  await tester.pump();
  if (waitForMockSave != null) {
    for (int i = 0;
        i < 100 && waitForMockSave.lastSavedImageBytes == null;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }
  await tester.pumpAndSettle();
}

Future<void> _runGuardedWidgetTest(Future<void> Function() body) async {
  await runZonedGuarded(body, (error, stack) {
    if (error.toString().contains('GoogleFonts.config.allowRuntimeFetching')) {
      return;
    }
    Error.throwWithStackTrace(error, stack);
  });
}

String _cellText(Data? cell) {
  final value = cell?.value;
  if (value == null) return '';
  if (value is TextCellValue) return value.value.text ?? '';
  if (value is IntCellValue) return value.value.toString();
  if (value is DoubleCellValue) return value.value.toString();
  return value.toString();
}

void _expectAllBlackThinBorders(Sheet sheet, {required int rowCount}) {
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

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  testWidgets(
    'Empty List Guard shows warning toast and does not invoke Excel or JPG save',
    (WidgetTester tester) async {
      _configureSurface(tester, const Size(1280, 800));
      final mockDialogService = MockDialogService(
        mockSavePath:
            'content://com.android.externalstorage.documents/document/Danh_sach_thuoc.xlsx',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardPage(dialogService: mockDialogService),
        ),
      );
      await tester.pumpAndSettle();

      await _tapExportExcel(tester);

      expect(find.text('No items to export'), findsOneWidget);
      expect(mockDialogService.lastSavedBytes, isNull);
      expect(mockDialogService.lastSavedFileName, isNull);
      expect(mockDialogService.lastSavedImageBytes, isNull);
      expect(mockDialogService.lastSavedImageFileName, isNull);
    },
  );

  testWidgets(
    'Successful Dual Export on Desktop encodes 4-col All-Borders Excel and decodable JPG',
    (WidgetTester tester) async {
      await _runGuardedWidgetTest(() async {
        _configureSurface(tester, const Size(1280, 800));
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
          name: 'Paracetamol 500mg',
          brand: 'DHG Pharma',
          quyCach: 'Hộp 10 vỉ x 10 viên',
        );

        await _tapExportExcel(tester, waitForMockSave: mockDialogService);

        expect(
          find.text('Exported Excel & JPG image successfully!'),
          findsOneWidget,
        );
        expect(
          mockDialogService.lastSavedFileName,
          equals('Danh_sach_thuoc.xlsx'),
        );
        expect(
          mockDialogService.lastSavedImageFileName,
          equals('Danh_sach_thuoc.jpg'),
        );
        expect(mockDialogService.lastSavedBytes, isNotNull);
        expect(mockDialogService.lastSavedBytes, isNotEmpty);
        expect(mockDialogService.lastSavedImageBytes, isNotNull);
        expect(mockDialogService.lastSavedImageBytes, isNotEmpty);

        final decoded = Excel.decodeBytes(mockDialogService.lastSavedBytes!);
        final sheet = decoded.tables['Sheet1']!;
        expect(sheet.maxColumns, equals(4));
        expect(sheet.maxRows, equals(2));
        _expectAllBlackThinBorders(sheet, rowCount: 2);

        const expectedHeaders = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng'];
        for (int col = 0; col < expectedHeaders.length; col++) {
          final cell = sheet.cell(
            CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0),
          );
          expect(_cellText(cell), equals(expectedHeaders[col]));
        }

        for (final row in sheet.rows) {
          for (final cell in row) {
            final text = _cellText(cell);
            expect(text, isNot(contains('Thương hiệu')));
            expect(text, isNot(contains('DHG Pharma')));
          }
        }

        expect(
          _cellText(sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1))),
          equals('1'),
        );
        expect(
          _cellText(sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1))),
          equals('Paracetamol 500mg'),
        );
        expect(
          _cellText(sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1))),
          equals('Hộp 10 vỉ x 10 viên'),
        );
        expect(
          _cellText(sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1))),
          equals('1'),
        );

        final decodedJpg = img.decodeJpg(mockDialogService.lastSavedImageBytes!);
        expect(decodedJpg, isNotNull);
        expect(decodedJpg!.width, greaterThan(400));
        expect(decodedJpg.height, greaterThan(100));
      });
    },
  );

  testWidgets(
    'Cancellation Handling passes Excel & JPG bytes and shows Export cancelled toast',
    (WidgetTester tester) async {
      await _runGuardedWidgetTest(() async {
        _configureSurface(tester, const Size(1280, 800));
        final mockDialogService = MockDialogService(mockSavePath: null);

        await tester.pumpWidget(
          MaterialApp(
            home: DashboardPage(dialogService: mockDialogService),
          ),
        );
        await tester.pumpAndSettle();

        await _addManualItem(
          tester,
          name: 'Panadol Extra',
          brand: 'GSK',
          quyCach: 'Hộp 12 vỉ x 10 viên',
        );

        await _tapExportExcel(tester, waitForMockSave: mockDialogService);

        expect(mockDialogService.lastSavedBytes, isNotNull);
        expect(
          mockDialogService.lastSavedFileName,
          equals('Danh_sach_thuoc.xlsx'),
        );
        expect(mockDialogService.lastSavedImageBytes, isNotNull);
        expect(
          mockDialogService.lastSavedImageFileName,
          equals('Danh_sach_thuoc.jpg'),
        );
        expect(find.text('Export cancelled'), findsOneWidget);
      });
    },
  );

  testWidgets(
    'Error Handling shows Export failed toast with exception details',
    (WidgetTester tester) async {
      await _runGuardedWidgetTest(() async {
        _configureSurface(tester, const Size(1280, 800));
        final mockDialogService = MockDialogService(
          mockSaveError: Exception('SAF write failed'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: DashboardPage(dialogService: mockDialogService),
          ),
        );
        await tester.pumpAndSettle();

        await _addManualItem(
          tester,
          name: 'Augmentin 1g',
          brand: 'GSK',
          quyCach: 'Hộp 14 viên',
        );

        await _tapExportExcel(tester, waitForMockSave: mockDialogService);

        expect(
          find.text('Export failed: Exception: SAF write failed'),
          findsOneWidget,
        );
      });
    },
  );

  testWidgets(
    'Mobile Layout Flow (390x800) exports directly from Input tab without mounting table tab',
    (WidgetTester tester) async {
      await _runGuardedWidgetTest(() async {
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
          name: 'Amoxicillin 500mg',
          brand: 'Imexpharm',
          quyCach: 'Lọ 100 viên',
        );

        await _tapExportExcel(tester, waitForMockSave: mockDialogService);

        expect(
          find.text('Exported Excel & JPG image successfully!'),
          findsOneWidget,
        );
        expect(
          mockDialogService.lastSavedFileName,
          equals('Danh_sach_thuoc.xlsx'),
        );
        expect(
          mockDialogService.lastSavedImageFileName,
          equals('Danh_sach_thuoc.jpg'),
        );
        expect(mockDialogService.lastSavedBytes, isNotNull);
        expect(mockDialogService.lastSavedImageBytes, isNotNull);

        final decoded = Excel.decodeBytes(mockDialogService.lastSavedBytes!);
        final sheet = decoded.tables['Sheet1']!;
        expect(sheet.maxColumns, equals(4));
        expect(sheet.maxRows, equals(2));
        _expectAllBlackThinBorders(sheet, rowCount: 2);

        final decodedJpg = img.decodeJpg(mockDialogService.lastSavedImageBytes!);
        expect(decodedJpg, isNotNull);
        expect(decodedJpg!.width, greaterThan(400));
        expect(decodedJpg.height, greaterThan(100));
      });
    },
  );
}
