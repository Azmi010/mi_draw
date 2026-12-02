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

  @override
  void paint(Canvas canvas, Size size) {
    for (final element in elementsInZOrder(elements)) {
      if (element.isDeleted) continue;
      saveElementTransform(canvas, element);
      final drawables = generateElementDrawables(element);
      final paths = cache.pathsFor(element, () => drawables);
      for (var i = 0; i < drawables.length; i++) {
        paintDrawable(
          canvas,
          drawables[i],
          element,
          fillColor: element.strokeColor,
          cachedPaths: paths[i],
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(LinearPainter oldDelegate) =>
      !identical(elements, oldDelegate.elements) ||
      !identical(cache, oldDelegate.cache);
}
