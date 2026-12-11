import 'package:material_ui/material_ui.dart';

import '../core/model/linear_elements.dart';
import '../core/rough/excalidraw_rough_adapter.dart';
import 'drawable_painter.dart';
import 'element_transform.dart';
import 'shape_cache.dart';
import 'z_order.dart';

/// Paints line and arrow elements in scene coordinates.
class LinearPainter extends CustomPainter {
  /// Creates a painter for [elements].
  LinearPainter(this.elements, {ShapeCache? cache})
    : cache = cache ?? ShapeCache.shared;

  /// Linear elements to paint in list order.
  final List<ExcalidrawLinearElement> elements;

  /// Cache for generated paths.
  final ShapeCache cache;

  /// Paints a single linear [element] onto [canvas] using [cache].
  static void paintElement(
    Canvas canvas,
    ExcalidrawLinearElement element,
    ShapeCache cache,
  ) {
    if (element.isDeleted) {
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
        fillColor: element.strokeColor,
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
  bool shouldRepaint(LinearPainter oldDelegate) =>
      !identical(elements, oldDelegate.elements) ||
      !identical(cache, oldDelegate.cache);
}
