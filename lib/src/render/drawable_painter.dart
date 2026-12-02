import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/model/excalidraw_element.dart';
import '../core/rough/rough_types.dart';
import 'path_conversion.dart';

/// Paints rough.js [drawable] with style from [element].
void paintDrawable(
  Canvas canvas,
  Drawable drawable,
  ExcalidrawElement element, {
  String? fillColor,
  List<ui.Path>? cachedPaths,
}) {
  final paths = cachedPaths ?? drawableToPaths(drawable);
  for (var i = 0; i < drawable.sets.length; i++) {
    final set = drawable.sets[i];
    final paint = Paint()..isAntiAlias = true;
    switch (set.type) {
      case OpSetType.path:
        paint
          ..color = _color(element.strokeColor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = element.strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      case OpSetType.fillPath:
        paint
          ..color = _color(fillColor ?? element.backgroundColor)
          ..style = PaintingStyle.fill;
      case OpSetType.fillSketch:
        paint
          ..color = _color(element.backgroundColor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = element.strokeWidth / 2;
    }
    paint.color = paint.color.withValues(
      alpha: paint.color.a * element.opacity.clamp(0, 100) / 100,
    );
    canvas.drawPath(paths[i], paint);
  }
}

Color _color(String value) {
  final hex = value.startsWith('#') ? value.substring(1) : value;
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return Colors.transparent;
  return Color((hex.length == 6 ? 0xff000000 : 0) | parsed);
}
