import 'dart:math' as math;

import '../math/math.dart';
import '../model/point_2d.dart';
import 'heading.dart';

/// Default corner rounding radius (in scene pixels) for elbow arrows, matching
/// Excalidraw's `generateElbowArrowShape`.
const double defaultElbowCornerRadius = 16;

/// Converts an orthogonal elbow arrow polyline [localPoints] into an SVG path
/// string (`M / L / Q`) with rounded 90-degree corners capped at [radius].
String generateElbowArrowShape(
  List<Point2D> localPoints, {
  double radius = defaultElbowCornerRadius,
}) {
  if (localPoints.isEmpty) {
    return '';
  }
  if (localPoints.length == 1) {
    return 'M ${localPoints[0].x} ${localPoints[0].y}';
  }

  final subpoints = <Point2D>[];
  for (var i = 1; i < localPoints.length - 1; i++) {
    final prev = localPoints[i - 1];
    final point = localPoints[i];
    final next = localPoints[i + 1];
    final prevH = headingForPoint(point, prev).isHorizontal;
    final nextH = headingForPoint(next, point).isHorizontal;
    final corner = math.min(
      radius,
      math.min(pointDistance(point, next) / 2, pointDistance(point, prev) / 2),
    );

    if (prevH) {
      subpoints.add(
        Point2D(
          prev.x < point.x ? point.x - corner : point.x + corner,
          point.y,
        ),
      );
    } else {
      subpoints.add(
        Point2D(
          point.x,
          prev.y < point.y ? point.y - corner : point.y + corner,
        ),
      );
    }
    subpoints.add(point);
    if (nextH) {
      subpoints.add(
        Point2D(
          next.x < point.x ? point.x - corner : point.x + corner,
          point.y,
        ),
      );
    } else {
      subpoints.add(
        Point2D(
          point.x,
          next.y < point.y ? point.y - corner : point.y + corner,
        ),
      );
    }
  }

  final buffer = StringBuffer('M ${localPoints[0].x} ${localPoints[0].y}');
  for (var i = 0; i < subpoints.length; i += 3) {
    buffer
      ..write(' L ${subpoints[i].x} ${subpoints[i].y}')
      ..write(
        ' Q ${subpoints[i + 1].x} ${subpoints[i + 1].y}, '
        '${subpoints[i + 2].x} ${subpoints[i + 2].y}',
      );
  }
  buffer.write(' L ${localPoints.last.x} ${localPoints.last.y}');
  return buffer.toString();
}
