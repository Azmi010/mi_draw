import 'package:material_ui/material_ui.dart';

import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/model/app_state.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/linear_elements.dart';
import '../core/model/scene.dart';
import '../core/model/shape_elements.dart';
import '../core/model/special_elements.dart';
import 'free_draw_painter.dart';
import 'image_painter.dart';
import 'linear_painter.dart';
import 'shape_cache.dart';
import 'shape_painter.dart';
import 'text_painter.dart';
import 'z_order.dart';

/// Paints supported scene elements in Excalidraw z-order.
class ScenePainter extends CustomPainter {
  /// Creates a painter for [scene].
  factory ScenePainter(
    Scene scene, {
    DecodedImageCache? cache,
    ShapeCache? shapeCache,
  }) {
    final repaint = _SceneRepaintNotifier();
    return ScenePainter._(
      scene,
      cache ?? DecodedImageCache.shared,
      shapeCache ?? ShapeCache.shared,
      repaint,
    );
  }

  ScenePainter._(this.scene, this.cache, this.shapeCache, this._repaint)
    : super(repaint: _repaint);

  /// Scene to paint.
  final Scene scene;

  /// Cache for decoded images.
  final DecodedImageCache cache;

  /// Cache for generated element paths.
  final ShapeCache shapeCache;

  final _SceneRepaintNotifier _repaint;

  @override
  void paint(Canvas canvas, Size size) {
    final appState = scene.appState;
    final isDark = appState.theme == ExcalidrawTheme.dark;
    final backgroundColor =
        _parseColor(appState.viewBackgroundColor) ??
        (isDark ? const Color(0xff121212) : Colors.white);
    canvas.drawColor(
      isDark && appState.viewBackgroundColor.toLowerCase() == '#ffffff'
          ? const Color(0xff121212)
          : backgroundColor,
      BlendMode.src,
    );
    if (appState.gridModeEnabled && appState.gridSize > 0) {
      _paintGrid(canvas, size, isDark);
    }

    final viewport = Bounds(0, 0, size.width, size.height);
    for (final element in elementsInZOrder(scene.elements)) {
      if (element.isDeleted || !_isVisible(element, viewport)) continue;
      switch (element) {
        case ExcalidrawRectangleElement() ||
            ExcalidrawEllipseElement() ||
            ExcalidrawDiamondElement():
          ShapePainter(<ExcalidrawElement>[
            element,
          ], cache: shapeCache).paint(canvas, size);
        case ExcalidrawLinearElement():
          LinearPainter(<ExcalidrawLinearElement>[
            element,
          ], cache: shapeCache).paint(canvas, size);
        case ExcalidrawFreedrawElement():
          FreeDrawPainter(<ExcalidrawFreedrawElement>[
            element,
          ], cache: shapeCache).paint(canvas, size);
        case ExcalidrawTextElement():
          ExcalidrawTextPainter(<ExcalidrawTextElement>[element])
              .paint(canvas, size);
        case ExcalidrawImageElement():
          paintExcalidrawImageElement(
            canvas,
            element,
            scene.files,
            cache,
            _repaint.imageReady,
          );
        default:
          break;
      }
    }
  }

  void _paintGrid(Canvas canvas, Size size, bool isDark) {
    final appState = scene.appState;
    final steps = appState.gridStep > 0 ? appState.gridStep : 1;
    final spacing = (appState.gridSize / steps).clamp(4.0, double.infinity);
    final majorEvery = (appState.gridSize / spacing).round().clamp(1, steps);
    final minorPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08)
      ..strokeWidth = 1;
    final majorPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.16)
      ..strokeWidth = 1;
    var i = 0;
    for (var x = 0.0; x <= size.width; i++, x += spacing) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        i % majorEvery == 0 ? majorPaint : minorPaint,
      );
    }
    i = 0;
    for (var y = 0.0; y <= size.height; i++, y += spacing) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        i % majorEvery == 0 ? majorPaint : minorPaint,
      );
    }
  }

  bool _isVisible(ExcalidrawElement element, Bounds viewport) {
    final padding =
        element.strokeWidth.abs() * 10 + element.roughness.abs() * 10;
    return getElementBounds(element).expand(padding).intersects(viewport);
  }

  @override
  bool shouldRepaint(ScenePainter oldDelegate) =>
      !identical(scene, oldDelegate.scene) ||
      !identical(cache, oldDelegate.cache) ||
      !identical(shapeCache, oldDelegate.shapeCache);
}

Color? _parseColor(String value) {
  final hex = value.startsWith('#') ? value.substring(1) : value;
  if (hex.length != 6 && hex.length != 8) return null;
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return null;
  return Color(hex.length == 6 ? 0xff000000 | parsed : parsed);
}

class _SceneRepaintNotifier extends ChangeNotifier {
  void imageReady() => notifyListeners();
}
