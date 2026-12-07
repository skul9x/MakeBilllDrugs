import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugs_maker/models/drug_item.dart';
import 'package:drugs_maker/services/excel_service.dart';

void _expectUniformThinBlackBorders(CellStyle? style, {required String contextLabel}) {
  expect(style, isNotNull, reason: '$contextLabel should have a CellStyle');
  final borders = <String, Border>{
    'leftBorder': style!.leftBorder,
    'rightBorder': style.rightBorder,
    'topBorder': style.topBorder,
    'bottomBorder': style.bottomBorder,
  };

  for (final entry in borders.entries) {
    expect(
      entry.value.borderStyle,
      equals(BorderStyle.Thin),
      reason: '$contextLabel ${entry.key} should be BorderStyle.Thin',
    );
    expect(
      entry.value.borderColorHex,
      equals('FF000000'),
      reason: '$contextLabel ${entry.key} should be FF000000',
    );
    expect(
      entry.value.borderColorHex,
      isNot(anyOf(equals('FFE2E8F0'), equals('#FFE2E8F0'), equals('FFCBD5E1'), equals('#FFCBD5E1'))),
      reason: '$contextLabel ${entry.key} must not retain faint slate border hex',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExcelService Uniform Black All Borders Tests', () {
    late ExcelService excelService;
    late Directory tempDir;

    setUp(() {
      excelService = ExcelService();
      tempDir = Directory.systemTemp.createTempSync('excel_all_borders_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('multi-row Vietnamese drug list has uniform thin black All Borders and preserved styling', () {
      final unsortedItems = [
        DrugItem(
          stt: 10,
          name: 'Paracetamol 500mg Dược Hậu Giang',
          brand: 'DHG Pharma',
          quyCach: 'Hộp 10 vỉ x 10 viên',
          quantity: 20,
        ),
        DrugItem(
          stt: 2,
          name: 'Đông trùng hạ thảo',
          brand: 'An Thiên',
          quyCach: 'Hộp 60 viên',
          quantity: 3,
        ),
        DrugItem(
          stt: 5,
          name: 'Amoxicillin 500mg Kháng Sinh',
          brand: 'Imexpharm',
          quyCach: 'Lọ 100 viên',
          quantity: 5,
        ),
      ];

      final bytes = excelService.encodeExcel(unsortedItems);
      expect(bytes, isNotEmpty);

      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.containsKey('Sheet1'), isTrue);

      final sheet = decoded.tables['Sheet1']!;
      expect(sheet.maxRows, equals(unsortedItems.length + 1));
      expect(sheet.maxColumns, equals(4));

      for (int row = 0; row <= unsortedItems.length; row++) {
        for (int col = 0; col < 4; col++) {
          final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
          final style = cell.cellStyle;
          _expectUniformThinBlackBorders(style, contextLabel: 'Cell(row=$row, col=$col)');

          expect(style?.fontFamily, equals('Times New Roman'));
          expect(style?.fontSize, equals(12));

          if (row == 0) {
            expect(style?.isBold, isTrue);
            expect(style?.backgroundColor.colorHex, equals('FFE2E8F0'));
          }
        }
      }

      expect(sheet.getRowHeight(0), equals(28.0));
      for (int row = 1; row <= unsortedItems.length; row++) {
        expect(sheet.getRowHeight(row), equals(24.0));
      }
      for (int col = 0; col < 4; col++) {
        expect(sheet.getColumnWidth(col), greaterThanOrEqualTo(12.0));
      }
    });

    test('empty drug list produces 1x4 header with uniform thin black All Borders', () {
      final bytes = excelService.encodeExcel(const []);
      expect(bytes, isNotEmpty);

      final decoded = Excel.decodeBytes(bytes);
      final sheet = decoded.tables['Sheet1']!;
      expect(sheet.maxRows, equals(1));
      expect(sheet.maxColumns, equals(4));

      for (int col = 0; col < 4; col++) {
        final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        _expectUniformThinBlackBorders(cell.cellStyle, contextLabel: 'EmptyHeader(col=$col)');
        expect(cell.cellStyle?.fontFamily, equals('Times New Roman'));
        expect(cell.cellStyle?.fontSize, equals(12));
        expect(cell.cellStyle?.isBold, isTrue);
        expect(cell.cellStyle?.backgroundColor.colorHex, equals('FFE2E8F0'));
      }
    });

    test('disk round-trip via generateExcel and importExcel preserves borders and sorted items', () async {
      final items = [
        DrugItem(
          stt: 20,
          name: 'Vitamin C 500mg',
          brand: 'DHG Pharma',
          quyCach: 'Hộp 10 vỉ x 10 viên',
          quantity: 12,
        ),
        DrugItem(
          stt: 1,
          name: 'Bổ phế Nam Hà',
          brand: 'Nam Hà',
          quyCach: 'Chai 125ml',
          quantity: 4,
        ),
      ];

      final outputPath = '${tempDir.path}/nested/all_borders_export.xlsx';
      await excelService.generateExcel(items, outputPath);

      final file = File(outputPath);
      expect(file.existsSync(), isTrue);

      final diskBytes = file.readAsBytesSync();
      final decoded = Excel.decodeBytes(diskBytes);
      final sheet = decoded.tables['Sheet1']!;
      expect(sheet.maxRows, equals(3));
      expect(sheet.maxColumns, equals(4));

      for (int row = 0; row <= items.length; row++) {
        for (int col = 0; col < 4; col++) {
          final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
          _expectUniformThinBlackBorders(cell.cellStyle, contextLabel: 'DiskCell(row=$row, col=$col)');
        }
      }

      final imported = await excelService.importExcel(outputPath);
      expect(imported.length, equals(2));
      expect(imported[0].stt, equals(1));
      expect(imported[0].name, equals('Bổ phế Nam Hà'));
      expect(imported[0].quyCach, equals('Chai 125ml'));
      expect(imported[0].quantity, equals(4));

      expect(imported[1].stt, equals(2));
      expect(imported[1].name, equals('Vitamin C 500mg'));
      expect(imported[1].quyCach, equals('Hộp 10 vỉ x 10 viên'));
      expect(imported[1].quantity, equals(12));
    });
  });
}
