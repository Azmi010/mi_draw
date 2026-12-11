import 'package:material_ui/material_ui.dart';

import '../core/freehand/excalidraw_freehand.dart';
import '../core/model/special_elements.dart';
import 'element_transform.dart';
import 'path_conversion.dart';
import 'shape_cache.dart';
import 'z_order.dart';

/// Paints freehand elements in scene coordinates.
class FreeDrawPainter extends CustomPainter {
  /// Creates a painter for [elements].
  FreeDrawPainter(this.elements, {ShapeCache? cache})
    : cache = cache ?? ShapeCache.shared;

  /// Freehand elements to paint in list order.
  final List<ExcalidrawFreedrawElement> elements;

  /// Cache for generated paths.
  final ShapeCache cache;

  /// Paints a single freedraw [element] onto [canvas] using [cache].
  static void paintElement(
    Canvas canvas,
    ExcalidrawFreedrawElement element,
    ShapeCache cache,
  ) {
    if (element.isDeleted || element.points.isEmpty) {
      return;
    }
    final path = cache.pathFor(element, () {
      final outline = getFreeDrawOutline(element);
      if (outline.isEmpty) return Path();
      return svgPathToPath(getFreeDrawSvgPath(outline));
    });
    if (path.getBounds().isEmpty) {
      return;
    }
    saveElementTransform(canvas, element);
    canvas
      ..drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.fill
          ..color = _parseFreedrawColor(element.strokeColor)
              .withValues(alpha: element.opacity.clamp(0, 100) / 100),
      )
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final element in elementsInZOrder(elements)) {
      paintElement(canvas, element, cache);
    }
  }

  static Color _parseFreedrawColor(String value) {
    final hex = value.startsWith('#') ? value.substring(1) : value;
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) return Colors.transparent;
    return Color((hex.length == 6 ? 0xff000000 : 0) | parsed);
  }

  @override
  bool shouldRepaint(FreeDrawPainter oldDelegate) =>
      !identical(elements, oldDelegate.elements);
}
