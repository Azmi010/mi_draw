import 'package:material_ui/material_ui.dart';

import '../core/frame/frames.dart';
import '../core/geometry/bounds.dart';
import '../core/geometry/viewport.dart';
import '../core/model/app_state.dart';
import '../core/model/element_flags.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/linear_elements.dart';
import '../core/model/scene.dart';
import '../core/model/shape_elements.dart';
import '../core/model/special_elements.dart';
import 'frame_painter.dart';
import 'free_draw_painter.dart';
import 'image_painter.dart';
import 'linear_painter.dart';
import 'shape_cache.dart';
import 'shape_painter.dart';
import 'text_painter.dart';

/// Paints supported scene elements in Excalidraw z-order.
class ScenePainter extends CustomPainter {
  /// Creates a painter for [scene].
  factory ScenePainter(
    Scene scene, {
    DecodedImageCache? cache,
    ShapeCache? shapeCache,
    SceneViewport? viewport,
    SceneViewport Function()? viewportProvider,
    Listenable? repaint,
    bool paintBackground = true,
    bool paintGrid = true,
    String? editingElementId,
  }) {
    final notifier = _SceneRepaintNotifier();
    final mergedRepaint = repaint == null
        ? notifier
        : Listenable.merge(<Listenable>[notifier, repaint]);
    return ScenePainter._(
      scene,
      cache ?? DecodedImageCache.shared,
      shapeCache ?? ShapeCache.shared,
      viewport,
      viewportProvider,
      paintBackground,
      paintGrid,
      editingElementId,
      notifier,
      mergedRepaint,
    );
  }

  ScenePainter._(
    this.scene,
    this.cache,
    this.shapeCache,
    this.viewport,
    this.viewportProvider,
    this.paintBackground,
    this.paintGrid,
    this.editingElementId,
    this._repaint,
    Listenable repaintListenable,
  ) : super(repaint: repaintListenable);

  /// Scene to paint.
  final Scene scene;

  /// Cache for decoded images.
  final DecodedImageCache cache;

  /// Cache for generated element paths.
  final ShapeCache shapeCache;

  /// Optional viewport override; defaults to [Scene.appState] scroll/zoom.
  final SceneViewport? viewport;

  /// Optional live viewport reader used when repainting via `repaint` without
  /// rebuilding the parent widget.
  final SceneViewport Function()? viewportProvider;

  /// Whether to fill the canvas background color before painting elements.
  final bool paintBackground;

  /// Whether to paint the background grid when `gridModeEnabled` is true.
  final bool paintGrid;

  /// Optional element ID currently being edited inline (skipped during paint).
  final String? editingElementId;

  final _SceneRepaintNotifier _repaint;

  @override
  void paint(Canvas canvas, Size size) {
    final appState = scene.appState;
    final resolvedViewport = viewportProvider?.call() ?? viewport;
    final activeViewport =
        (resolvedViewport ?? SceneViewport.fromAppState(appState)).copyWith(
          width: size.width,
          height: size.height,
        );
    final isDark = appState.theme == ExcalidrawTheme.dark;
    final backgroundColor =
        _parseColor(appState.viewBackgroundColor) ??
        (isDark ? const Color(0xff121212) : Colors.white);
    if (paintBackground) {
      canvas.drawColor(
        isDark && appState.viewBackgroundColor.toLowerCase() == '#ffffff'
            ? const Color(0xff121212)
            : backgroundColor,
        BlendMode.src,
      );
    }
    canvas
      ..save()
      ..scale(activeViewport.zoom)
      ..translate(activeViewport.scrollX, activeViewport.scrollY);

    final visibleBounds = activeViewport.visibleSceneBounds;
    if (paintGrid && appState.gridModeEnabled && appState.gridSize > 0) {
      _paintGrid(canvas, visibleBounds, activeViewport.zoom, isDark);
    }

    final renderIndex = shapeCache.renderIndexFor(scene.elements);
    final sortedElements = renderIndex.sortedElements;
    final framesById = renderIndex.framesById;
    final cullingBounds = renderIndex.cullingBounds;
    final candidates = renderIndex.spatialIndex.query(visibleBounds);

    for (var c = 0; c < candidates.length; c++) {
      final idx = candidates[c];
      final element = sortedElements[idx];
      if (element.isDeleted || element.id == editingElementId) {
        continue;
      }
      if (!cullingBounds[idx].intersects(visibleBounds)) {
        continue;
      }
      final parentFrame = element.frameId != null
          ? framesById[element.frameId]
          : null;
      if (parentFrame != null && !_isVisible(parentFrame, visibleBounds)) {
        continue;
      }

      if (parentFrame != null) {
        canvas.save();
        FramePainter.clipCanvasToFrame(canvas, parentFrame);
      }

      switch (element) {
        case ExcalidrawFrameElement():
          FramePainter.paintElement(
            canvas,
            element,
            zoom: activeViewport.zoom,
            isDark: isDark,
          );
        case ExcalidrawRectangleElement() ||
            ExcalidrawEllipseElement() ||
            ExcalidrawDiamondElement():
          ShapePainter.paintElement(canvas, element, shapeCache);
        case ExcalidrawLinearElement():
          LinearPainter.paintElement(canvas, element, shapeCache);
        case ExcalidrawFreedrawElement():
          FreeDrawPainter.paintElement(canvas, element, shapeCache);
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

      if (parentFrame != null) {
        canvas.restore();
      }

      if (isSafeLinkUrl(element.link)) {
        _paintLinkBadge(canvas, element, activeViewport.zoom, isDark);
      }
    }

    canvas.restore();
  }

  void _paintLinkBadge(
    Canvas canvas,
    ExcalidrawElement element,
    double zoom,
    bool isDark,
  ) {
    final bounds = shapeCache.boundsFor(element);
    final effectiveZoom = zoom > 0 ? zoom : 1.0;
    final radius = 9.0 / effectiveZoom;
    final center = Offset(
      bounds.maxX - 2.0 / effectiveZoom,
      bounds.minY + 2.0 / effectiveZoom,
    );
    final bgColor = isDark ? const Color(0xff2c2f59) : const Color(0xffe9e7fd);
    final fgColor = isDark ? const Color(0xffb5b0ff) : const Color(0xff5b53d6);
    final paint = Paint()
      ..color = bgColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, paint);
    paint
      ..color = fgColor.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / effectiveZoom;
    canvas.drawCircle(center, radius, paint);
    final iconSize = 10.0 / effectiveZoom;
    paint
      ..color = fgColor
      ..strokeWidth = 1.5 / effectiveZoom
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final half = iconSize * 0.4;
    final topRight = Offset(center.dx + half, center.dy - half);
    final bottomLeft = Offset(center.dx - half, center.dy + half);
    canvas
      ..drawLine(bottomLeft, topRight, paint)
      ..drawLine(
        topRight,
        Offset(topRight.dx - half * 1.1, topRight.dy),
        paint,
      )
      ..drawLine(
        topRight,
        Offset(topRight.dx, topRight.dy + half * 1.1),
        paint,
      );
  }

  void _paintGrid(
    Canvas canvas,
    Bounds visibleBounds,
    double zoom,
    bool isDark,
  ) {
    final appState = scene.appState;
    final steps = appState.gridStep > 0 ? appState.gridStep : 1;
    final spacing = (appState.gridSize / steps).clamp(4.0, double.infinity);
    final majorEvery = (appState.gridSize / spacing).round().clamp(1, steps);
    final strokeWidth = 1.0 / zoom;
    final minorPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08)
      ..strokeWidth = strokeWidth;
    final majorPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.16)
      ..strokeWidth = strokeWidth;

    final startCol = (visibleBounds.minX / spacing).floor();
    final endCol = (visibleBounds.maxX / spacing).ceil();
    for (var i = startCol; i <= endCol; i++) {
      final x = i * spacing;
      canvas.drawLine(
        Offset(x, visibleBounds.minY),
        Offset(x, visibleBounds.maxY),
        i % majorEvery == 0 ? majorPaint : minorPaint,
      );
    }

    final startRow = (visibleBounds.minY / spacing).floor();
    final endRow = (visibleBounds.maxY / spacing).ceil();
    for (var i = startRow; i <= endRow; i++) {
      final y = i * spacing;
      canvas.drawLine(
        Offset(visibleBounds.minX, y),
        Offset(visibleBounds.maxX, y),
        i % majorEvery == 0 ? majorPaint : minorPaint,
      );
    }
  }

  bool _isVisible(ExcalidrawElement element, Bounds viewport) {
    final extraTop = element is ExcalidrawFrameElement
        ? frameLabelFontSize * 3
        : 0.0;
    final padding =
        element.strokeWidth.abs() * 10 +
        element.roughness.abs() * 10 +
        extraTop;
    return shapeCache.boundsFor(element).expand(padding).intersects(viewport);
  }

  @override
  bool shouldRepaint(ScenePainter oldDelegate) =>
      !identical(scene, oldDelegate.scene) ||
      !identical(cache, oldDelegate.cache) ||
      !identical(shapeCache, oldDelegate.shapeCache) ||
      viewport != oldDelegate.viewport ||
      paintBackground != oldDelegate.paintBackground ||
      paintGrid != oldDelegate.paintGrid ||
      editingElementId != oldDelegate.editingElementId;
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
