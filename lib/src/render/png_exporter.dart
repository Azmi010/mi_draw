import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/geometry/viewport.dart';
import '../core/model/app_state.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/linear_elements.dart';
import '../core/model/scene.dart';
import '../core/model/shape_elements.dart';
import '../core/model/special_elements.dart';
import '../core/serialization/scene_embed.dart';
import 'image_painter.dart';
import 'scene_painter.dart';
import 'shape_cache.dart';
import 'z_order.dart';

/// Exports [scene] as a PNG-encoded [Uint8List] via [ui.PictureRecorder].
///
/// - [scale]: Pixel scale multiplier (must be finite and `> 0`, defaults to `1`).
/// - [background]: Whether to paint the scene background; defaults to
///   [AppState.exportBackground]. When `false`, the exported PNG has a
///   transparent background.
/// - [padding]: Logical pixel padding around scene bounds (defaults to `10`).
/// - [darkMode]: Overrides dark mode rendering; defaults to
///   [AppState.exportWithDarkMode] or [ExcalidrawTheme.dark].
/// - [elementIds]: When provided, exports only elements whose `id` is in this
///   set.
/// - [exportFrame]: When provided, exports only the frame with that `id` and
///   its child elements (`element.frameId == exportFrame`).
/// - [includeFrameBorder]: Whether to render the frame border and label when
///   [exportFrame] is specified (defaults to `true`).
/// - [backgroundColor]: Overrides the background fill color when [background]
///   is enabled.
/// - [embedScene]: When `true`, embeds the serialized [scene] in a PNG `tEXt`
///   chunk (`application/vnd.excalidraw+json`) so it can be re-opened in
///   Excalidraw or `mi_draw` (`T5.01`).
Future<Uint8List> exportSceneToPng(
  Scene scene, {
  double scale = 1,
  bool? background,
  double padding = 10,
  bool? darkMode,
  Set<String>? elementIds,
  String? exportFrame,
  bool includeFrameBorder = true,
  String? backgroundColor,
  bool embedScene = false,
  DecodedImageCache? imageCache,
  ShapeCache? shapeCache,
}) async {
  if (!scale.isFinite || scale <= 0) {
    throw ArgumentError.value(scale, 'scale', 'must be finite and > 0');
  }
  final safePadding = padding.isFinite && padding >= 0 ? padding : 0.0;

  final visibleElements = <ExcalidrawElement>[
    for (final element in elementsInZOrder(scene.elements))
      if (!element.isDeleted &&
          _isRenderableElement(element) &&
          _matchesPngExportFilter(
            element,
            elementIds: elementIds,
            exportFrame: exportFrame,
            includeFrameBorder: includeFrameBorder,
          ))
        element,
  ];

  final cache = imageCache ?? DecodedImageCache.shared;
  for (final element in visibleElements) {
    if (element is ExcalidrawImageElement && element.fileId != null) {
      final file = scene.files[element.fileId!];
      if (file != null) {
        await cache.predecode(file);
      }
    }
  }

  final bounds = visibleElements.isEmpty
      ? Bounds.zero
      : getCommonBounds(visibleElements);
  final logicalWidth =
      (visibleElements.isEmpty ? 0.0 : bounds.width) + safePadding * 2;
  final logicalHeight =
      (visibleElements.isEmpty ? 0.0 : bounds.height) + safePadding * 2;
  final pixelWidth = math.max(1, (logicalWidth * scale).round());
  final pixelHeight = math.max(1, (logicalHeight * scale).round());

  final offsetX = visibleElements.isEmpty
      ? safePadding
      : -bounds.minX + safePadding;
  final offsetY = visibleElements.isEmpty
      ? safePadding
      : -bounds.minY + safePadding;

  final appState = scene.appState;
  final includeBackground = background ?? appState.exportBackground;
  final isDark =
      darkMode ??
      (appState.exportWithDarkMode || appState.theme == ExcalidrawTheme.dark);
  final effectiveAppState = appState.copyWith(
    theme: isDark ? ExcalidrawTheme.dark : ExcalidrawTheme.light,
    viewBackgroundColor: backgroundColor ?? appState.viewBackgroundColor,
  );
  final effectiveScene = scene.copyWith(
    elements: visibleElements,
    appState: effectiveAppState,
  );

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, pixelWidth.toDouble(), pixelHeight.toDouble()),
  )..scale(scale);

  ScenePainter(
    effectiveScene,
    cache: cache,
    shapeCache: shapeCache ?? ShapeCache.shared,
    viewport: SceneViewport(
      scrollX: offsetX,
      scrollY: offsetY,
      width: logicalWidth,
      height: logicalHeight,
    ),
    paintBackground: includeBackground,
    paintGrid: false,
  ).paint(canvas, Size(logicalWidth, logicalHeight));

  final picture = recorder.endRecording();
  ui.Image? image;
  try {
    image = await picture.toImage(pixelWidth, pixelHeight);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to encode exported scene as PNG.');
    }
    final pngBytes = byteData.buffer.asUint8List();
    if (embedScene) {
      return embedSceneInPngBytes(pngBytes, scene.toJsonString());
    }
    return pngBytes;
  } finally {
    image?.dispose();
    picture.dispose();
  }
}

bool _matchesPngExportFilter(
  ExcalidrawElement element, {
  required Set<String>? elementIds,
  required String? exportFrame,
  required bool includeFrameBorder,
}) {
  if (elementIds != null && !elementIds.contains(element.id)) {
    return false;
  }
  if (exportFrame != null) {
    if (element.id == exportFrame) {
      return includeFrameBorder;
    }
    return element.frameId == exportFrame;
  }
  return true;
}

bool _isRenderableElement(ExcalidrawElement element) =>
    element is ExcalidrawRectangleElement ||
    element is ExcalidrawEllipseElement ||
    element is ExcalidrawDiamondElement ||
    element is ExcalidrawLinearElement ||
    element is ExcalidrawFreedrawElement ||
    element is ExcalidrawTextElement ||
    element is ExcalidrawImageElement;
