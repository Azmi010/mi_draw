import 'rough_random.dart';

/// Drawing operation type emitted by [RoughGenerator].
enum OpType {
  /// Move pen to `(x, y)` without drawing.
  move,

  /// Cubic Bézier curve `(cp1x, cp1y, cp2x, cp2y, x, y)`.
  bcurveTo,

  /// Straight line segment to `(x, y)`.
  lineTo,
}

/// Role of an [OpSet] within a [Drawable].
enum OpSetType {
  /// Main outline stroke path.
  path,

  /// Solid fill path.
  fillPath,

  /// Sketchy pattern fill strokes (hachure, cross-hatch, zigzag).
  fillSketch,
}

/// A single low-level drawing command with coordinate [data].
class Op {
  /// Creates a drawing operation of type [op] with [data].
  const Op(this.op, this.data);

  /// Operation kind.
  final OpType op;

  /// Coordinate parameters for [op].
  final List<double> data;
}

/// A typed sequence of [Op] commands forming a stroke or fill layer.
class OpSet {
  /// Creates an [OpSet] with [type] and [ops].
  const OpSet({required this.type, required this.ops});

  /// Role of this operation set.
  final OpSetType type;

  /// Ordered drawing operations.
  final List<Op> ops;
}

/// Pure-Dart rough.js geometry output for a single shape.
class Drawable {
  /// Creates a [Drawable] for [shape] containing [sets].
  const Drawable({required this.shape, required this.sets});

  /// Rough.js shape name (for example `'line'`, `'linearPath'`, `'curve'`).
  final String shape;

  /// Ordered operation sets (fill sets followed by outline path).
  final List<OpSet> sets;
}

/// Configuration options matching `roughjs@4.6.4` `Options`.
class RoughOptions {
  /// Creates a [RoughOptions] instance with rough.js defaults.
  RoughOptions({
    this.maxRandomnessOffset = 2,
    this.roughness = 1,
    this.bowing = 1,
    this.stroke = '#000',
    this.strokeWidth = 1,
    this.curveTightness = 0,
    this.curveFitting = 0.95,
    this.curveStepCount = 9,
    this.fill,
    this.fillStyle = 'hachure',
    this.fillWeight = -1,
    this.hachureAngle = -41,
    this.hachureGap = -1,
    this.dashOffset = -1,
    this.dashGap = -1,
    this.zigzagOffset = -1,
    this.seed = 0,
    this.disableMultiStroke = false,
    this.disableMultiStrokeFill = false,
    this.preserveVertices = false,
    this.fillShapeRoughnessGain = 0.8,
    this.randomizer,
  });

  /// Maximum random vertex displacement in pixels.
  double maxRandomnessOffset;

  /// Roughness multiplier (`0` disables randomness).
  double roughness;

  /// Curve bowing multiplier for line segments.
  double bowing;

  /// Stroke color string.
  String stroke;

  /// Stroke width in pixels.
  double strokeWidth;

  /// Cardinal spline tightness for `curve` shapes.
  double curveTightness;

  /// Ellipse fitting factor.
  double curveFitting;

  /// Step count used when approximating ellipses.
  double curveStepCount;

  /// Fill color string (`null`, `'none'`, or `'transparent'` disables fill).
  String? fill;

  /// Fill pattern style (`hachure`, `solid`, `zigzag`, `cross-hatch`, etc.).
  String fillStyle;

  /// Stroke weight for pattern fills (`-1` uses `strokeWidth / 2`).
  double fillWeight;

  /// Hachure line angle in degrees.
  double hachureAngle;

  /// Spacing between hachure lines (`-1` uses `strokeWidth * 4`).
  double hachureGap;

  /// Dash length for dashed fills (`-1` uses default).
  double dashOffset;

  /// Gap length for dashed fills (`-1` uses default).
  double dashGap;

  /// Zigzag offset (`-1` uses default).
  double zigzagOffset;

  /// PRNG seed for deterministic output.
  int seed;

  /// When `true`, draws a single outline stroke instead of double-stroke.
  bool disableMultiStroke;

  /// When `true`, draws a single stroke for pattern fills.
  bool disableMultiStrokeFill;

  /// When `true`, endpoints of segments are not randomly displaced.
  bool preserveVertices;

  /// Roughness multiplier applied to pattern fills.
  double fillShapeRoughnessGain;

  /// Optional shared PRNG instance.
  RoughRandom? randomizer;

  /// Returns a copy of these options with selected fields overridden.
  RoughOptions copyWith({
    double? maxRandomnessOffset,
    double? roughness,
    double? bowing,
    String? stroke,
    double? strokeWidth,
    double? curveTightness,
    double? curveFitting,
    double? curveStepCount,
    String? fill,
    String? fillStyle,
    double? fillWeight,
    double? hachureAngle,
    double? hachureGap,
    double? dashOffset,
    double? dashGap,
    double? zigzagOffset,
    int? seed,
    bool? disableMultiStroke,
    bool? disableMultiStrokeFill,
    bool? preserveVertices,
    double? fillShapeRoughnessGain,
    RoughRandom? randomizer,
    bool clearRandomizer = false,
  }) => RoughOptions(
    maxRandomnessOffset: maxRandomnessOffset ?? this.maxRandomnessOffset,
    roughness: roughness ?? this.roughness,
    bowing: bowing ?? this.bowing,
    stroke: stroke ?? this.stroke,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    curveTightness: curveTightness ?? this.curveTightness,
    curveFitting: curveFitting ?? this.curveFitting,
    curveStepCount: curveStepCount ?? this.curveStepCount,
    fill: fill ?? this.fill,
    fillStyle: fillStyle ?? this.fillStyle,
    fillWeight: fillWeight ?? this.fillWeight,
    hachureAngle: hachureAngle ?? this.hachureAngle,
    hachureGap: hachureGap ?? this.hachureGap,
    dashOffset: dashOffset ?? this.dashOffset,
    dashGap: dashGap ?? this.dashGap,
    zigzagOffset: zigzagOffset ?? this.zigzagOffset,
    seed: seed ?? this.seed,
    disableMultiStroke: disableMultiStroke ?? this.disableMultiStroke,
    disableMultiStrokeFill:
        disableMultiStrokeFill ?? this.disableMultiStrokeFill,
    preserveVertices: preserveVertices ?? this.preserveVertices,
    fillShapeRoughnessGain:
        fillShapeRoughnessGain ?? this.fillShapeRoughnessGain,
    randomizer: clearRandomizer ? null : (randomizer ?? this.randomizer),
  );
}
