import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugs_maker/models/drug_item.dart';
import 'package:drugs_maker/services/excel_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExcelService 4-Column & Pure Bytes Tests', () {
    late ExcelService excelService;
    late Directory tempDir;

    setUp(() {
      excelService = ExcelService();
      tempDir = Directory.systemTemp.createTempSync('excel_4col_bytes_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('encodeExcel produces 4-column sorted & styled .xlsx bytes without Thương hiệu', () {
      final unsortedItems = [
        DrugItem(
          stt: 99,
          name: 'Paracetamol 500mg Dược Hậu Giang',
          brand: 'DHG Pharma',
          quyCach: 'Hộp 10 vỉ x 10 viên',
          quantity: 20,
        ),
        DrugItem(
          stt: 50,
          name: 'Đông trùng hạ thảo',
          brand: 'An Thiên',
          quyCach: 'Hộp 60 viên',
          quantity: 3,
        ),
        DrugItem(
          stt: 10,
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
      expect(sheet.maxColumns, equals(4));
      expect(sheet.maxRows, equals(unsortedItems.length + 1));

      const expectedHeaders = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng'];
      for (int col = 0; col < expectedHeaders.length; col++) {
        final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        expect((cell.value as TextCellValue).value.text, equals(expectedHeaders[col]));
        expect(cell.cellStyle?.fontFamily, equals('Times New Roman'));
        expect(cell.cellStyle?.fontSize, equals(12));
        expect(cell.cellStyle?.isBold, isTrue);
      }

      // Ensure 'Thương hiệu' does not appear anywhere in the workbook
      for (final row in sheet.rows) {
        for (final cell in row) {
          final val = cell?.value;
          if (val is TextCellValue) {
            expect(val.value.text, isNot(contains('Thương hiệu')));
          }
        }
      }

      // Verify Vietnamese A-Z sorting: Amoxicillin -> Đông trùng -> Paracetamol
      final expectedOrder = [
        ('Amoxicillin 500mg Kháng Sinh', 'Lọ 100 viên', 5),
        ('Đông trùng hạ thảo', 'Hộp 60 viên', 3),
        ('Paracetamol 500mg Dược Hậu Giang', 'Hộp 10 vỉ x 10 viên', 20),
      ];

      for (int i = 0; i < expectedOrder.length; i++) {
        final rowIdx = i + 1;
        final sttCell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx));
        final nameCell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx));
        final quyCachCell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIdx));
        final qtyCell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIdx));

        expect((sttCell.value as IntCellValue).value, equals(i + 1));
        expect((nameCell.value as TextCellValue).value.text, equals(expectedOrder[i].$1));
        expect((quyCachCell.value as TextCellValue).value.text, equals(expectedOrder[i].$2));
        expect((qtyCell.value as IntCellValue).value, equals(expectedOrder[i].$3));

        for (final cell in [sttCell, nameCell, quyCachCell, qtyCell]) {
          expect(cell.cellStyle?.fontFamily, equals('Times New Roman'));
          expect(cell.cellStyle?.fontSize, equals(12));
        }
      }

      // Verify row heights and auto-fitted column widths
      expect(sheet.getRowHeight(0), equals(28.0));
      for (int r = 1; r <= expectedOrder.length; r++) {
        expect(sheet.getRowHeight(r), equals(24.0));
      }
      for (int c = 0; c < 4; c++) {
        final colWidth = sheet.getColumnWidth(c);
        expect(colWidth, greaterThanOrEqualTo(12.0));
      }
    });

    test('generateExcel delegates to encodeExcel and writes to disk recursively', () async {
      final items = [
        DrugItem(
          stt: 1,
          name: 'Vitamin C 500mg',
          brand: 'DHG',
          quyCach: 'Hộp 100 viên',
          quantity: 4,
        ),
      ];

      final outputPath = '${tempDir.path}/nested/dir/export.xlsx';
      await excelService.generateExcel(items, outputPath);

      final file = File(outputPath);
      expect(file.existsSync(), isTrue);

      final fileBytes = await file.readAsBytes();
      final directBytes = excelService.encodeExcel(items);
      expect(fileBytes, equals(directBytes));
    });

    test('importExcelBytes and importExcel restore 4-column exports with empty brand', () async {
      final items = [
        DrugItem(
          stt: 5,
          name: 'Paracetamol 500mg',
          brand: 'Some Brand',
          quyCach: 'Hộp 10 vỉ',
          quantity: 12,
        ),
        DrugItem(
          stt: 2,
          name: 'Amoxicillin 500mg',
          brand: 'Other Brand',
          quyCach: 'Lọ 100 viên',
          quantity: 3,
        ),
      ];

      final bytes = excelService.encodeExcel(items);
      final fromBytes = excelService.importExcelBytes(bytes);

      expect(fromBytes.length, equals(2));
      expect(fromBytes[0].stt, equals(1));
      expect(fromBytes[0].name, equals('Amoxicillin 500mg'));
      expect(fromBytes[0].brand, equals(''));
      expect(fromBytes[0].quyCach, equals('Lọ 100 viên'));
      expect(fromBytes[0].quantity, equals(3));

      expect(fromBytes[1].stt, equals(2));
      expect(fromBytes[1].name, equals('Paracetamol 500mg'));
      expect(fromBytes[1].brand, equals(''));
      expect(fromBytes[1].quyCach, equals('Hộp 10 vỉ'));
      expect(fromBytes[1].quantity, equals(12));

      final filePath = '${tempDir.path}/roundtrip.xlsx';
      await excelService.generateExcel(items, filePath);
      final fromFile = await excelService.importExcel(filePath);
      expect(fromFile, equals(fromBytes));
    });

    test('importExcelBytes tolerates trailing empty header cells on 4-column workbooks', () {
      final excel = Excel.createExcel();
      final sheet = excel['Sheet1'];
      const headers = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng'];
      for (int c = 0; c < headers.length; c++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
            TextCellValue(headers[c]);
      }
      // Add trailing blank cells at column indices 4 and 5
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 0)).value =
          TextCellValue('');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 0)).value =
          TextCellValue('   ');

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value = IntCellValue(1);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1)).value =
          TextCellValue('Panadol Extra');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1)).value =
          TextCellValue('Hộp 12 vỉ');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1)).value = IntCellValue(7);

      final bytes = Uint8List.fromList(excel.save()!);
      final imported = excelService.importExcelBytes(bytes);

      expect(imported.length, equals(1));
      expect(imported[0].stt, equals(1));
      expect(imported[0].name, equals('Panadol Extra'));
      expect(imported[0].brand, equals(''));
      expect(imported[0].quyCach, equals('Hộp 12 vỉ'));
      expect(imported[0].quantity, equals(7));
    });

    test('importExcelBytes preserves legacy 5-column workbooks and normalizes An Thiên brand', () {
      final excel = Excel.createExcel();
      final sheet = excel['Sheet1'];
      const headers = ['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng'];
      for (int c = 0; c < headers.length; c++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
            TextCellValue(headers[c]);
      }

      // Row 1: An Thiên long brand name -> normalized to 'An Thiên'
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value = IntCellValue(1);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1)).value =
          TextCellValue('Izac Syrup');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1)).value =
          TextCellValue('Dược phẩm An Thiên (A.T PHARMA CORP)');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1)).value =
          TextCellValue('Chai 60ml');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 1)).value = IntCellValue(3);

      // Row 2: Standard brand preserved
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2)).value = IntCellValue(2);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 2)).value =
          TextCellValue('Efferalgan 500mg');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 2)).value =
          TextCellValue('UPSA');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 2)).value =
          TextCellValue('Hộp 16 viên');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 2)).value = IntCellValue(8);

      final bytes = Uint8List.fromList(excel.save()!);
      final imported = excelService.importExcelBytes(bytes);

      expect(imported.length, equals(2));
      expect(imported[0].brand, equals('An Thiên'));
      expect(imported[0].name, equals('Izac Syrup'));
      expect(imported[0].quyCach, equals('Chai 60ml'));
      expect(imported[0].quantity, equals(3));

      expect(imported[1].brand, equals('UPSA'));
      expect(imported[1].name, equals('Efferalgan 500mg'));
      expect(imported[1].quyCach, equals('Hộp 16 viên'));
      expect(imported[1].quantity, equals(8));
    });

    test('importExcelBytes throws descriptive exceptions on invalid inputs', () {
      // 1. Empty sheet (no rows)
      final emptyExcel = Excel.createExcel();
      final emptyBytes = Uint8List.fromList(emptyExcel.save()!);
      expect(
        () => excelService.importExcelBytes(emptyBytes),
        throwsA(isA<Exception>()),
      );

      // 2. Invalid header names
      final badHeaderExcel = Excel.createExcel();
      final badHeaderSheet = badHeaderExcel['Sheet1'];
      badHeaderSheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).value =
          TextCellValue('Wrong');
      badHeaderSheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 0)).value =
          TextCellValue('Header');
      badHeaderSheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 0)).value =
          TextCellValue('Cols');
      badHeaderSheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 0)).value =
          TextCellValue('Here');
      final badHeaderBytes = Uint8List.fromList(badHeaderExcel.save()!);
      expect(
        () => excelService.importExcelBytes(badHeaderBytes),
        throwsA(isA<Exception>()),
      );

      // 3. Non-integer STT
      final badSttExcel = Excel.createExcel();
      final badSttSheet = badSttExcel['Sheet1'];
      const headers = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng'];
      for (int c = 0; c < headers.length; c++) {
        badSttSheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
            TextCellValue(headers[c]);
      }
      badSttSheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
          TextCellValue('abc');
      badSttSheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1)).value =
          TextCellValue('Drug A');
      badSttSheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1)).value =
          TextCellValue('Box');
      badSttSheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1)).value =
          IntCellValue(5);
      final badSttBytes = Uint8List.fromList(badSttExcel.save()!);
      expect(
        () => excelService.importExcelBytes(badSttBytes),
        throwsA(isA<Exception>()),
      );

      // 4. Quantity < 1
      final badQtyExcel = Excel.createExcel();
      final badQtySheet = badQtyExcel['Sheet1'];
      for (int c = 0; c < headers.length; c++) {
        badQtySheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
            TextCellValue(headers[c]);
      }
      badQtySheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
          IntCellValue(1);
      badQtySheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1)).value =
          TextCellValue('Drug A');
      badQtySheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1)).value =
          TextCellValue('Box');
      badQtySheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1)).value =
          IntCellValue(0);
      final badQtyBytes = Uint8List.fromList(badQtyExcel.save()!);
      expect(
        () => excelService.importExcelBytes(badQtyBytes),
        throwsA(isA<Exception>()),
      );
    });
  });
}
