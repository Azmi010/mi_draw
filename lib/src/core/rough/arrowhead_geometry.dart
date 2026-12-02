import 'dart:math' as math;

import '../model/element_enums.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'rough_generator.dart';
import 'rough_types.dart';

int _getArrowheadSize(Arrowhead arrowhead) {
  switch (arrowhead) {
    case Arrowhead.arrow:
      return 25;
    case Arrowhead.diamond:
    case Arrowhead.diamondOutline:
      return 12;
    case Arrowhead.crowfootMany:
    case Arrowhead.crowfootOne:
    case Arrowhead.crowfootOneOrMany:
      return 20;
    default:
      return 15;
  }
}

int _getArrowheadAngle(Arrowhead arrowhead) {
  switch (arrowhead) {
    case Arrowhead.bar:
      return 90;
    case Arrowhead.arrow:
      return 20;
    default:
      return 25;
  }
}

(double, double) _rotateAround(
  double x,
  double y,
  double cx,
  double cy,
  double angle,
) {
  final cos = math.cos(angle);
  final sin = math.sin(angle);
  final dx = x - cx;
  final dy = y - cy;
  return (dx * cos - dy * sin + cx, dx * sin + dy * cos + cy);
}

/// Computes the control coordinates for an [arrowhead] at the start or end of
/// an [ExcalidrawArrowElement], matching Excalidraw `v0.18.1`
/// `getArrowheadPoints`.
///
/// Returns `null` if [shapeDrawables] does not contain a valid Bézier body op.
List<double>? getArrowheadPoints(
  ExcalidrawArrowElement element,
  List<Drawable> shapeDrawables, {
  required bool isStart,
  required Arrowhead arrowhead,
}) {
  if (shapeDrawables.isEmpty) {
    return null;
  }
  final firstDrawable = shapeDrawables.first;
  if (firstDrawable.sets.isEmpty) {
    return null;
  }
  final ops = firstDrawable.sets.first.ops;
  if (ops.length < 2) {
    return null;
  }

  final idx = isStart ? 1 : ops.length - 1;
  final op = ops[idx];
  if (op.data.length != 6) {
    return null;
  }

  final sX = op.data[4];
  final sY = op.data[5];
  final dX = op.data[2];
  final dY = op.data[3];
  final cX = op.data[0];
  final cY = op.data[1];

  final prevOp = ops[idx - 1];
  var uX = 0.0;
  var uY = 0.0;
  if (prevOp.op == OpType.move && prevOp.data.length >= 2) {
    uX = prevOp.data[0];
    uY = prevOp.data[1];
  } else if (prevOp.op == OpType.bcurveTo && prevOp.data.length >= 6) {
    uX = prevOp.data[4];
    uY = prevOp.data[5];
  }

  // Evaluate cubic Bézier at t = 0.3 from end toward start.
  const t = 0.3;
  const oneMinusT = 1 - t;
  const c0 = oneMinusT * oneMinusT * oneMinusT;
  const c1 = 3 * t * oneMinusT * oneMinusT;
  const c2 = 3 * t * t * oneMinusT;
  const c3 = t * t * t;

  final eX = c0 * sX + c1 * dX + c2 * cX + c3 * uX;
  final eY = c0 * sY + c1 * dY + c2 * cY + c3 * uY;

  final tipX = isStart ? uX : sX;
  final tipY = isStart ? uY : sY;

  final dx = tipX - eX;
  final dy = tipY - eY;
  final hypot = math.sqrt(dx * dx + dy * dy);
  if (hypot == 0) {
    return null;
  }
  final dirX = dx / hypot;
  final dirY = dy / hypot;

  final arrowheadSize = _getArrowheadSize(arrowhead);
  var length = 0.0;
  if (element.points.length > 1) {
    final pA = isStart ? element.points.first : element.points.last;
    final pB = isStart
        ? element.points[1]
        : element.points[element.points.length - 2];
    final pdx = pA.x - pB.x;
    final pdy = pA.y - pB.y;
    length = math.sqrt(pdx * pdx + pdy * pdy);
  }

  final isDiamond =
      arrowhead == Arrowhead.diamond || arrowhead == Arrowhead.diamondOutline;
  final minSize = math.min(
    arrowheadSize.toDouble(),
    length * (isDiamond ? 0.25 : 0.5),
  );
  final baseX = tipX - dirX * minSize;
  final baseY = tipY - dirY * minSize;

  if (arrowhead == Arrowhead.dot ||
      arrowhead == Arrowhead.circle ||
      arrowhead == Arrowhead.circleOutline) {
    final bx = baseX - tipX;
    final by = baseY - tipY;
    final diameter = math.sqrt(bx * bx + by * by) + element.strokeWidth - 2;
    return <double>[tipX, tipY, diameter];
  }

  final angleDeg = _getArrowheadAngle(arrowhead);
  final angleRad = angleDeg * math.pi / 180;

  if (arrowhead == Arrowhead.crowfootMany ||
      arrowhead == Arrowhead.crowfootOneOrMany) {
    final (vx, vy) = _rotateAround(tipX, tipY, baseX, baseY, -angleRad);
    final (jx, jy) = _rotateAround(tipX, tipY, baseX, baseY, angleRad);
    return <double>[baseX, baseY, vx, vy, jx, jy];
  }

  final (bX, bY) = _rotateAround(baseX, baseY, tipX, tipY, -angleRad);
  final (wX, wY) = _rotateAround(baseX, baseY, tipX, tipY, angleRad);

  if (isDiamond) {
    final double vx;
    final double vy;
    if (isStart) {
      final p = element.points.length > 1
          ? element.points[1]
          : const Point2D(0, 0);
      (vx, vy) = _rotateAround(
        tipX + minSize * 2,
        tipY,
        tipX,
        tipY,
        math.atan2(p.y - tipY, p.x - tipX),
      );
    } else {
      final p = element.points.length > 1
          ? element.points[element.points.length - 2]
          : const Point2D(0, 0);
      (vx, vy) = _rotateAround(
        tipX - minSize * 2,
        tipY,
        tipX,
        tipY,
        math.atan2(tipY - p.y, tipX - p.x),
      );
    }
    return <double>[tipX, tipY, bX, bY, vx, vy, wX, wY];
  }

  return <double>[tipX, tipY, bX, bY, wX, wY];
}

/// Generates rough.js [Drawable]s for an [arrowhead] on [element], matching
/// Excalidraw `v0.18.1` `generateArrowheadShapes`.
List<Drawable> generateArrowheadDrawables(
  ExcalidrawArrowElement element,
  List<Drawable> shapeDrawables, {
  required bool isStart,
  required Arrowhead arrowhead,
  required RoughGenerator generator,
  required RoughOptions options,
  String canvasBackgroundColor = '#ffffff',
}) {
  if (arrowhead == Arrowhead.unknown) {
    return const <Drawable>[];
  }
  final pts = getArrowheadPoints(
    element,
    shapeDrawables,
    isStart: isStart,
    arrowhead: arrowhead,
  );
  if (pts == null) {
    return const <Drawable>[];
  }

  List<Drawable> crowfootOne(List<double>? coords, RoughOptions opts) {
    if (coords == null) {
      return const <Drawable>[];
    }
    return <Drawable>[
      generator.line(coords[2], coords[3], coords[4], coords[5], opts),
    ];
  }

  switch (arrowhead) {
    case Arrowhead.dot:
    case Arrowhead.circle:
    case Arrowhead.circleOutline:
      final headOpts = options.copyWith(
        clearRandomizer: true,
        fill: arrowhead == Arrowhead.circleOutline
            ? canvasBackgroundColor
            : element.strokeColor,
        fillStyle: 'solid',
        stroke: element.strokeColor,
        roughness: math.min<double>(0.5, options.roughness),
      );
      return <Drawable>[generator.circle(pts[0], pts[1], pts[2], headOpts)];

    case Arrowhead.triangle:
    case Arrowhead.triangleOutline:
      final headOpts = options.copyWith(
        clearRandomizer: true,
        fill: arrowhead == Arrowhead.triangleOutline
            ? canvasBackgroundColor
            : element.strokeColor,
        fillStyle: 'solid',
        roughness: math.min<double>(1, options.roughness),
      );
      return <Drawable>[
        generator.polygon(
          [
            Point2D(pts[0], pts[1]),
            Point2D(pts[2], pts[3]),
            Point2D(pts[4], pts[5]),
            Point2D(pts[0], pts[1]),
          ],
          headOpts,
        ),
      ];

    case Arrowhead.diamond:
    case Arrowhead.diamondOutline:
      final headOpts = options.copyWith(
        clearRandomizer: true,
        fill: arrowhead == Arrowhead.diamondOutline
            ? canvasBackgroundColor
            : element.strokeColor,
        fillStyle: 'solid',
        roughness: math.min<double>(1, options.roughness),
      );
      return <Drawable>[
        generator.polygon(
          [
            Point2D(pts[0], pts[1]),
            Point2D(pts[2], pts[3]),
            Point2D(pts[4], pts[5]),
            Point2D(pts[6], pts[7]),
            Point2D(pts[0], pts[1]),
          ],
          headOpts,
        ),
      ];

    case Arrowhead.crowfootOne:
      return crowfootOne(pts, options);

    case Arrowhead.bar:
    case Arrowhead.arrow:
    case Arrowhead.crowfootMany:
    case Arrowhead.crowfootOneOrMany:
    case Arrowhead.unknown:
      options.roughness = math.min<double>(1, options.roughness);
      final drawables = <Drawable>[
        generator.line(pts[2], pts[3], pts[0], pts[1], options),
        generator.line(pts[4], pts[5], pts[0], pts[1], options),
      ];
      if (arrowhead == Arrowhead.crowfootOneOrMany) {
        final onePts = getArrowheadPoints(
          element,
          shapeDrawables,
          isStart: isStart,
          arrowhead: Arrowhead.crowfootOne,
        );
        drawables.addAll(crowfootOne(onePts, options));
      }
      return drawables;
  }
}
