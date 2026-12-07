import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/geometry/viewport.dart';
import '../core/math/vector_2d.dart';
import '../core/model/editor_state.dart';
import '../core/model/point_2d.dart';
import '../render/mi_draw_controller.dart';

/// High-level interaction phase resolved by [MiDrawGestureRecognizer].
enum CanvasInteractionPhase {
  /// No active pointer interaction.
  idle,

  /// Buffering touch finger #1 during the pinch grace window.
  disambiguating,

  /// Creating a shape, line, arrow, freedraw stroke, or text element.
  drawing,

  /// Erasing elements along the pointer path.
  erasing,

  /// Selecting or transforming elements with [MiDrawTool.selection].
  selecting,

  /// Panning the canvas viewport.
  panning,

  /// Multi-touch or trackpad pinch-to-zoom and pan.
  pinchZoomPan,
}

/// Single sampled pointer point in screen and scene coordinates.
class CanvasGestureSample {
  /// Creates a [CanvasGestureSample].
  const CanvasGestureSample({
    required this.screenPosition,
    required this.scenePosition,
    required this.pressure,
    required this.tilt,
    required this.orientation,
    required this.radiusMajor,
    required this.kind,
    required this.timestampMs,
  });

  /// Position in widget-local logical pixels.
  final Offset screenPosition;

  /// Position converted to scene coordinates.
  final Offset scenePosition;

  /// Normalized pointer pressure (`0.0..1.0`, or `1.0` when unavailable).
  final double pressure;

  /// Stylus tilt angle in radians.
  final double tilt;

  /// Stylus orientation angle in radians.
  final double orientation;

  /// Contact major radius in logical pixels.
  final double radiusMajor;

  /// Hardware device kind (`touch`, `stylus`, `mouse`, `trackpad`).
  final PointerDeviceKind kind;

  /// Monotonic event timestamp in milliseconds.
  final int timestampMs;
}

/// Configuration for [MiDrawGestureRecognizer] and [MiDrawGestureSurface].
class CanvasGestureConfig {
  /// Creates a [CanvasGestureConfig] with S0.10 / ADR-0005 defaults.
  const CanvasGestureConfig({
    this.pinchGraceMs = 55,
    this.drawCommitSlop = 22.0,
    this.palmRadiusThreshold = 25.0,
    this.palmStylusCooldownMs = 350,
    this.doubleTapWindowMs = 300,
    this.doubleTapSlop = 24.0,
    this.stylusOnlyDraw = false,
    this.enablePan = true,
    this.enableZoom = true,
    this.minZoom = SceneViewport.minZoom,
    this.maxZoom = SceneViewport.maxZoom,
  });

  /// Grace window (ms) to wait for a 2nd finger before committing touch input.
  final int pinchGraceMs;

  /// Movement threshold (dp) that commits touch input before [pinchGraceMs].
  final double drawCommitSlop;

  /// Touch `radiusMajor` (dp) at or above which input is rejected as a palm.
  final double palmRadiusThreshold;

  /// Cooldown (ms) after stylus activity during which touch is treated as palm.
  final int palmStylusCooldownMs;

  /// Maximum interval (ms) between two taps to trigger a passive double-tap.
  final int doubleTapWindowMs;

  /// Maximum distance (dp) between two taps to trigger a passive double-tap.
  final double doubleTapSlop;

  /// When `true`, touch input only navigates and never draws.
  final bool stylusOnlyDraw;

  /// Whether viewport panning is enabled.
  final bool enablePan;

  /// Whether viewport zooming is enabled.
  final bool enableZoom;

  /// Minimum allowed zoom factor.
  final double minZoom;

  /// Maximum allowed zoom factor.
  final double maxZoom;
}

/// Callbacks invoked by [MiDrawGestureRecognizer] and [MiDrawGestureSurface]
/// for tool actions, navigation, hover, and passive double-tap.
class CanvasGestureCallbacks {
  /// Creates a [CanvasGestureCallbacks].
  const CanvasGestureCallbacks({
    this.onActionStart,
    this.onActionUpdate,
    this.onActionEnd,
    this.onActionCancel,
    this.onDoubleTap,
    this.onHover,
    this.onPhaseChanged,
    this.onConflictDetected,
  });

  /// Called when a drawing, selection, or eraser gesture starts.
  final void Function(MiDrawTool tool, CanvasGestureSample sample)?
  onActionStart;

  /// Called as the active gesture pointer moves.
  final void Function(MiDrawTool tool, CanvasGestureSample sample)?
  onActionUpdate;

  /// Called when the active gesture completes normally.
  final void Function(MiDrawTool tool, CanvasGestureSample sample)? onActionEnd;

  /// Called when an active gesture is cancelled (e.g. OS edge-swipe or pinch).
  final void Function(MiDrawTool tool)? onActionCancel;

  /// Called on passive post-up double-tap without delaying single strokes.
  final void Function(CanvasGestureSample sample)? onDoubleTap;

  /// Called on mouse/stylus hover movement.
  final void Function(Offset screenPosition, Offset scenePosition)? onHover;

  /// Called whenever [CanvasInteractionPhase] changes.
  final void Function(CanvasInteractionPhase phase)? onPhaseChanged;

  /// Optional diagnostic hook when a conflict (palm, cancelled stroke) is
  /// intercepted by the explicit arena.
  final void Function(String conflictType)? onConflictDetected;
}

class _TrackedPointer {
  _TrackedPointer({
    required this.pointer,
    required this.kind,
    required this.downPosition,
    required this.position,
    required this.buttons,
  }) : lastPosition = position;

  final int pointer;
  final PointerDeviceKind kind;
  final Offset downPosition;
  Offset position;
  Offset lastPosition;
  int buttons;
}

/// Explicit `OneSequenceGestureRecognizer` implementing the S0.10 / ADR-0005
/// canvas gesture arena.
///
/// Prevents stray dots before 2-finger pinch (`55 ms` / `22 dp` touch buffer),
/// locks 2->1 finger lift transitions to navigation until all pointers lift,
/// provides zero-delay paths for mouse and stylus, and supports both native
/// trackpad pan-zoom and Web pointer signals.
class MiDrawGestureRecognizer extends OneSequenceGestureRecognizer {
  /// Creates a [MiDrawGestureRecognizer].
  MiDrawGestureRecognizer({
    required this.controller,
    this.config = const CanvasGestureConfig(),
    this.callbacks = const CanvasGestureCallbacks(),
    int Function()? clock,
    super.debugOwner,
  }) : _clock = clock ?? _defaultClock;

  /// Controller providing active tool, view mode, and viewport operations.
  MiDrawController controller;

  /// Gesture disambiguation and navigation configuration.
  CanvasGestureConfig config;

  /// Callbacks for resolved tool actions, hover, and passive double-tap.
  CanvasGestureCallbacks callbacks;

  final int Function() _clock;

  final Map<int, _TrackedPointer> _activePointers = <int, _TrackedPointer>{};
  final List<CanvasGestureSample> _pendingTouchSamples =
      <CanvasGestureSample>[];

  CanvasInteractionPhase _phase = CanvasInteractionPhase.idle;
  Timer? _graceTimer;
  int? _primaryActionPointer;
  MiDrawTool? _activeActionTool;
  bool _navigationLockedUntilAllUp = false;

  /// Whether the `Space` modifier is currently held for temporary pan.
  bool spacePressed = false;
  bool _activeStylusDown = false;
  int _lastStylusUpMs = -1000000;
  int? _lastTapUpMs;
  Offset? _lastTapUpPosition;

  // Trackpad pan-zoom tracking (native desktop).
  double _lastTrackpadScale = 1;

  // Multi-touch pinch tracking.
  double? _lastPinchDistance;
  Offset? _lastPinchFocal;

  static int _defaultClock() => DateTime.now().millisecondsSinceEpoch;

  /// Current resolved interaction phase.
  CanvasInteractionPhase get phase => _phase;

  @override
  String get debugDescription => 'mi_draw_canvas_gesture';

  @override
  bool isPointerAllowed(PointerDownEvent event) {
    if (_isPalmTouch(event)) {
      callbacks.onConflictDetected?.call('palm_rejected');
      return false;
    }
    return super.isPointerAllowed(event);
  }

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => true;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _handlePointerDown(event);
  }

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    super.addAllowedPointerPanZoom(event);
    resolve(GestureDisposition.accepted);
    _lastTrackpadScale = 1;
    _setPhase(CanvasInteractionPhase.pinchZoomPan);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _handlePointerMove(event);
    } else if (event is PointerUpEvent) {
      _handlePointerUp(event);
    } else if (event is PointerCancelEvent) {
      _handlePointerCancel(event);
    } else if (event is PointerPanZoomUpdateEvent) {
      _handlePanZoomUpdate(event);
    } else if (event is PointerPanZoomEndEvent) {
      _handlePanZoomEnd(event);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _cancelGraceTimer();
    _pendingTouchSamples.clear();
    _activePointers.clear();
    _primaryActionPointer = null;
    _activeActionTool = null;
    _navigationLockedUntilAllUp = false;
    _lastPinchDistance = null;
    _lastPinchFocal = null;
    _setPhase(CanvasInteractionPhase.idle);
  }

  @override
  void dispose() {
    _cancelGraceTimer();
    super.dispose();
  }

  void _setPhase(CanvasInteractionPhase next) {
    if (_phase == next) {
      return;
    }
    _phase = next;
    callbacks.onPhaseChanged?.call(next);
  }

  bool _isStylus(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.stylus ||
      kind == PointerDeviceKind.invertedStylus;

  bool _isPalmTouch(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) {
      return false;
    }
    if (event.radiusMajor >= config.palmRadiusThreshold) {
      return true;
    }
    if (_activeStylusDown) {
      return true;
    }
    final nowMs = _clock();
    return (nowMs - _lastStylusUpMs) <= config.palmStylusCooldownMs;
  }

  CanvasGestureSample _sampleFromEvent(PointerEvent event) {
    final scenePoint = controller.viewport.viewportToScene(
      Point2D(event.localPosition.dx, event.localPosition.dy),
    );
    return CanvasGestureSample(
      screenPosition: event.localPosition,
      scenePosition: Offset(scenePoint.x, scenePoint.y),
      pressure: event.pressureMax > event.pressureMin
          ? ((event.pressure - event.pressureMin) /
                    (event.pressureMax - event.pressureMin))
                .clamp(0.0, 1.0)
          : 1.0,
      tilt: event.tilt,
      orientation: event.orientation,
      radiusMajor: event.radiusMajor,
      kind: event.kind,
      timestampMs: _clock(),
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    final tracked = _TrackedPointer(
      pointer: event.pointer,
      kind: event.kind,
      downPosition: event.localPosition,
      position: event.localPosition,
      buttons: event.buttons,
    );
    _activePointers[event.pointer] = tracked;

    if (_isStylus(event.kind)) {
      _activeStylusDown = true;
    }

    // Claim the arena immediately so ancestor Scrollables cannot steal drags.
    resolvePointer(event.pointer, GestureDisposition.accepted);

    // 2+ pointers always transition into pinchZoomPan navigation.
    if (_activePointers.length >= 2) {
      _enterPinchZoomPan();
      return;
    }

    // Navigation-only triggers (middle mouse, Space+Drag, hand tool, view mode,
    // or touch when stylusOnlyDraw is active).
    final isMiddleMouse =
        event.kind == PointerDeviceKind.mouse &&
        (event.buttons & kMiddleMouseButton) != 0;
    final isNavigationOnly =
        _navigationLockedUntilAllUp ||
        isMiddleMouse ||
        spacePressed ||
        controller.viewModeEnabled ||
        controller.activeTool == MiDrawTool.hand ||
        (config.stylusOnlyDraw && event.kind == PointerDeviceKind.touch);

    if (isNavigationOnly) {
      _navigationLockedUntilAllUp = true;
      _setPhase(CanvasInteractionPhase.panning);
      return;
    }

    final sample = _sampleFromEvent(event);
    final tool = controller.activeTool;

    // Mouse and stylus bypass the 55 ms touch disambiguation buffer.
    if (event.kind != PointerDeviceKind.touch) {
      _commitActionStart(event.pointer, tool, sample);
      return;
    }

    // Touch finger #1 enters the 55 ms / 22 dp disambiguation buffer.
    _pendingTouchSamples
      ..clear()
      ..add(sample);
    _primaryActionPointer = event.pointer;
    _activeActionTool = tool;
    _setPhase(CanvasInteractionPhase.disambiguating);
    _startGraceTimer();
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final tracked = _activePointers[event.pointer];
    if (tracked == null) {
      return;
    }
    tracked
      ..lastPosition = tracked.position
      ..position = event.localPosition
      ..buttons = event.buttons;

    if (_phase == CanvasInteractionPhase.pinchZoomPan &&
        _activePointers.length >= 2) {
      _applyMultiTouchPinchPan();
      return;
    }

    if (_phase == CanvasInteractionPhase.panning ||
        _navigationLockedUntilAllUp) {
      final delta = tracked.position - tracked.lastPosition;
      if (config.enablePan && delta != Offset.zero) {
        controller.viewportController.panBy(Vector2D(delta.dx, delta.dy));
      }
      return;
    }

    final sample = _sampleFromEvent(event);
    if (_phase == CanvasInteractionPhase.disambiguating &&
        event.pointer == _primaryActionPointer) {
      _pendingTouchSamples.add(sample);
      final distance = (event.localPosition - tracked.downPosition).distance;
      if (distance >= config.drawCommitSlop) {
        _flushPendingTouchSamples();
      }
      return;
    }

    if (_isActionPhase && event.pointer == _primaryActionPointer) {
      final tool = _activeActionTool ?? controller.activeTool;
      callbacks.onActionUpdate?.call(tool, sample);
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    final tracked = _activePointers.remove(event.pointer);
    if (_isStylus(event.kind)) {
      _activeStylusDown = false;
      _lastStylusUpMs = _clock();
    }

    if (_phase == CanvasInteractionPhase.disambiguating &&
        event.pointer == _primaryActionPointer) {
      // Quick tap within 55 ms: commit start + end retroactively.
      _cancelGraceTimer();
      _flushPendingTouchSamples(requireActivePointer: false);
      final sample = _sampleFromEvent(event);
      final tool = _activeActionTool ?? controller.activeTool;
      callbacks.onActionEnd?.call(tool, sample);
      _maybeEmitDoubleTap(tracked, sample);
      _primaryActionPointer = null;
      _activeActionTool = null;
      _setPhase(CanvasInteractionPhase.idle);
      stopTrackingPointer(event.pointer);
      return;
    }

    if (_isActionPhase && event.pointer == _primaryActionPointer) {
      final sample = _sampleFromEvent(event);
      final tool = _activeActionTool ?? controller.activeTool;
      callbacks.onActionEnd?.call(tool, sample);
      _maybeEmitDoubleTap(tracked, sample);
      _primaryActionPointer = null;
      _activeActionTool = null;
    }

    if (_activePointers.length == 1 && _navigationLockedUntilAllUp) {
      // 2->1 finger lift: stay locked in panning, never fall back to draw.
      _lastPinchDistance = null;
      _lastPinchFocal = null;
      _setPhase(CanvasInteractionPhase.panning);
    } else if (_activePointers.isEmpty) {
      _navigationLockedUntilAllUp = false;
      _lastPinchDistance = null;
      _lastPinchFocal = null;
      _setPhase(CanvasInteractionPhase.idle);
    }

    stopTrackingPointer(event.pointer);
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    final tracked = _activePointers.remove(event.pointer);
    if (tracked != null && _isStylus(tracked.kind)) {
      _activeStylusDown = false;
      _lastStylusUpMs = _clock();
    }

    if (_phase == CanvasInteractionPhase.disambiguating &&
        event.pointer == _primaryActionPointer) {
      _cancelGraceTimer();
      _pendingTouchSamples.clear();
      _primaryActionPointer = null;
      _activeActionTool = null;
      callbacks.onConflictDetected?.call('disambiguation_cancelled');
    } else if (_isActionPhase && event.pointer == _primaryActionPointer) {
      final tool = _activeActionTool ?? controller.activeTool;
      callbacks.onActionCancel?.call(tool);
      _primaryActionPointer = null;
      _activeActionTool = null;
      callbacks.onConflictDetected?.call('action_cancelled');
    }

    if (_activePointers.isEmpty) {
      _navigationLockedUntilAllUp = false;
      _lastPinchDistance = null;
      _lastPinchFocal = null;
      _setPhase(CanvasInteractionPhase.idle);
    }

    stopTrackingPointer(event.pointer);
  }

  void _handlePanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (config.enablePan && event.panDelta != Offset.zero) {
      controller.viewportController.panBy(
        Vector2D(event.panDelta.dx, event.panDelta.dy),
      );
    }
    if (config.enableZoom &&
        event.scale != 1.0 &&
        (event.scale - _lastTrackpadScale).abs() > 1e-6) {
      final factor = event.scale / _lastTrackpadScale;
      _lastTrackpadScale = event.scale;
      controller.viewportController.zoomTo(
        controller.viewport.zoom * factor,
        focalPoint: Point2D(event.localPosition.dx, event.localPosition.dy),
        minZoom: config.minZoom,
        maxZoom: config.maxZoom,
      );
    }
  }

  void _handlePanZoomEnd(PointerPanZoomEndEvent event) {
    _lastTrackpadScale = 1;
    stopTrackingPointer(event.pointer);
    if (_activePointers.isEmpty) {
      _setPhase(CanvasInteractionPhase.idle);
    }
  }

  void _enterPinchZoomPan() {
    _cancelGraceTimer();
    if (_phase == CanvasInteractionPhase.disambiguating) {
      _pendingTouchSamples.clear();
      _primaryActionPointer = null;
      _activeActionTool = null;
      callbacks.onConflictDetected?.call('pinch_prevented_stray_stroke');
    } else if (_isActionPhase) {
      final tool = _activeActionTool ?? controller.activeTool;
      callbacks.onActionCancel?.call(tool);
      _primaryActionPointer = null;
      _activeActionTool = null;
    }

    _navigationLockedUntilAllUp = true;
    final pair = _activePointers.values.take(2).toList(growable: false);
    if (pair.length == 2) {
      _lastPinchDistance = (pair[0].position - pair[1].position).distance;
      _lastPinchFocal = (pair[0].position + pair[1].position) / 2;
    }
    _setPhase(CanvasInteractionPhase.pinchZoomPan);
  }

  void _applyMultiTouchPinchPan() {
    final pair = _activePointers.values.take(2).toList(growable: false);
    if (pair.length < 2) {
      return;
    }
    final focal = (pair[0].position + pair[1].position) / 2;
    final distance = (pair[0].position - pair[1].position).distance;

    if (config.enablePan && _lastPinchFocal != null) {
      final panDelta = focal - _lastPinchFocal!;
      if (panDelta != Offset.zero) {
        controller.viewportController.panBy(Vector2D(panDelta.dx, panDelta.dy));
      }
    }

    if (config.enableZoom &&
        _lastPinchDistance != null &&
        _lastPinchDistance! > 1.0 &&
        distance > 1.0) {
      final scaleFactor = distance / _lastPinchDistance!;
      if ((scaleFactor - 1.0).abs() > 1e-6) {
        controller.viewportController.zoomTo(
          controller.viewport.zoom * scaleFactor,
          focalPoint: Point2D(focal.dx, focal.dy),
          minZoom: config.minZoom,
          maxZoom: config.maxZoom,
        );
      }
    }

    _lastPinchFocal = focal;
    _lastPinchDistance = distance;
  }

  void _startGraceTimer() {
    _cancelGraceTimer();
    _graceTimer = Timer(
      Duration(milliseconds: config.pinchGraceMs),
      _flushPendingTouchSamples,
    );
  }

  void _cancelGraceTimer() {
    _graceTimer?.cancel();
    _graceTimer = null;
  }

  void _flushPendingTouchSamples({bool requireActivePointer = true}) {
    _cancelGraceTimer();
    if (_phase != CanvasInteractionPhase.disambiguating ||
        _pendingTouchSamples.isEmpty) {
      return;
    }
    final pointer = _primaryActionPointer;
    if (pointer == null ||
        (requireActivePointer && !_activePointers.containsKey(pointer))) {
      _pendingTouchSamples.clear();
      return;
    }
    final tool = _activeActionTool ?? controller.activeTool;
    _setPhase(_phaseForTool(tool));
    callbacks.onActionStart?.call(tool, _pendingTouchSamples.first);
    for (var i = 1; i < _pendingTouchSamples.length; i++) {
      callbacks.onActionUpdate?.call(tool, _pendingTouchSamples[i]);
    }
    _pendingTouchSamples.clear();
  }

  void _commitActionStart(
    int pointer,
    MiDrawTool tool,
    CanvasGestureSample sample,
  ) {
    _primaryActionPointer = pointer;
    _activeActionTool = tool;
    _setPhase(_phaseForTool(tool));
    callbacks.onActionStart?.call(tool, sample);
  }

  CanvasInteractionPhase _phaseForTool(MiDrawTool tool) => switch (tool) {
    MiDrawTool.selection => CanvasInteractionPhase.selecting,
    MiDrawTool.eraser => CanvasInteractionPhase.erasing,
    MiDrawTool.hand => CanvasInteractionPhase.panning,
    _ => CanvasInteractionPhase.drawing,
  };

  bool get _isActionPhase =>
      _phase == CanvasInteractionPhase.drawing ||
      _phase == CanvasInteractionPhase.erasing ||
      _phase == CanvasInteractionPhase.selecting;

  void _maybeEmitDoubleTap(
    _TrackedPointer? tracked,
    CanvasGestureSample upSample,
  ) {
    if (tracked == null || _navigationLockedUntilAllUp) {
      return;
    }
    final travel = (upSample.screenPosition - tracked.downPosition).distance;
    if (travel > config.drawCommitSlop) {
      _lastTapUpMs = null;
      _lastTapUpPosition = null;
      return;
    }

    final nowMs = upSample.timestampMs;
    final prevMs = _lastTapUpMs;
    final prevPos = _lastTapUpPosition;
    if (prevMs != null &&
        prevPos != null &&
        (nowMs - prevMs) <= config.doubleTapWindowMs &&
        (upSample.screenPosition - prevPos).distance <= config.doubleTapSlop) {
      _lastTapUpMs = null;
      _lastTapUpPosition = null;
      callbacks.onDoubleTap?.call(upSample);
    } else {
      _lastTapUpMs = nowMs;
      _lastTapUpPosition = upSample.screenPosition;
    }
  }
}

/// Interactive gesture surface wrapping a canvas [child] with the S0.10 /
/// ADR-0005 explicit gesture arena, mouse wheel/scale signals, hover, and
/// `Space`-key temporary panning.
class MiDrawGestureSurface extends StatefulWidget {
  /// Creates a [MiDrawGestureSurface].
  const MiDrawGestureSurface({
    required this.controller,
    required this.child,
    this.config = const CanvasGestureConfig(),
    this.callbacks = const CanvasGestureCallbacks(),
    this.clock,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  /// Controller providing active tool, view mode, and viewport operations.
  final MiDrawController controller;

  /// Canvas content widget rendered beneath the gesture surface.
  final Widget child;

  /// Gesture disambiguation and navigation configuration.
  final CanvasGestureConfig config;

  /// Callbacks for resolved tool actions, hover, and passive double-tap.
  final CanvasGestureCallbacks callbacks;

  /// Optional monotonic millisecond clock override for deterministic tests.
  final int Function()? clock;

  /// Optional focus node for keyboard modifiers (`Space` pan).
  final FocusNode? focusNode;

  /// Whether this surface should request focus automatically.
  final bool autofocus;

  @override
  State<MiDrawGestureSurface> createState() => _MiDrawGestureSurfaceState();
}

class _MiDrawGestureSurfaceState extends State<MiDrawGestureSurface> {
  MiDrawGestureRecognizer? _recognizer;

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final isZoomModifier =
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (isZoomModifier) {
        if (!widget.config.enableZoom) {
          return;
        }
        final factor = math.exp(-event.scrollDelta.dy * 0.0025);
        widget.controller.viewportController.zoomTo(
          widget.controller.viewport.zoom * factor,
          focalPoint: Point2D(event.localPosition.dx, event.localPosition.dy),
          minZoom: widget.config.minZoom,
          maxZoom: widget.config.maxZoom,
        );
      } else if (widget.config.enablePan) {
        widget.controller.viewportController.panBy(
          Vector2D(-event.scrollDelta.dx, -event.scrollDelta.dy),
        );
      }
    } else if (event is PointerScaleEvent && widget.config.enableZoom) {
      widget.controller.viewportController.zoomTo(
        widget.controller.viewport.zoom * event.scale,
        focalPoint: Point2D(event.localPosition.dx, event.localPosition.dy),
        minZoom: widget.config.minZoom,
        maxZoom: widget.config.maxZoom,
      );
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        _recognizer?.spacePressed = true;
      } else if (event is KeyUpEvent) {
        _recognizer?.spacePressed = false;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: widget.focusNode,
    autofocus: widget.autofocus,
    onKeyEvent: _handleKeyEvent,
    child: MouseRegion(
      onHover: (event) {
        final scenePos = widget.controller.viewport.viewportToScene(
          Point2D(event.localPosition.dx, event.localPosition.dy),
        );
        widget.callbacks.onHover?.call(
          event.localPosition,
          Offset(scenePos.x, scenePos.y),
        );
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: _handlePointerSignal,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            MiDrawGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<MiDrawGestureRecognizer>(
                  () => MiDrawGestureRecognizer(
                    controller: widget.controller,
                    config: widget.config,
                    callbacks: widget.callbacks,
                    clock: widget.clock,
                  ),
                  (instance) {
                    _recognizer = instance;
                    instance
                      ..controller = widget.controller
                      ..config = widget.config
                      ..callbacks = widget.callbacks;
                  },
                ),
          },
          child: widget.child,
        ),
      ),
    ),
  );
}
