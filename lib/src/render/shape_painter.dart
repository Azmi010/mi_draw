import 'package:material_ui/material_ui.dart';

import '../core/model/excalidraw_element.dart';
import '../core/model/shape_elements.dart';
import '../core/rough/excalidraw_rough_adapter.dart';
import 'drawable_painter.dart';
import 'element_transform.dart';
import 'shape_cache.dart';
import 'z_order.dart';

/// Paints rectangle, ellipse, and diamond elements in scene coordinates.
class ShapePainter extends CustomPainter {
  /// Creates a painter for [elements].
  ShapePainter(this.elements, {ShapeCache? cache})
    : cache = cache ?? ShapeCache.shared;

  /// Elements to paint in list order.
  final List<ExcalidrawElement> elements;

  /// Cache for generated paths.
  final ShapeCache cache;

  /// Paints a single shape [element] onto [canvas] using [cache].
  static void paintElement(
    Canvas canvas,
    ExcalidrawElement element,
    ShapeCache cache,
  ) {
    if (element.isDeleted ||
        (element is! ExcalidrawRectangleElement &&
            element is! ExcalidrawEllipseElement &&
            element is! ExcalidrawDiamondElement)) {
      return;
    }
    saveElementTransform(canvas, element);
    final entry = cache.drawablesFor(
      element,
      () => generateElementDrawables(element),
    );
    for (var i = 0; i < entry.drawables.length; i++) {
      paintDrawable(
        canvas,
        entry.drawables[i],
        element,
        cachedPaths: entry.paths[i],
      );
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final element in elementsInZOrder(elements)) {
      paintElement(canvas, element, cache);
    }
  }

  @override
  bool shouldRepaint(ShapePainter oldDelegate) =>
      !identical(elements, oldDelegate.elements) ||
      !identical(cache, oldDelegate.cache);
}
