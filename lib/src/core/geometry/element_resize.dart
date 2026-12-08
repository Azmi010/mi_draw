import 'dart:math' as math;

import '../hit_test/transform_handles.dart';
import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../model/special_elements.dart';
import 'bounds.dart';
import 'element_bounds.dart';

/// Minimum width or height (in scene units) allowed when resizing an element.
const double minResizeSize = 1;

/// Minimum font size (in scene units) allowed when resizing a text element.
const double minResizeFontSize = 4;

/// Returns `true` if [handle] is a resize handle (not
/// [TransformHandleType.rotation]).
bool isResizeHandle(TransformHandleType handle) =>
    handle != TransformHandleType.rotation;

/// Computes the resized unrotated [Bounds] for [initialBounds] when dragging
/// [handle] from [startPointer] to [currentPointer] in scene space.
///
/// When [angle] is non-zero, pointer coordinates are transformed into the
/// unrotated local frame around `initialBounds.center` before computing bounds.
/// Supports [keepAspectRatio] (Shift) and [fromCenter] (Alt).
Bounds computeResizedBounds({
  required Bounds initialBounds,
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  double angle = 0,
  bool keepAspectRatio = false,
  bool fromCenter = false,
  double minSize = minResizeSize,
}) => _computeResizedBoundsResult(
  initialBounds: initialBounds,
  handle: handle,
  startPointer: startPointer,
  currentPointer: currentPointer,
  angle: angle,
  keepAspectRatio: keepAspectRatio,
  fromCenter: fromCenter,
  minSize: minSize,
).bounds;

({Bounds bounds, bool flipX, bool flipY}) _computeResizedBoundsResult({
  required Bounds initialBounds,
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  double angle = 0,
  bool keepAspectRatio = false,
  bool fromCenter = false,
  double minSize = minResizeSize,
}) {
  if (!isResizeHandle(handle)) {
    return (bounds: initialBounds, flipX: false, flipY: false);
  }

  final center0 = initialBounds.center;
  final localStart = angle == 0
      ? startPointer
      : pointRotateRadians(startPointer, center0, -angle);
  final localCurrent = angle == 0
      ? currentPointer
      : pointRotateRadians(currentPointer, center0, -angle);

  final dx = localCurrent.x - localStart.x;
  final dy = localCurrent.y - localStart.y;

  final hasWest =
      handle == TransformHandleType.nw ||
      handle == TransformHandleType.w ||
      handle == TransformHandleType.sw;
  final hasEast =
      handle == TransformHandleType.ne ||
      handle == TransformHandleType.e ||
      handle == TransformHandleType.se;
  final hasNorth =
      handle == TransformHandleType.nw ||
      handle == TransformHandleType.n ||
      handle == TransformHandleType.ne;
  final hasSouth =
      handle == TransformHandleType.sw ||
      handle == TransformHandleType.s ||
      handle == TransformHandleType.se;

  var left = hasWest
      ? initialBounds.minX + dx
      : (fromCenter && hasEast ? initialBounds.minX - dx : initialBounds.minX);
  var right = hasEast
      ? initialBounds.maxX + dx
      : (fromCenter && hasWest ? initialBounds.maxX - dx : initialBounds.maxX);
  var top = hasNorth
      ? initialBounds.minY + dy
      : (fromCenter && hasSouth ? initialBounds.minY - dy : initialBounds.minY);
  var bottom = hasSouth
      ? initialBounds.maxY + dy
      : (fromCenter && hasNorth ? initialBounds.maxY - dy : initialBounds.maxY);

  if (keepAspectRatio) {
    final w0 = initialBounds.width;
    final h0 = initialBounds.height;
    final aspect = w0 > 0 && h0 > 0 ? w0 / h0 : 1.0;
    final rawW = (right - left).abs();
    final rawH = (bottom - top).abs();
    final isCorner = (hasWest || hasEast) && (hasNorth || hasSouth);

    if (isCorner) {
      late final double targetW;
      late final double targetH;
      if (rawW / aspect > rawH) {
        targetW = rawW;
        targetH = rawW / aspect;
      } else {
        targetH = rawH;
        targetW = rawH * aspect;
      }
      if (fromCenter) {
        left = center0.x - targetW / 2.0;
        right = center0.x + targetW / 2.0;
        top = center0.y - targetH / 2.0;
        bottom = center0.y + targetH / 2.0;
      } else {
        final signX = right >= left ? 1.0 : -1.0;
        final signY = bottom >= top ? 1.0 : -1.0;
        if (hasEast) {
          right = left + signX * targetW;
        } else {
          left = right - signX * targetW;
        }
        if (hasSouth) {
          bottom = top + signY * targetH;
        } else {
          top = bottom - signY * targetH;
        }
      }
    } else if (hasNorth || hasSouth) {
      final targetH = math.max(minSize, rawH);
      final targetW = math.max(minSize, targetH * aspect);
      left = center0.x - targetW / 2.0;
      right = center0.x + targetW / 2.0;
      if (!fromCenter) {
        final signY = bottom >= top ? 1.0 : -1.0;
        if (hasSouth) {
          bottom = top + signY * targetH;
        } else {
          top = bottom - signY * targetH;
        }
      }
    } else if (hasWest || hasEast) {
      final targetW = math.max(minSize, rawW);
      final targetH = math.max(minSize, targetW / aspect);
      top = center0.y - targetH / 2.0;
      bottom = center0.y + targetH / 2.0;
      if (!fromCenter) {
        final signX = right >= left ? 1.0 : -1.0;
        if (hasEast) {
          right = left + signX * targetW;
        } else {
          left = right - signX * targetW;
        }
      }
    }
  }

  final flipX = right < left;
  final flipY = bottom < top;

  var minX = math.min(left, right);
  var maxX = math.max(left, right);
  var minY = math.min(top, bottom);
  var maxY = math.max(top, bottom);

  final enforceMinX = initialBounds.width >= minSize || hasWest || hasEast;
  final enforceMinY = initialBounds.height >= minSize || hasNorth || hasSouth;

  if (enforceMinX && maxX - minX < minSize) {
    if (fromCenter) {
      minX = center0.x - minSize / 2.0;
      maxX = center0.x + minSize / 2.0;
    } else if (hasWest && !hasEast) {
      minX = maxX - minSize;
    } else {
      maxX = minX + minSize;
    }
  }
  if (enforceMinY && maxY - minY < minSize) {
    if (fromCenter) {
      minY = center0.y - minSize / 2.0;
      maxY = center0.y + minSize / 2.0;
    } else if (hasNorth && !hasSouth) {
      minY = maxY - minSize;
    } else {
      maxY = minY + minSize;
    }
  }

  return (bounds: Bounds(minX, minY, maxX, maxY), flipX: flipX, flipY: flipY);
}

/// Resizes a single [element] (shape, linear, freedraw, or text) from its
/// initial snapshot when dragging [handle] from [startPointer] to
/// [currentPointer] in scene coordinates.
///
/// Locked elements are returned unchanged.
ExcalidrawElement resizeElement(
  ExcalidrawElement element, {
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  bool keepAspectRatio = false,
  bool fromCenter = false,
  double minSize = minResizeSize,
}) {
  if (element.locked || !isResizeHandle(handle)) {
    return element;
  }

  if (element is ExcalidrawTextElement) {
    return _resizeTextElement(
      element,
      handle: handle,
      startPointer: startPointer,
      currentPointer: currentPointer,
      fromCenter: fromCenter,
      minSize: minSize,
    );
  }

  if (element is ExcalidrawLinearElement ||
      element is ExcalidrawFreedrawElement) {
    return _resizePointsElement(
      element,
      handle: handle,
      startPointer: startPointer,
      currentPointer: currentPointer,
      keepAspectRatio: keepAspectRatio,
      fromCenter: fromCenter,
      minSize: minSize,
    );
  }

  final initialBounds = Bounds(
    element.x,
    element.y,
    element.x + element.width,
    element.y + element.height,
  );
  final resizedLocal = computeResizedBounds(
    initialBounds: initialBounds,
    handle: handle,
    startPointer: startPointer,
    currentPointer: currentPointer,
    angle: element.angle,
    keepAspectRatio: keepAspectRatio,
    fromCenter: fromCenter,
    minSize: minSize,
  );

  final center0 = initialBounds.center;
  final sceneCenter = element.angle == 0
      ? resizedLocal.center
      : pointRotateRadians(resizedLocal.center, center0, element.angle);
  final newWidth = resizedLocal.width;
  final newHeight = resizedLocal.height;
  return element.copyWithGeometry(
    x: sceneCenter.x - newWidth / 2.0,
    y: sceneCenter.y - newHeight / 2.0,
    width: newWidth,
    height: newHeight,
  );
}

/// Resizes one or more [initialElements] (shapes, linear, freedraw, and text)
/// from their initial snapshots when dragging [handle] from [startPointer] to
/// [currentPointer] in scene space.
///
/// Locked elements are returned unchanged.
List<ExcalidrawElement> resizeElements(
  List<ExcalidrawElement> initialElements, {
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  bool keepAspectRatio = false,
  bool fromCenter = false,
  double minSize = minResizeSize,
}) {
  if (initialElements.isEmpty || !isResizeHandle(handle)) {
    return initialElements;
  }
  if (initialElements.length == 1) {
    return <ExcalidrawElement>[
      resizeElement(
        initialElements.first,
        handle: handle,
        startPointer: startPointer,
        currentPointer: currentPointer,
        keepAspectRatio: keepAspectRatio,
        fromCenter: fromCenter,
        minSize: minSize,
      ),
    ];
  }

  final box0 = getCommonBounds(initialElements);
  final result = _computeResizedBoundsResult(
    initialBounds: box0,
    handle: handle,
    startPointer: startPointer,
    currentPointer: currentPointer,
    keepAspectRatio: keepAspectRatio,
    fromCenter: fromCenter,
    minSize: minSize,
  );
  final box1 = result.bounds;
  final scaleX = box0.width > 0 ? box1.width / box0.width : 1.0;
  final scaleY = box0.height > 0 ? box1.height / box0.height : 1.0;

  return <ExcalidrawElement>[
    for (final element in initialElements)
      if (element.locked)
        element
      else
        _resizeElementInGroup(
          element,
          box0: box0,
          box1: box1,
          scaleX: scaleX,
          scaleY: scaleY,
          flipX: result.flipX,
          flipY: result.flipY,
          minSize: minSize,
        ),
  ];
}

/// Alias for [resizeElement] retained for shape-resize callers.
ExcalidrawElement resizeShapeElement(
  ExcalidrawElement element, {
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  bool keepAspectRatio = false,
  bool fromCenter = false,
  double minSize = minResizeSize,
}) => resizeElement(
  element,
  handle: handle,
  startPointer: startPointer,
  currentPointer: currentPointer,
  keepAspectRatio: keepAspectRatio,
  fromCenter: fromCenter,
  minSize: minSize,
);

/// Alias for [resizeElements] retained for shape-resize callers.
List<ExcalidrawElement> resizeShapeElements(
  List<ExcalidrawElement> initialElements, {
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  bool keepAspectRatio = false,
  bool fromCenter = false,
  double minSize = minResizeSize,
}) => resizeElements(
  initialElements,
  handle: handle,
  startPointer: startPointer,
  currentPointer: currentPointer,
  keepAspectRatio: keepAspectRatio,
  fromCenter: fromCenter,
  minSize: minSize,
);

ExcalidrawElement _resizeTextElement(
  ExcalidrawTextElement element, {
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  required bool fromCenter,
  required double minSize,
}) {
  final isCorner =
      handle == TransformHandleType.nw ||
      handle == TransformHandleType.ne ||
      handle == TransformHandleType.se ||
      handle == TransformHandleType.sw;
  final isHorizontalEdge =
      handle == TransformHandleType.e || handle == TransformHandleType.w;

  // Vertical edge handles (n/s) do not stretch standalone text height.
  if (!isCorner && !isHorizontalEdge) {
    return element;
  }

  final initialBounds = Bounds(
    element.x,
    element.y,
    element.x + element.width,
    element.y + element.height,
  );
  final center0 = initialBounds.center;

  if (isCorner) {
    final resizedLocal = computeResizedBounds(
      initialBounds: initialBounds,
      handle: handle,
      startPointer: startPointer,
      currentPointer: currentPointer,
      angle: element.angle,
      keepAspectRatio: true,
      fromCenter: fromCenter,
      minSize: minSize,
    );
    final rawScale = element.height > 0
        ? resizedLocal.height / element.height
        : (element.width > 0 ? resizedLocal.width / element.width : 1.0);
    final targetFontSize = math.max(
      minResizeFontSize,
      element.fontSize * rawScale,
    );
    final effectiveScale = element.fontSize > 0
        ? targetFontSize / element.fontSize
        : 1.0;
    final newWidth = element.width * effectiveScale;
    final newHeight = element.height * effectiveScale;

    // Recompute local center with clamped fontSize so anchor corner stays
    // pinned even when hitting minResizeFontSize.
    final clampedLocal = _reclampCornerBounds(
      initialBounds: initialBounds,
      resizedBounds: resizedLocal,
      handle: handle,
      targetWidth: newWidth,
      targetHeight: newHeight,
      fromCenter: fromCenter,
    );
    final sceneCenter = element.angle == 0
        ? clampedLocal.center
        : pointRotateRadians(clampedLocal.center, center0, element.angle);
    return element.copyWith(
      x: sceneCenter.x - newWidth / 2.0,
      y: sceneCenter.y - newHeight / 2.0,
      width: newWidth,
      height: newHeight,
      fontSize: targetFontSize,
    );
  }

  // Horizontal edge handle (e/w): updates text box width and disables autoResize.
  final resizedLocal = computeResizedBounds(
    initialBounds: initialBounds,
    handle: handle,
    startPointer: startPointer,
    currentPointer: currentPointer,
    angle: element.angle,
    fromCenter: fromCenter,
    minSize: minSize,
  );
  final sceneCenter = element.angle == 0
      ? resizedLocal.center
      : pointRotateRadians(resizedLocal.center, center0, element.angle);
  return element.copyWith(
    x: sceneCenter.x - resizedLocal.width / 2.0,
    y: sceneCenter.y - element.height / 2.0,
    width: resizedLocal.width,
    autoResize: false,
  );
}

Bounds _reclampCornerBounds({
  required Bounds initialBounds,
  required Bounds resizedBounds,
  required TransformHandleType handle,
  required double targetWidth,
  required double targetHeight,
  required bool fromCenter,
}) {
  if (fromCenter) {
    final c = initialBounds.center;
    return Bounds(
      c.x - targetWidth / 2.0,
      c.y - targetHeight / 2.0,
      c.x + targetWidth / 2.0,
      c.y + targetHeight / 2.0,
    );
  }
  final hasEast =
      handle == TransformHandleType.ne || handle == TransformHandleType.se;
  final hasSouth =
      handle == TransformHandleType.sw || handle == TransformHandleType.se;
  final minX = hasEast ? resizedBounds.minX : resizedBounds.maxX - targetWidth;
  final minY = hasSouth
      ? resizedBounds.minY
      : resizedBounds.maxY - targetHeight;
  return Bounds(minX, minY, minX + targetWidth, minY + targetHeight);
}

ExcalidrawElement _resizePointsElement(
  ExcalidrawElement element, {
  required TransformHandleType handle,
  required Point2D startPointer,
  required Point2D currentPointer,
  required bool keepAspectRatio,
  required bool fromCenter,
  required double minSize,
}) {
  final points = switch (element) {
    ExcalidrawLinearElement() => element.points,
    ExcalidrawFreedrawElement() => element.points,
    _ => const <Point2D>[],
  };
  if (points.isEmpty) {
    return element;
  }

  final localBounds0 = Bounds.fromPoints(points);
  final bounds0 = Bounds(
    element.x + localBounds0.minX,
    element.y + localBounds0.minY,
    element.x + localBounds0.maxX,
    element.y + localBounds0.maxY,
  );
  final result = _computeResizedBoundsResult(
    initialBounds: bounds0,
    handle: handle,
    startPointer: startPointer,
    currentPointer: currentPointer,
    angle: element.angle,
    keepAspectRatio: keepAspectRatio,
    fromCenter: fromCenter,
    minSize: minSize,
  );

  return _applyBoundsToPointsElement(
    element,
    points: points,
    localBounds0: localBounds0,
    bounds0: bounds0,
    targetBounds: result.bounds,
    flipX: result.flipX,
    flipY: result.flipY,
  );
}

ExcalidrawElement _applyBoundsToPointsElement(
  ExcalidrawElement element, {
  required List<Point2D> points,
  required Bounds localBounds0,
  required Bounds bounds0,
  required Bounds targetBounds,
  required bool flipX,
  required bool flipY,
}) {
  final scaleX = bounds0.width > 0 ? targetBounds.width / bounds0.width : 1.0;
  final scaleY = bounds0.height > 0
      ? targetBounds.height / bounds0.height
      : 1.0;

  final scaled = <Point2D>[
    for (final p in points)
      Point2D(
        (flipX ? (localBounds0.maxX - p.x) : (p.x - localBounds0.minX)) *
            scaleX,
        (flipY ? (localBounds0.maxY - p.y) : (p.y - localBounds0.minY)) *
            scaleY,
      ),
  ];

  final origin = scaled.first;
  final normalizedPoints = <Point2D>[
    for (final p in scaled) Point2D(p.x - origin.x, p.y - origin.y),
  ];
  final newLocalBounds = Bounds.fromPoints(normalizedPoints);

  final center0 = bounds0.center;
  final sceneCenter = element.angle == 0
      ? targetBounds.center
      : pointRotateRadians(targetBounds.center, center0, element.angle);
  final newX = sceneCenter.x - newLocalBounds.width / 2.0 - newLocalBounds.minX;
  final newY =
      sceneCenter.y - newLocalBounds.height / 2.0 - newLocalBounds.minY;

  return switch (element) {
    ExcalidrawLineElement() => element.copyWith(
      x: newX,
      y: newY,
      width: newLocalBounds.width,
      height: newLocalBounds.height,
      points: normalizedPoints,
      lastCommittedPoint: element.lastCommittedPoint == null
          ? null
          : normalizedPoints.last,
    ),
    ExcalidrawArrowElement() => element.copyWith(
      x: newX,
      y: newY,
      width: newLocalBounds.width,
      height: newLocalBounds.height,
      points: normalizedPoints,
      lastCommittedPoint: element.lastCommittedPoint == null
          ? null
          : normalizedPoints.last,
    ),
    ExcalidrawFreedrawElement() => element.copyWith(
      x: newX,
      y: newY,
      width: newLocalBounds.width,
      height: newLocalBounds.height,
      points: normalizedPoints,
      lastCommittedPoint: element.lastCommittedPoint == null
          ? null
          : normalizedPoints.last,
    ),
    _ => element,
  };
}

ExcalidrawElement _resizeElementInGroup(
  ExcalidrawElement element, {
  required Bounds box0,
  required Bounds box1,
  required double scaleX,
  required double scaleY,
  required bool flipX,
  required bool flipY,
  required double minSize,
}) {
  final coords = getElementAbsoluteCoords(element);
  final elW0 = (coords.x2 - coords.x1).abs();
  final elH0 = (coords.y2 - coords.y1).abs();
  final newW = elW0 > 0 ? math.max(minSize, elW0 * scaleX) : 0.0;
  final newH = elH0 > 0 ? math.max(minSize, elH0 * scaleY) : 0.0;
  final relCx = coords.cx - box0.minX;
  final relCy = coords.cy - box0.minY;
  final newCx = flipX ? box1.maxX - relCx * scaleX : box1.minX + relCx * scaleX;
  final newCy = flipY ? box1.maxY - relCy * scaleY : box1.minY + relCy * scaleY;
  final targetBounds = Bounds(
    newCx - newW / 2.0,
    newCy - newH / 2.0,
    newCx + newW / 2.0,
    newCy + newH / 2.0,
  );

  if (element is ExcalidrawLinearElement ||
      element is ExcalidrawFreedrawElement) {
    final points = switch (element) {
      ExcalidrawLinearElement() => element.points,
      ExcalidrawFreedrawElement() => element.points,
      _ => const <Point2D>[],
    };
    if (points.isEmpty) {
      return element;
    }
    final localBounds0 = Bounds.fromPoints(points);
    final bounds0 = Bounds(coords.x1, coords.y1, coords.x2, coords.y2);
    return _applyBoundsToPointsElement(
      element,
      points: points,
      localBounds0: localBounds0,
      bounds0: bounds0,
      targetBounds: targetBounds,
      flipX: flipX,
      flipY: flipY,
    );
  }

  if (element is ExcalidrawTextElement) {
    final fontScale = math.min(scaleX, scaleY);
    final nextFontSize = math.max(
      minResizeFontSize,
      element.fontSize * fontScale,
    );
    return element.copyWith(
      x: newCx - newW / 2.0,
      y: newCy - newH / 2.0,
      width: newW,
      height: newH,
      fontSize: nextFontSize,
    );
  }

  return element.copyWithGeometry(
    x: newCx - newW / 2.0,
    y: newCy - newH / 2.0,
    width: newW,
    height: newH,
  );
}
