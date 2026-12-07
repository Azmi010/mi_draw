import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/geometry/viewport.dart';
import '../core/hit_test/hit_test.dart';
import '../core/model/editor_state.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/freedraw_drawing.dart';
import '../core/model/linear_drawing.dart';
import '../core/model/linear_elements.dart';
import '../core/model/point_2d.dart';
import '../core/model/shape_drawing.dart';
import '../core/model/special_elements.dart';
import '../render/free_draw_painter.dart';
import '../render/linear_painter.dart';
import '../render/mi_draw_controller.dart';
import '../render/scene_painter.dart';
import '../render/shape_cache.dart';
import '../render/shape_painter.dart';
import 'canvas_gesture_router.dart';

/// Interactive Excalidraw canvas supporting pan, zoom, and shape/linear drawing
/// with live preview.
///
/// Renders the committed scene on a [RepaintBoundary]-isolated static layer via
/// [ScenePainter], and renders active drawing previews on a separate
/// interactive layer above it.
class MiDrawCanvas extends StatefulWidget {
  /// Creates a [MiDrawCanvas] bound to [controller].
  const MiDrawCanvas({
    required this.controller,
    this.gestureConfig = const CanvasGestureConfig(),
    this.clipBehavior = Clip.hardEdge,
    this.focusNode,
    this.autofocus = false,
    this.clock,
    this.random,
    this.onPhaseChanged,
    this.onConflictDetected,
    this.onMultiPointChanged,
    super.key,
  });

  /// Controller managing scene data, active tool, selection, and viewport.
  final MiDrawController controller;

  /// Gesture arena and navigation configuration.
  final CanvasGestureConfig gestureConfig;

  /// How to clip the canvas content.
  final Clip clipBehavior;

  /// Optional focus node for keyboard shortcuts and modifiers.
  final FocusNode? focusNode;

  /// Whether this canvas should request focus automatically.
  final bool autofocus;

  /// Optional monotonic millisecond clock override for deterministic tests.
  final int Function()? clock;

  /// Optional random generator override for deterministic element IDs/seeds.
  final math.Random? random;

  /// Optional listener for [CanvasInteractionPhase] transitions.
  final ValueChanged<CanvasInteractionPhase>? onPhaseChanged;

  /// Optional diagnostic hook for intercepted gesture conflicts.
  final ValueChanged<String>? onConflictDetected;

  /// Called when multi-point line/arrow drawing starts, adds a vertex, or
  /// ends (`null` when inactive, otherwise the committed vertex count).
  final ValueChanged<int?>? onMultiPointChanged;

  @override
  State<MiDrawCanvas> createState() => MiDrawCanvasState();
}

/// State for [MiDrawCanvas], exposing [finishDrawing] and [cancelDrawing] for
/// explicit completion of multi-point line/arrow sessions.
class MiDrawCanvasState extends State<MiDrawCanvas> {
  late ShapeDrawingSession _shapeSession;
  late LinearDrawingSession _linearSession;
  late FreedrawDrawingSession _freedrawSession;
  final ShapeCache _previewCache = ShapeCache(maxEntries: 4);
  ExcalidrawElement? _previewElement;
  CanvasInteractionPhase _phase = CanvasInteractionPhase.idle;
  int? _lastMultiPointCount;
  Point2D? _selectionPointerStart;
  bool _selectionDidDrag = false;
  String? _pendingNarrowSelectionId;
  bool _isMarqueeCandidate = false;
  Bounds? _marqueeBounds;
  Set<String> _marqueeBaseSelection = const <String>{};
  TransformHandleType? _activeHandle;

  /// Currently grabbed transform handle, if any.
  TransformHandleType? get activeTransformHandle => _activeHandle;

  /// Whether a multi-point line/arrow drawing session is currently active.
  bool get isMultiPointDrawing =>
      _linearSession.isActive && _linearSession.isMultiPoint;

  /// Finalizes an active multi-point line/arrow session if at least 2 points
  /// were committed, or cancels it otherwise.
  void finishDrawing() {
    _finishLinearMultiPoint();
  }

  /// Cancels any active shape or multi-point drawing preview without adding an
  /// element to the scene.
  void cancelDrawing() {
    _shapeSession.cancel();
    _linearSession.cancel();
    _freedrawSession.cancel();
    setState(() {
      _previewElement = null;
    });
    _notifyMultiPoint(null);
  }

  @override
  void initState() {
    super.initState();
    _shapeSession = ShapeDrawingSession(
      random: widget.random,
      clock: widget.clock,
    );
    _linearSession = LinearDrawingSession(
      random: widget.random,
      clock: widget.clock,
    );
    _freedrawSession = FreedrawDrawingSession(
      random: widget.random,
      clock: widget.clock,
    );
    _attachController(widget.controller);
  }

  @override
  void didUpdateWidget(MiDrawCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _detachController(oldWidget.controller);
      _shapeSession.cancel();
      _linearSession.cancel();
      _freedrawSession.cancel();
      _previewElement = null;
      _notifyMultiPoint(null);
      _attachController(widget.controller);
    }
    if (widget.random != oldWidget.random || widget.clock != oldWidget.clock) {
      _shapeSession = ShapeDrawingSession(
        random: widget.random,
        clock: widget.clock,
      );
      _linearSession = LinearDrawingSession(
        random: widget.random,
        clock: widget.clock,
      );
      _freedrawSession = FreedrawDrawingSession(
        random: widget.random,
        clock: widget.clock,
      );
      _previewElement = null;
      _notifyMultiPoint(null);
    }
  }

  @override
  void dispose() {
    _detachController(widget.controller);
    _previewCache.clear();
    super.dispose();
  }

  void _attachController(MiDrawController controller) {
    controller.addListener(_onControllerChanged);
    controller.viewportController.addListener(_onControllerChanged);
  }

  void _detachController(MiDrawController controller) {
    controller.removeListener(_onControllerChanged);
    controller.viewportController.removeListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    if (widget.controller.viewModeEnabled) {
      if (_shapeSession.isActive ||
          _linearSession.isActive ||
          _freedrawSession.isActive) {
        _shapeSession.cancel();
        _linearSession.cancel();
        _freedrawSession.cancel();
        _previewElement = null;
        _notifyMultiPoint(null);
      }
    } else if (_linearSession.isActive &&
        widget.controller.activeTool != _linearSession.activeTool) {
      if (_linearSession.isMultiPoint &&
          _linearSession.committedPointCount >= 2) {
        _finishLinearMultiPoint(switchToSelection: false);
        return;
      }
      _linearSession.cancel();
      _previewElement = null;
      _notifyMultiPoint(null);
    }
    setState(() {});
  }

  void _notifyMultiPoint(int? count) {
    if (_lastMultiPointCount == count) {
      return;
    }
    _lastMultiPointCount = count;
    widget.onMultiPointChanged?.call(count);
  }

  void _handleActionStart(MiDrawTool tool, CanvasGestureSample sample) {
    if (widget.controller.viewModeEnabled) {
      return;
    }
    final scenePt = Point2D(sample.scenePosition.dx, sample.scenePosition.dy);
    if (ShapeDrawingSession.supportsTool(tool)) {
      final draft = _shapeSession.start(
        tool: tool,
        startPoint: scenePt,
        style: widget.controller.currentStyle,
        index: nextElementIndex(widget.controller.scene.elements),
      );
      setState(() {
        _previewElement = draft;
      });
    } else if (LinearDrawingSession.supportsTool(tool)) {
      final draft = _linearSession.start(
        tool: tool,
        startPoint: scenePt,
        style: widget.controller.currentStyle,
        index: nextElementIndex(widget.controller.scene.elements),
      );
      setState(() {
        _previewElement = draft;
      });
    } else if (tool == MiDrawTool.freedraw) {
      final isStylus = _isStylusKind(sample.kind);
      final draft = _freedrawSession.start(
        startPoint: scenePt,
        style: widget.controller.currentStyle,
        simulatePressure: !isStylus,
        pressure: sample.pressure,
        index: nextElementIndex(widget.controller.scene.elements),
      );
      setState(() {
        _previewElement = draft;
      });
    } else if (tool == MiDrawTool.selection) {
      _handleSelectionStart(scenePt, sample.kind);
    }
  }

  void _handleSelectionStart(Point2D scenePt, PointerDeviceKind kind) {
    _selectionPointerStart = scenePt;
    _selectionDidDrag = false;
    _pendingNarrowSelectionId = null;
    _isMarqueeCandidate = false;
    _marqueeBounds = null;

    final selected = widget.controller.selectedElements;
    if (selected.isNotEmpty) {
      final zoom = widget.controller.viewport.zoom;
      final layout = computeTransformHandles(selected, zoom: zoom);
      if (layout != null) {
        final hitRadius =
            kind == PointerDeviceKind.mouse ||
                kind == PointerDeviceKind.trackpad
            ? defaultMouseHandleHitRadius
            : defaultTouchHandleHitRadius;
        final handle = hitTestTransformHandles(
          layout,
          scenePt,
          zoom: zoom,
          hitRadiusPx: hitRadius,
        );
        if (handle != null) {
          setState(() {
            _activeHandle = handle;
          });
          return;
        }
      }
    }

    final shift = HardwareKeyboard.instance.isShiftPressed;
    _marqueeBaseSelection = shift
        ? Set<String>.from(widget.controller.selectedElementIds)
        : const <String>{};

    final hit = widget.controller.hitTestAtPoint(scenePt);
    if (shift) {
      if (hit != null) {
        widget.controller.toggleElementSelection(hit.id);
      } else {
        _isMarqueeCandidate = true;
      }
      return;
    }

    if (hit == null) {
      widget.controller.clearSelection();
      _isMarqueeCandidate = true;
      return;
    }

    if (widget.controller.isSelected(hit.id)) {
      if (widget.controller.selectedElementIds.length > 1) {
        _pendingNarrowSelectionId = hit.id;
      }
    } else {
      widget.controller.selectElement(hit.id);
    }
  }

  bool _isStylusKind(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.stylus ||
      kind == PointerDeviceKind.invertedStylus;

  void _handleActionUpdate(MiDrawTool tool, CanvasGestureSample sample) {
    final scenePt = Point2D(sample.scenePosition.dx, sample.scenePosition.dy);
    final keyboard = HardwareKeyboard.instance;
    if (_shapeSession.isActive && ShapeDrawingSession.supportsTool(tool)) {
      final updated = _shapeSession.update(
        scenePt,
        keepAspectRatio: keyboard.isShiftPressed,
        fromCenter: keyboard.isAltPressed,
      );
      if (updated != null) {
        setState(() {
          _previewElement = updated;
        });
      }
    } else if (_linearSession.isActive &&
        LinearDrawingSession.supportsTool(tool)) {
      final updated = _linearSession.updateDrag(
        scenePt,
        snapAngle: keyboard.isShiftPressed,
      );
      if (updated != null) {
        setState(() {
          _previewElement = updated;
        });
      }
    } else if (_freedrawSession.isActive && tool == MiDrawTool.freedraw) {
      final updated = _freedrawSession.addPoint(
        scenePt,
        pressure: sample.pressure,
      );
      if (updated != null && !identical(updated, _previewElement)) {
        setState(() {
          _previewElement = updated;
        });
      }
    } else if (tool == MiDrawTool.selection && _selectionPointerStart != null) {
      final dx =
          (scenePt.x - _selectionPointerStart!.x) *
          widget.controller.viewport.zoom;
      final dy =
          (scenePt.y - _selectionPointerStart!.y) *
          widget.controller.viewport.zoom;
      if (dx * dx + dy * dy > 16.0) {
        _selectionDidDrag = true;
      }
      if (_isMarqueeCandidate && _selectionDidDrag) {
        final bounds = Bounds.fromPoints(<Point2D>[
          _selectionPointerStart!,
          scenePt,
        ]);
        final matches = getElementsInBounds(
          widget.controller.scene.activeElements,
          bounds,
        );
        final nextIds = <String>{
          ..._marqueeBaseSelection,
          for (final element in matches) element.id,
        };
        widget.controller.selectElements(nextIds);
        setState(() {
          _marqueeBounds = bounds;
        });
      }
    }
  }

  void _handleActionEnd(MiDrawTool tool, CanvasGestureSample sample) {
    final scenePt = Point2D(sample.scenePosition.dx, sample.scenePosition.dy);
    final keyboard = HardwareKeyboard.instance;
    if (_shapeSession.isActive && ShapeDrawingSession.supportsTool(tool)) {
      _shapeSession.update(
        scenePt,
        keepAspectRatio: keyboard.isShiftPressed,
        fromCenter: keyboard.isAltPressed,
      );
      final finalized = _shapeSession.finish();
      setState(() {
        _previewElement = null;
      });
      if (finalized != null) {
        widget.controller.addElement(finalized, select: true);
        if (!widget.controller.isToolLocked) {
          widget.controller.setTool(MiDrawTool.selection);
        }
      }
    } else if (_linearSession.isActive &&
        LinearDrawingSession.supportsTool(tool)) {
      final result = _linearSession.endPointer(
        scenePt,
        snapAngle: keyboard.isShiftPressed,
      );
      if (result.completed != null) {
        setState(() {
          _previewElement = null;
        });
        _notifyMultiPoint(null);
        widget.controller.addElement(result.completed!, select: true);
        if (!widget.controller.isToolLocked) {
          widget.controller.setTool(MiDrawTool.selection);
        }
      } else {
        setState(() {
          _previewElement = _linearSession.draftElement;
        });
        _notifyMultiPoint(
          result.isMultiPoint ? _linearSession.committedPointCount : null,
        );
      }
    } else if (_freedrawSession.isActive && tool == MiDrawTool.freedraw) {
      final finalized = _freedrawSession.finish(
        endPoint: scenePt,
        pressure: sample.pressure,
      );
      setState(() {
        _previewElement = null;
      });
      if (finalized != null) {
        widget.controller.addElement(finalized);
      }
    } else if (tool == MiDrawTool.selection) {
      if (!_selectionDidDrag && _pendingNarrowSelectionId != null) {
        widget.controller.selectElement(_pendingNarrowSelectionId!);
      }
      final hadMarquee = _marqueeBounds != null;
      final hadHandle = _activeHandle != null;
      _selectionPointerStart = null;
      _selectionDidDrag = false;
      _pendingNarrowSelectionId = null;
      _isMarqueeCandidate = false;
      _marqueeBaseSelection = const <String>{};
      if (hadMarquee || hadHandle) {
        setState(() {
          _marqueeBounds = null;
          _activeHandle = null;
        });
      }
    }
  }

  void _handleActionCancel(MiDrawTool tool) {
    if (_shapeSession.isActive) {
      _shapeSession.cancel();
      setState(() {
        _previewElement = null;
      });
    } else if (_linearSession.isActive && !_linearSession.isMultiPoint) {
      _linearSession.cancel();
      setState(() {
        _previewElement = null;
      });
      _notifyMultiPoint(null);
    } else if (_freedrawSession.isActive) {
      _freedrawSession.cancel();
      setState(() {
        _previewElement = null;
      });
    } else if (tool == MiDrawTool.selection) {
      final hadMarquee = _marqueeBounds != null;
      final hadHandle = _activeHandle != null;
      _selectionPointerStart = null;
      _selectionDidDrag = false;
      _pendingNarrowSelectionId = null;
      _isMarqueeCandidate = false;
      _marqueeBaseSelection = const <String>{};
      if (hadMarquee || hadHandle) {
        setState(() {
          _marqueeBounds = null;
          _activeHandle = null;
        });
      }
    }
  }

  void _handleHover(Offset screenPosition, Offset scenePosition) {
    if (!_linearSession.isActive || !_linearSession.isMultiPoint) {
      return;
    }
    final updated = _linearSession.updateHover(
      Point2D(scenePosition.dx, scenePosition.dy),
      snapAngle: HardwareKeyboard.instance.isShiftPressed,
    );
    if (updated != null) {
      setState(() {
        _previewElement = updated;
      });
    }
  }

  void _handleDoubleTap(CanvasGestureSample sample) {
    if (_linearSession.isActive && _linearSession.isMultiPoint) {
      _finishLinearMultiPoint();
    }
  }

  void _finishLinearMultiPoint({bool switchToSelection = true}) {
    if (!_linearSession.isActive) {
      return;
    }
    final finalized = _linearSession.finishMultiPoint();
    setState(() {
      _previewElement = null;
    });
    _notifyMultiPoint(null);
    if (finalized != null) {
      widget.controller.addElement(finalized, select: true);
      if (switchToSelection && !widget.controller.isToolLocked) {
        widget.controller.setTool(MiDrawTool.selection);
      }
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        !_linearSession.isActive ||
        !_linearSession.isMultiPoint) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _finishLinearMultiPoint();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      cancelDrawing();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handlePhaseChanged(CanvasInteractionPhase phase) {
    if (_phase != phase) {
      setState(() {
        _phase = phase;
      });
    }
    widget.onPhaseChanged?.call(phase);
  }

  MouseCursor _cursorForState() {
    if (_phase == CanvasInteractionPhase.panning) {
      return SystemMouseCursors.grabbing;
    }
    if (widget.controller.activeTool == MiDrawTool.hand ||
        widget.controller.viewModeEnabled) {
      return SystemMouseCursors.grab;
    }
    final tool = widget.controller.activeTool;
    if (ShapeDrawingSession.supportsTool(tool) ||
        LinearDrawingSession.supportsTool(tool) ||
        tool == MiDrawTool.freedraw) {
      return SystemMouseCursors.precise;
    }
    return MouseCursor.defer;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
      final height = constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : 0.0;
      widget.controller.viewportController.syncViewportSize(width, height);

      return Focus(
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          cursor: _cursorForState(),
          child: MiDrawGestureSurface(
            controller: widget.controller,
            config: widget.gestureConfig,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            clock: widget.clock,
            callbacks: CanvasGestureCallbacks(
              onActionStart: _handleActionStart,
              onActionUpdate: _handleActionUpdate,
              onActionEnd: _handleActionEnd,
              onActionCancel: _handleActionCancel,
              onDoubleTap: _handleDoubleTap,
              onHover: _handleHover,
              onPhaseChanged: _handlePhaseChanged,
              onConflictDetected: widget.onConflictDetected,
            ),
            child: ClipRect(
              clipBehavior: widget.clipBehavior,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  RepaintBoundary(
                    child: CustomPaint(
                      size: Size(width, height),
                      painter: ScenePainter(
                        widget.controller.scene,
                        cache: widget.controller.imageCache,
                        shapeCache: widget.controller.shapeCache,
                        viewport: widget.controller.viewport,
                      ),
                    ),
                  ),
                  if (widget.controller.hasSelection || _marqueeBounds != null)
                    CustomPaint(
                      size: Size(width, height),
                      painter: _SelectionOverlayPainter(
                        selectedElements: widget.controller.selectedElements,
                        viewport: widget.controller.viewport,
                        marqueeBounds: _marqueeBounds,
                        activeHandle: _activeHandle,
                      ),
                    ),
                  if (_previewElement != null)
                    CustomPaint(
                      size: Size(width, height),
                      painter: _InteractivePreviewPainter(
                        previewElement: _previewElement!,
                        viewport: widget.controller.viewport,
                        previewCache: _previewCache,
                        committedVertexCount: _linearSession.isMultiPoint
                            ? _linearSession.committedPointCount
                            : 0,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _InteractivePreviewPainter extends CustomPainter {
  _InteractivePreviewPainter({
    required this.previewElement,
    required this.viewport,
    required this.previewCache,
    this.committedVertexCount = 0,
  });

  final ExcalidrawElement previewElement;
  final SceneViewport viewport;
  final ShapeCache previewCache;
  final int committedVertexCount;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(viewport.zoom)
      ..translate(viewport.scrollX, viewport.scrollY);
    final element = previewElement;
    if (element is ExcalidrawLinearElement) {
      LinearPainter(<ExcalidrawLinearElement>[
        element,
      ], cache: previewCache).paint(canvas, size);
      if (committedVertexCount > 0) {
        final radius = 4.0 / viewport.zoom;
        final fillPaint = Paint()
          ..color = const Color(0xffffffff)
          ..style = PaintingStyle.fill;
        final strokePaint = Paint()
          ..color = const Color(0xff1971c2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / viewport.zoom;
        final count = math.min(committedVertexCount, element.points.length);
        for (var i = 0; i < count; i++) {
          final p = element.points[i];
          final center = Offset(element.x + p.x, element.y + p.y);
          canvas
            ..drawCircle(center, radius, fillPaint)
            ..drawCircle(center, radius, strokePaint);
        }
      }
    } else if (element is ExcalidrawFreedrawElement) {
      FreeDrawPainter(<ExcalidrawFreedrawElement>[
        element,
      ], cache: previewCache).paint(canvas, size);
    } else {
      ShapePainter(<ExcalidrawElement>[
        element,
      ], cache: previewCache).paint(canvas, size);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InteractivePreviewPainter oldDelegate) =>
      previewElement != oldDelegate.previewElement ||
      viewport != oldDelegate.viewport ||
      committedVertexCount != oldDelegate.committedVertexCount;
}

class _SelectionOverlayPainter extends CustomPainter {
  _SelectionOverlayPainter({
    required this.selectedElements,
    required this.viewport,
    this.marqueeBounds,
    this.activeHandle,
  });

  final List<ExcalidrawElement> selectedElements;
  final SceneViewport viewport;
  final Bounds? marqueeBounds;
  final TransformHandleType? activeHandle;

  static const Color _selectionColor = Color(0xff6965db);
  static const Color _handleFillColor = Color(0xffffffff);
  static const Color _marqueeFillColor = Color(0x146965db);

  @override
  void paint(Canvas canvas, Size size) {
    if (selectedElements.isEmpty && marqueeBounds == null) {
      return;
    }
    canvas
      ..save()
      ..scale(viewport.zoom)
      ..translate(viewport.scrollX, viewport.scrollY);

    final strokePaint = Paint()
      ..color = _selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / viewport.zoom;

    final pad = 4.0 / viewport.zoom;
    if (selectedElements.length > 1) {
      for (final element in selectedElements) {
        final coords = getElementAbsoluteCoords(element);
        final rect = Rect.fromLTRB(
          coords.x1 - pad,
          coords.y1 - pad,
          coords.x2 + pad,
          coords.y2 + pad,
        );
        if (element.angle == 0) {
          canvas.drawRect(rect, strokePaint);
        } else {
          canvas
            ..save()
            ..translate(coords.cx, coords.cy)
            ..rotate(element.angle)
            ..translate(-coords.cx, -coords.cy)
            ..drawRect(rect, strokePaint)
            ..restore();
        }
      }
    }

    final layout = computeTransformHandles(
      selectedElements,
      zoom: viewport.zoom,
    );
    if (layout != null) {
      final boxRect = Rect.fromLTRB(
        layout.box.minX,
        layout.box.minY,
        layout.box.maxX,
        layout.box.maxY,
      );
      if (layout.angle == 0) {
        canvas.drawRect(boxRect, strokePaint);
      } else {
        canvas
          ..save()
          ..translate(layout.center.x, layout.center.y)
          ..rotate(layout.angle)
          ..translate(-layout.center.x, -layout.center.y)
          ..drawRect(boxRect, strokePaint)
          ..restore();
      }

      final rotPos = layout.handles[TransformHandleType.rotation];
      if (rotPos != null) {
        canvas.drawLine(
          Offset(layout.topCenter.x, layout.topCenter.y),
          Offset(rotPos.x, rotPos.y),
          strokePaint,
        );
      }

      final handleSize = defaultHandleSize / viewport.zoom;
      final handleCorner = Radius.circular(2.0 / viewport.zoom);
      final handleStroke = Paint()
        ..color = _selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / viewport.zoom;
      final handleFill = Paint()
        ..color = _handleFillColor
        ..style = PaintingStyle.fill;
      final activeFill = Paint()
        ..color = _selectionColor
        ..style = PaintingStyle.fill;

      for (final entry in layout.handles.entries) {
        final type = entry.key;
        final pos = entry.value;
        final isActive = type == activeHandle;
        final fill = isActive ? activeFill : handleFill;

        if (type == TransformHandleType.rotation) {
          final radius = handleSize * 0.55;
          canvas
            ..drawCircle(Offset(pos.x, pos.y), radius, fill)
            ..drawCircle(Offset(pos.x, pos.y), radius, handleStroke);
        } else {
          final handleRect = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(pos.x, pos.y),
              width: handleSize,
              height: handleSize,
            ),
            handleCorner,
          );
          if (layout.angle == 0) {
            canvas
              ..drawRRect(handleRect, fill)
              ..drawRRect(handleRect, handleStroke);
          } else {
            canvas
              ..save()
              ..translate(pos.x, pos.y)
              ..rotate(layout.angle)
              ..translate(-pos.x, -pos.y)
              ..drawRRect(handleRect, fill)
              ..drawRRect(handleRect, handleStroke)
              ..restore();
          }
        }
      }
    }

    if (marqueeBounds != null) {
      final marqueeRect = Rect.fromLTRB(
        marqueeBounds!.minX,
        marqueeBounds!.minY,
        marqueeBounds!.maxX,
        marqueeBounds!.maxY,
      );
      final fillPaint = Paint()
        ..color = _marqueeFillColor
        ..style = PaintingStyle.fill;
      canvas
        ..drawRect(marqueeRect, fillPaint)
        ..drawRect(marqueeRect, strokePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_SelectionOverlayPainter oldDelegate) {
    if (viewport != oldDelegate.viewport ||
        marqueeBounds != oldDelegate.marqueeBounds ||
        activeHandle != oldDelegate.activeHandle ||
        selectedElements.length != oldDelegate.selectedElements.length) {
      return true;
    }
    for (var i = 0; i < selectedElements.length; i++) {
      if (selectedElements[i] != oldDelegate.selectedElements[i]) {
        return true;
      }
    }
    return false;
  }
}
