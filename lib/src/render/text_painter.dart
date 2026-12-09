import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:material_ui/material_ui.dart' as ui show TextAlign;

import '../core/model/element_enums.dart' as model;
import '../core/model/special_elements.dart';
import 'excalidraw_font.dart';
import 'z_order.dart';

/// Measures updated `(x, width, height)` for [element] with [text], preserving
/// center/right alignment anchors when `autoResize` is `true`.
({double x, double width, double height}) measureExcalidrawTextBounds(
  ExcalidrawTextElement element,
  String text, {
  Color color = const Color(0xff1e1e1e),
}) {
  final effectiveText = text.isEmpty ? ' ' : text;
  final maxWidth = !element.autoResize && element.width > 0
      ? math.max(12, element.width).toDouble()
      : double.infinity;
  final painter = TextPainter(
    text: TextSpan(
      text: effectiveText,
      style: excalidrawFontStyle(element.fontFamily).copyWith(
        color: color,
        fontSize: element.fontSize,
        height: element.lineHeight,
        leadingDistribution: TextLeadingDistribution.even,
      ),
    ),
    textAlign: _textAlign(element.textAlign),
    textDirection: TextDirection.ltr,
    strutStyle: StrutStyle.disabled,
  )..layout(minWidth: 0, maxWidth: maxWidth);

  final explicitLines = '\n'.allMatches(text).length + 1;
  final wrappedLines = painter.computeLineMetrics().length;
  final lineCount = element.autoResize
      ? explicitLines
      : math.max(explicitLines, wrappedLines);
  final unscaledLineHeight = element.fontSize * element.lineHeight;
  final newHeight = math.max(
    unscaledLineHeight,
    lineCount * unscaledLineHeight,
  );

  final rawWidth = painter.width;
  painter.dispose();

  final newWidth = element.autoResize
      ? math.max(12, rawWidth).toDouble()
      : math.max(12, element.width).toDouble();

  final deltaW = newWidth - element.width;
  final newX = switch (element.textAlign) {
    model.TextAlign.center => element.x - deltaW / 2,
    model.TextAlign.right => element.x - deltaW,
    model.TextAlign.left => element.x,
  };

  return (x: newX, width: newWidth, height: newHeight);
}

/// Paints Excalidraw text using stored element bounds.
class ExcalidrawTextPainter extends CustomPainter {
  /// Creates a painter for [elements].
  const ExcalidrawTextPainter(this.elements);

  /// Text elements to paint in list order.
  final List<ExcalidrawTextElement> elements;

  @override
  void paint(Canvas canvas, Size size) {
    for (final element in elementsInZOrder(elements)) {
      if (element.isDeleted || element.text.isEmpty) continue;

      final autoResize = element.autoResize;
      final painter =
          TextPainter(
            text: TextSpan(
              text: element.text,
              style: excalidrawFontStyle(element.fontFamily).copyWith(
                color: _textColor(element.strokeColor, element.opacity),
                fontSize: element.fontSize,
                height: element.lineHeight,
              ),
            ),
            textAlign: _textAlign(element.textAlign),
            textDirection: TextDirection.ltr,
          )..layout(
            minWidth: !autoResize && element.width > 0 ? element.width : 0,
            maxWidth: !autoResize && element.width > 0
                ? element.width
                : double.infinity,
          );

      final lines = painter.computeLineMetrics().length;
      final textHeight = lines * element.fontSize * element.lineHeight;
      final horizontalOffset = autoResize && element.width > 0
          ? switch (element.textAlign) {
              model.TextAlign.left => 0.0,
              model.TextAlign.center => (element.width - painter.width) / 2,
              model.TextAlign.right => element.width - painter.width,
            }
          : 0.0;
      final verticalOffset = element.verticalAlign == model.VerticalAlign.middle
          ? (element.height - textHeight) / 2
          : element.verticalAlign == model.VerticalAlign.bottom
          ? element.height - textHeight
          : 0.0;

      canvas
        ..save()
        ..translate(
          element.x + element.width / 2,
          element.y + element.height / 2,
        )
        ..rotate(element.angle)
        ..translate(-element.width / 2, -element.height / 2);
      if (!autoResize && element.width > 0 && element.height > 0) {
        canvas.clipRect(Rect.fromLTWH(0, 0, element.width, element.height));
      }
      painter.paint(canvas, Offset(horizontalOffset, verticalOffset));
      canvas.restore();
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(ExcalidrawTextPainter oldDelegate) =>
      !identical(elements, oldDelegate.elements);
}

ui.TextAlign _textAlign(model.TextAlign value) => switch (value) {
  model.TextAlign.left => ui.TextAlign.left,
  model.TextAlign.center => ui.TextAlign.center,
  model.TextAlign.right => ui.TextAlign.right,
};

Color _textColor(String value, int opacity) {
  final hex = value.startsWith('#') ? value.substring(1) : value;
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return Colors.transparent;
  final color = Color((hex.length == 6 ? 0xff000000 : 0) | parsed);
  return color.withValues(alpha: color.a * opacity / 100);
}
