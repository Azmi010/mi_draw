import 'dart:math' as math;

import '../model/point_2d.dart';

/// Input sample point with optional stylus [pressure] in `[0.0, 1.0]`.
class FreehandInputPoint {
  /// Creates a [FreehandInputPoint] at `(x, y)` with optional [pressure].
  const FreehandInputPoint(this.x, this.y, [this.pressure]);

  /// X coordinate.
  final double x;

  /// Y coordinate.
  final double y;

  /// Optional pressure sample (`null` or negative triggers default fallback).
  final double? pressure;
}

/// Start or end taper configuration for [FreehandOptions].
class FreehandTaperOptions {
  /// Creates taper options for a stroke cap.
  const FreehandTaperOptions({
    this.cap = true,
    this.taper = 0,
    this.taperToLength = false,
    this.easing,
  });

  /// Whether to draw a rounded end cap when [taper] is `0`.
  final bool cap;

  /// Taper distance in pixels (`0` disables taper).
  final double taper;

  /// When `true`, tapers over the full stroke length.
  final bool taperToLength;

  /// Optional easing curve `f(t)` for taper falloff.
  final double Function(double t)? easing;
}

/// Configuration options matching `perfect-freehand@1.2.0`.
class FreehandOptions {
  /// Creates [FreehandOptions].
  const FreehandOptions({
    this.size = 16,
    this.thinning = 0.5,
    this.smoothing = 0.5,
    this.streamline = 0.5,
    this.easing,
    this.simulatePressure = true,
    this.start = const FreehandTaperOptions(),
    this.end = const FreehandTaperOptions(),
    this.last = false,
  });

  /// Base stroke diameter.
  final double size;

  /// Pressure sensitivity factor (`0` = uniform width).
  final double thinning;

  /// Minimum distance factor between outline vertices.
  final double smoothing;

  /// Input point smoothing factor in `[0, 1]`.
  final double streamline;

  /// Optional easing function applied to pressure radius.
  final double Function(double t)? easing;

  /// Whether to synthesize pressure from pointer velocity.
  final bool simulatePressure;

  /// Start cap/taper options.
  final FreehandTaperOptions start;

  /// End cap/taper options.
  final FreehandTaperOptions end;

  /// Whether this stroke is complete (commits the final point without lerp).
  final bool last;
}

/// Internal processed point along a stroke path.
class StrokePoint {
  /// Creates a [StrokePoint].
  StrokePoint({
    required this.point,
    required this.pressure,
    required this.vector,
    required this.distance,
    required this.runningLength,
  });

  /// Interpolated `[x, y]` coordinate.
  final List<double> point;

  /// Normalized pressure at this sample.
  final double pressure;

  /// Unit direction vector from this point to the previous point.
  List<double> vector;

  /// Euclidean distance from the previous [StrokePoint].
  final double distance;

  /// Cumulative arc length along the stroke.
  final double runningLength;
}

const double _rateOfPressureChange = 0.275;
const double _fixedPi = math.pi + 0.0001;

List<double> _neg(List<double> a) => <double>[-a[0], -a[1]];
List<double> _add(List<double> a, List<double> b) =>
    <double>[a[0] + b[0], a[1] + b[1]];
List<double> _sub(List<double> a, List<double> b) =>
    <double>[a[0] - b[0], a[1] - b[1]];
List<double> _mul(List<double> a, double n) => <double>[a[0] * n, a[1] * n];
List<double> _div(List<double> a, double n) => <double>[a[0] / n, a[1] / n];
List<double> _per(List<double> a) => <double>[a[1], -a[0]];
double _dpr(List<double> a, List<double> b) => a[0] * b[0] + a[1] * b[1];
bool _isEqual(List<double> a, List<double> b) => a[0] == b[0] && a[1] == b[1];
double _vecLen(List<double> a) => math.sqrt(a[0] * a[0] + a[1] * a[1]);
double _len2(List<double> a) => a[0] * a[0] + a[1] * a[1];
double _dist2(List<double> a, List<double> b) => _len2(_sub(a, b));
List<double> _uni(List<double> a) => _div(a, _vecLen(a));

double _dist(List<double> a, List<double> b) {
  final dx = b[0] - a[0];
  final dy = b[1] - a[1];
  return math.sqrt(dy * dy + dx * dx);
}

List<double> _rotAround(List<double> a, List<double> c, double r) {
  final s = math.sin(r);
  final co = math.cos(r);
  final px = a[0] - c[0];
  final py = a[1] - c[1];
  final nx = px * co - py * s;
  final ny = px * s + py * co;
  return <double>[nx + c[0], ny + c[1]];
}

List<double> _lrp(List<double> a, List<double> b, double t) =>
    _add(a, _mul(_sub(b, a), t));

List<double> _prj(List<double> a, List<double> b, double c) =>
    _add(a, _mul(b, c));

double _getStrokeRadius(
  double size,
  double thinning,
  double pressure,
  double Function(double) easing,
) =>
    size * easing(0.5 - thinning * (0.5 - pressure));

/// Processes raw [points] into streamlined [StrokePoint] samples.
List<StrokePoint> getStrokePoints(
  List<FreehandInputPoint> points, [
  FreehandOptions options = const FreehandOptions(),
]) {
  if (points.isEmpty) {
    return const <StrokePoint>[];
  }

  final streamline = options.streamline;
  final size = options.size;
  final isComplete = options.last;
  final t = 0.15 + (1 - streamline) * 0.85;

  var pts = points
      .map((p) => <double?>[p.x, p.y, p.pressure])
      .toList();

  if (pts.length == 2) {
    final last = pts[1];
    pts = pts.sublist(0, pts.length - 1);
    for (var i = 1; i < 5; i++) {
      final interp = _lrp(
        <double>[pts[0][0]!, pts[0][1]!],
        <double>[last[0]!, last[1]!],
        i / 4,
      );
      pts.add(<double?>[interp[0], interp[1], null]);
    }
  }

  if (pts.length == 1) {
    final p0 = pts[0];
    pts = <List<double?>>[
      p0,
      <double?>[p0[0]! + 1, p0[1]! + 1, p0[2]],
    ];
  }

  final strokePoints = <StrokePoint>[
    StrokePoint(
      point: <double>[pts[0][0]!, pts[0][1]!],
      pressure: (pts[0][2] != null && pts[0][2]! >= 0) ? pts[0][2]! : 0.25,
      vector: <double>[1, 1],
      distance: 0,
      runningLength: 0,
    ),
  ];

  var hasReachedMinimumLength = false;
  var runningLength = 0.0;
  var prev = strokePoints[0];
  final maxIdx = pts.length - 1;

  for (var i = 1; i < pts.length; i++) {
    final currPt = <double>[pts[i][0]!, pts[i][1]!];
    final point =
        (isComplete && i == maxIdx) ? currPt : _lrp(prev.point, currPt, t);

    if (_isEqual(prev.point, point)) {
      continue;
    }

    final distance = _dist(point, prev.point);
    runningLength += distance;

    if (i < maxIdx && !hasReachedMinimumLength) {
      if (runningLength < size) {
        continue;
      }
      hasReachedMinimumLength = true;
    }

    prev = StrokePoint(
      point: point,
      pressure: (pts[i][2] != null && pts[i][2]! >= 0) ? pts[i][2]! : 0.5,
      vector: _uni(_sub(prev.point, point)),
      distance: distance,
      runningLength: runningLength,
    );

    strokePoints.add(prev);
  }

  strokePoints[0].vector =
      strokePoints.length > 1 ? strokePoints[1].vector : <double>[0, 0];

  return strokePoints;
}

/// Computes the closed outline polygon from processed [points].
List<Point2D> getStrokeOutlinePoints(
  List<StrokePoint> points, [
  FreehandOptions options = const FreehandOptions(),
]) {
  final size = options.size;
  final smoothing = options.smoothing;
  final thinning = options.thinning;
  final simulatePressure = options.simulatePressure;
  final easing = options.easing ?? (double t) => t;
  final start = options.start;
  final end = options.end;
  final isComplete = options.last;

  final capStart = start.cap;
  final taperStartEase = start.easing ?? (double t) => t * (2 - t);
  final capEnd = end.cap;
  final taperEndEase = end.easing ?? (double t) {
    final r = t - 1;
    return r * r * r + 1;
  };

  if (points.isEmpty || size <= 0) {
    return const <Point2D>[];
  }

  final totalLength = points.last.runningLength;
  final taperStart =
      start.taperToLength ? math.max(size, totalLength) : start.taper;
  final taperEnd =
      end.taperToLength ? math.max(size, totalLength) : end.taper;

  final minDistance = math.pow(size * smoothing, 2).toDouble();

  final leftPts = <List<double>>[];
  final rightPts = <List<double>>[];

  var prevPressure = points.take(10).fold<double>(
    points[0].pressure,
    (acc, curr) {
      var pressure = curr.pressure;
      if (simulatePressure) {
        final sp = math.min<double>(1, curr.distance / size);
        final rp = math.min<double>(1, 1 - sp);
        pressure = math.min<double>(
          1,
          acc + (rp - acc) * (sp * _rateOfPressureChange),
        );
      }
      return (acc + pressure) / 2;
    },
  );

  var radius = _getStrokeRadius(
    size,
    thinning,
    points.last.pressure,
    easing,
  );
  double? firstRadius;
  var prevVector = points[0].vector;
  var pl = points[0].point;
  var pr = pl;
  var tl = pl;
  var tr = pr;
  var isSharpCorner = false;

  for (var i = 0; i < points.length; i++) {
    var pressure = points[i].pressure;
    final point = points[i].point;
    final vector = points[i].vector;
    final distance = points[i].distance;
    final runningLength = points[i].runningLength;

    if (i < points.length - 1 && totalLength - runningLength < 3) {
      continue;
    }

    if (thinning != 0) {
      if (simulatePressure) {
        final sp = math.min<double>(1, distance / size);
        final rp = math.min<double>(1, 1 - sp);
        pressure = math.min<double>(
          1,
          prevPressure + (rp - prevPressure) * (sp * _rateOfPressureChange),
        );
      }
      radius = _getStrokeRadius(size, thinning, pressure, easing);
    } else {
      radius = size / 2;
    }

    firstRadius ??= radius;

    final ts = runningLength < taperStart
        ? taperStartEase(runningLength / taperStart)
        : 1.0;
    final te = (totalLength - runningLength) < taperEnd
        ? taperEndEase((totalLength - runningLength) / taperEnd)
        : 1.0;

    radius = math.max(0.01, radius * math.min(ts, te));

    final nextVector =
        (i < points.length - 1 ? points[i + 1] : points[i]).vector;
    final nextDpr = i < points.length - 1 ? _dpr(vector, nextVector) : 1.0;
    final prevDpr = _dpr(vector, prevVector);

    final isPointSharpCorner = prevDpr < 0 && !isSharpCorner;
    final isNextPointSharpCorner = nextDpr < 0;

    if (isPointSharpCorner || isNextPointSharpCorner) {
      final offset = _mul(_per(prevVector), radius);
      const step = 1 / 13;
      for (var t = 0.0; t <= 1; t += step) {
        tl = _rotAround(_sub(point, offset), point, _fixedPi * t);
        leftPts.add(tl);
        tr = _rotAround(_add(point, offset), point, _fixedPi * -t);
        rightPts.add(tr);
      }
      pl = tl;
      pr = tr;
      if (isNextPointSharpCorner) {
        isSharpCorner = true;
      }
      continue;
    }

    isSharpCorner = false;

    if (i == points.length - 1) {
      final offset = _mul(_per(vector), radius);
      leftPts.add(_sub(point, offset));
      rightPts.add(_add(point, offset));
      continue;
    }

    final offset = _mul(_per(_lrp(nextVector, vector, nextDpr)), radius);
    tl = _sub(point, offset);
    if (i <= 1 || _dist2(pl, tl) > minDistance) {
      leftPts.add(tl);
      pl = tl;
    }
    tr = _add(point, offset);
    if (i <= 1 || _dist2(pr, tr) > minDistance) {
      rightPts.add(tr);
      pr = tr;
    }

    prevPressure = pressure;
    prevVector = vector;
  }

  final firstPoint = <double>[points[0].point[0], points[0].point[1]];
  final lastPoint = points.length > 1
      ? <double>[points.last.point[0], points.last.point[1]]
      : _add(points[0].point, <double>[1, 1]);

  final startCap = <List<double>>[];
  final endCap = <List<double>>[];

  if (points.length == 1) {
    if (!(taperStart != 0 || taperEnd != 0) || isComplete) {
      final startPt = _prj(
        firstPoint,
        _uni(_per(_sub(firstPoint, lastPoint))),
        -(firstRadius ?? radius),
      );
      final dotPts = <Point2D>[];
      const step = 1 / 13;
      for (var t = step; t <= 1; t += step) {
        final rot = _rotAround(startPt, firstPoint, _fixedPi * 2 * t);
        dotPts.add(Point2D(rot[0], rot[1]));
      }
      return dotPts;
    }
  } else {
    if (!(taperStart != 0 || (taperEnd != 0 && points.length == 1))) {
      if (capStart) {
        const step = 1 / 13;
        for (var t = step; t <= 1; t += step) {
          startCap.add(_rotAround(rightPts[0], firstPoint, _fixedPi * t));
        }
      } else {
        final cornersVec = _sub(leftPts[0], rightPts[0]);
        final offsetA = _mul(cornersVec, 0.5);
        final offsetB = _mul(cornersVec, 0.51);
        startCap.addAll(<List<double>>[
          _sub(firstPoint, offsetA),
          _sub(firstPoint, offsetB),
          _add(firstPoint, offsetB),
          _add(firstPoint, offsetA),
        ]);
      }
    }

    final direction = _per(_neg(points.last.vector));
    if (taperEnd != 0 || (taperStart != 0 && points.length == 1)) {
      endCap.add(lastPoint);
    } else if (capEnd) {
      final startPt = _prj(lastPoint, direction, radius);
      const step = 1 / 29;
      for (var t = step; t < 1; t += step) {
        endCap.add(_rotAround(startPt, lastPoint, _fixedPi * 3 * t));
      }
    } else {
      endCap.addAll(<List<double>>[
        _add(lastPoint, _mul(direction, radius)),
        _add(lastPoint, _mul(direction, radius * 0.99)),
        _sub(lastPoint, _mul(direction, radius * 0.99)),
        _sub(lastPoint, _mul(direction, radius)),
      ]);
    }
  }

  return <Point2D>[
    for (final p in leftPts) Point2D(p[0], p[1]),
    for (final p in endCap) Point2D(p[0], p[1]),
    for (final p in rightPts.reversed) Point2D(p[0], p[1]),
    for (final p in startCap) Point2D(p[0], p[1]),
  ];
}

/// Computes the closed outline polygon for raw input [points].
List<Point2D> getStroke(
  List<FreehandInputPoint> points, [
  FreehandOptions options = const FreehandOptions(),
]) =>
    getStrokeOutlinePoints(getStrokePoints(points, options), options);
