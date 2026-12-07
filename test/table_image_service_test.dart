import 'dart:typed_data';

import 'package:drugs_maker/models/drug_item.dart';
import 'package:drugs_maker/services/table_image_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TableImageService', () {
    late TableImageService service;

    setUp(() {
      service = TableImageService();
    });

    test(
      'encodes valid JPEG with white margin, #E2E8F0 header band, and black All Borders',
      () async {
        final unsortedItems = [
          DrugItem(
            stt: 99,
            name: 'Paracetamol 500mg Dược Hậu Giang',
            brand: 'DHG Pharma',
            quyCach: 'Hộp 10 vỉ x 10 viên',
            quantity: 12,
          ),
          DrugItem(
            stt: 5,
            name: 'Đông trùng hạ thảo Thiên Phúc',
            brand: 'Thiên Phúc',
            quyCach: 'Hộp 60 viên nang cứng',
            quantity: 3,
          ),
          DrugItem(
            stt: 1,
            name: 'Amoxicillin 500mg Imexpharm Kháng Sinh Phổ Rộng',
            brand: 'Imexpharm',
            quyCach: 'Lọ 100 viên',
            quantity: 7,
          ),
        ];

        final Uint8List jpgBytes = await service.encodeTableToJpg(
          unsortedItems,
          pixelRatio: 2.0,
          quality: 94,
        );

        // JPEG SOI (FF D8 FF) and EOI (FF D9)
        expect(jpgBytes.length, greaterThan(100));
        expect(jpgBytes[0], equals(0xFF));
        expect(jpgBytes[1], equals(0xD8));
        expect(jpgBytes[2], equals(0xFF));
        expect(jpgBytes[jpgBytes.length - 2], equals(0xFF));
        expect(jpgBytes[jpgBytes.length - 1], equals(0xD9));

        final decoded = img.decodeJpg(jpgBytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, greaterThan(0));
        expect(decoded.height, greaterThan(0));

        // Sample white outer margin pixels (at pixelRatio 2.0, margin is 32px)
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

        // Sample header background fill (#E2E8F0 -> 226, 232, 240) inside top-left padding
        final headerPixel = decoded.getPixel(40, 40);
        expect(headerPixel.r, inInclusiveRange(215, 240));
        expect(headerPixel.g, inInclusiveRange(220, 245));
        expect(headerPixel.b, inInclusiveRange(228, 250));

        // Verify outer + internal vertical column borders along header top padding (y = 40)
        // Expected: left outer + 3 internal dividers + right outer = 5 border crossings
        final verticalBorderCrossings = _countDarkRunsAlongHorizontalLine(
          decoded,
          y: 40,
          startX: 28,
          endX: decoded.width - 29,
        );
        expect(verticalBorderCrossings, equals(5));

        // Verify outer + internal horizontal row borders along col 0 left padding (x = 40)
        // Expected: top outer + header/row1 + row1/row2 + row2/row3 + bottom outer = 5 crossings
        final horizontalBorderCrossings = _countDarkRunsAlongVerticalLine(
          decoded,
          x: 40,
          startY: 28,
          endY: decoded.height - 29,
        );
        expect(horizontalBorderCrossings, equals(unsortedItems.length + 2));
      },
    );

    test('grows vertically for more rows and multi-line wrapped drug names', () async {
      final twoRows = List<DrugItem>.generate(
        2,
        (i) => DrugItem(
          stt: i + 1,
          name: 'Thuốc $i',
          brand: 'Brand',
          quyCach: 'Hộp 10 viên',
          quantity: i + 1,
        ),
      );
      final sixRows = List<DrugItem>.generate(
        6,
        (i) => DrugItem(
          stt: i + 1,
          name: 'Thuốc $i',
          brand: 'Brand',
          quyCach: 'Hộp 10 viên',
          quantity: i + 1,
        ),
      );

      final twoRowImg = img.decodeJpg(await service.encodeTableToJpg(twoRows))!;
      final sixRowImg = img.decodeJpg(await service.encodeTableToJpg(sixRows))!;
      expect(sixRowImg.height, greaterThan(twoRowImg.height));

      final shortNameItem = [
        DrugItem(
          stt: 1,
          name: 'Paracetamol',
          brand: 'DHG',
          quyCach: 'Hộp 10 viên',
          quantity: 1,
        ),
      ];
      final longNameItem = [
        DrugItem(
          stt: 1,
          name: 'Viên uống bổ sung Vitamin tổng hợp khoáng chất thiết yếu hỗ trợ tăng cường sức đề kháng và phục hồi thể lực cho người lớn tuổi mỗi ngày',
          brand: 'DHG',
          quyCach: 'Hộp 10 viên',
          quantity: 1,
        ),
      ];

      final shortImg = img.decodeJpg(await service.encodeTableToJpg(shortNameItem))!;
      final longImg = img.decodeJpg(await service.encodeTableToJpg(longNameItem))!;
      expect(longImg.height, greaterThan(shortImg.height));
    });

    test('clamps tall 250-row table within maxImageDimensionPx (8192)', () async {
      final manyItems = List<DrugItem>.generate(
        250,
        (i) => DrugItem(
          stt: i + 1,
          name: 'Thuốc điều trị số ${i + 1} hàm lượng 500mg',
          brand: 'Nhà sản xuất ${i + 1}',
          quyCach: 'Hộp 3 vỉ x 10 viên',
          quantity: (i % 20) + 1,
        ),
      );

      final jpgBytes = await service.encodeTableToJpg(
        manyItems,
        pixelRatio: 2.0,
        quality: 85,
      );

      final decoded = img.decodeJpg(jpgBytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, lessThanOrEqualTo(TableImageService.maxImageDimensionPx));
      expect(decoded.height, lessThanOrEqualTo(TableImageService.maxImageDimensionPx));
    });

    test('throws ArgumentError for invalid inputs', () async {
      final validItems = [
        DrugItem(
          stt: 1,
          name: 'Paracetamol 500mg',
          brand: 'DHG',
          quyCach: 'Hộp 10 viên',
          quantity: 1,
        ),
      ];

      await expectLater(
        service.encodeTableToJpg(const []),
        throwsArgumentError,
      );
      await expectLater(
        service.encodeTableToJpg(validItems, pixelRatio: 0),
        throwsArgumentError,
      );
      await expectLater(
        service.encodeTableToJpg(validItems, pixelRatio: -1.5),
        throwsArgumentError,
      );
      await expectLater(
        service.encodeTableToJpg(validItems, quality: 0),
        throwsArgumentError,
      );
      await expectLater(
        service.encodeTableToJpg(validItems, quality: 101),
        throwsArgumentError,
      );
    });
  });
}
