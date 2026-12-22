import 'dart:math' as math;

import '../geometry/bounds.dart';
import '../geometry/element_bounds.dart';
import '../model/element_value_objects.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/opaque_element.dart';
import '../model/point_2d.dart';
import '../model/shape_drawing.dart';
import '../model/shape_elements.dart';
import '../model/special_elements.dart';

/// Corner radius (in scene units) used by Excalidraw frames.
const double frameBorderRadius = 8;

/// Vertical gap (in scene units) between a frame's top edge and its label.
const double frameLabelVerticalGap = 4;

/// Label font size (in scene units) rendered above a frame.
const double frameLabelFontSize = 14;

/// Default stroke color for newly created Excalidraw frames.
const String defaultFrameStrokeColor = '#bbb';

/// Returns a copy of [element] with its `frameId` set to [frameId].
T copyWithFrameId<T extends ExcalidrawElement>(T element, String? frameId) =>
    switch (element) {
      ExcalidrawRectangleElement e => e.copyWith(frameId: frameId),
      ExcalidrawEllipseElement e => e.copyWith(frameId: frameId),
      ExcalidrawDiamondElement e => e.copyWith(frameId: frameId),
      ExcalidrawLineElement e => e.copyWith(frameId: frameId),
      ExcalidrawArrowElement e => e.copyWith(frameId: frameId),
      ExcalidrawFreedrawElement e => e.copyWith(frameId: frameId),
      ExcalidrawTextElement e => e.copyWith(frameId: frameId),
      ExcalidrawImageElement e => e.copyWith(frameId: frameId),
      ExcalidrawFrameElement e => e.copyWith(frameId: frameId),
      ExcalidrawOpaqueElement e => e.copyWith(frameId: frameId),
      RawExcalidrawElement e => e.copyWith(frameId: frameId),
      _ => element,
    } as T;

/// Returns all active (non-deleted) elements whose `frameId` matches [frameId].
List<ExcalidrawElement> getElementsInFrame(
  Iterable<ExcalidrawElement> elements,
  String frameId, {
  bool includeDeleted = false,
}) => <ExcalidrawElement>[
  for (final element in elements)
    if ((includeDeleted || !element.isDeleted) && element.frameId == frameId)
      element,
];

/// Returns a map of active [ExcalidrawFrameElement]s keyed by element ID.
Map<String, ExcalidrawFrameElement> getFramesById(
  Iterable<ExcalidrawElement> elements,
) => <String, ExcalidrawFrameElement>{
  for (final element in elements)
    if (!element.isDeleted && element is ExcalidrawFrameElement)
      element.id: element,
};

/// Returns `true` if [element]'s center lies inside [frame]'s unrotated
/// bounds.
bool isElementCenterInFrame(
  ExcalidrawElement element,
  ExcalidrawFrameElement frame,
) {
  if (element.id == frame.id ||
      element.isDeleted ||
      element is ExcalidrawFrameElement ||
      element is ExcalidrawOpaqueElement) {
    return false;
  }
  final center = getElementBounds(element).center;
  final frameBounds = getElementBounds(frame);
  return center.x >= frameBounds.minX &&
      center.x <= frameBounds.maxX &&
      center.y >= frameBounds.minY &&
      center.y <= frameBounds.maxY;
}

/// Returns the topmost active [ExcalidrawFrameElement] whose bounds contain
/// [element]'s center, or `null` if none match.
ExcalidrawFrameElement? findContainingFrame(
  ExcalidrawElement element,
  Iterable<ExcalidrawElement> elements,
) {
  ExcalidrawFrameElement? match;
  for (final candidate in elements) {
    if (candidate is ExcalidrawFrameElement &&
        !candidate.isDeleted &&
        isElementCenterInFrame(element, candidate)) {
      match = candidate;
    }
  }
  return match;
}

/// Returns the display label for [frame] (`frame.name` if non-empty, else
/// `'Frame'`).
String getFrameDisplayName(ExcalidrawFrameElement frame) {
  final trimmed = frame.name?.trim() ?? '';
  return trimmed.isEmpty ? 'Frame' : trimmed;
}

/// Computes the next sequential default frame name (`'Frame 1'`, `'Frame 2'`,
/// etc.) based on existing active frames in [elements].
String nextFrameName(Iterable<ExcalidrawElement> elements) {
  var maxNum = 0;
  final pattern = RegExp(r'^Frame\s+(\d+)$');
  for (final element in elements) {
    if (element is ExcalidrawFrameElement && !element.isDeleted) {
      final match = pattern.firstMatch(element.name?.trim() ?? '');
      if (match != null) {
        final num = int.tryParse(match.group(1) ?? '');
        if (num != null && num > maxNum) {
          maxNum = num;
        }
      }
    }
  }
  return 'Frame ${maxNum + 1}';
}

/// Pure-Dart state machine for drawing [ExcalidrawFrameElement]s by dragging a
/// rectangle on the canvas.
class FrameDrawingSession {
  /// Creates a [FrameDrawingSession] with optional deterministic [random] and
  /// [clock] overrides for testing.
  FrameDrawingSession({this._random, this._clock});

  final math.Random? _random;
  final int Function()? _clock;

  Point2D? _origin;
  ExcalidrawFrameElement? _draft;

  /// Whether a frame drawing gesture is currently active.
  bool get isActive => _draft != null;

  /// Current preview frame element, or `null` when idle.
  ExcalidrawFrameElement? get draftElement => _draft;

  /// Starts a new frame drawing gesture at [scenePoint].
  ExcalidrawFrameElement start(
    Point2D scenePoint, {
    required String name,
    String? index,
  }) {
    final nowMs = (_clock ?? () => DateTime.now().millisecondsSinceEpoch)();
    _origin = scenePoint;
    _draft = ExcalidrawFrameElement(
      id: generateElementId(random: _random),
      name: name,
      x: scenePoint.x,
      y: scenePoint.y,
      width: 0,
      height: 0,
      strokeColor: defaultFrameStrokeColor,
      roundness: Roundness(type: 2),
      seed: generateElementSeed(random: _random),
      versionNonce: generateElementSeed(random: _random),
      updated: nowMs,
      index: index,
    );
    return _draft!;
  }

  /// Updates the active frame bounds to [scenePoint].
  ExcalidrawFrameElement? update(Point2D scenePoint) {
    final origin = _origin;
    final current = _draft;
    if (origin == null || current == null) {
      return null;
    }
    final bounds = Bounds.fromPoints(<Point2D>[origin, scenePoint]);
    return _draft = current.copyWith(
      x: bounds.minX,
      y: bounds.minY,
      width: bounds.width,
      height: bounds.height,
    );
  }

  /// Finalizes and returns the drawn frame element, or `null` if it is
  /// smaller than [minSize] in either dimension.
  ExcalidrawFrameElement? finish({double minSize = 16}) {
    final current = _draft;
    cancel();
    if (current == null ||
        current.width.abs() < minSize ||
        current.height.abs() < minSize) {
      return null;
    }
    return current;
  }

  /// Cancels the active frame drawing gesture.
  void cancel() {
    _origin = null;
    _draft = null;
  }
}
