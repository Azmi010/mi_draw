import 'dart:math' as math;

import '../model/point_2d.dart';
import 'hachure_fill.dart';
import 'points_on_curve.dart';
import 'rough_random.dart';
import 'rough_types.dart';
import 'svg_path_parser.dart';

/// Pure-Dart port of `roughjs@4.6.4` (`RoughGenerator` / `renderer.js`).
class RoughGenerator {
  /// Creates a [RoughGenerator].
  const RoughGenerator();

  /// Generates a sketchy line segment from `(x1, y1)` to `(x2, y2)`.
  Drawable line(
    double x1,
    double y1,
    double x2,
    double y2, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    return Drawable(shape: 'line', sets: [_lineOpSet(x1, y1, x2, y2, o)]);
  }

  /// Generates an open sketchy polyline through [points].
  Drawable linearPath(
    List<Point2D> points, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    return Drawable(
      shape: 'linearPath',
      sets: [_linearPathOpSet(points, close: false, o: o)],
    );
  }

  /// Generates a sketchy cardinal spline curve through [points].
  Drawable curve(
    List<Point2D> points, [
    RoughOptions? options,
  ]) {
    if (points.length < 2) {
      return const Drawable(
        shape: 'curve',
        sets: [OpSet(type: OpSetType.path, ops: [])],
      );
    }
    final o = (options ?? RoughOptions()).copyWith();
    final paths = <OpSet>[];
    final outline = _curveOpSet(points, o);
    if (_hasFill(o) && points.length >= 3) {
      if (o.fillStyle == 'solid') {
        final fillOpts = o.copyWith(
          disableMultiStroke: true,
          roughness:
              o.roughness != 0 ? (o.roughness + o.fillShapeRoughnessGain) : 0,
        )..randomizer = o.randomizer;
        final fillShape = _curveOpSet(points, fillOpts);
        paths.add(
          OpSet(
            type: OpSetType.fillPath,
            ops: _mergedShape(fillShape.ops),
          ),
        );
      } else {
        final bcurve = curveToBezier(points);
        final polyPoints = pointsOnBezierCurves(
          bcurve,
          10,
          (1 + o.roughness) / 2,
        );
        paths.add(_patternFillPolygons([polyPoints], o));
      }
    }
    if (o.stroke != 'none') {
      paths.add(outline);
    }
    return Drawable(shape: 'curve', sets: paths);
  }

  /// Generates a sketchy cubic Bézier segment from [start] to [end] using
  /// control points [cp1] and [cp2], matching `roughjs@4.6.4` `_bezierTo`.
  Drawable bezier(
    Point2D start,
    Point2D cp1,
    Point2D cp2,
    Point2D end, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    return Drawable(
      shape: 'path',
      sets: [
        OpSet(
          type: OpSetType.path,
          ops: _bezierTo(cp1.x, cp1.y, cp2.x, cp2.y, end.x, end.y, start, o),
        ),
      ],
    );
  }

  /// Generates a sketchy sharp rectangle at `(x, y)` with [width] and [height].
  Drawable rectangle(
    double x,
    double y,
    double width,
    double height, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    final paths = <OpSet>[];
    final outline = _linearPathOpSet(
      [
        Point2D(x, y),
        Point2D(x + width, y),
        Point2D(x + width, y + height),
        Point2D(x, y + height),
      ],
      close: true,
      o: o,
    );
    if (_hasFill(o)) {
      final points = [
        Point2D(x, y),
        Point2D(x + width, y),
        Point2D(x + width, y + height),
        Point2D(x, y + height),
      ];
      if (o.fillStyle == 'solid') {
        paths.add(_solidFillPolygon([points], o));
      } else {
        paths.add(_patternFillPolygons([points], o));
      }
    }
    if (o.stroke != 'none') {
      paths.add(outline);
    }
    return Drawable(shape: 'rectangle', sets: paths);
  }

  /// Generates a closed sketchy polygon through [points].
  Drawable polygon(
    List<Point2D> points, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    final paths = <OpSet>[];
    final outline = _linearPathOpSet(points, close: true, o: o);
    if (_hasFill(o)) {
      if (o.fillStyle == 'solid') {
        paths.add(_solidFillPolygon([points], o));
      } else {
        paths.add(_patternFillPolygons([points], o));
      }
    }
    if (o.stroke != 'none') {
      paths.add(outline);
    }
    return Drawable(shape: 'polygon', sets: paths);
  }

  /// Generates a sketchy ellipse centered at `(x, y)` with [width] and [height].
  Drawable ellipse(
    double x,
    double y,
    double width,
    double height, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    final paths = <OpSet>[];
    final params = _generateEllipseParams(width, height, o);
    final result = _ellipseWithParams(x, y, o, params);
    if (_hasFill(o)) {
      if (o.fillStyle == 'solid') {
        final shape = _ellipseWithParams(x, y, o, params).opset;
        paths.add(OpSet(type: OpSetType.fillPath, ops: shape.ops));
      } else {
        paths.add(_patternFillPolygons([result.estimatedPoints], o));
      }
    }
    if (o.stroke != 'none') {
      paths.add(result.opset);
    }
    return Drawable(shape: 'ellipse', sets: paths);
  }

  /// Generates a sketchy circle centered at `(x, y)` with [diameter].
  Drawable circle(
    double x,
    double y,
    double diameter, [
    RoughOptions? options,
  ]) {
    final result = ellipse(x, y, diameter, diameter, options);
    return Drawable(shape: 'circle', sets: result.sets);
  }

  /// Generates a sketchy shape from an SVG path data string [d].
  ///
  /// Used by Excalidraw for rounded rectangles, rounded diamonds, and elbow
  /// arrows.
  Drawable path(
    String d, [
    RoughOptions? options,
  ]) {
    final o = (options ?? RoughOptions()).copyWith();
    if (d.isEmpty) {
      return const Drawable(shape: 'path', sets: []);
    }
    final sanitized = d
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'(-\s)'), '-')
        .replaceAll(RegExp(r'\s\s+'), ' ');
    final paths = <OpSet>[];
    final sets = pointsOnPath(sanitized, 1, (1 + o.roughness) / 2);
    final shape = _svgPathOpSet(sanitized, o);
    if (_hasFill(o)) {
      if (o.fillStyle == 'solid') {
        if (sets.length == 1) {
          final fillOpts = o.copyWith(
            disableMultiStroke: true,
            roughness: o.roughness != 0
                ? (o.roughness + o.fillShapeRoughnessGain)
                : 0,
          )..randomizer = o.randomizer;
          final fillShape = _svgPathOpSet(sanitized, fillOpts);
          paths.add(
            OpSet(
              type: OpSetType.fillPath,
              ops: _mergedShape(fillShape.ops),
            ),
          );
        } else {
          paths.add(_solidFillPolygon(sets, o));
        }
      } else {
        paths.add(_patternFillPolygons(sets, o));
      }
    }
    if (o.stroke != 'none') {
      paths.add(shape);
    }
    return Drawable(shape: 'path', sets: paths);
  }

  OpSet _lineOpSet(
    double x1,
    double y1,
    double x2,
    double y2,
    RoughOptions o,
  ) => OpSet(
    type: OpSetType.path,
    ops: _doubleLine(x1, y1, x2, y2, o),
  );

  OpSet _linearPathOpSet(
    List<Point2D> points, {
    required bool close,
    required RoughOptions o,
  }) {
    final len = points.length;
    if (len > 2) {
      final ops = <Op>[];
      for (var i = 0; i < len - 1; i++) {
        ops.addAll(
          _doubleLine(
            points[i].x,
            points[i].y,
            points[i + 1].x,
            points[i + 1].y,
            o,
          ),
        );
      }
      if (close) {
        ops.addAll(
          _doubleLine(
            points[len - 1].x,
            points[len - 1].y,
            points[0].x,
            points[0].y,
            o,
          ),
        );
      }
      return OpSet(type: OpSetType.path, ops: ops);
    } else if (len == 2) {
      return _lineOpSet(
        points[0].x,
        points[0].y,
        points[1].x,
        points[1].y,
        o,
      );
    }
    return const OpSet(type: OpSetType.path, ops: []);
  }

  OpSet _curveOpSet(List<Point2D> points, RoughOptions o) {
    var o1 = _curveWithOffset(points, 1 * (1 + o.roughness * 0.2), o);
    if (!o.disableMultiStroke) {
      final o2 = _curveWithOffset(
        points,
        1.5 * (1 + o.roughness * 0.22),
        _cloneOptionsAlterSeed(o),
      );
      o1 = [...o1, ...o2];
    }
    return OpSet(type: OpSetType.path, ops: o1);
  }

  List<Op> _curveWithOffset(
    List<Point2D> points,
    double offset,
    RoughOptions o,
  ) {
    final ps = <Point2D>[
      Point2D(
        points[0].x + _offsetOpt(offset, o),
        points[0].y + _offsetOpt(offset, o),
      ),
      Point2D(
        points[0].x + _offsetOpt(offset, o),
        points[0].y + _offsetOpt(offset, o),
      ),
    ];
    for (var i = 1; i < points.length; i++) {
      ps.add(
        Point2D(
          points[i].x + _offsetOpt(offset, o),
          points[i].y + _offsetOpt(offset, o),
        ),
      );
      if (i == points.length - 1) {
        ps.add(
          Point2D(
            points[i].x + _offsetOpt(offset, o),
            points[i].y + _offsetOpt(offset, o),
          ),
        );
      }
    }
    return _curve(ps, null, o);
  }

  List<Op> _curve(
    List<Point2D> points,
    Point2D? closePoint,
    RoughOptions o,
  ) {
    final len = points.length;
    final ops = <Op>[];
    if (len > 3) {
      final s = 1 - o.curveTightness;
      ops.add(Op(OpType.move, [points[1].x, points[1].y]));
      for (var i = 1; (i + 2) < len; i++) {
        final cached = points[i];
        final b1x = cached.x + (s * points[i + 1].x - s * points[i - 1].x) / 6;
        final b1y = cached.y + (s * points[i + 1].y - s * points[i - 1].y) / 6;
        final b2x =
            points[i + 1].x + (s * points[i].x - s * points[i + 2].x) / 6;
        final b2y =
            points[i + 1].y + (s * points[i].y - s * points[i + 2].y) / 6;
        final b3x = points[i + 1].x;
        final b3y = points[i + 1].y;
        ops.add(Op(OpType.bcurveTo, [b1x, b1y, b2x, b2y, b3x, b3y]));
      }
      if (closePoint != null) {
        final ro = o.maxRandomnessOffset;
        ops.add(
          Op(OpType.lineTo, [
            closePoint.x + _offsetOpt(ro, o),
            closePoint.y + _offsetOpt(ro, o),
          ]),
        );
      }
    } else if (len == 3) {
      ops
        ..add(Op(OpType.move, [points[1].x, points[1].y]))
        ..add(
          Op(OpType.bcurveTo, [
            points[1].x,
            points[1].y,
            points[2].x,
            points[2].y,
            points[2].x,
            points[2].y,
          ]),
        );
    } else if (len == 2) {
      ops.addAll(
        _doubleLine(
          points[0].x,
          points[0].y,
          points[1].x,
          points[1].y,
          o,
        ),
      );
    }
    return ops;
  }

  List<Op> _bezierTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x,
    double y,
    Point2D current,
    RoughOptions o,
  ) {
    final ops = <Op>[];
    final baseOffset = o.maxRandomnessOffset != 0 ? o.maxRandomnessOffset : 1.0;
    final ros = <double>[baseOffset, baseOffset + 0.3];
    final iterations = o.disableMultiStroke ? 1 : 2;
    final preserveVertices = o.preserveVertices;

    for (var i = 0; i < iterations; i++) {
      if (i == 0) {
        ops.add(Op(OpType.move, [current.x, current.y]));
      } else {
        ops.add(
          Op(OpType.move, [
            current.x + (preserveVertices ? 0 : _offsetOpt(ros[0], o)),
            current.y + (preserveVertices ? 0 : _offsetOpt(ros[0], o)),
          ]),
        );
      }
      final fx = preserveVertices ? x : x + _offsetOpt(ros[i], o);
      final fy = preserveVertices ? y : y + _offsetOpt(ros[i], o);
      ops.add(
        Op(OpType.bcurveTo, [
          x1 + _offsetOpt(ros[i], o),
          y1 + _offsetOpt(ros[i], o),
          x2 + _offsetOpt(ros[i], o),
          y2 + _offsetOpt(ros[i], o),
          fx,
          fy,
        ]),
      );
    }
    return ops;
  }

  RoughOptions _cloneOptionsAlterSeed(RoughOptions ops) => ops.copyWith(
    clearRandomizer: true,
    seed: ops.seed != 0 ? ops.seed + 1 : 0,
  );

  bool _hasFill(RoughOptions o) =>
      o.fill != null &&
      o.fill!.isNotEmpty &&
      o.fill != 'transparent' &&
      o.fill != 'none';

  List<Op> _mergedShape(List<Op> input) {
    final out = <Op>[];
    for (var i = 0; i < input.length; i++) {
      if (i == 0 || input[i].op != OpType.move) {
        out.add(input[i]);
      }
    }
    return out;
  }

  OpSet _solidFillPolygon(
    List<List<Point2D>> polygonList,
    RoughOptions o,
  ) {
    final ops = <Op>[];
    for (final points in polygonList) {
      if (points.isNotEmpty) {
        final offset = o.maxRandomnessOffset;
        final len = points.length;
        if (len > 2) {
          ops.add(
            Op(OpType.move, [
              points[0].x + _offsetOpt(offset, o),
              points[0].y + _offsetOpt(offset, o),
            ]),
          );
          for (var i = 1; i < len; i++) {
            ops.add(
              Op(OpType.lineTo, [
                points[i].x + _offsetOpt(offset, o),
                points[i].y + _offsetOpt(offset, o),
              ]),
            );
          }
        }
      }
    }
    return OpSet(type: OpSetType.fillPath, ops: ops);
  }

  OpSet _patternFillPolygons(
    List<List<Point2D>> polygonList,
    RoughOptions o,
  ) {
    switch (o.fillStyle) {
      case 'zigzag':
        return _zigzagFillPolygons(polygonList, o);
      case 'cross-hatch':
        return _crossHatchFillPolygons(polygonList, o);
      case 'hachure':
      default:
        return _hachureFillPolygons(polygonList, o);
    }
  }

  OpSet _zigzagFillPolygons(
    List<List<Point2D>> polygonList,
    RoughOptions o,
  ) {
    var gap = o.hachureGap;
    if (gap < 0) {
      gap = o.strokeWidth * 4;
    }
    gap = math.max(gap, 0.1);
    final o2 = o.copyWith()
      ..hachureGap = gap
      ..randomizer = o.randomizer;
    final lines = _polygonHachureLines(polygonList, o2);
    final zigZagAngle = (math.pi / 180) * o.hachureAngle;
    final zigzagLines = <HachureLine>[];
    final dgx = gap * 0.5 * math.cos(zigZagAngle);
    final dgy = gap * 0.5 * math.sin(zigZagAngle);
    for (final line in lines) {
      final p1 = line.$1;
      final p2 = line.$2;
      final dx = p1.x - p2.x;
      final dy = p1.y - p2.y;
      final len = math.sqrt(dx * dx + dy * dy);
      if (len != 0) {
        zigzagLines
          ..add((Point2D(p1.x - dgx, p1.y + dgy), p2))
          ..add((Point2D(p1.x + dgx, p1.y - dgy), p2));
      }
    }
    return OpSet(
      type: OpSetType.fillSketch,
      ops: _renderFillLines(zigzagLines, o),
    );
  }

  OpSet _hachureFillPolygons(
    List<List<Point2D>> polygonList,
    RoughOptions o,
  ) {
    final lines = _polygonHachureLines(polygonList, o);
    return OpSet(type: OpSetType.fillSketch, ops: _renderFillLines(lines, o));
  }

  OpSet _crossHatchFillPolygons(
    List<List<Point2D>> polygonList,
    RoughOptions o,
  ) {
    final set1 = _hachureFillPolygons(polygonList, o);
    final o2 = o.copyWith()
      ..hachureAngle = o.hachureAngle + 90
      ..randomizer = o.randomizer;
    final set2 = _hachureFillPolygons(polygonList, o2);
    return OpSet(type: OpSetType.fillSketch, ops: [...set1.ops, ...set2.ops]);
  }

  List<HachureLine> _polygonHachureLines(
    List<List<Point2D>> polygonList,
    RoughOptions o,
  ) {
    final angle = o.hachureAngle + 90;
    var gap = o.hachureGap;
    if (gap < 0) {
      gap = o.strokeWidth * 4;
    }
    gap = math.max(gap, 0.1);
    var skipOffset = 1.0;
    if (o.roughness >= 1 && _random(o) > 0.7) {
      skipOffset = gap;
    }
    return hachureLines(
      polygonList,
      gap,
      angle,
      skipOffset == 0 ? 1 : skipOffset,
    );
  }

  List<Op> _renderFillLines(List<HachureLine> lines, RoughOptions o) {
    final ops = <Op>[];
    for (final line in lines) {
      ops.addAll(
        _doubleLine(
          line.$1.x,
          line.$1.y,
          line.$2.x,
          line.$2.y,
          o,
          filling: true,
        ),
      );
    }
    return ops;
  }

  OpSet _svgPathOpSet(String pathData, RoughOptions o) {
    final segments = normalizeSvgPath(absolutizeSvgPath(parseSvgPath(pathData)));
    final ops = <Op>[];
    var first = const Point2D(0, 0);
    var current = const Point2D(0, 0);

    for (final seg in segments) {
      switch (seg.key) {
        case 'M':
          current = Point2D(seg.data[0], seg.data[1]);
          first = current;
        case 'L':
          ops.addAll(
            _doubleLine(current.x, current.y, seg.data[0], seg.data[1], o),
          );
          current = Point2D(seg.data[0], seg.data[1]);
        case 'C':
          ops.addAll(
            _bezierTo(
              seg.data[0],
              seg.data[1],
              seg.data[2],
              seg.data[3],
              seg.data[4],
              seg.data[5],
              current,
              o,
            ),
          );
          current = Point2D(seg.data[4], seg.data[5]);
        case 'Z':
          ops.addAll(_doubleLine(current.x, current.y, first.x, first.y, o));
          current = first;
      }
    }
    return OpSet(type: OpSetType.path, ops: ops);
  }

  _EllipseParams _generateEllipseParams(
    double width,
    double height,
    RoughOptions o,
  ) {
    final psq = math.sqrt(
      math.pi *
          2 *
          math.sqrt((math.pow(width / 2, 2) + math.pow(height / 2, 2)) / 2),
    );
    final stepCount = math
        .max(o.curveStepCount, (o.curveStepCount / math.sqrt(200)) * psq)
        .ceil();
    final increment = (math.pi * 2) / stepCount;
    var rx = (width / 2).abs();
    var ry = (height / 2).abs();
    final curveFitRandomness = 1 - o.curveFitting;
    rx += _offsetOpt(rx * curveFitRandomness, o);
    ry += _offsetOpt(ry * curveFitRandomness, o);
    return _EllipseParams(increment: increment, rx: rx, ry: ry);
  }

  _EllipseResult _ellipseWithParams(
    double x,
    double y,
    RoughOptions o,
    _EllipseParams ellipseParams,
  ) {
    final first = _computeEllipsePoints(
      ellipseParams.increment,
      x,
      y,
      ellipseParams.rx,
      ellipseParams.ry,
      1,
      ellipseParams.increment * _offset(0.1, _offset(0.4, 1, o), o),
      o,
    );
    var o1 = _curve(first.allPoints, null, o);
    if (!o.disableMultiStroke && o.roughness != 0) {
      final second = _computeEllipsePoints(
        ellipseParams.increment,
        x,
        y,
        ellipseParams.rx,
        ellipseParams.ry,
        1.5,
        0,
        o,
      );
      final o2 = _curve(second.allPoints, null, o);
      o1 = [...o1, ...o2];
    }
    return _EllipseResult(
      estimatedPoints: first.corePoints,
      opset: OpSet(type: OpSetType.path, ops: o1),
    );
  }

  _EllipsePoints _computeEllipsePoints(
    double increment,
    double cx,
    double cy,
    double rx,
    double ry,
    double offset,
    double overlap,
    RoughOptions o,
  ) {
    final coreOnly = o.roughness == 0;
    final corePoints = <Point2D>[];
    final allPoints = <Point2D>[];
    if (coreOnly) {
      final inc = increment / 4;
      allPoints.add(
        Point2D(cx + rx * math.cos(-inc), cy + ry * math.sin(-inc)),
      );
      for (var angle = 0.0; angle <= math.pi * 2; angle = angle + inc) {
        final p = Point2D(
          cx + rx * math.cos(angle),
          cy + ry * math.sin(angle),
        );
        corePoints.add(p);
        allPoints.add(p);
      }
      allPoints
        ..add(Point2D(cx + rx * math.cos(0), cy + ry * math.sin(0)))
        ..add(Point2D(cx + rx * math.cos(inc), cy + ry * math.sin(inc)));
    } else {
      final radOffset = _offsetOpt(0.5, o) - (math.pi / 2);
      allPoints.add(
        Point2D(
          _offsetOpt(offset, o) + cx + 0.9 * rx * math.cos(radOffset - increment),
          _offsetOpt(offset, o) + cy + 0.9 * ry * math.sin(radOffset - increment),
        ),
      );
      final endAngle = math.pi * 2 + radOffset - 0.01;
      for (var angle = radOffset; angle < endAngle; angle = angle + increment) {
        final p = Point2D(
          _offsetOpt(offset, o) + cx + rx * math.cos(angle),
          _offsetOpt(offset, o) + cy + ry * math.sin(angle),
        );
        corePoints.add(p);
        allPoints.add(p);
      }
      allPoints
        ..add(
          Point2D(
            _offsetOpt(offset, o) +
                cx +
                rx * math.cos(radOffset + math.pi * 2 + overlap * 0.5),
            _offsetOpt(offset, o) +
                cy +
                ry * math.sin(radOffset + math.pi * 2 + overlap * 0.5),
          ),
        )
        ..add(
          Point2D(
            _offsetOpt(offset, o) + cx + 0.98 * rx * math.cos(radOffset + overlap),
            _offsetOpt(offset, o) + cy + 0.98 * ry * math.sin(radOffset + overlap),
          ),
        )
        ..add(
          Point2D(
            _offsetOpt(offset, o) +
                cx +
                0.9 * rx * math.cos(radOffset + overlap * 0.5),
            _offsetOpt(offset, o) +
                cy +
                0.9 * ry * math.sin(radOffset + overlap * 0.5),
          ),
        );
    }
    return _EllipsePoints(allPoints: allPoints, corePoints: corePoints);
  }

  double _random(RoughOptions ops) {
    ops.randomizer ??= RoughRandom(ops.seed);
    return ops.randomizer!.next();
  }

  double _offset(
    double min,
    double max,
    RoughOptions ops, [
    double roughnessGain = 1,
  ]) =>
      ops.roughness * roughnessGain * ((_random(ops) * (max - min)) + min);

  double _offsetOpt(
    double x,
    RoughOptions ops, [
    double roughnessGain = 1,
  ]) =>
      _offset(-x, x, ops, roughnessGain);

  List<Op> _doubleLine(
    double x1,
    double y1,
    double x2,
    double y2,
    RoughOptions o, {
    bool filling = false,
  }) {
    final singleStroke =
        filling ? o.disableMultiStrokeFill : o.disableMultiStroke;
    final o1 = _line(x1, y1, x2, y2, o, move: true, overlay: false);
    if (singleStroke) {
      return o1;
    }
    final o2 = _line(x1, y1, x2, y2, o, move: true, overlay: true);
    return [...o1, ...o2];
  }

  List<Op> _line(
    double x1,
    double y1,
    double x2,
    double y2,
    RoughOptions o, {
    required bool move,
    required bool overlay,
  }) {
    final dx = x1 - x2;
    final dy = y1 - y2;
    final lengthSq = dx * dx + dy * dy;
    final length = math.sqrt(lengthSq);

    final double roughnessGain;
    if (length < 200) {
      roughnessGain = 1;
    } else if (length > 500) {
      roughnessGain = 0.4;
    } else {
      roughnessGain = (-0.0016668) * length + 1.233334;
    }

    var offset = o.maxRandomnessOffset;
    if ((offset * offset * 100) > lengthSq) {
      offset = length / 10;
    }
    final halfOffset = offset / 2;
    final divergePoint = 0.2 + _random(o) * 0.2;
    var midDispX = o.bowing * o.maxRandomnessOffset * (y2 - y1) / 200;
    var midDispY = o.bowing * o.maxRandomnessOffset * (x1 - x2) / 200;
    midDispX = _offsetOpt(midDispX, o, roughnessGain);
    midDispY = _offsetOpt(midDispY, o, roughnessGain);

    final ops = <Op>[];
    double randomHalf() => _offsetOpt(halfOffset, o, roughnessGain);
    double randomFull() => _offsetOpt(offset, o, roughnessGain);
    final preserveVertices = o.preserveVertices;

    if (move) {
      if (overlay) {
        ops.add(
          Op(OpType.move, [
            x1 + (preserveVertices ? 0 : randomHalf()),
            y1 + (preserveVertices ? 0 : randomHalf()),
          ]),
        );
      } else {
        ops.add(
          Op(OpType.move, [
            x1 + (preserveVertices ? 0 : _offsetOpt(offset, o, roughnessGain)),
            y1 + (preserveVertices ? 0 : _offsetOpt(offset, o, roughnessGain)),
          ]),
        );
      }
    }

    if (overlay) {
      ops.add(
        Op(OpType.bcurveTo, [
          midDispX + x1 + (x2 - x1) * divergePoint + randomHalf(),
          midDispY + y1 + (y2 - y1) * divergePoint + randomHalf(),
          midDispX + x1 + 2 * (x2 - x1) * divergePoint + randomHalf(),
          midDispY + y1 + 2 * (y2 - y1) * divergePoint + randomHalf(),
          x2 + (preserveVertices ? 0 : randomHalf()),
          y2 + (preserveVertices ? 0 : randomHalf()),
        ]),
      );
    } else {
      ops.add(
        Op(OpType.bcurveTo, [
          midDispX + x1 + (x2 - x1) * divergePoint + randomFull(),
          midDispY + y1 + (y2 - y1) * divergePoint + randomFull(),
          midDispX + x1 + 2 * (x2 - x1) * divergePoint + randomFull(),
          midDispY + y1 + 2 * (y2 - y1) * divergePoint + randomFull(),
          x2 + (preserveVertices ? 0 : randomFull()),
          y2 + (preserveVertices ? 0 : randomFull()),
        ]),
      );
    }

    return ops;
  }
}

class _EllipseParams {
  const _EllipseParams({
    required this.increment,
    required this.rx,
    required this.ry,
  });

  final double increment;
  final double rx;
  final double ry;
}

class _EllipseResult {
  const _EllipseResult({
    required this.estimatedPoints,
    required this.opset,
  });

  final List<Point2D> estimatedPoints;
  final OpSet opset;
}

class _EllipsePoints {
  const _EllipsePoints({
    required this.allPoints,
    required this.corePoints,
  });

  final List<Point2D> allPoints;
  final List<Point2D> corePoints;
}
