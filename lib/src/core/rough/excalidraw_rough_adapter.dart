import 'dart:math' as math;

import '../arrow/elbow_shape.dart';
import '../model/element_enums.dart';
import '../model/element_value_objects.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../model/shape_elements.dart';
import 'arrowhead_geometry.dart';
import 'rough_generator.dart';
import 'rough_types.dart';

const double _defaultProportionalRadius = 0.25;
const double _defaultAdaptiveRadius = 32;
const double _lineConfirmThreshold = 8;

/// Returns `true` when [points] form a closed loop, matching Excalidraw
/// `v0.18.1` `isPathALoop`.
bool isPathALoop(List<Point2D> points, {double zoomValue = 1}) {
  if (points.length < 3) {
    return false;
  }
  final first = points.first;
  final last = points.last;
  final dx = first.x - last.x;
  final dy = first.y - last.y;
  final distance = math.sqrt(dx * dx + dy * dy);
  return distance <= _lineConfirmThreshold / zoomValue;
}

/// Computes the corner radius for a shape dimension [x] and [roundness],
/// matching Excalidraw `v0.18.1` `getCornerRadius`.
double getCornerRadius(double x, Roundness roundness) {
  switch (roundness.type) {
    case 1: // ROUNDNESS.LEGACY
    case 2: // ROUNDNESS.PROPORTIONAL_RADIUS
      return x * (roundness.value ?? _defaultProportionalRadius);
    case 3: // ROUNDNESS.ADAPTIVE_RADIUS
      final fixedRadius = roundness.value ?? _defaultAdaptiveRadius;
      const cutoffSize = _defaultAdaptiveRadius / _defaultProportionalRadius;
      if (x <= cutoffSize) {
        return x * _defaultProportionalRadius;
      }
      return fixedRadius;
    default:
      return 0;
  }
}

/// Returns the dash pattern `[dash, gap]` for [style] and [strokeWidth],
/// matching Excalidraw `v0.18.1` (`getDashArrayDashed` / `getDashArrayDotted`).
List<double> getStrokeLineDash(StrokeStyle style, double strokeWidth) {
  switch (style) {
    case StrokeStyle.dashed:
      return <double>[8, 8 + strokeWidth];
    case StrokeStyle.dotted:
      return <double>[1.5, 6.0 + strokeWidth];
    case StrokeStyle.solid:
      return const <double>[];
  }
}

/// Adjusts [ExcalidrawElement.roughness] for small shapes, matching Excalidraw
/// `v0.18.1` `adjustRoughness`.
double adjustRoughness(ExcalidrawElement element) {
  final roughness = element.roughness;
  final maxSize = math.max(element.width, element.height);
  final minSize = math.min(element.width, element.height);

  if (element is ExcalidrawLinearElement) {
    if (maxSize >= 50) {
      return roughness;
    }
    return math.min(roughness / (maxSize < 10 ? 3 : 2), 2.5);
  }

  final hasRoundness = element.roundness != null;
  final canChangeRoundness = element.type != ExcalidrawElementType.rectangle;
  if ((minSize >= 20 && maxSize >= 50) ||
      (minSize >= 15 && hasRoundness && canChangeRoundness)) {
    return roughness;
  }
  return math.min(roughness / (maxSize < 10 ? 3 : 2), 2.5);
}

/// Maps an [ExcalidrawElement] to [RoughOptions] following Excalidraw
/// `v0.18.1` (`Shape.ts` `generateRoughOptions`).
RoughOptions generateRoughOptions(
  ExcalidrawElement element, {
  bool continuousPath = false,
}) {
  final isNonSolidStroke = element.strokeStyle != StrokeStyle.solid;
  final adjustedRoughness = adjustRoughness(element);
  final hasFill = switch (element) {
    ExcalidrawArrowElement() => false,
    ExcalidrawLineElement() =>
      isPathALoop(element.points) &&
          element.backgroundColor.isNotEmpty &&
          element.backgroundColor != 'transparent',
    _ =>
      element.backgroundColor.isNotEmpty &&
          element.backgroundColor != 'transparent',
  };

  return RoughOptions(
    seed: element.seed,
    stroke: element.strokeColor,
    strokeWidth: isNonSolidStroke
        ? element.strokeWidth + 0.5
        : element.strokeWidth,
    fillWeight: element.strokeWidth / 2,
    hachureGap: element.strokeWidth * 4,
    roughness: adjustedRoughness,
    disableMultiStroke: isNonSolidStroke,
    fill: hasFill ? element.backgroundColor : null,
    fillStyle: element.fillStyle.jsonValue,
    curveFitting: element.type == ExcalidrawElementType.ellipse ? 1.0 : 0.95,
    preserveVertices: continuousPath || element.roughness < 2,
  );
}

/// Generates rough.js [Drawable]s for a shape or linear [element].
///
/// Supports `rectangle`, `ellipse`, `diamond`, `line`, and `arrow` (including
/// `startArrowhead` and `endArrowhead`).
List<Drawable> generateElementDrawables(
  ExcalidrawElement element, {
  RoughGenerator generator = const RoughGenerator(),
  String canvasBackgroundColor = '#ffffff',
}) {
  final options = generateRoughOptions(element);

  if (element is ExcalidrawRectangleElement) {
    final roundness = element.roundness;
    if (roundness == null) {
      return <Drawable>[
        generator.rectangle(0, 0, element.width, element.height, options),
      ];
    }
    final w = element.width;
    final h = element.height;
    final r = getCornerRadius(math.min(w, h), roundness);
    final d =
        'M $r 0 L ${w - r} 0 Q $w 0, $w $r L $w ${h - r} '
        'Q $w $h, ${w - r} $h L $r $h Q 0 $h, 0 ${h - r} '
        'L 0 $r Q 0 0, $r 0';
    return <Drawable>[
      generator.path(d, generateRoughOptions(element, continuousPath: true)),
    ];
  }

  if (element is ExcalidrawEllipseElement) {
    return <Drawable>[
      generator.ellipse(
        element.width / 2,
        element.height / 2,
        element.width,
        element.height,
        options,
      ),
    ];
  }

  if (element is ExcalidrawDiamondElement) {
    final w = element.width;
    final h = element.height;
    final topX = (w / 2).floorToDouble() + 1;
    const topY = 0.0;
    final rightX = w;
    final rightY = (h / 2).floorToDouble() + 1;
    final bottomX = topX;
    final bottomY = h;
    const leftX = 0.0;
    final leftY = rightY;

    final roundness = element.roundness;
    if (roundness == null) {
      return <Drawable>[
        generator.polygon([
          Point2D(topX, topY),
          Point2D(rightX, rightY),
          Point2D(bottomX, bottomY),
          Point2D(leftX, leftY),
        ], options),
      ];
    }
    final vRad = getCornerRadius((topX - leftX).abs(), roundness);
    final hRad = getCornerRadius((rightY - topY).abs(), roundness);
    final d =
        'M ${topX + vRad} ${topY + hRad} '
        'L ${rightX - vRad} ${rightY - hRad} '
        'C $rightX $rightY, $rightX $rightY, '
        '${rightX - vRad} ${rightY + hRad} '
        'L ${bottomX + vRad} ${bottomY - hRad} '
        'C $bottomX $bottomY, $bottomX $bottomY, '
        '${bottomX - vRad} ${bottomY - hRad} '
        'L ${leftX + vRad} ${leftY + hRad} '
        'C $leftX $leftY, $leftX $leftY, '
        '${leftX + vRad} ${leftY - hRad} '
        'L ${topX - vRad} ${topY + hRad} '
        'C $topX $topY, $topX $topY, '
        '${topX + vRad} ${topY + hRad}';
    return <Drawable>[
      generator.path(d, generateRoughOptions(element, continuousPath: true)),
    ];
  }

  if (element is ExcalidrawLinearElement) {
    final points = element.points.isNotEmpty
        ? element.points
        : const <Point2D>[Point2D(0, 0)];
    final drawables = <Drawable>[
      if (element is ExcalidrawArrowElement && (element.elbowed ?? false))
        generator.path(
          generateElbowArrowShape(points),
          generateRoughOptions(element, continuousPath: true),
        )
      else if (element.roundness != null)
        generator.curve(points, options)
      else if (options.fill != null)
        generator.polygon(points, options)
      else
        generator.linearPath(points, options),
    ];

    if (element is ExcalidrawArrowElement) {
      if (element.startArrowhead != null) {
        drawables.addAll(
          generateArrowheadDrawables(
            element,
            drawables,
            isStart: true,
            arrowhead: element.startArrowhead!,
            generator: generator,
            options: options,
            canvasBackgroundColor: canvasBackgroundColor,
          ),
        );
      }
      if (element.endArrowhead != null) {
        drawables.addAll(
          generateArrowheadDrawables(
            element,
            drawables,
            isStart: false,
            arrowhead: element.endArrowhead!,
            generator: generator,
            options: options,
            canvasBackgroundColor: canvasBackgroundColor,
          ),
        );
      }
    }
    return drawables;
  }

  return const <Drawable>[];
}
