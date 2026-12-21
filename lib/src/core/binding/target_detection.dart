import 'dart:math' as math;

import '../geometry/bindable_element_geometry.dart';
import '../hit_test/shape_hit_test.dart';
import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'binding_model.dart';

/// Computes the maximum gap threshold (in scene pixels) within which an arrow
/// endpoint can bind to [element], matching Excalidraw's `maxBindingGap`.
double maxBindingGap(
  ExcalidrawElement element,
  double width,
  double height, {
  double zoom = 1.0,
}) {
  final zoomValue = zoom < 1.0 ? zoom : 1.0;
  final shapeRatio = element.type == ExcalidrawElementType.diamond
      ? 1.0 / math.sqrt2
      : 1.0;
  final smallerDimension = shapeRatio * math.min(width, height);
  return math.max(
    16,
    math.max(
      math.min(0.25 * smallerDimension, 32),
      bindingHighlightThickness / zoomValue + bindingHighlightOffset,
    ),
  );
}

/// Returns `true` if [element] allows arrows to pass through its interior
/// without binding unless the pointer is near its border.
bool isBindingFallthroughEnabled(ExcalidrawElement element) =>
    element.fillStyle != FillStyle.solid ||
    element.backgroundColor == 'transparent';

/// Tests whether [point] is within binding range of [element].
///
/// When [fullShape] is `true` (and [element] is not a `frame`) or when
/// [element] has a solid fill (`!isBindingFallthroughEnabled(element)`), points
/// inside the element's interior also pass. Otherwise, only points within
/// [maxBindingGap] of the element's outline pass.
bool bindingBorderTest(
  ExcalidrawElement element,
  Point2D point, {
  double zoom = 1.0,
  bool fullShape = false,
}) {
  final threshold = maxBindingGap(
    element,
    element.width,
    element.height,
    zoom: zoom,
  );
  if (distanceToBindableElement(element, point) <= threshold) {
    return true;
  }

  final allowInterior =
      (fullShape && element.type != ExcalidrawElementType.frame) ||
      !isBindingFallthroughEnabled(element);
  if (!allowInterior) {
    return false;
  }

  return _isPointInsideBindableInterior(element, point);
}

/// Finds the topmost bindable element in [elements] (iterating in reverse
/// z-order) that passes [bindingBorderTest] at [point].
ExcalidrawElement? getHoveredElementForBinding(
  Point2D point,
  List<ExcalidrawElement> elements, {
  double zoom = 1.0,
  bool fullShape = false,
  Set<String> excludedIds = const <String>{},
}) {
  for (var i = elements.length - 1; i >= 0; i--) {
    final element = elements[i];
    if (excludedIds.contains(element.id)) {
      continue;
    }
    if (!isBindableElement(element)) {
      continue;
    }
    if (bindingBorderTest(element, point, zoom: zoom, fullShape: fullShape)) {
      return element;
    }
  }
  return null;
}

/// Returns `true` when [arrow] has fewer than 3 points and its opposite endpoint
/// is already bound to [target], preventing a 2-point arrow from binding both
/// ends to the same element.
bool isLinearElementSimpleAndAlreadyBoundOnOppositeEdge(
  ExcalidrawLinearElement arrow,
  ExcalidrawElement target, {
  required bool isStart,
}) {
  if (arrow.points.length >= 3) {
    return false;
  }
  final oppositeBinding = isStart ? arrow.endBinding : arrow.startBinding;
  return oppositeBinding?.elementId == target.id;
}

bool _isPointInsideBindableInterior(ExcalidrawElement element, Point2D point) {
  if (isBasicShapeElement(element)) {
    return isPointInBasicShapeFill(element, point);
  }
  final center = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final local = pointRotateRadians(point, center, -element.angle);
  return local.x >= element.x &&
      local.x <= element.x + element.width &&
      local.y >= element.y &&
      local.y <= element.y + element.height;
}
