import 'dart:math' as math;

import '../geometry/bounds.dart';
import 'editor_state.dart';
import 'element_enums.dart';
import 'element_mutation.dart';
import 'element_value_objects.dart';
import 'linear_elements.dart';
import 'point_2d.dart';
import 'shape_drawing.dart';

/// Result returned by [LinearDrawingSession.endPointer].
class LinearPointerUpResult {
  /// Creates a [LinearPointerUpResult].
  const LinearPointerUpResult({required this.isMultiPoint, this.completed});

  /// Finalized linear element when a 2-point drag completed, or `null` when
  /// waiting for more points in multi-point mode.
  final ExcalidrawLinearElement? completed;

  /// Whether the session is now in interactive multi-point mode.
  final bool isMultiPoint;
}

/// Pure-Dart state machine for drawing `line` and `arrow` elements in both
/// 2-point drag mode and multi-point click/tap mode (without binding).
class LinearDrawingSession {
  /// Creates a [LinearDrawingSession] with optional deterministic [random] and
  /// [clock] overrides for testing.
  LinearDrawingSession({math.Random? random, int Function()? clock})
    // ignore: prefer_initializing_formals
    : _random = random,
      // ignore: prefer_initializing_formals
      _clock = clock;

  final math.Random? _random;
  final int Function()? _clock;

  MiDrawTool? _tool;
  Point2D? _origin;
  ExcalidrawLinearElement? _draftElement;
  final List<Point2D> _committedPoints = <Point2D>[];
  bool _isMultiPoint = false;

  /// Tool currently being drawn, or `null` when idle.
  MiDrawTool? get activeTool => _tool;

  /// Current preview element, or `null` when idle.
  ExcalidrawLinearElement? get draftElement => _draftElement;

  /// Whether a linear drawing session is currently active.
  bool get isActive => _draftElement != null;

  /// Whether the session is in multi-point click/tap mode.
  bool get isMultiPoint => _isMultiPoint;

  /// Number of committed vertices so far (at least 1 when active).
  int get committedPointCount => _committedPoints.length;

  /// Returns `true` if [tool] is supported by [LinearDrawingSession].
  static bool supportsTool(MiDrawTool tool) =>
      tool == MiDrawTool.line || tool == MiDrawTool.arrow;

  /// Starts a new linear element at [startPoint], or begins placing the next
  /// vertex when already in multi-point mode.
  ///
  /// Throws [ArgumentError] if [tool] is not `line` or `arrow`.
  ExcalidrawLinearElement start({
    required MiDrawTool tool,
    required Point2D startPoint,
    required EditorStyleState style,
    String? index,
  }) {
    if (!supportsTool(tool)) {
      throw ArgumentError.value(tool, 'tool', 'Expected line or arrow.');
    }

    if (_draftElement != null && _isMultiPoint && _tool == tool) {
      return updateDrag(startPoint)!;
    }

    final id = generateElementId(random: _random);
    final seed = generateElementSeed(random: _random);
    final versionNonce = generateVersionNonce(random: _random);
    final updated = (_clock ?? _defaultNow)();
    final roundness = style.roundness == null
        ? null
        : Roundness(type: RoundnessType.proportionalRadius.jsonValue);

    _committedPoints
      ..clear()
      ..add(const Point2D(0, 0));
    final initialPoints = <Point2D>[const Point2D(0, 0), const Point2D(0, 0)];

    final draft = switch (tool) {
      MiDrawTool.line => ExcalidrawLineElement(
        id: id,
        x: startPoint.x,
        y: startPoint.y,
        points: initialPoints,
        strokeColor: style.strokeColor,
        backgroundColor: style.backgroundColor,
        fillStyle: style.fillStyle,
        strokeWidth: style.strokeWidth,
        strokeStyle: style.strokeStyle,
        roughness: style.roughness,
        opacity: style.opacity,
        roundness: roundness,
        seed: seed,
        versionNonce: versionNonce,
        updated: updated,
        index: index,
      ),
      MiDrawTool.arrow => ExcalidrawArrowElement(
        id: id,
        x: startPoint.x,
        y: startPoint.y,
        points: initialPoints,
        strokeColor: style.strokeColor,
        backgroundColor: style.backgroundColor,
        fillStyle: style.fillStyle,
        strokeWidth: style.strokeWidth,
        strokeStyle: style.strokeStyle,
        roughness: style.roughness,
        opacity: style.opacity,
        roundness: roundness,
        startArrowhead: style.startArrowhead,
        endArrowhead: style.endArrowhead,
        seed: seed,
        versionNonce: versionNonce,
        updated: updated,
        index: index,
      ),
      _ => throw StateError('Unsupported tool: $tool'),
    };

    _tool = tool;
    _origin = startPoint;
    _draftElement = draft;
    _isMultiPoint = false;
    return draft;
  }

  /// Updates the active trailing point during pointer drag.
  ExcalidrawLinearElement? updateDrag(
    Point2D currentPoint, {
    bool snapAngle = false,
  }) => _updateTrailingPoint(currentPoint, snapAngle: snapAngle);

  /// Updates the trailing rubber-band point during hover in multi-point mode.
  ExcalidrawLinearElement? updateHover(
    Point2D currentPoint, {
    bool snapAngle = false,
  }) {
    if (!_isMultiPoint) {
      return null;
    }
    return _updateTrailingPoint(currentPoint, snapAngle: snapAngle);
  }

  /// Handles pointer release at [endPoint].
  ///
  /// On the initial gesture, drags of at least [dragThreshold] complete a
  /// 2-point line/arrow immediately; shorter taps enter multi-point mode.
  /// Subsequent taps in multi-point mode commit vertices when at least
  /// [minSegmentLength] away from the previous vertex.
  LinearPointerUpResult endPointer(
    Point2D endPoint, {
    double dragThreshold = 10.0,
    double minSegmentLength = 2.0,
    bool snapAngle = false,
  }) {
    final draft = _draftElement;
    final origin = _origin;
    if (draft == null || origin == null) {
      return const LinearPointerUpResult(isMultiPoint: false);
    }

    final updated =
        _updateTrailingPoint(endPoint, snapAngle: snapAngle) ?? draft;
    final relEnd = updated.points.last;

    if (!_isMultiPoint) {
      final distance = _hypot(relEnd.x, relEnd.y);
      if (distance >= dragThreshold) {
        final finalized = _withPoints(updated, <Point2D>[
          const Point2D(0, 0),
          relEnd,
        ]);
        cancel();
        return LinearPointerUpResult(completed: finalized, isMultiPoint: false);
      }
      _isMultiPoint = true;
      return const LinearPointerUpResult(isMultiPoint: true);
    }

    final prev = _committedPoints.last;
    final segLen = _hypot(relEnd.x - prev.x, relEnd.y - prev.y);
    if (segLen >= minSegmentLength) {
      _committedPoints.add(relEnd);
      _draftElement = _withPoints(updated, <Point2D>[
        ..._committedPoints,
        relEnd,
      ]);
    }
    return const LinearPointerUpResult(isMultiPoint: true);
  }

  /// Finalizes multi-point drawing, discarding any unconfirmed rubber-band
  /// point. Returns `null` if fewer than 2 points were committed or if total
  /// bounds are smaller than [minLength].
  ExcalidrawLinearElement? finishMultiPoint({double minLength = 2.0}) {
    final draft = _draftElement;
    if (draft == null) {
      return null;
    }
    final points = List<Point2D>.of(_committedPoints);
    cancel();
    if (points.length < 2) {
      return null;
    }
    final bounds = Bounds.fromPoints(points);
    if (bounds.width < minLength && bounds.height < minLength) {
      return null;
    }
    return _withPoints(draft, points);
  }

  /// Cancels the active session and discards the preview element.
  void cancel() {
    _tool = null;
    _origin = null;
    _draftElement = null;
    _committedPoints.clear();
    _isMultiPoint = false;
  }

  ExcalidrawLinearElement? _updateTrailingPoint(
    Point2D currentPoint, {
    required bool snapAngle,
  }) {
    final draft = _draftElement;
    final origin = _origin;
    if (draft == null || origin == null) {
      return null;
    }
    var rel = Point2D(currentPoint.x - origin.x, currentPoint.y - origin.y);
    if (snapAngle && _committedPoints.isNotEmpty) {
      rel = _snapTo15Degrees(_committedPoints.last, rel);
    }
    final nextPoints = <Point2D>[..._committedPoints, rel];
    final next = _withPoints(draft, nextPoints);
    _draftElement = next;
    return next;
  }

  ExcalidrawLinearElement _withPoints(
    ExcalidrawLinearElement element,
    List<Point2D> points,
  ) {
    final bounds = Bounds.fromPoints(points);
    return mutateElement(
      element,
      (current) => switch (current) {
        ExcalidrawLineElement() => current.copyWith(
          points: points,
          width: bounds.width,
          height: bounds.height,
          lastCommittedPoint: _committedPoints.length >= 2
              ? _committedPoints.last
              : null,
        ),
        ExcalidrawArrowElement() => current.copyWith(
          points: points,
          width: bounds.width,
          height: bounds.height,
          lastCommittedPoint: _committedPoints.length >= 2
              ? _committedPoints.last
              : null,
        ),
        _ => current,
      },
      random: _random,
      now: _clock,
    );
  }

  static double _hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

  static Point2D _snapTo15Degrees(Point2D anchor, Point2D target) {
    final dx = target.x - anchor.x;
    final dy = target.y - anchor.y;
    final dist = _hypot(dx, dy);
    if (dist < 1e-6) {
      return target;
    }
    const step = math.pi / 12; // 15 degrees
    final angle = (math.atan2(dy, dx) / step).round() * step;
    return Point2D(
      anchor.x + dist * math.cos(angle),
      anchor.y + dist * math.sin(angle),
    );
  }

  static int _defaultNow() => DateTime.now().millisecondsSinceEpoch;
}
