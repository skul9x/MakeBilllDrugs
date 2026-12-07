import 'dart:io';
import 'dart:typed_data';

import 'package:drugs_maker/models/drug_info.dart';
import 'package:drugs_maker/models/drug_item.dart';
import 'package:drugs_maker/services/dialog_service_impl.dart';
import 'package:drugs_maker/services/drug_parser.dart';
import 'package:drugs_maker/services/excel_service.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Android & Desktop Excel Export E2E Tests', () {
    late DrugParser parser;
    late ExcelService excelService;

    setUp(() {
      parser = DrugParser();
      excelService = ExcelService();
    });

    test('Full Pipeline — Android SAF Simulation', () async {
      final items = <DrugItem>[];

      final info123 = await parser.fetchAndParse('LongChau/123.html');
      _addOrUpdateDrug(items, info123, 2);

      final info456 = await parser.fetchAndParse('LongChau/456-aug.html');
      _addOrUpdateDrug(items, info456, 4);

      // Duplicate add of 123.html to verify aggregation/deduplication
      final dup123 = await parser.fetchAndParse('LongChau/123.html');
      _addOrUpdateDrug(items, dup123, 3);

      expect(items.length, equals(2));
      expect(items[0].quantity, equals(5)); // 2 + 3

      final encodedBytes = excelService.encodeExcel(items);
      expect(encodedBytes, isNotEmpty);

      const safUri =
          'content://com.android.externalstorage.documents/document/primary:Download/Danh_sach_thuoc.xlsx';
      Uint8List? capturedBytes;
      String? capturedFileName;
      FileType? capturedType;
      List<String>? capturedExtensions;
      var writeCalls = 0;

      final dialogService = DialogServiceImpl(
        isMobileOrWebCheck: () => true,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          capturedFileName = fileName;
          capturedBytes = bytes;
          capturedType = type;
          capturedExtensions = allowedExtensions;
          return safUri;
        },
        writeBytesHandler: (path, bytes) async {
          writeCalls++;
        },
      );

      final savedUri = await dialogService.saveExcelFile(bytes: encodedBytes);

      expect(savedUri, equals(safUri));
      expect(capturedFileName, equals('Danh_sach_thuoc.xlsx'));
      expect(capturedType, equals(FileType.custom));
      expect(capturedExtensions, equals(['xlsx']));
      expect(capturedBytes, isNotNull);
      expect(writeCalls, equals(0));

      // Decode captured SAF bytes and verify 4-column schema + Times New Roman 12pt
      final decoded = Excel.decodeBytes(capturedBytes!);
      expect(decoded.tables.containsKey('Sheet1'), isTrue);
      final sheet = decoded.tables['Sheet1']!;

      expect(sheet.maxColumns, equals(4));
      expect(sheet.maxRows, equals(3));

      const expectedHeaders = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng'];
      for (int col = 0; col < expectedHeaders.length; col++) {
        final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        expect((cell.value as TextCellValue).value.text, equals(expectedHeaders[col]));
        expect(cell.cellStyle?.fontFamily, equals('Times New Roman'));
        expect(cell.cellStyle?.fontSize, equals(12));
        expect(cell.cellStyle?.isBold, isTrue);
      }

      for (int row = 1; row < sheet.maxRows; row++) {
        for (int col = 0; col < 4; col++) {
          final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
          expect(cell.cellStyle?.fontFamily, equals('Times New Roman'));
          expect(cell.cellStyle?.fontSize, equals(12));
        }
      }

      for (final row in sheet.rows) {
        for (final cell in row) {
          final val = cell?.value;
          if (val is TextCellValue) {
            expect(val.value.text, isNot(contains('Thương hiệu')));
          }
        }
      }

      // Import captured bytes back and verify sorted A-Z order and empty brand
      final imported = excelService.importExcelBytes(capturedBytes!);
      expect(imported.length, equals(2));

      // "Thuốc Augmentin 1g..." sorts before "Viên nén Paracetamol Stada..."
      expect(imported[0].stt, equals(1));
      expect(imported[0].name, equals(info456.name));
      expect(imported[0].brand, equals(''));
      expect(imported[0].quyCach, equals(info456.quyCach));
      expect(imported[0].quantity, equals(4));

      expect(imported[1].stt, equals(2));
      expect(imported[1].name, equals(info123.name));
      expect(imported[1].brand, equals(''));
      expect(imported[1].quyCach, equals(info123.quyCach));
      expect(imported[1].quantity, equals(5));
    });

    test('Full Pipeline — Desktop Write & Import', () async {
      final tempDir = await Directory.systemTemp.createTemp('desktop_e2e_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final items = [
        DrugItem(
          stt: 2,
          name: 'Paracetamol 500mg',
          brand: 'DHG',
          quyCach: 'Hộp 10 vỉ x 10 viên',
          quantity: 12,
        ),
        DrugItem(
          stt: 1,
          name: 'Amoxicillin 500mg',
          brand: 'Imexpharm',
          quyCach: 'Lọ 100 viên',
          quantity: 6,
        ),
      ];

      final encodedBytes = excelService.encodeExcel(items);
      final pathWithoutExtension = '${tempDir.path}/nested/export_list';

      final dialogService = DialogServiceImpl(
        isMobileOrWebCheck: () => false,
        saveFileHandler: ({
          required String dialogTitle,
          required String fileName,
          required Uint8List bytes,
          required FileType type,
          required List<String> allowedExtensions,
        }) async {
          return pathWithoutExtension;
        },
      );

      final savedPath = await dialogService.saveExcelFile(bytes: encodedBytes);

      expect(savedPath, equals('$pathWithoutExtension.xlsx'));
      final savedFile = File(savedPath!);
      expect(await savedFile.exists(), isTrue);

      final imported = await excelService.importExcel(savedPath);
      expect(imported.length, equals(2));

      expect(imported[0].stt, equals(1));
      expect(imported[0].name, equals('Amoxicillin 500mg'));
      expect(imported[0].brand, equals(''));
      expect(imported[0].quyCach, equals('Lọ 100 viên'));
      expect(imported[0].quantity, equals(6));

      expect(imported[1].stt, equals(2));
      expect(imported[1].name, equals('Paracetamol 500mg'));
      expect(imported[1].brand, equals(''));
      expect(imported[1].quyCach, equals('Hộp 10 vỉ x 10 viên'));
      expect(imported[1].quantity, equals(12));
    });

    test('Legacy 5-Column Import to 4-Column Export Migration', () {
      // Construct a legacy 5-column workbook with 'Thương hiệu' at column 2
      final legacyExcel = Excel.createExcel();
      final sheet = legacyExcel['Sheet1'];
      const legacyHeaders = ['STT', 'Tên thuốc', 'Thương hiệu', 'Quy cách', 'Số lượng'];
      for (int col = 0; col < legacyHeaders.length; col++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0)).value =
            TextCellValue(legacyHeaders[col]);
      }

      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value = IntCellValue(1);
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1)).value =
          TextCellValue('Izac Syrup');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1)).value =
          TextCellValue('Dược phẩm An Thiên (A.T PHARMA CORP)');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1)).value =
          TextCellValue('Chai 60ml');
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 1)).value = IntCellValue(3);

      final legacyBytes = Uint8List.fromList(legacyExcel.save()!);

      // Import legacy 5-column workbook -> brand is preserved & normalized
      final importedLegacy = excelService.importExcelBytes(legacyBytes);
      expect(importedLegacy.length, equals(1));
      expect(importedLegacy[0].stt, equals(1));
      expect(importedLegacy[0].name, equals('Izac Syrup'));
      expect(importedLegacy[0].brand, equals('An Thiên'));
      expect(importedLegacy[0].quyCach, equals('Chai 60ml'));
      expect(importedLegacy[0].quantity, equals(3));

      // Re-export via 4-column encodeExcel -> 'Thương hiệu' is dropped
      final migratedBytes = excelService.encodeExcel(importedLegacy);
      final migratedWorkbook = Excel.decodeBytes(migratedBytes);
      final migratedSheet = migratedWorkbook.tables['Sheet1']!;

      expect(migratedSheet.maxColumns, equals(4));
      const fourColHeaders = ['STT', 'Tên thuốc', 'Quy cách', 'Số lượng'];
      for (int col = 0; col < fourColHeaders.length; col++) {
        final cell = migratedSheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        expect((cell.value as TextCellValue).value.text, equals(fourColHeaders[col]));
      }

      for (final row in migratedSheet.rows) {
        for (final cell in row) {
          final val = cell?.value;
          if (val is TextCellValue) {
            expect(val.value.text, isNot(contains('Thương hiệu')));
            expect(val.value.text, isNot(contains('An Thiên')));
          }
        }
      }

      final reimported = excelService.importExcelBytes(migratedBytes);
      expect(reimported.length, equals(1));
      expect(reimported[0].name, equals('Izac Syrup'));
      expect(reimported[0].brand, equals(''));
      expect(reimported[0].quyCach, equals('Chai 60ml'));
      expect(reimported[0].quantity, equals(3));
    });
  });
}
