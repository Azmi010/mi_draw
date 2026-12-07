import 'dart:math' as math;

import '../geometry/bounds.dart';
import 'editor_state.dart';
import 'element_mutation.dart';
import 'point_2d.dart';
import 'shape_drawing.dart';
import 'special_elements.dart';

/// Pure-Dart state machine for drawing `freedraw` strokes with optional real
/// stylus pressure or velocity-simulated pressure.
class FreedrawDrawingSession {
  /// Creates a [FreedrawDrawingSession] with optional deterministic [random]
  /// and [clock] overrides for testing.
  FreedrawDrawingSession({math.Random? random, int Function()? clock})
    // ignore: prefer_initializing_formals
    : _random = random,
      // ignore: prefer_initializing_formals
      _clock = clock;

  final math.Random? _random;
  final int Function()? _clock;

  Point2D? _origin;
  ExcalidrawFreedrawElement? _draftElement;
  final List<Point2D> _points = <Point2D>[];
  final List<double> _pressures = <double>[];
  bool _simulatePressure = true;

  /// Current preview element, or `null` when idle.
  ExcalidrawFreedrawElement? get draftElement => _draftElement;

  /// Whether a freedraw stroke is currently being recorded.
  bool get isActive => _draftElement != null;

  /// Whether the active stroke uses simulated (velocity-based) pressure.
  bool get simulatePressure => _simulatePressure;

  /// Begins a new freedraw stroke at [startPoint].
  ///
  /// Set [simulatePressure] to `false` for stylus input and pass the initial
  /// normalized [pressure] (`0.0..1.0`).
  ExcalidrawFreedrawElement start({
    required Point2D startPoint,
    required EditorStyleState style,
    bool simulatePressure = true,
    double pressure = 0.5,
    String? index,
  }) {
    final id = generateElementId(random: _random);
    final seed = generateElementSeed(random: _random);
    final versionNonce = generateVersionNonce(random: _random);
    final updated = (_clock ?? _defaultNow)();

    _origin = startPoint;
    _simulatePressure = simulatePressure;
    _points
      ..clear()
      ..add(const Point2D(0, 0));
    _pressures.clear();
    if (!simulatePressure) {
      _pressures.add(pressure.clamp(0.0, 1.0));
    }

    final draft = ExcalidrawFreedrawElement(
      id: id,
      x: startPoint.x,
      y: startPoint.y,
      points: _points,
      pressures: _pressures,
      simulatePressure: simulatePressure,
      strokeColor: style.strokeColor,
      backgroundColor: style.backgroundColor,
      fillStyle: style.fillStyle,
      strokeWidth: style.strokeWidth,
      strokeStyle: style.strokeStyle,
      roughness: style.roughness,
      opacity: style.opacity,
      seed: seed,
      versionNonce: versionNonce,
      updated: updated,
      index: index,
    );
    _draftElement = draft;
    return draft;
  }

  /// Appends a sampled point to the active stroke.
  ///
  /// Points closer than [minPointDistance] to the previous point are skipped
  /// to keep the `perfect-freehand` outline smooth.
  ExcalidrawFreedrawElement? addPoint(
    Point2D point, {
    double pressure = 0.5,
    double minPointDistance = 1.0,
  }) {
    final draft = _draftElement;
    final origin = _origin;
    if (draft == null || origin == null) {
      return null;
    }

    final rel = Point2D(point.x - origin.x, point.y - origin.y);
    final last = _points.last;
    final dx = rel.x - last.x;
    final dy = rel.y - last.y;
    if (dx * dx + dy * dy < minPointDistance * minPointDistance) {
      return draft;
    }

    _points.add(rel);
    if (!_simulatePressure) {
      _pressures.add(pressure.clamp(0.0, 1.0));
    }

    final bounds = Bounds.fromPoints(_points);
    final next = mutateElement(
      draft,
      (current) => current.copyWith(
        points: List<Point2D>.of(_points),
        pressures: List<double>.of(_pressures),
        width: bounds.width,
        height: bounds.height,
      ),
      random: _random,
      now: _clock,
    );
    _draftElement = next;
    return next;
  }

  /// Finalizes the stroke, setting `lastCommittedPoint` for tapered end-cap
  /// rendering, and resets the session.
  ExcalidrawFreedrawElement? finish({Point2D? endPoint, double? pressure}) {
    if (endPoint != null) {
      addPoint(endPoint, pressure: pressure ?? 0.5, minPointDistance: 0.25);
    }
    final draft = _draftElement;
    if (draft == null) {
      return null;
    }
    final lastPoint = _points.last;
    final bounds = Bounds.fromPoints(_points);
    final finalized = mutateElement(
      draft,
      (current) => current.copyWith(
        points: List<Point2D>.of(_points),
        pressures: List<double>.of(_pressures),
        width: bounds.width,
        height: bounds.height,
        lastCommittedPoint: lastPoint,
      ),
      random: _random,
      now: _clock,
    );
    cancel();
    return finalized;
  }

  /// Cancels the active stroke and discards the preview element.
  void cancel() {
    _origin = null;
    _draftElement = null;
    _points.clear();
    _pressures.clear();
    _simulatePressure = true;
  }

  static int _defaultNow() => DateTime.now().millisecondsSinceEpoch;
}
