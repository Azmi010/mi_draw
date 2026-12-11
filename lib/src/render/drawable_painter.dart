import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/model/element_enums.dart';
import '../core/model/excalidraw_element.dart';
import '../core/rough/excalidraw_rough_adapter.dart';
import '../core/rough/rough_types.dart';
import 'path_conversion.dart';

final Paint _reusablePaint = Paint()..isAntiAlias = true;
final Map<String, Color> _parsedColorCache = <String, Color>{};

/// Paints rough.js [drawable] with style from [element].
void paintDrawable(
  Canvas canvas,
  Drawable drawable,
  ExcalidrawElement element, {
  String? fillColor,
  List<ui.Path>? cachedPaths,
}) {
  final paths = cachedPaths ?? drawableToPaths(drawable);
  final dashPattern = getStrokeLineDash(
    element.strokeStyle,
    element.strokeWidth,
  );
  final opacityFactor = element.opacity.clamp(0, 100) / 100.0;
  for (var i = 0; i < drawable.sets.length; i++) {
    final set = drawable.sets[i];
    final paint = _reusablePaint;
    var pathToDraw = paths[i];
    switch (set.type) {
      case OpSetType.path:
        paint
          ..color = _color(element.strokeColor)
          ..style = PaintingStyle.stroke
          ..strokeWidth = element.strokeStyle != StrokeStyle.solid
              ? element.strokeWidth + 0.5
              : element.strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        if (dashPattern.isNotEmpty) {
          pathToDraw = _dashPath(pathToDraw, dashPattern);
        }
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
    paint.color = paint.color.withValues(alpha: paint.color.a * opacityFactor);
    canvas.drawPath(pathToDraw, paint);
  }
}

ui.Path _dashPath(ui.Path source, List<double> dashArray) {
  if (dashArray.isEmpty) {
    return source;
  }
  final dash = dashArray[0];
  final gap = dashArray.length > 1 ? dashArray[1] : dash;
  if (dash <= 0 || gap <= 0) {
    return source;
  }
  final result = ui.Path();
  for (final metric in source.computeMetrics()) {
    var distance = 0.0;
    while (distance < metric.length) {
      final end = math.min(distance + dash, metric.length);
      result.addPath(metric.extractPath(distance, end), ui.Offset.zero);
      distance += dash + gap;
    }
  }
  return result;
}

Color _color(String value) {
  final cached = _parsedColorCache[value];
  if (cached != null) {
    return cached;
  }
  final hex = value.startsWith('#') ? value.substring(1) : value;
  final parsed = int.tryParse(hex, radix: 16);
  final color = parsed == null
      ? Colors.transparent
      : Color((hex.length == 6 ? 0xff000000 : 0) | parsed);
  if (_parsedColorCache.length >= 128) {
    _parsedColorCache.clear();
  }
  _parsedColorCache[value] = color;
  return color;
}
