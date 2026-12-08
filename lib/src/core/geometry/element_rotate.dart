import 'dart:math' as math;

import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/point_2d.dart';
import 'element_bounds.dart';

/// Default angular snap increment in radians (`15°`, matching Excalidraw).
const double defaultRotationSnapAngle = math.pi / 12;

/// Normalizes [angle] in radians into `[0, 2 * pi)`, snapping values within
/// `1e-12` of `0` or `2 * pi` to `0.0`.
double normalizeRotationAngle(double angle) {
  const twoPi = 2 * math.pi;
  var normalized = angle % twoPi;
  if (normalized < 0) {
    normalized += twoPi;
  }
  if (normalized.abs() < 1e-12 || (twoPi - normalized).abs() < 1e-12) {
    return 0;
  }
  return normalized;
}

/// Computes the signed rotation delta (in radians) from [startPointer] to
/// [currentPointer] around [center].
double computeRotationDelta({
  required Point2D center,
  required Point2D startPointer,
  required Point2D currentPointer,
}) {
  final startAngle = math.atan2(
    startPointer.y - center.y,
    startPointer.x - center.x,
  );
  final currentAngle = math.atan2(
    currentPointer.y - center.y,
    currentPointer.x - center.x,
  );
  return currentAngle - startAngle;
}

/// Rotates a single [element] around its center by the pointer gesture from
/// [startPointer] to [currentPointer].
///
/// When [snapAngle] is `true`, snaps the resulting `element.angle` to the
/// nearest multiple of [snapIncrement] (default `15°`). Locked elements are
/// returned unchanged.
ExcalidrawElement rotateElement(
  ExcalidrawElement element, {
  required Point2D startPointer,
  required Point2D currentPointer,
  bool snapAngle = false,
  double snapIncrement = defaultRotationSnapAngle,
}) {
  if (element.locked) {
    return element;
  }
  final center = getElementAbsoluteCoords(element).center;
  final delta = computeRotationDelta(
    center: center,
    startPointer: startPointer,
    currentPointer: currentPointer,
  );
  var nextAngle = element.angle + delta;
  if (snapAngle && snapIncrement > 0) {
    nextAngle = (nextAngle / snapIncrement).round() * snapIncrement;
  }
  return element.copyWithGeometry(angle: normalizeRotationAngle(nextAngle));
}

/// Rotates one or more [initialElements] around their selection center by the
/// pointer gesture from [startPointer] to [currentPointer].
///
/// For a single element, rotates in place around its own center (and snaps the
/// resulting angle when [snapAngle] is `true`). For multi-selection, rotates
/// all unlocked elements around the common bounding box center (and snaps the
/// group rotation delta when [snapAngle] is `true`).
///
/// Locked elements are returned unchanged.
List<ExcalidrawElement> rotateElements(
  List<ExcalidrawElement> initialElements, {
  required Point2D startPointer,
  required Point2D currentPointer,
  bool snapAngle = false,
  double snapIncrement = defaultRotationSnapAngle,
}) {
  if (initialElements.isEmpty) {
    return initialElements;
  }
  if (initialElements.length == 1) {
    return <ExcalidrawElement>[
      rotateElement(
        initialElements.first,
        startPointer: startPointer,
        currentPointer: currentPointer,
        snapAngle: snapAngle,
        snapIncrement: snapIncrement,
      ),
    ];
  }

  final groupCenter = getCommonBounds(initialElements).center;
  var delta = computeRotationDelta(
    center: groupCenter,
    startPointer: startPointer,
    currentPointer: currentPointer,
  );
  if (snapAngle && snapIncrement > 0) {
    delta = (delta / snapIncrement).round() * snapIncrement;
  }

  return <ExcalidrawElement>[
    for (final element in initialElements)
      if (element.locked)
        element
      else
        () {
          final c0 = getElementAbsoluteCoords(element).center;
          final c1 = pointRotateRadians(c0, groupCenter, delta);
          return element.copyWithGeometry(
            x: element.x + (c1.x - c0.x),
            y: element.y + (c1.y - c0.y),
            angle: normalizeRotationAngle(element.angle + delta),
          );
        }(),
  ];
}
