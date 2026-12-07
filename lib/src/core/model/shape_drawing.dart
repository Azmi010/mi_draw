import 'dart:math' as math;

import 'editor_state.dart';
import 'element_mutation.dart';
import 'element_value_objects.dart';
import 'excalidraw_element.dart';
import 'point_2d.dart';
import 'shape_elements.dart';

const String _idAlphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
const String _indexAlphabet =
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

final math.Random _defaultRandom = math.Random();

int _defaultNow() => DateTime.now().millisecondsSinceEpoch;

/// Generates a 21-character URL-safe element identifier compatible with
/// Excalidraw's NanoID format.
String generateElementId({math.Random? random}) {
  final rng = random ?? _defaultRandom;
  final buffer = StringBuffer();
  for (var i = 0; i < 21; i++) {
    buffer.write(_idAlphabet[rng.nextInt(_idAlphabet.length)]);
  }
  return buffer.toString();
}

/// Generates a 31-bit non-negative `seed` integer for rough.js rendering.
int generateElementSeed({math.Random? random}) =>
    (random ?? _defaultRandom).nextInt(0x7fffffff);

/// Computes an `index` string that sorts lexicographically after all
/// non-null `index` values in [elements].
///
/// Returns `'a0'` when [elements] is empty, or `null` when [elements] contains
/// an element without an `index` (preserving list-order fallback).
String? nextElementIndex(List<ExcalidrawElement> elements) {
  if (elements.isEmpty) {
    return 'a0';
  }
  String? maxIndex;
  for (final element in elements) {
    final idx = element.index;
    if (idx == null) {
      return null;
    }
    if (maxIndex == null || idx.compareTo(maxIndex) > 0) {
      maxIndex = idx;
    }
  }
  if (maxIndex == null || maxIndex.isEmpty) {
    return 'a0';
  }
  final lastChar = maxIndex[maxIndex.length - 1];
  final pos = _indexAlphabet.indexOf(lastChar);
  if (pos >= 0 && pos + 1 < _indexAlphabet.length) {
    return '${maxIndex.substring(0, maxIndex.length - 1)}'
        '${_indexAlphabet[pos + 1]}';
  }
  return '${maxIndex}0';
}

/// Pure-Dart state machine for drawing `rectangle`, `ellipse`, and `diamond`
/// elements with live preview bounds and optional Shift/Alt modifiers.
class ShapeDrawingSession {
  /// Creates a [ShapeDrawingSession] with optional deterministic [random] and
  /// [clock] overrides for testing.
  ShapeDrawingSession({math.Random? random, int Function()? clock})
    // ignore: prefer_initializing_formals
    : _random = random,
      // ignore: prefer_initializing_formals
      _clock = clock;

  final math.Random? _random;
  final int Function()? _clock;

  MiDrawTool? _tool;
  Point2D? _startPoint;
  ExcalidrawElement? _draftElement;

  /// Tool currently being drawn, or `null` when idle.
  MiDrawTool? get activeTool => _tool;

  /// Scene-space anchor point where the drag started, or `null` when idle.
  Point2D? get startPoint => _startPoint;

  /// Current preview element, or `null` when idle.
  ExcalidrawElement? get draftElement => _draftElement;

  /// Whether a shape drawing gesture is currently active.
  bool get isActive => _draftElement != null;

  /// Returns `true` if [tool] is supported by [ShapeDrawingSession].
  static bool supportsTool(MiDrawTool tool) =>
      tool == MiDrawTool.rectangle ||
      tool == MiDrawTool.ellipse ||
      tool == MiDrawTool.diamond;

  /// Begins a new shape drawing session at [startPoint] using [style].
  ///
  /// Throws [ArgumentError] if [tool] is not a basic shape tool.
  ExcalidrawElement start({
    required MiDrawTool tool,
    required Point2D startPoint,
    required EditorStyleState style,
    String? index,
  }) {
    if (!supportsTool(tool)) {
      throw ArgumentError.value(
        tool,
        'tool',
        'Expected rectangle, ellipse, or diamond.',
      );
    }
    final id = generateElementId(random: _random);
    final seed = generateElementSeed(random: _random);
    final versionNonce = generateVersionNonce(random: _random);
    final updated = (_clock ?? _defaultNow)();
    final roundness = style.roundness == null
        ? null
        : Roundness(type: style.roundness!.jsonValue);

    final draft = switch (tool) {
      MiDrawTool.rectangle => ExcalidrawRectangleElement(
        id: id,
        x: startPoint.x,
        y: startPoint.y,
        width: 0,
        height: 0,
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
      MiDrawTool.ellipse => ExcalidrawEllipseElement(
        id: id,
        x: startPoint.x,
        y: startPoint.y,
        width: 0,
        height: 0,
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
      MiDrawTool.diamond => ExcalidrawDiamondElement(
        id: id,
        x: startPoint.x,
        y: startPoint.y,
        width: 0,
        height: 0,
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
      _ => throw StateError('Unsupported tool: $tool'),
    };

    _tool = tool;
    _startPoint = startPoint;
    _draftElement = draft;
    return draft;
  }

  /// Updates the preview element's geometry for [currentPoint].
  ///
  /// - [keepAspectRatio]: Constrains width and height to equal values (square
  ///   or circle).
  /// - [fromCenter]: Expands symmetrically around [startPoint].
  ///
  /// Returns the updated preview element, or `null` if no session is active.
  ExcalidrawElement? update(
    Point2D currentPoint, {
    bool keepAspectRatio = false,
    bool fromCenter = false,
  }) {
    final start = _startPoint;
    final current = _draftElement;
    if (start == null || current == null) {
      return null;
    }

    final dx = currentPoint.x - start.x;
    final dy = currentPoint.y - start.y;

    var rawWidth = dx.abs();
    var rawHeight = dy.abs();
    if (keepAspectRatio) {
      final side = math.max(rawWidth, rawHeight);
      rawWidth = side;
      rawHeight = side;
    }

    final double x;
    final double y;
    final double width;
    final double height;
    if (fromCenter) {
      width = rawWidth * 2;
      height = rawHeight * 2;
      x = start.x - rawWidth;
      y = start.y - rawHeight;
    } else {
      width = rawWidth;
      height = rawHeight;
      x = dx >= 0 ? start.x : start.x - rawWidth;
      y = dy >= 0 ? start.y : start.y - rawHeight;
    }

    final next = mutateElement(
      current,
      (element) => switch (element) {
        ExcalidrawRectangleElement() => element.copyWith(
          x: x,
          y: y,
          width: width,
          height: height,
        ),
        ExcalidrawEllipseElement() => element.copyWith(
          x: x,
          y: y,
          width: width,
          height: height,
        ),
        ExcalidrawDiamondElement() => element.copyWith(
          x: x,
          y: y,
          width: width,
          height: height,
        ),
        _ => element,
      },
      random: _random,
      now: _clock,
    );
    _draftElement = next;
    return next;
  }

  /// Finalizes and clears the active session.
  ///
  /// Returns `null` if no session is active or if both `width` and `height`
  /// are smaller than [minSize] (preventing accidental zero-size shapes).
  ExcalidrawElement? finish({double minSize = 2.0}) {
    final draft = _draftElement;
    cancel();
    if (draft == null) {
      return null;
    }
    if (draft.width < minSize && draft.height < minSize) {
      return null;
    }
    return draft;
  }

  /// Cancels the active session and discards the preview element.
  void cancel() {
    _tool = null;
    _startPoint = null;
    _draftElement = null;
  }
}
