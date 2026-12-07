import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

import '../models/drug_item.dart';

class _JpgEncodePayload {
  const _JpgEncodePayload({
    required this.width,
    required this.height,
    required this.rgbaBytes,
    required this.quality,
  });

  final int width;
  final int height;
  final Uint8List rgbaBytes;
  final int quality;
}

Uint8List _encodeRgbaToJpg(_JpgEncodePayload payload) {
  final decoded = img.Image.fromBytes(
    width: payload.width,
    height: payload.height,
    bytes: payload.rgbaBytes.buffer,
    bytesOffset: payload.rgbaBytes.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(img.encodeJpg(decoded, quality: payload.quality));
}

class _ColumnBounds {
  const _ColumnBounds({required this.minWidth, required this.maxWidth});

  final double minWidth;
  final double maxWidth;
}

class _TableLayout {
  const _TableLayout({
    required this.colWidths,
    required this.rowHeights,
    required this.cellPainters,
    required this.tableWidth,
    required this.tableHeight,
  });

  final List<double> colWidths;
  final List<double> rowHeights;
  final List<List<TextPainter>> cellPainters;
  final double tableWidth;
  final double tableHeight;

  void dispose() {
    for (final row in cellPainters) {
      for (final painter in row) {
        painter.dispose();
      }
    }
  }
}

/// Renders a [List<DrugItem>] offscreen into a 4-column JPG table image.
class TableImageService {
  static const int maxImageDimensionPx = 8192;

  static const List<String> _headers = [
    'STT',
    'Tên thuốc',
    'Quy cách',
    'Số lượng',
  ];

  static const List<_ColumnBounds> _columnBounds = [
    _ColumnBounds(minWidth: 64.0, maxWidth: 96.0),
    _ColumnBounds(minWidth: 200.0, maxWidth: 420.0),
    _ColumnBounds(minWidth: 140.0, maxWidth: 260.0),
    _ColumnBounds(minWidth: 96.0, maxWidth: 130.0),
  ];

  static const double _outerMargin = 16.0;
  static const double _horizontalPadding = 12.0;
  static const double _verticalPadding = 10.0;
  static const double _minHeaderHeight = 40.0;
  static const double _minDataRowHeight = 36.0;

  static const Color _canvasBgColor = Color(0xFFFFFFFF);
  static const Color _headerBgColor = Color(0xFFE2E8F0);
  static const Color _headerTextColor = Color(0xFF1A202C);
  static const Color _dataTextColor = Color(0xFF000000);
  static const Color _borderColor = Color(0xFF000000);

  static const TextStyle _headerTextStyle = TextStyle(
    color: _headerTextColor,
    fontSize: 15.0,
    fontWeight: FontWeight.bold,
  );

  static const TextStyle _dataTextStyle = TextStyle(
    color: _dataTextColor,
    fontSize: 14.0,
    fontWeight: FontWeight.normal,
  );

  /// Encodes [items] into a crisp 4-column JPG image (`Uint8List`).
  Future<Uint8List> encodeTableToJpg(
    List<DrugItem> items, {
    double pixelRatio = 2.0,
    int quality = 94,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError.value(
        items.length,
        'items',
        'Cannot encode an empty drug list to JPG.',
      );
    }
    if (!pixelRatio.isFinite || pixelRatio <= 0) {
      throw ArgumentError.value(
        pixelRatio,
        'pixelRatio',
        'pixelRatio must be a finite number greater than 0.',
      );
    }
    if (quality < 1 || quality > 100) {
      throw ArgumentError.value(
        quality,
        'quality',
        'quality must be between 1 and 100 inclusive.',
      );
    }

    final sortedItems = DrugItem.sortAndReindex(items);
    final rows = <List<String>>[
      _headers,
      for (final item in sortedItems)
        [
          item.stt.toString(),
          item.name,
          item.quyCach,
          item.quantity.toString(),
        ],
    ];

    final colWidths = _measureColumnWidths(rows);
    final layout = _layoutCellGrid(rows, colWidths);

    ui.Picture? picture;
    ui.Image? uiImage;

    try {
      final logicalWidth = layout.tableWidth + (_outerMargin * 2);
      final logicalHeight = layout.tableHeight + (_outerMargin * 2);

      // Clamp scale so neither texture dimension exceeds GPU/Skia limits.
      final maxScaleByWidth = maxImageDimensionPx / logicalWidth;
      final maxScaleByHeight = maxImageDimensionPx / logicalHeight;
      final effectiveScale = math.min(
        pixelRatio,
        math.min(maxScaleByWidth, maxScaleByHeight),
      );

      final pixelWidth = (logicalWidth * effectiveScale)
          .round()
          .clamp(1, maxImageDimensionPx);
      final pixelHeight = (logicalHeight * effectiveScale)
          .round()
          .clamp(1, maxImageDimensionPx);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(effectiveScale);

      _paintTable(
        canvas: canvas,
        layout: layout,
        logicalWidth: logicalWidth,
        logicalHeight: logicalHeight,
      );

      picture = recorder.endRecording();
      uiImage = await picture.toImage(pixelWidth, pixelHeight);
      final byteData = await uiImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) {
        throw StateError('Failed to extract rawRgba bytes from rendered image.');
      }

      final rgbaBytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );

      return await compute(
        _encodeRgbaToJpg,
        _JpgEncodePayload(
          width: pixelWidth,
          height: pixelHeight,
          rgbaBytes: rgbaBytes,
          quality: quality,
        ),
      );
    } finally {
      layout.dispose();
      uiImage?.dispose();
      picture?.dispose();
    }
  }

  List<double> _measureColumnWidths(List<List<String>> rows) {
    final widths = List<double>.generate(
      _columnBounds.length,
      (col) => _columnBounds[col].minWidth,
    );

    for (int rowIdx = 0; rowIdx < rows.length; rowIdx++) {
      final style = rowIdx == 0 ? _headerTextStyle : _dataTextStyle;
      final row = rows[rowIdx];

      for (int colIdx = 0; colIdx < _columnBounds.length; colIdx++) {
        final painter = TextPainter(
          text: TextSpan(text: row[colIdx], style: style),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: double.infinity);

        final desiredWidth = painter.width + (_horizontalPadding * 2);
        painter.dispose();

        if (desiredWidth > widths[colIdx]) {
          widths[colIdx] = desiredWidth;
        }
      }
    }

    for (int colIdx = 0; colIdx < _columnBounds.length; colIdx++) {
      final bounds = _columnBounds[colIdx];
      widths[colIdx] = widths[colIdx].clamp(bounds.minWidth, bounds.maxWidth);
    }

    return widths;
  }

  _TableLayout _layoutCellGrid(
    List<List<String>> rows,
    List<double> colWidths,
  ) {
    final rowHeights = <double>[];
    final cellPainters = <List<TextPainter>>[];

    for (int rowIdx = 0; rowIdx < rows.length; rowIdx++) {
      final isHeader = rowIdx == 0;
      final style = isHeader ? _headerTextStyle : _dataTextStyle;
      final minHeight = isHeader ? _minHeaderHeight : _minDataRowHeight;
      final row = rows[rowIdx];

      final paintersForRow = <TextPainter>[];
      double maxTextHeight = 0.0;

      for (int colIdx = 0; colIdx < colWidths.length; colIdx++) {
        final contentWidth = math.max(
          1.0,
          colWidths[colIdx] - (_horizontalPadding * 2),
        );
        final align = _cellTextAlign(isHeader: isHeader, colIdx: colIdx);

        final painter = TextPainter(
          text: TextSpan(text: row[colIdx], style: style),
          textAlign: align,
          textDirection: TextDirection.ltr,
        )..layout(minWidth: contentWidth, maxWidth: contentWidth);

        paintersForRow.add(painter);
        if (painter.height > maxTextHeight) {
          maxTextHeight = painter.height;
        }
      }

      cellPainters.add(paintersForRow);
      rowHeights.add(
        math.max(minHeight, maxTextHeight + (_verticalPadding * 2)),
      );
    }

    final tableWidth = colWidths.fold<double>(0.0, (sum, w) => sum + w);
    final tableHeight = rowHeights.fold<double>(0.0, (sum, h) => sum + h);

    return _TableLayout(
      colWidths: colWidths,
      rowHeights: rowHeights,
      cellPainters: cellPainters,
      tableWidth: tableWidth,
      tableHeight: tableHeight,
    );
  }

  TextAlign _cellTextAlign({required bool isHeader, required int colIdx}) {
    if (isHeader || colIdx == 0 || colIdx == 3) {
      return TextAlign.center;
    }
    return TextAlign.left;
  }

  void _paintTable({
    required Canvas canvas,
    required _TableLayout layout,
    required double logicalWidth,
    required double logicalHeight,
  }) {
    // 1. Opaque white canvas background
    final bgPaint = Paint()..color = _canvasBgColor;
    canvas.drawRect(Rect.fromLTWH(0, 0, logicalWidth, logicalHeight), bgPaint);

    // 2. Slate-gray header row fill
    final headerRect = Rect.fromLTWH(
      _outerMargin,
      _outerMargin,
      layout.tableWidth,
      layout.rowHeights.first,
    );
    final headerPaint = Paint()..color = _headerBgColor;
    canvas.drawRect(headerRect, headerPaint);

    // 3. Vertically centered cell text
    double currentY = _outerMargin;
    for (int rowIdx = 0; rowIdx < layout.cellPainters.length; rowIdx++) {
      final rowHeight = layout.rowHeights[rowIdx];
      final painters = layout.cellPainters[rowIdx];

      double currentX = _outerMargin;
      for (int colIdx = 0; colIdx < painters.length; colIdx++) {
        final colWidth = layout.colWidths[colIdx];
        final painter = painters[colIdx];
        final textOffset = Offset(
          currentX + _horizontalPadding,
          currentY + (rowHeight - painter.height) / 2.0,
        );
        painter.paint(canvas, textOffset);
        currentX += colWidth;
      }

      currentY += rowHeight;
    }

    // 4. Crisp 1.0 logical px solid black All Borders
    final borderPaint = Paint()
      ..color = _borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..isAntiAlias = false;

    final tableRect = Rect.fromLTWH(
      _outerMargin,
      _outerMargin,
      layout.tableWidth,
      layout.tableHeight,
    );
    canvas.drawRect(tableRect, borderPaint);

    // Internal vertical column dividers
    double colX = _outerMargin;
    for (int colIdx = 0; colIdx < layout.colWidths.length - 1; colIdx++) {
      colX += layout.colWidths[colIdx];
      canvas.drawLine(
        Offset(colX, _outerMargin),
        Offset(colX, _outerMargin + layout.tableHeight),
        borderPaint,
      );
    }

    // Internal horizontal row dividers
    double rowY = _outerMargin;
    for (int rowIdx = 0; rowIdx < layout.rowHeights.length - 1; rowIdx++) {
      rowY += layout.rowHeights[rowIdx];
      canvas.drawLine(
        Offset(_outerMargin, rowY),
        Offset(_outerMargin + layout.tableWidth, rowY),
        borderPaint,
      );
    }
  }
}
