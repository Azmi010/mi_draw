import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/binding/binding.dart';
import '../core/frame/frames.dart';
import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/geometry/element_resize.dart';
import '../core/geometry/element_rotate.dart';
import '../core/geometry/snapping.dart';
import '../core/geometry/viewport.dart';
import '../core/group/groups.dart';
import '../core/history/history.dart';
import '../core/hit_test/hit_test.dart';
import '../core/model/editor_state.dart';
import '../core/model/element_enums.dart';
import '../core/model/element_value_objects.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/freedraw_drawing.dart';
import '../core/model/linear_drawing.dart';
import '../core/model/linear_elements.dart';
import '../core/model/point_2d.dart';
import '../core/model/shape_drawing.dart';
import '../core/model/special_elements.dart';
import '../core/serialization/clipboard_codec.dart';
import '../core/sync/sync.dart';
import '../render/collaborator_overlay_painter.dart';
import '../render/excalidraw_font.dart';
import '../render/frame_painter.dart';
import '../render/free_draw_painter.dart';
import '../render/linear_painter.dart';
import '../render/mi_draw_controller.dart';
import '../render/scene_painter.dart';
import '../render/shape_cache.dart';
import '../render/shape_painter.dart';
import 'canvas_gesture_router.dart';
import 'mi_draw_config.dart';
import 'mi_draw_library_panel.dart';
import 'mi_draw_menu_button.dart';
import 'mi_draw_mobile_toolbar.dart';
import 'mi_draw_style_panel.dart';
import 'mi_draw_ui_tokens.dart';
import 'mi_draw_zoom_controls.dart';
import 'text_editor_overlay.dart';
import 'tools/elbow_segment_editor.dart';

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
    this.config,
    this.gestureConfig = const CanvasGestureConfig(),
    this.clipBehavior = Clip.hardEdge,
    this.focusNode,
    this.autofocus = false,
    this.clock,
    this.random,
    this.onPhaseChanged,
    this.onConflictDetected,
    this.onMultiPointChanged,
    this.onPickImage,
    this.onLinkOpen,
    this.onOpenFile,
    this.onExport,
    this.onImportLibrary,
    this.onExportLibrary,
    this.extraMenuItems = const <PopupMenuEntry<String>>[],
    this.onExtraMenuItemSelected,
    this.onChange,
    this.collaborators = const <MiDrawCollaborator>[],
    super.key,
  });

  /// External remote collaborator presence data rendered on the overlay layer
  /// (cursors, name badges, and laser pointer trails; `T4.09`).
  final List<MiDrawCollaborator> collaborators;

  /// Optional callback invoked when the user activates an element's `link`.
  final ValueChanged<String>? onLinkOpen;

  /// Optional callback invoked from the built-in menu (`MiDrawConfig.showMenu`)
  /// when the user chooses Open `.excalidraw`.
  final VoidCallback? onOpenFile;

  /// Optional callback invoked from the built-in menu (`MiDrawConfig.showMenu`)
  /// when the user chooses an export format.
  final ValueChanged<MiDrawExportFormat>? onExport;

  /// Optional callback passed to the built-in [MiDrawLibraryPanel]'s Import
  /// button when opened from the built-in menu.
  final VoidCallback? onImportLibrary;

  /// Optional callback passed to the built-in [MiDrawLibraryPanel]'s Export
  /// button when opened from the built-in menu.
  final VoidCallback? onExportLibrary;

  /// Optional extra popup menu entries appended to the built-in menu button.
  final List<PopupMenuEntry<String>> extraMenuItems;

  /// Callback invoked when an entry from [extraMenuItems] is selected.
  final ValueChanged<String>? onExtraMenuItemSelected;

  /// Optional listener receiving versioned [MiDrawChange] sync deltas from
  /// [controller].
  final MiDrawChangeCallback? onChange;

  /// Controller managing scene data, active tool, selection, and viewport.
  final MiDrawController controller;

  /// Optional UI configuration controlling view-only mode, built-in toolbar
  /// visibility, zoom controls, and color theme.
  ///
  /// When `null`, [MiDrawCanvas] renders only the interactive canvas without
  /// built-in toolbar or zoom overlays.
  final MiDrawConfig? config;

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

  /// Optional user-provided image picker callback invoked when inserting an
  /// image via [MiDrawTool.image] or [MiDrawCanvasState.pickAndInsertImage].
  final MiDrawImagePicker? onPickImage;

  @override
  State<MiDrawCanvas> createState() => MiDrawCanvasState();
}

/// State for [MiDrawCanvas], exposing [finishDrawing] and [cancelDrawing] for
/// explicit completion of multi-point line/arrow sessions.
class MiDrawCanvasState extends State<MiDrawCanvas> {
  static const double _dragThresholdPx = 4;

  late ShapeDrawingSession _shapeSession;
  late FrameDrawingSession _frameSession;
  late LinearDrawingSession _linearSession;
  late FreedrawDrawingSession _freedrawSession;
  final ShapeCache _previewCache = ShapeCache(maxEntries: 4);
  ExcalidrawElement? _previewElement;
  List<ExcalidrawElement> _suggestedBindings = const <ExcalidrawElement>[];
  CanvasInteractionPhase _phase = CanvasInteractionPhase.idle;
  int? _lastMultiPointCount;
  Point2D? _selectionPointerStart;
  bool _selectionDidDrag = false;
  bool _lastSelectionTapHadShift = false;
  bool _prevSelectionTapHadShift = false;
  String? _pendingNarrowSelectionId;
  bool _isMarqueeCandidate = false;
  Bounds? _marqueeBounds;
  Set<String> _marqueeBaseSelection = const <String>{};
  bool _showBuiltInLibrary = false;
  bool _showDesktopStylePanel = false;
  final Object _stylePanelTapGroup = Object();
  final GlobalKey _styleButtonKey = GlobalKey();
  final GlobalKey _overlayStackKey = GlobalKey();
  Rect? _styleButtonRect;

  void _toggleDesktopStylePanel() {
    if (_showDesktopStylePanel) {
      setState(() => _showDesktopStylePanel = false);
      return;
    }
    Rect? anchorRect;
    final btnBox =
        _styleButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final stackBox =
        _overlayStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (btnBox != null && stackBox != null && btnBox.hasSize) {
      final topLeft = btnBox.localToGlobal(Offset.zero, ancestor: stackBox);
      anchorRect = topLeft & btnBox.size;
    }
    setState(() {
      _styleButtonRect = anchorRect;
      _showDesktopStylePanel = true;
    });
  }

  TransformHandleType? _activeHandle;
  Map<String, ExcalidrawElement>? _moveInitialElements;
  bool _didMoveElements = false;
  List<ExcalidrawElement>? _resizeInitialElements;
  bool _didResizeElements = false;
  List<ExcalidrawElement>? _rotateInitialElements;
  bool _didRotateElements = false;
  List<SnapGuide> _snapGuides = const <SnapGuide>[];
  bool _isErasing = false;
  final List<Point2D> _eraserTrail = <Point2D>[];
  final Set<String> _pendingEraseIds = <String>{};
  static const int _maxEraserTrailPoints = 24;
  TransformHandleType? _hoveredHandle;
  double _hoveredSelectionAngle = 0;
  final GlobalKey<MiDrawTextOverlayState> _textOverlayKey =
      GlobalKey<MiDrawTextOverlayState>();
  bool _isHoveringElement = false;
  bool _isCreatingNewText = false;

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
    _frameSession.cancel();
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
    _frameSession = FrameDrawingSession(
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
    _syncConfigToController();
  }

  void _syncConfigToController() {
    final config = widget.config;
    if (config == null) {
      return;
    }
    if (widget.controller.viewModeEnabled != config.viewMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        final latest = widget.config;
        if (latest != null &&
            widget.controller.viewModeEnabled != latest.viewMode) {
          widget.controller.setViewMode(enabled: latest.viewMode);
        }
      });
    }
  }

  @override
  void didUpdateWidget(MiDrawCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _detachController(oldWidget.controller);
      _shapeSession.cancel();
      _frameSession.cancel();
      _linearSession.cancel();
      _freedrawSession.cancel();
      _previewElement = null;
      _notifyMultiPoint(null);
      _attachController(widget.controller);
    } else if ((widget.onChange != null) != (oldWidget.onChange != null)) {
      if (widget.onChange != null) {
        widget.controller.addChangeListener(_onSceneChange);
      } else {
        widget.controller.removeChangeListener(_onSceneChange);
      }
    }
    if (widget.config != oldWidget.config ||
        widget.controller != oldWidget.controller) {
      _syncConfigToController();
    }
    if (widget.random != oldWidget.random || widget.clock != oldWidget.clock) {
      _shapeSession = ShapeDrawingSession(
        random: widget.random,
        clock: widget.clock,
      );
      _frameSession = FrameDrawingSession(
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
    controller.viewportController.addListener(_onViewportChanged);
    if (widget.onChange != null) {
      controller.addChangeListener(_onSceneChange);
    }
  }

  void _detachController(MiDrawController controller) {
    controller.removeListener(_onControllerChanged);
    controller.viewportController.removeListener(_onViewportChanged);
    controller.removeChangeListener(_onSceneChange);
  }

  void _onSceneChange(MiDrawChange change) {
    widget.onChange?.call(change);
  }

  void _onViewportChanged() {
    if (!mounted) {
      return;
    }
    // Only rebuild the widget tree on viewport changes when inline text
    // editing is active or selection/marquee overlay needs transform sync.
    if (widget.controller.editingElementId != null ||
        widget.controller.hasSelection ||
        _marqueeBounds != null ||
        _previewElement != null) {
      setState(() {});
    }
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    if (widget.controller.viewModeEnabled) {
      if (_shapeSession.isActive ||
          _frameSession.isActive ||
          _linearSession.isActive ||
          _freedrawSession.isActive) {
        _shapeSession.cancel();
        _frameSession.cancel();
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
    if (widget.controller.viewModeEnabled ||
        widget.controller.activeTool != MiDrawTool.selection) {
      _hoveredHandle = null;
      _hoveredSelectionAngle = 0;
      _isHoveringElement = false;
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
    if (widget.controller.editingElementId != null) {
      _commitTextEditing();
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
    } else if (tool == MiDrawTool.frame) {
      final draft = _frameSession.start(
        scenePt,
        name: nextFrameName(widget.controller.scene.elements),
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
      final nextBindings = tool == MiDrawTool.arrow
          ? _computeSuggestedBindings(draft: draft)
          : const <ExcalidrawElement>[];
      setState(() {
        _previewElement = draft;
        _suggestedBindings = nextBindings;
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
    } else if (tool == MiDrawTool.text) {
      _startOrCreateTextEditing(scenePt);
    } else if (tool == MiDrawTool.image) {
      pickAndInsertImage(centerAt: scenePt);
    } else if (tool == MiDrawTool.eraser) {
      _handleEraserStart(scenePt, sample.kind);
    } else if (tool == MiDrawTool.selection) {
      _handleSelectionStart(scenePt, sample.kind);
    }
  }

  void _handleEraserStart(Point2D scenePt, PointerDeviceKind kind) {
    _isErasing = true;
    _eraserTrail.clear();
    _pendingEraseIds.clear();
    _addEraserSample(scenePt, isTouch: kind == PointerDeviceKind.touch);
    setState(() {});
  }

  void _addEraserSample(Point2D scenePt, {required bool isTouch}) {
    final zoom = widget.controller.viewport.zoom;
    final safeZoom = zoom > 0 && zoom.isFinite ? zoom : 1.0;
    final threshold = isTouch ? 18.0 : defaultHitTestThreshold;

    final pointsToTest = <Point2D>[];
    if (_eraserTrail.isNotEmpty) {
      final prev = _eraserTrail.last;
      final dx = scenePt.x - prev.x;
      final dy = scenePt.y - prev.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      final step = 8.0 / safeZoom;
      if (dist > step) {
        final steps = math.min((dist / step).ceil(), 24);
        for (var i = 1; i < steps; i++) {
          final t = i / steps;
          pointsToTest.add(Point2D(prev.x + dx * t, prev.y + dy * t));
        }
      }
    }
    pointsToTest.add(scenePt);

    _eraserTrail.add(scenePt);
    if (_eraserTrail.length > _maxEraserTrailPoints) {
      _eraserTrail.removeRange(0, _eraserTrail.length - _maxEraserTrailPoints);
    }

    final activeElements = widget.controller.scene.activeElements;
    for (final pt in pointsToTest) {
      final hit = hitTestElements(
        activeElements,
        pt,
        threshold: threshold,
        zoom: safeZoom,
      );
      if (hit == null || hit.locked || _pendingEraseIds.contains(hit.id)) {
        continue;
      }
      _pendingEraseIds.add(hit.id);
      for (final bound in hit.boundElements ?? const <BoundElement>[]) {
        if (bound.type == 'text') {
          _pendingEraseIds.add(bound.id);
        }
      }
    }
  }

  void _clearEraserState() {
    _isErasing = false;
    _eraserTrail.clear();
    _pendingEraseIds.clear();
  }

  void _handleSelectionStart(Point2D scenePt, PointerDeviceKind kind) {
    _prevSelectionTapHadShift = _lastSelectionTapHadShift;
    _lastSelectionTapHadShift = HardwareKeyboard.instance.isShiftPressed;
    _selectionPointerStart = scenePt;
    _selectionDidDrag = false;
    _pendingNarrowSelectionId = null;
    _isMarqueeCandidate = false;
    _marqueeBounds = null;
    _moveInitialElements = null;
    _didMoveElements = false;
    _resizeInitialElements = null;
    _didResizeElements = false;
    _rotateInitialElements = null;
    _didRotateElements = false;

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
          if (selected.any((e) => !e.locked)) {
            if (isResizeHandle(handle)) {
              _resizeInitialElements = List<ExcalidrawElement>.unmodifiable(
                selected,
              );
            } else {
              _rotateInitialElements = List<ExcalidrawElement>.unmodifiable(
                selected,
              );
            }
          }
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
        final effectiveEditingGroupId =
            widget.controller.editingGroupId != null &&
                isElementInGroup(hit, widget.controller.editingGroupId!)
            ? widget.controller.editingGroupId
            : null;
        final targetIds = expandSelectionWithGroups(
          widget.controller.scene.activeElements,
          <String>[hit.id],
          editingGroupId: effectiveEditingGroupId,
        );
        final allSelected = targetIds.every(widget.controller.isSelected);
        final nextIds = Set<String>.from(widget.controller.selectedElementIds);
        if (allSelected) {
          nextIds.removeAll(targetIds);
        } else {
          nextIds.addAll(targetIds);
        }
        widget.controller.selectElements(nextIds);
        if (!allSelected) {
          _captureMoveInitialElements();
        }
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

    final outsideEditingGroup =
        widget.controller.editingGroupId != null &&
        !isElementInGroup(hit, widget.controller.editingGroupId!);
    final effectiveEditingGroupId = outsideEditingGroup
        ? null
        : widget.controller.editingGroupId;
    final targetIds = expandSelectionWithGroups(
      widget.controller.scene.activeElements,
      <String>[hit.id],
      editingGroupId: effectiveEditingGroupId,
    );

    if (!outsideEditingGroup && widget.controller.isSelected(hit.id)) {
      if (widget.controller.selectedElementIds.length > targetIds.length) {
        _pendingNarrowSelectionId = hit.id;
      }
    } else {
      widget.controller.selectAtPoint(scenePt);
    }
    _captureMoveInitialElements();
  }

  void _captureMoveInitialElements() {
    final movable = <String, ExcalidrawElement>{
      for (final element in widget.controller.selectedElements)
        if (!element.locked) element.id: element,
    };
    final frameIds = <String>{
      for (final element in movable.values)
        if (element is ExcalidrawFrameElement) element.id,
    };
    if (frameIds.isNotEmpty) {
      for (final element in widget.controller.scene.activeElements) {
        if (element.frameId != null &&
            frameIds.contains(element.frameId) &&
            !element.locked) {
          movable[element.id] = element;
        }
      }
    }
    if (movable.isNotEmpty) {
      _moveInitialElements = movable;
    }
  }

  void _resetSelectionGestureState() {
    final hadMarquee = _marqueeBounds != null;
    final hadHandle = _activeHandle != null;
    final hadSnapGuides = _snapGuides.isNotEmpty;
    _selectionPointerStart = null;
    _selectionDidDrag = false;
    _pendingNarrowSelectionId = null;
    _isMarqueeCandidate = false;
    _marqueeBaseSelection = const <String>{};
    _moveInitialElements = null;
    _didMoveElements = false;
    _resizeInitialElements = null;
    _didResizeElements = false;
    _rotateInitialElements = null;
    _didRotateElements = false;
    _snapGuides = const <SnapGuide>[];
    if (hadMarquee || hadHandle || hadSnapGuides) {
      setState(() {
        _marqueeBounds = null;
        _activeHandle = null;
        _snapGuides = const <SnapGuide>[];
      });
    }
  }

  bool _snapGuidesEqual(List<SnapGuide> a, List<SnapGuide> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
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
    } else if (_frameSession.isActive && tool == MiDrawTool.frame) {
      final updated = _frameSession.update(scenePt);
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
        final nextBindings = tool == MiDrawTool.arrow
            ? _computeSuggestedBindings(draft: updated)
            : const <ExcalidrawElement>[];
        setState(() {
          _previewElement = updated;
          _suggestedBindings = nextBindings;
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
      if (dx * dx + dy * dy > _dragThresholdPx * _dragThresholdPx) {
        _selectionDidDrag = true;
      }
      if (_activeHandle == TransformHandleType.rotation &&
          _rotateInitialElements != null) {
        final rotated = rotateElements(
          _rotateInitialElements!,
          startPointer: _selectionPointerStart!,
          currentPointer: scenePt,
          snapAngle: keyboard.isShiftPressed,
        );
        final byId = <String, ExcalidrawElement>{
          for (final element in rotated)
            if (!element.locked) element.id: element,
        };
        if (byId.isNotEmpty) {
          widget.controller
            ..updateElements(
              byId.keys,
              (current) => byId[current.id] ?? current,
              bumpVersion: false,
              captureUpdate: CaptureUpdateAction.eventually,
            )
            ..updateBoundArrowsFor(byId.keys);
          _didRotateElements = true;
        }
      } else if (_activeHandle != null &&
          isResizeHandle(_activeHandle!) &&
          _resizeInitialElements != null) {
        final resized = resizeElements(
          _resizeInitialElements!,
          handle: _activeHandle!,
          startPointer: _selectionPointerStart!,
          currentPointer: scenePt,
          keepAspectRatio: keyboard.isShiftPressed,
          fromCenter: keyboard.isAltPressed,
        );
        final byId = <String, ExcalidrawElement>{
          for (final element in resized)
            if (!element.locked)
              element.id:
                  element is ExcalidrawTextElement &&
                      (_activeHandle == TransformHandleType.e ||
                          _activeHandle == TransformHandleType.w)
                  ? _remeasureTextHeightAfterHorizontalResize(element)
                  : element,
        };
        if (byId.isNotEmpty) {
          final previousSizes = <String, (double, double)>{
            for (final id in byId.keys)
              if (widget.controller.getElementById(id) case final cur?)
                id: (cur.width, cur.height),
          };
          widget.controller
            ..invalidateShapeCache(byId.keys)
            ..updateElements(
              byId.keys,
              (current) => byId[current.id] ?? current,
              bumpVersion: false,
              captureUpdate: CaptureUpdateAction.eventually,
            )
            ..updateBoundArrowsFor(byId.keys, previousSizes: previousSizes);
          _didResizeElements = true;
        }
      } else if (_isMarqueeCandidate && _selectionDidDrag) {
        final bounds = Bounds.fromPoints(<Point2D>[
          _selectionPointerStart!,
          scenePt,
        ]);
        final matches = getElementsInBounds(
          widget.controller.scene.activeElements,
          bounds,
        );
        final expanded = expandSelectionWithGroups(
          widget.controller.scene.activeElements,
          matches.map((element) => element.id),
          editingGroupId: widget.controller.editingGroupId,
        );
        final nextIds = <String>{..._marqueeBaseSelection, ...expanded};
        widget.controller.selectElements(
          nextIds,
          captureUpdate: CaptureUpdateAction.eventually,
        );
        setState(() {
          _marqueeBounds = bounds;
        });
      } else if (_moveInitialElements != null && _selectionDidDrag) {
        final rawDx = scenePt.x - _selectionPointerStart!.x;
        final rawDy = scenePt.y - _selectionPointerStart!.y;
        final snapshots = _moveInitialElements!;
        var appliedDx = rawDx;
        var appliedDy = rawDy;
        var nextGuides = const <SnapGuide>[];

        final bypassSnap = keyboard.isControlPressed || keyboard.isMetaPressed;
        final gridSize = widget.controller.appState.gridSize;
        final useGridSnap =
            !bypassSnap &&
            widget.controller.appState.gridModeEnabled &&
            gridSize > 0;

        if (useGridSnap) {
          final candidateBounds = Bounds.unionAll(
            snapshots.values.map(
              (initial) => getElementBounds(
                initial.copyWithPosition(
                  x: initial.x + rawDx,
                  y: initial.y + rawDy,
                ),
              ),
            ),
          );
          final gridOffset = getGridSnapOffset(candidateBounds, gridSize);
          appliedDx += gridOffset.x;
          appliedDy += gridOffset.y;
        } else if (!bypassSnap && widget.controller.objectsSnapModeEnabled) {
          final excludedIds = <String>{
            ...snapshots.keys,
            ...widget.controller.selectedElementIds,
            ..._collectBoundArrowIds(
              snapshots.keys,
              excluding: snapshots.keys.toSet(),
            ),
          };
          final candidateBounds = Bounds.unionAll(
            snapshots.values.map(
              (initial) => getElementBounds(
                initial.copyWithPosition(
                  x: initial.x + rawDx,
                  y: initial.y + rawDy,
                ),
              ),
            ),
          );
          final references = widget.controller.scene.activeElements.where(
            (element) => !excludedIds.contains(element.id),
          );
          final snapResult = snapToObjects(
            selectionBounds: candidateBounds,
            referenceElements: references,
            snapDistance: snapDistanceForZoom(widget.controller.viewport.zoom),
          );
          appliedDx += snapResult.offsetX;
          appliedDy += snapResult.offsetY;
          nextGuides = snapResult.guides;
        }

        if (!_snapGuidesEqual(_snapGuides, nextGuides)) {
          setState(() {
            _snapGuides = nextGuides;
          });
        }

        widget.controller
          ..updateElements(
            snapshots.keys,
            (current) {
              final initial = snapshots[current.id];
              if (initial == null) {
                return current;
              }
              return current.copyWithPosition(
                x: initial.x + appliedDx,
                y: initial.y + appliedDy,
              );
            },
            bumpVersion: false,
            captureUpdate: CaptureUpdateAction.eventually,
          )
          ..updateBoundArrowsFor(snapshots.keys);
        _didMoveElements = true;
      }
    } else if (tool == MiDrawTool.eraser && _isErasing) {
      _addEraserSample(
        scenePt,
        isTouch: sample.kind == PointerDeviceKind.touch,
      );
      setState(() {});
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
    } else if (_frameSession.isActive && tool == MiDrawTool.frame) {
      _frameSession.update(scenePt);
      final finalized = _frameSession.finish();
      setState(() {
        _previewElement = null;
      });
      if (finalized != null) {
        widget.controller.addFrameWithContainedChildren(finalized);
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
          _suggestedBindings = const <ExcalidrawElement>[];
        });
        _notifyMultiPoint(null);
        final completed = result.completed!;
        if (completed is ExcalidrawArrowElement) {
          widget.controller.addArrowWithBindings(completed, select: true);
        } else {
          widget.controller.addElement(completed, select: true);
        }
        if (!widget.controller.isToolLocked) {
          widget.controller.setTool(MiDrawTool.selection);
        }
      } else {
        final nextBindings = tool == MiDrawTool.arrow
            ? _computeSuggestedBindings(draft: _linearSession.draftElement)
            : const <ExcalidrawElement>[];
        setState(() {
          _previewElement = _linearSession.draftElement;
          _suggestedBindings = nextBindings;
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
      if (_didRotateElements && _rotateInitialElements != null) {
        final rotatedIds = <String>[
          for (final initial in _rotateInitialElements!)
            if (widget.controller.getElementById(initial.id) case final cur?)
              if (cur != initial) initial.id,
        ];
        if (rotatedIds.isNotEmpty) {
          final boundArrowIds = _collectBoundArrowIds(
            rotatedIds,
            excluding: rotatedIds.toSet(),
          );
          widget.controller.bumpElementsVersion(<String>[
            ...rotatedIds,
            ...boundArrowIds,
          ]);
        }
      } else if (_didResizeElements && _resizeInitialElements != null) {
        final resizedIds = <String>[
          for (final initial in _resizeInitialElements!)
            if (widget.controller.getElementById(initial.id) case final cur?)
              if (cur != initial) initial.id,
        ];
        if (resizedIds.isNotEmpty) {
          final boundArrowIds = _collectBoundArrowIds(
            resizedIds,
            excluding: resizedIds.toSet(),
          );
          widget.controller.bumpElementsVersion(<String>[
            ...resizedIds,
            ...boundArrowIds,
          ]);
        }
      } else if (!_selectionDidDrag && _pendingNarrowSelectionId != null) {
        final narrowIds = expandSelectionWithGroups(
          widget.controller.scene.activeElements,
          <String>[_pendingNarrowSelectionId!],
          editingGroupId: widget.controller.editingGroupId,
        );
        widget.controller.selectElements(narrowIds);
      } else if (_didMoveElements && _moveInitialElements != null) {
        final movedIds = <String>[
          for (final entry in _moveInitialElements!.entries)
            if (widget.controller.getElementById(entry.key) case final current?)
              if (current.x != entry.value.x || current.y != entry.value.y)
                entry.key,
        ];
        if (movedIds.isNotEmpty) {
          final boundArrowIds = _collectBoundArrowIds(
            movedIds,
            excluding: movedIds.toSet(),
          );
          widget.controller.bumpElementsVersion(<String>[
            ...movedIds,
            ...boundArrowIds,
          ]);
        }
      } else if (_isMarqueeCandidate && _selectionDidDrag) {
        widget.controller.commitHistory();
      }
      _resetSelectionGestureState();
    } else if (tool == MiDrawTool.eraser && _isErasing) {
      final toDelete = Set<String>.from(_pendingEraseIds);
      setState(_clearEraserState);
      if (toDelete.isNotEmpty) {
        widget.controller.deleteElements(toDelete);
      }
    }
  }

  void _handleActionCancel(MiDrawTool tool) {
    if (_shapeSession.isActive) {
      _shapeSession.cancel();
      setState(() {
        _previewElement = null;
      });
    } else if (_frameSession.isActive) {
      _frameSession.cancel();
      setState(() {
        _previewElement = null;
      });
    } else if (_linearSession.isActive && !_linearSession.isMultiPoint) {
      _linearSession.cancel();
      setState(() {
        _previewElement = null;
        _suggestedBindings = const <ExcalidrawElement>[];
      });
      _notifyMultiPoint(null);
    } else if (_freedrawSession.isActive) {
      _freedrawSession.cancel();
      setState(() {
        _previewElement = null;
      });
    } else if (tool == MiDrawTool.selection) {
      if (_didRotateElements && _rotateInitialElements != null) {
        final snapshots = <String, ExcalidrawElement>{
          for (final element in _rotateInitialElements!) element.id: element,
        };
        widget.controller
          ..updateElements(
            snapshots.keys,
            (current) => snapshots[current.id] ?? current,
            bumpVersion: false,
            captureUpdate: CaptureUpdateAction.eventually,
          )
          ..updateBoundArrowsFor(snapshots.keys);
      } else if (_didResizeElements && _resizeInitialElements != null) {
        final snapshots = <String, ExcalidrawElement>{
          for (final element in _resizeInitialElements!) element.id: element,
        };
        widget.controller
          ..invalidateShapeCache(snapshots.keys)
          ..updateElements(
            snapshots.keys,
            (current) => snapshots[current.id] ?? current,
            bumpVersion: false,
            captureUpdate: CaptureUpdateAction.eventually,
          )
          ..updateBoundArrowsFor(snapshots.keys);
      } else if (_didMoveElements && _moveInitialElements != null) {
        final snapshots = _moveInitialElements!;
        widget.controller
          ..updateElements(
            snapshots.keys,
            (current) {
              final initial = snapshots[current.id];
              if (initial == null) {
                return current;
              }
              return current.copyWithPosition(x: initial.x, y: initial.y);
            },
            bumpVersion: false,
            captureUpdate: CaptureUpdateAction.eventually,
          )
          ..updateBoundArrowsFor(snapshots.keys);
      }
      _resetSelectionGestureState();
    } else if (_isErasing) {
      setState(_clearEraserState);
    }
  }

  void _handleHover(Offset screenPosition, Offset scenePosition) {
    final scenePt = Point2D(scenePosition.dx, scenePosition.dy);
    if (_linearSession.isActive && _linearSession.isMultiPoint) {
      final updated = _linearSession.updateHover(
        scenePt,
        snapAngle: HardwareKeyboard.instance.isShiftPressed,
      );
      if (updated != null) {
        final nextBindings = widget.controller.activeTool == MiDrawTool.arrow
            ? _computeSuggestedBindings(draft: updated)
            : const <ExcalidrawElement>[];
        setState(() {
          _previewElement = updated;
          _suggestedBindings = nextBindings;
        });
      }
      return;
    }

    if (widget.controller.activeTool == MiDrawTool.arrow &&
        !widget.controller.viewModeEnabled) {
      final nextBindings = _computeSuggestedBindings(hoverPoint: scenePt);
      if (!_sameElementIds(_suggestedBindings, nextBindings)) {
        setState(() {
          _suggestedBindings = nextBindings;
        });
      }
      return;
    }

    if (_suggestedBindings.isNotEmpty) {
      setState(() {
        _suggestedBindings = const <ExcalidrawElement>[];
      });
    }

    if (widget.controller.activeTool != MiDrawTool.selection ||
        widget.controller.viewModeEnabled) {
      return;
    }

    TransformHandleType? nextHandle;
    var nextAngle = 0.0;
    var nextHoverElement = false;

    final selected = widget.controller.selectedElements;
    if (selected.isNotEmpty) {
      final zoom = widget.controller.viewport.zoom;
      final layout = computeTransformHandles(selected, zoom: zoom);
      if (layout != null) {
        final handle = hitTestTransformHandles(
          layout,
          scenePt,
          zoom: zoom,
          hitRadiusPx: defaultMouseHandleHitRadius,
        );
        if (handle != null) {
          nextHandle = handle;
          nextAngle = layout.angle;
        }
      }
    }

    if (nextHandle == null) {
      final hit = widget.controller.hitTestAtPoint(scenePt);
      nextHoverElement = hit != null && !hit.locked;
    }

    if (nextHandle != _hoveredHandle ||
        nextAngle != _hoveredSelectionAngle ||
        nextHoverElement != _isHoveringElement) {
      setState(() {
        _hoveredHandle = nextHandle;
        _hoveredSelectionAngle = nextAngle;
        _isHoveringElement = nextHoverElement;
      });
    }
  }

  void _handleMouseExit(PointerExitEvent event) {
    if (_hoveredHandle != null || _isHoveringElement) {
      setState(() {
        _hoveredHandle = null;
        _hoveredSelectionAngle = 0;
        _isHoveringElement = false;
      });
    }
  }

  void _handleDoubleTap(CanvasGestureSample sample) {
    if (_linearSession.isActive && _linearSession.isMultiPoint) {
      _finishLinearMultiPoint();
      return;
    }
    if (widget.controller.viewModeEnabled ||
        widget.controller.activeTool != MiDrawTool.selection ||
        _lastSelectionTapHadShift ||
        _prevSelectionTapHadShift) {
      return;
    }
    final scenePt = Point2D(sample.scenePosition.dx, sample.scenePosition.dy);
    final hit = widget.controller.hitTestAtPoint(scenePt);
    if (hit != null) {
      final targetGroupId = getSelectedGroupIdOfElement(
        hit,
        editingGroupId: widget.controller.editingGroupId,
      );
      if (targetGroupId != null) {
        widget.controller.enterGroup(targetGroupId, focusElementId: hit.id);
        return;
      }
    }
    if (hit is ExcalidrawFrameElement && !hit.locked) {
      _promptRenameFrame(hit);
      return;
    }
    if (hit is ExcalidrawTextElement && !hit.locked) {
      _isCreatingNewText = false;
      widget.controller.selectElement(hit.id);
      widget.controller.setEditingElement(hit.id);
    } else if (hit != null && isTextContainerEligible(hit)) {
      final created = widget.controller.openOrCreateContainerText(
        hit.id,
        lineHeight: defaultLineHeightForFontFamily(
          widget.controller.currentStyle.fontFamily,
        ),
      );
      _isCreatingNewText = created != null && created.text.isEmpty;
    }
  }

  Future<void> _promptRenameFrame(ExcalidrawFrameElement frame) async {
    final nextName = await showDialog<String>(
      context: context,
      builder: (dialogContext) =>
          _RenameFrameDialog(initialName: frame.name ?? ''),
    );
    if (nextName != null && mounted) {
      widget.controller.renameFrame(frame.id, nextName);
    }
  }

  /// Opens a dialog to edit or remove the `link` URL on [element].
  Future<void> promptEditLink(ExcalidrawElement element) =>
      _promptEditLink(element);

  Future<void> _promptEditLink(ExcalidrawElement element) async {
    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) =>
          _EditLinkDialog(initialLink: element.link ?? ''),
    );
    if (result != null && mounted) {
      widget.controller.setElementLink(element.id, result);
    }
  }

  void _startOrCreateTextEditing(Point2D scenePt) {
    final hit = widget.controller.hitTestAtPoint(scenePt);
    if (hit is ExcalidrawFrameElement && !hit.locked) {
      _promptRenameFrame(hit);
      return;
    }
    if (hit is ExcalidrawTextElement && !hit.locked) {
      _isCreatingNewText = false;
      widget.controller.selectElement(hit.id);
      widget.controller.setEditingElement(hit.id);
      return;
    }

    _isCreatingNewText = true;
    final style = widget.controller.currentStyle;
    final lineHeight = defaultLineHeightForFontFamily(style.fontFamily);
    final now = widget.clock?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final element = ExcalidrawTextElement(
      id: generateElementId(random: widget.random),
      x: scenePt.x,
      y: scenePt.y,
      width: 24,
      height: style.fontSize * lineHeight,
      strokeColor: style.strokeColor,
      opacity: style.opacity,
      fontSize: style.fontSize,
      fontFamily: style.fontFamily,
      textAlign: style.textAlign,
      lineHeight: lineHeight,
      seed: generateElementSeed(random: widget.random),
      updated: now,
      index: nextElementIndex(widget.controller.scene.elements),
    );
    widget.controller.addElement(
      element,
      select: true,
      captureUpdate: CaptureUpdateAction.eventually,
    );
    widget.controller.setEditingElement(element.id);
  }

  ExcalidrawTextElement _remeasureTextHeightAfterHorizontalResize(
    ExcalidrawTextElement element,
  ) {
    final measured = MiDrawTextOverlay.measureTextBounds(element, element.text);
    final deltaH = measured.height - element.height;
    if (deltaH.abs() < 1e-6) {
      return element;
    }
    final sinA = math.sin(element.angle);
    final cosA = math.cos(element.angle);
    final oldCenterX = element.x + element.width / 2.0;
    final oldCenterY = element.y + element.height / 2.0;
    final newCenterX = oldCenterX - sinA * (deltaH / 2.0);
    final newCenterY = oldCenterY + cosA * (deltaH / 2.0);
    return element.copyWith(
      x: newCenterX - element.width / 2.0,
      y: newCenterY - measured.height / 2.0,
      height: measured.height,
    );
  }

  void _handleTextOverlayChanged(String text) {
    final editingId = widget.controller.editingElementId;
    if (editingId == null) return;
    final existing = widget.controller.getElementById(editingId);
    if (existing is! ExcalidrawTextElement) return;
    final measured = MiDrawTextOverlay.measureTextBounds(existing, text);
    widget.controller.updateElement(
      existing.id,
      (current) => (current as ExcalidrawTextElement).copyWith(
        x: measured.x,
        width: measured.width,
        height: measured.height,
        text: text,
        originalText: text,
      ),
      captureUpdate: CaptureUpdateAction.eventually,
    );
  }

  void _commitTextEditing() {
    final editingId = widget.controller.editingElementId;
    if (editingId == null) {
      return;
    }
    final text = _textOverlayKey.currentState?.currentText;
    final existing = widget.controller.getElementById(editingId);
    final wasCreatingNewText = _isCreatingNewText;
    _isCreatingNewText = false;
    widget.controller.setEditingElement(null);

    if (existing is ExcalidrawTextElement && text != null) {
      if (text.trim().isEmpty) {
        widget.controller.deleteElements(
          <String>[existing.id],
          captureUpdate: wasCreatingNewText
              ? CaptureUpdateAction.never
              : CaptureUpdateAction.immediately,
        );
      } else {
        final measured = MiDrawTextOverlay.measureTextBounds(existing, text);
        if (text != existing.text ||
            measured.width != existing.width ||
            measured.height != existing.height) {
          widget.controller.updateElement(
            existing.id,
            (current) => (current as ExcalidrawTextElement).copyWith(
              x: measured.x,
              width: measured.width,
              height: measured.height,
              text: text,
              originalText: text,
            ),
            captureUpdate: CaptureUpdateAction.eventually,
          );
        }
        widget.controller.commitHistory();
      }
    }

    if (!widget.controller.isToolLocked &&
        widget.controller.activeTool == MiDrawTool.text) {
      widget.controller.setTool(MiDrawTool.selection);
    }
  }

  void _finishLinearMultiPoint({bool switchToSelection = true}) {
    if (!_linearSession.isActive) {
      return;
    }
    final finalized = _linearSession.finishMultiPoint();
    setState(() {
      _previewElement = null;
      _suggestedBindings = const <ExcalidrawElement>[];
    });
    _notifyMultiPoint(null);
    if (finalized != null) {
      if (finalized is ExcalidrawArrowElement) {
        widget.controller.addArrowWithBindings(finalized, select: true);
      } else {
        widget.controller.addElement(finalized, select: true);
      }
      if (switchToSelection && !widget.controller.isToolLocked) {
        widget.controller.setTool(MiDrawTool.selection);
      }
    }
  }

  List<ExcalidrawElement> _computeSuggestedBindings({
    Point2D? hoverPoint,
    ExcalidrawLinearElement? draft,
  }) {
    final elements = widget.controller.scene.elements;
    final zoom = widget.controller.viewport.zoom;
    if (draft == null) {
      if (hoverPoint == null) {
        return const <ExcalidrawElement>[];
      }
      final hovered = getHoveredElementForBinding(
        hoverPoint,
        elements,
        zoom: zoom,
      );
      return hovered == null
          ? const <ExcalidrawElement>[]
          : <ExcalidrawElement>[hovered];
    }

    if (draft.points.isEmpty) {
      return const <ExcalidrawElement>[];
    }
    final excluded = <String>{draft.id};
    final startPt = Point2D(
      draft.x + draft.points.first.x,
      draft.y + draft.points.first.y,
    );
    final startTarget = getHoveredElementForBinding(
      startPt,
      elements,
      zoom: zoom,
      excludedIds: excluded,
    );

    if (draft.points.length < 2) {
      return startTarget == null
          ? const <ExcalidrawElement>[]
          : <ExcalidrawElement>[startTarget];
    }

    final endPt = Point2D(
      draft.x + draft.points.last.x,
      draft.y + draft.points.last.y,
    );
    final rawEndTarget = getHoveredElementForBinding(
      endPt,
      elements,
      zoom: zoom,
      excludedIds: excluded,
    );
    final endTarget =
        (draft.points.length < 3 &&
            startTarget != null &&
            rawEndTarget?.id == startTarget.id)
        ? null
        : rawEndTarget;

    return <ExcalidrawElement>[
      ?startTarget,
      if (endTarget != null && endTarget.id != startTarget?.id) endTarget,
    ];
  }

  bool _sameElementIds(List<ExcalidrawElement> a, List<ExcalidrawElement> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) {
        return false;
      }
    }
    return true;
  }

  Set<String> _collectBoundArrowIds(
    Iterable<String> elementIds, {
    Set<String> excluding = const <String>{},
  }) {
    final ids = <String>{};
    for (final id in elementIds) {
      final element = widget.controller.getElementById(id);
      final bound = element?.boundElements;
      if (bound == null) {
        continue;
      }
      for (final ref in bound) {
        if (ref.boundType == BoundElementType.arrow &&
            !excluding.contains(ref.id)) {
          ids.add(ref.id);
        }
      }
    }
    return ids;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (_linearSession.isActive && _linearSession.isMultiPoint) {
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
    if (widget.controller.editingElementId != null) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    final isPrimaryModifier =
        keyboard.isControlPressed || keyboard.isMetaPressed;
    final isShift = keyboard.isShiftPressed;
    final isAlt = keyboard.isAltPressed;
    final key = event.logicalKey;

    // Zoom & fit-to-content shortcuts (available even in viewModeEnabled).
    if (isPrimaryModifier && !isAlt) {
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.add ||
          key == LogicalKeyboardKey.numpadAdd) {
        widget.controller.zoomIn();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        widget.controller.zoomOut();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit0 ||
          key == LogicalKeyboardKey.numpad0) {
        widget.controller.resetZoom();
        return KeyEventResult.handled;
      }
    }
    if (!isPrimaryModifier &&
        !isAlt &&
        isShift &&
        (key == LogicalKeyboardKey.digit1 ||
            key == LogicalKeyboardKey.exclamation)) {
      widget.controller.fitToContent();
      return KeyEventResult.handled;
    }

    if (widget.controller.viewModeEnabled) {
      return KeyEventResult.ignored;
    }

    // Primary-modifier editing shortcuts.
    if (isPrimaryModifier && !isAlt) {
      if (key == LogicalKeyboardKey.keyZ) {
        final handled = isShift
            ? widget.controller.redo()
            : widget.controller.undo();
        return handled ? KeyEventResult.handled : KeyEventResult.ignored;
      }
      if (key == LogicalKeyboardKey.keyY) {
        return widget.controller.redo()
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
      if (key == LogicalKeyboardKey.keyA) {
        widget.controller.selectAll();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        pasteFromClipboard();
        return KeyEventResult.handled;
      }
      if (widget.controller.hasSelection) {
        if (key == LogicalKeyboardKey.keyL && isShift) {
          return widget.controller.toggleLockSelectedElements().isNotEmpty
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        if (key == LogicalKeyboardKey.keyK && !isShift) {
          final selected = widget.controller.selectedElements;
          if (selected.length == 1 && !selected.single.locked) {
            _promptEditLink(selected.single);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        }
        if (key == LogicalKeyboardKey.keyG) {
          if (isShift) {
            return widget.controller.ungroupSelectedElements().isNotEmpty
                ? KeyEventResult.handled
                : KeyEventResult.ignored;
          }
          return widget.controller.groupSelectedElements() != null
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        if (key == LogicalKeyboardKey.keyD) {
          widget.controller.duplicateSelectedElements();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyC) {
          copySelectionToClipboard();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyX) {
          cutSelectionToClipboard();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.bracketRight) {
          return widget.controller.bringSelectedToFront().isNotEmpty
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        if (key == LogicalKeyboardKey.bracketLeft) {
          return widget.controller.sendSelectedToBack().isNotEmpty
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
      }
      return KeyEventResult.ignored;
    }

    // Escape: cancel preview, clear selection, or switch back to selection tool.
    if (key == LogicalKeyboardKey.escape) {
      if (_shapeSession.isActive ||
          _frameSession.isActive ||
          _linearSession.isActive ||
          _freedrawSession.isActive) {
        cancelDrawing();
        return KeyEventResult.handled;
      }
      if (widget.controller.hasSelection) {
        widget.controller.clearSelection();
        return KeyEventResult.handled;
      }
      if (widget.controller.activeTool != MiDrawTool.selection) {
        widget.controller.setTool(MiDrawTool.selection);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Single-key tool & lock shortcuts (no modifiers).
    if (!isPrimaryModifier && !isAlt && !isShift) {
      final toolShortcut = _toolForShortcutKey(key);
      if (toolShortcut != null) {
        widget.controller.setTool(toolShortcut);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyQ) {
        widget.controller.setToolLocked(
          locked: !widget.controller.isToolLocked,
        );
        return KeyEventResult.handled;
      }
    }

    if (!widget.controller.hasSelection) {
      return KeyEventResult.ignored;
    }

    // Selection editing shortcuts.
    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      widget.controller.deleteSelectedElements();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        !isAlt) {
      final selected = widget.controller.selectedElements;
      if (selected.length == 1 &&
          selected.single is ExcalidrawTextElement &&
          !selected.single.locked) {
        _isCreatingNewText = false;
        widget.controller.setEditingElement(selected.single.id);
        return KeyEventResult.handled;
      }
    }
    if (!isPrimaryModifier && !isAlt) {
      final step = isShift ? 10.0 : 1.0;
      if (key == LogicalKeyboardKey.arrowLeft) {
        widget.controller.moveSelectedElements(dx: -step, dy: 0);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        widget.controller.moveSelectedElements(dx: step, dy: 0);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        widget.controller.moveSelectedElements(dx: 0, dy: -step);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        widget.controller.moveSelectedElements(dx: 0, dy: step);
        return KeyEventResult.handled;
      }
      if (!isShift && key == LogicalKeyboardKey.bracketRight) {
        return widget.controller.bringSelectedForward().isNotEmpty
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
      if (!isShift && key == LogicalKeyboardKey.bracketLeft) {
        return widget.controller.sendSelectedBackward().isNotEmpty
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
    }

    return KeyEventResult.ignored;
  }

  static MiDrawTool? _toolForShortcutKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.keyV || key == LogicalKeyboardKey.digit1) {
      return MiDrawTool.selection;
    }
    if (key == LogicalKeyboardKey.keyH) {
      return MiDrawTool.hand;
    }
    if (key == LogicalKeyboardKey.keyR || key == LogicalKeyboardKey.digit2) {
      return MiDrawTool.rectangle;
    }
    if (key == LogicalKeyboardKey.keyD || key == LogicalKeyboardKey.digit3) {
      return MiDrawTool.diamond;
    }
    if (key == LogicalKeyboardKey.keyF) {
      return MiDrawTool.frame;
    }
    if (key == LogicalKeyboardKey.keyO || key == LogicalKeyboardKey.digit4) {
      return MiDrawTool.ellipse;
    }
    if (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.digit5) {
      return MiDrawTool.arrow;
    }
    if (key == LogicalKeyboardKey.keyL || key == LogicalKeyboardKey.digit6) {
      return MiDrawTool.line;
    }
    if (key == LogicalKeyboardKey.keyP || key == LogicalKeyboardKey.digit7) {
      return MiDrawTool.freedraw;
    }
    if (key == LogicalKeyboardKey.keyT || key == LogicalKeyboardKey.digit8) {
      return MiDrawTool.text;
    }
    if (key == LogicalKeyboardKey.digit9) {
      return MiDrawTool.image;
    }
    return null;
  }

  /// Invokes [MiDrawCanvas.onPickImage] and inserts the chosen image into the
  /// scene at [centerAt] (or the viewport center when omitted).
  Future<ExcalidrawImageElement?> pickAndInsertImage({
    Point2D? centerAt,
  }) async {
    if (widget.controller.viewModeEnabled) {
      return null;
    }
    final picker = widget.onPickImage;
    if (picker == null) {
      return null;
    }
    final picked = await picker();
    if (!mounted || picked == null) {
      return null;
    }
    return widget.controller.insertImage(picked, centerAt: centerAt);
  }

  /// Copies the current selection to the internal and system clipboards in
  /// `excalidraw/clipboard` format.
  Future<void> copySelectionToClipboard() async {
    final payload = widget.controller.copySelectedElements();
    if (payload == null) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: payload.toJsonString()));
  }

  /// Cuts the current selection to the internal and system clipboards in
  /// `excalidraw/clipboard` format.
  Future<void> cutSelectionToClipboard() async {
    final payload = widget.controller.cutSelectedElements();
    if (payload == null) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: payload.toJsonString()));
  }

  /// Pastes `excalidraw/clipboard` elements from the system clipboard, falling
  /// back to [MiDrawController.internalClipboard] if unavailable.
  Future<List<ExcalidrawElement>> pasteFromClipboard() async {
    if (widget.controller.viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) {
      return const <ExcalidrawElement>[];
    }
    final parsed = ExcalidrawClipboardData.tryParse(data?.text);
    final payload = parsed ?? widget.controller.internalClipboard;
    if (payload == null) {
      return const <ExcalidrawElement>[];
    }
    return widget.controller.pasteFromClipboardData(payload);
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
    if (_activeHandle != null) {
      if (_activeHandle == TransformHandleType.rotation) {
        return SystemMouseCursors.grabbing;
      }
      final activeAngle = _resizeInitialElements?.length == 1
          ? _resizeInitialElements!.first.angle
          : _hoveredSelectionAngle;
      return _resizeCursorForHandle(_activeHandle!, activeAngle);
    }
    if (_didMoveElements) {
      return SystemMouseCursors.move;
    }
    final tool = widget.controller.activeTool;
    if (ShapeDrawingSession.supportsTool(tool) ||
        LinearDrawingSession.supportsTool(tool) ||
        tool == MiDrawTool.freedraw) {
      return SystemMouseCursors.precise;
    }
    if (tool == MiDrawTool.eraser) {
      return SystemMouseCursors.cell;
    }
    if (tool == MiDrawTool.selection) {
      if (_hoveredHandle == TransformHandleType.rotation) {
        return SystemMouseCursors.grab;
      }
      if (_hoveredHandle != null) {
        return _resizeCursorForHandle(_hoveredHandle!, _hoveredSelectionAngle);
      }
      if (_isHoveringElement) {
        return SystemMouseCursors.move;
      }
    }
    return MouseCursor.defer;
  }

  MouseCursor _resizeCursorForHandle(TransformHandleType handle, double angle) {
    final baseAngle = switch (handle) {
      TransformHandleType.e || TransformHandleType.w => 0.0,
      TransformHandleType.se || TransformHandleType.nw => math.pi / 4,
      TransformHandleType.s || TransformHandleType.n => math.pi / 2,
      TransformHandleType.sw || TransformHandleType.ne => 3 * math.pi / 4,
      TransformHandleType.rotation => 0.0,
    };
    var effective = (baseAngle + angle) % math.pi;
    if (effective < 0) {
      effective += math.pi;
    }
    final sector = ((effective + math.pi / 8) / (math.pi / 4)).floor() % 4;
    return switch (sector) {
      0 => SystemMouseCursors.resizeLeftRight,
      1 => SystemMouseCursors.resizeUpLeftDownRight,
      2 => SystemMouseCursors.resizeUpDown,
      _ => SystemMouseCursors.resizeUpRightDownLeft,
    };
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
      final height = constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : 0.0;
      widget.controller.viewportController.syncViewportSize(width, height);

      final editingId = widget.controller.editingElementId;
      final editingElement = editingId == null
          ? null
          : widget.controller.getElementById(editingId);
      final activeTextElement =
          editingElement is ExcalidrawTextElement && !editingElement.isDeleted
          ? editingElement
          : null;
      final config = widget.config;
      final platformBrightness =
          MediaQuery.maybePlatformBrightnessOf(context) ??
          Theme.of(context).brightness;
      final effectiveScene = config == null
          ? widget.controller.scene
          : widget.controller.scene.copyWith(
              appState: widget.controller.appState.copyWith(
                theme: config.theme.resolveExcalidrawTheme(platformBrightness),
              ),
            );

      return Focus(
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          cursor: _cursorForState(),
          onExit: _handleMouseExit,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              MiDrawGestureSurface(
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
                            effectiveScene,
                            cache: widget.controller.imageCache,
                            shapeCache: widget.controller.shapeCache,
                            viewportProvider: () => widget.controller.viewport,
                            repaint: widget.controller.viewportController,
                            editingElementId: activeTextElement?.id,
                          ),
                        ),
                      ),
                      if (activeTextElement == null &&
                          (widget.controller.hasSelection ||
                              widget.controller.editingGroupId != null ||
                              _marqueeBounds != null ||
                              _suggestedBindings.isNotEmpty ||
                              _snapGuides.isNotEmpty))
                        CustomPaint(
                          size: Size(width, height),
                          painter: _SelectionOverlayPainter(
                            selectedElements:
                                widget.controller.selectedElements,
                            viewport: widget.controller.viewport,
                            marqueeBounds: _marqueeBounds,
                            activeHandle: _activeHandle,
                            suggestedBindings: _suggestedBindings,
                            selectedGroupIds:
                                widget.controller.selectedGroupIds,
                            editingGroupBounds: _computeEditingGroupBounds(),
                            snapGuides: _snapGuides,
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
                      if (_isErasing &&
                          (_eraserTrail.isNotEmpty ||
                              _pendingEraseIds.isNotEmpty))
                        CustomPaint(
                          size: Size(width, height),
                          painter: _EraserOverlayPainter(
                            trail: List<Point2D>.unmodifiable(_eraserTrail),
                            pendingElements: widget
                                .controller
                                .scene
                                .activeElements
                                .where((e) => _pendingEraseIds.contains(e.id))
                                .toList(growable: false),
                            viewport: widget.controller.viewport,
                          ),
                        ),
                      if (widget.collaborators.isNotEmpty)
                        RepaintBoundary(
                          child: IgnorePointer(
                            child: CustomPaint(
                              size: Size(width, height),
                              painter: CollaboratorOverlayPainter(
                                collaborators: widget.collaborators,
                                viewport: widget.controller.viewport,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (activeTextElement != null)
                ClipRect(
                  clipBehavior: widget.clipBehavior,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      MiDrawTextOverlay(
                        key: _textOverlayKey,
                        controller: widget.controller,
                        element: activeTextElement,
                        viewportSize: Size(width, height),
                        onChanged: _handleTextOverlayChanged,
                        onCommit: _commitTextEditing,
                      ),
                    ],
                  ),
                ),
              if (config != null &&
                  (config.showToolbar || config.showZoomControls))
                ..._buildConfigOverlays(context, config, platformBrightness),
            ],
          ),
        ),
      );
    },
  );

  Bounds? _computeEditingGroupBounds() {
    final gid = widget.controller.editingGroupId;
    if (gid == null) {
      return null;
    }
    final members = getElementsInGroup(
      widget.controller.scene.activeElements,
      gid,
    );
    if (members.isEmpty) {
      return null;
    }
    return getCommonBounds(members);
  }

  List<Widget> _buildConfigOverlays(
    BuildContext context,
    MiDrawConfig config,
    Brightness platformBrightness,
  ) {
    final brightness = config.theme.resolveBrightness(platformBrightness);
    final baseScheme = Theme.of(context).colorScheme;
    final overlayTheme = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: baseScheme.primary,
        brightness: brightness,
      ),
    );

    if (!config.showZoomControls && !config.showToolbar && !config.showMenu) {
      return const <Widget>[];
    }

    return <Widget>[
      Positioned.fill(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop =
                config.responsiveLayout &&
                constraints.maxWidth >= MiDrawUiTokens.desktopBreakpoint;
            final isWideDesktop =
                config.responsiveLayout && constraints.maxWidth >= 1080;
            final toolbarAlignment =
                isDesktop && config.toolbarAlignment == Alignment.bottomCenter
                ? Alignment.topCenter
                : config.toolbarAlignment;
            final openDownward =
                toolbarAlignment == Alignment.topCenter ||
                toolbarAlignment == Alignment.topLeft ||
                toolbarAlignment == Alignment.topRight;
            final showZoomControls =
                config.showZoomControls &&
                (!config.responsiveLayout || isDesktop);
            final toolbarTopOffset =
                isDesktop && config.showMenu && !isWideDesktop ? 66.0 : 12.0;
            final overlayTopOffset =
                toolbarTopOffset + (isDesktop ? 58.0 : 0.0);

            return Theme(
              data: overlayTheme,
              child: Stack(
                key: _overlayStackKey,
                children: <Widget>[
                  if (showZoomControls)
                    Align(
                      alignment: config.zoomControlsAlignment,
                      child: Padding(
                        padding: config.overlayPadding,
                        child: MiDrawZoomControls(
                          controller: widget.controller,
                          showUndoRedo: isDesktop && config.showToolbar,
                        ),
                      ),
                    ),
                  if (config.showToolbar)
                    Align(
                      alignment: toolbarAlignment,
                      child: Padding(
                        padding:
                            config.overlayPadding is EdgeInsets &&
                                isDesktop &&
                                toolbarAlignment == Alignment.topCenter
                            ? EdgeInsets.fromLTRB(
                                isWideDesktop ? 76 : 12,
                                toolbarTopOffset,
                                isWideDesktop ? 76 : 12,
                                12,
                              )
                            : config.overlayPadding,
                        child: MiDrawMobileToolbar(
                          controller: widget.controller,
                          showUndoRedo: !isDesktop,
                          lockToolOnLeft: isDesktop,
                          showShortcutBadges: isDesktop,
                          openOverlaysDownward: openDownward,
                          isStylePanelOpen: isDesktop
                              ? _showDesktopStylePanel
                              : null,
                          stylePanelTapGroupId: isDesktop
                              ? _stylePanelTapGroup
                              : null,
                          styleButtonKey: isDesktop ? _styleButtonKey : null,
                          onToggleStylePanel: isDesktop
                              ? _toggleDesktopStylePanel
                              : null,
                          onPickImage: widget.onPickImage == null
                              ? null
                              : pickAndInsertImage,
                        ),
                      ),
                    ),
                  if (config.showMenu)
                    Align(
                      alignment: config.menuAlignment,
                      child: Padding(
                        padding: config.overlayPadding,
                        child: SafeArea(
                          bottom: false,
                          child: MiDrawMenuButton(
                            controller: widget.controller,
                            isLibraryOpen: _showBuiltInLibrary,
                            onOpenFile: widget.onOpenFile,
                            onExport: widget.onExport,
                            onToggleLibrary: () => setState(
                              () => _showBuiltInLibrary = !_showBuiltInLibrary,
                            ),
                            onPaste: pasteFromClipboard,
                            extraMenuItems: widget.extraMenuItems,
                            onExtraMenuItemSelected:
                                widget.onExtraMenuItemSelected,
                          ),
                        ),
                      ),
                    ),
                  if (isDesktop &&
                      config.showToolbar &&
                      _showDesktopStylePanel &&
                      !widget.controller.viewModeEnabled)
                    Positioned(
                      top:
                          (_styleButtonRect?.bottom ?? overlayTopOffset - 10) +
                          10,
                      right: _styleButtonRect != null
                          ? math.max(
                              12,
                              constraints.maxWidth - _styleButtonRect!.right,
                            )
                          : null,
                      left: _styleButtonRect == null ? 12 : null,
                      child: TapRegion(
                        groupId: _stylePanelTapGroup,
                        onTapOutside: (_) {
                          if (_showDesktopStylePanel) {
                            setState(() => _showDesktopStylePanel = false);
                          }
                        },
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: math.max(
                              180,
                              constraints.maxHeight -
                                  ((_styleButtonRect?.bottom ??
                                          overlayTopOffset - 10) +
                                      10) -
                                  (showZoomControls ? 76 : 16),
                            ),
                          ),
                          child: SingleChildScrollView(
                            child: MiDrawStylePanel(
                              controller: widget.controller,
                              showText: true,
                              onClose: () => setState(
                                () => _showDesktopStylePanel = false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (config.showMenu && _showBuiltInLibrary)
                    Positioned(
                      top: isDesktop ? overlayTopOffset : 68,
                      right: 12,
                      child: MiDrawLibraryPanel(
                        controller: widget.controller,
                        onClose: () =>
                            setState(() => _showBuiltInLibrary = false),
                        onImportPressed: widget.onImportLibrary,
                        onExportPressed: widget.onExportLibrary,
                      ),
                    ),
                  if (_lastMultiPointCount != null)
                    Positioned(
                      top: isDesktop ? overlayTopOffset : 68,
                      left: 12,
                      right: 12,
                      child: Center(
                        child: MiDrawIsland(
                          borderRadius: 20,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                'Multi-titik: $_lastMultiPointCount titik',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: overlayTheme.colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton.icon(
                                onPressed: finishDrawing,
                                icon: const Icon(Icons.check, size: 16),
                                label: const Text('Selesai'),
                              ),
                              IconButton(
                                tooltip: 'Batal',
                                icon: Icon(
                                  Icons.close,
                                  size: 18,
                                  color:
                                      overlayTheme.colorScheme.onSurfaceVariant,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: MiDrawUiTokens.minTouchTarget,
                                  minHeight: MiDrawUiTokens.minTouchTarget,
                                ),
                                onPressed: cancelDrawing,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ];
  }
}

class _RenameFrameDialog extends StatefulWidget {
  const _RenameFrameDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameFrameDialog> createState() => _RenameFrameDialogState();
}

class _RenameFrameDialogState extends State<_RenameFrameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename frame'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        hintText: 'Frame name',
      ),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}

class _EditLinkDialog extends StatefulWidget {
  const _EditLinkDialog({required this.initialLink});

  final String initialLink;

  @override
  State<_EditLinkDialog> createState() => _EditLinkDialogState();
}

class _EditLinkDialogState extends State<_EditLinkDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialLink);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Element link'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        hintText: 'https://example.com',
      ),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: <Widget>[
      if (widget.initialLink.isNotEmpty)
        TextButton(
          onPressed: () => Navigator.of(context).pop(''),
          child: const Text('Remove'),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Save'),
      ),
    ],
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
    } else if (element is ExcalidrawFrameElement) {
      FramePainter.paintElement(canvas, element, zoom: viewport.zoom);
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
    this.suggestedBindings = const <ExcalidrawElement>[],
    this.selectedGroupIds = const <String>{},
    this.editingGroupBounds,
    this.snapGuides = const <SnapGuide>[],
  });

  final List<ExcalidrawElement> selectedElements;
  final SceneViewport viewport;
  final Bounds? marqueeBounds;
  final TransformHandleType? activeHandle;
  final List<ExcalidrawElement> suggestedBindings;
  final Set<String> selectedGroupIds;
  final Bounds? editingGroupBounds;
  final List<SnapGuide> snapGuides;

  static const Color _selectionColor = Color(0xff6965db);
  static const Color _handleFillColor = Color(0xffffffff);
  static const Color _marqueeFillColor = Color(0x146965db);
  static const Color _bindingHighlightColor = Color(0x556965db);
  static const Color _snapGuideColor = Color(0xffff6b6b);

  @override
  void paint(Canvas canvas, Size size) {
    if (selectedElements.isEmpty &&
        editingGroupBounds == null &&
        marqueeBounds == null &&
        suggestedBindings.isEmpty &&
        snapGuides.isEmpty) {
      return;
    }
    canvas
      ..save()
      ..scale(viewport.zoom)
      ..translate(viewport.scrollX, viewport.scrollY);

    if (editingGroupBounds != null) {
      final editPad = 8.0 / viewport.zoom;
      final editRect = Rect.fromLTRB(
        editingGroupBounds!.minX - editPad,
        editingGroupBounds!.minY - editPad,
        editingGroupBounds!.maxX + editPad,
        editingGroupBounds!.maxY + editPad,
      );
      final editPaint = Paint()
        ..color = _selectionColor.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / viewport.zoom;
      _drawDashedRect(
        canvas,
        editRect,
        editPaint,
        dash: 6.0 / viewport.zoom,
        gap: 4.0 / viewport.zoom,
      );
    }

    if (snapGuides.isNotEmpty) {
      _drawSnapGuides(canvas, snapGuides);
    }

    if (suggestedBindings.isNotEmpty) {
      final highlightPaint = Paint()
        ..color = _bindingHighlightColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = bindingHighlightThickness / viewport.zoom
        ..strokeJoin = StrokeJoin.round;
      final pad = bindingHighlightOffset / viewport.zoom;
      for (final target in suggestedBindings) {
        _drawBindingHighlight(canvas, target, pad, highlightPaint);
      }
    }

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

    final allLocked =
        selectedElements.isNotEmpty && selectedElements.every((e) => e.locked);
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
      canvas.save();
      if (layout.angle != 0) {
        canvas
          ..translate(layout.center.x, layout.center.y)
          ..rotate(layout.angle)
          ..translate(-layout.center.x, -layout.center.y);
      }
      if (allLocked) {
        _drawDashedRect(
          canvas,
          boxRect,
          strokePaint,
          dash: 5.0 / viewport.zoom,
          gap: 3.0 / viewport.zoom,
        );
      } else {
        canvas.drawRect(boxRect, strokePaint);
      }
      canvas.restore();

      final rotPos = layout.handles[TransformHandleType.rotation];
      if (!allLocked && rotPos != null) {
        canvas.drawLine(
          Offset(layout.topCenter.x, layout.topCenter.y),
          Offset(rotPos.x, rotPos.y),
          strokePaint,
        );
      }

      if (allLocked) {
        canvas.restore();
        return;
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

    if (selectedElements.length == 1 &&
        selectedElements.first is ExcalidrawArrowElement) {
      final arrow = selectedElements.first as ExcalidrawArrowElement;
      if (arrow.elbowed ?? false) {
        paintElbowSegmentHandles(canvas, arrow, viewport);
      }
    }

    canvas.restore();
  }

  void _drawBindingHighlight(
    Canvas canvas,
    ExcalidrawElement element,
    double pad,
    Paint paint,
  ) {
    final cx = element.x + element.width / 2;
    final cy = element.y + element.height / 2;
    canvas.save();
    if (element.angle != 0) {
      canvas
        ..translate(cx, cy)
        ..rotate(element.angle)
        ..translate(-cx, -cy);
    }

    final rect = Rect.fromLTWH(
      element.x - pad,
      element.y - pad,
      element.width + pad * 2,
      element.height + pad * 2,
    );
    switch (element.type) {
      case ExcalidrawElementType.ellipse:
        canvas.drawOval(rect, paint);
      case ExcalidrawElementType.diamond:
        final path = Path()
          ..moveTo(cx, rect.top)
          ..lineTo(rect.right, cy)
          ..lineTo(cx, rect.bottom)
          ..lineTo(rect.left, cy)
          ..close();
        canvas.drawPath(path, paint);
      default:
        final radius = Radius.circular(pad * 2);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), paint);
    }
    canvas.restore();
  }

  void _drawSnapGuides(Canvas canvas, List<SnapGuide> guides) {
    final zoom = viewport.zoom;
    final paint = Paint()
      ..color = _snapGuideColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / zoom
      ..strokeCap = StrokeCap.round;
    final crossSize = 3.0 / zoom;
    final capSize = 4.0 / zoom;

    for (final guide in guides) {
      switch (guide) {
        case PointSnapGuide():
          if (guide.orientation == SnapOrientation.vertical) {
            canvas.drawLine(
              Offset(guide.value, guide.start),
              Offset(guide.value, guide.end),
              paint,
            );
          } else {
            canvas.drawLine(
              Offset(guide.start, guide.value),
              Offset(guide.end, guide.value),
              paint,
            );
          }
          for (final point in guide.points) {
            canvas
              ..drawLine(
                Offset(point.x - crossSize, point.y - crossSize),
                Offset(point.x + crossSize, point.y + crossSize),
                paint,
              )
              ..drawLine(
                Offset(point.x - crossSize, point.y + crossSize),
                Offset(point.x + crossSize, point.y - crossSize),
                paint,
              );
          }
        case GapSnapGuide():
          if (guide.orientation == SnapOrientation.horizontal) {
            final y = guide.crossAxis;
            canvas
              ..drawLine(Offset(guide.start, y), Offset(guide.end, y), paint)
              ..drawLine(
                Offset(guide.start, y - capSize),
                Offset(guide.start, y + capSize),
                paint,
              )
              ..drawLine(
                Offset(guide.end, y - capSize),
                Offset(guide.end, y + capSize),
                paint,
              );
          } else {
            final x = guide.crossAxis;
            canvas
              ..drawLine(Offset(x, guide.start), Offset(x, guide.end), paint)
              ..drawLine(
                Offset(x - capSize, guide.start),
                Offset(x + capSize, guide.start),
                paint,
              )
              ..drawLine(
                Offset(x - capSize, guide.end),
                Offset(x + capSize, guide.end),
                paint,
              );
          }
      }
    }
  }

  void _drawDashedRect(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    final path = Path()..addRect(rect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_SelectionOverlayPainter oldDelegate) {
    if (viewport != oldDelegate.viewport ||
        marqueeBounds != oldDelegate.marqueeBounds ||
        activeHandle != oldDelegate.activeHandle ||
        editingGroupBounds != oldDelegate.editingGroupBounds ||
        selectedGroupIds.length != oldDelegate.selectedGroupIds.length ||
        !selectedGroupIds.containsAll(oldDelegate.selectedGroupIds) ||
        selectedElements.length != oldDelegate.selectedElements.length ||
        suggestedBindings.length != oldDelegate.suggestedBindings.length ||
        snapGuides.length != oldDelegate.snapGuides.length) {
      return true;
    }
    for (var i = 0; i < snapGuides.length; i++) {
      if (snapGuides[i] != oldDelegate.snapGuides[i]) {
        return true;
      }
    }
    for (var i = 0; i < selectedElements.length; i++) {
      if (selectedElements[i] != oldDelegate.selectedElements[i]) {
        return true;
      }
    }
    for (var i = 0; i < suggestedBindings.length; i++) {
      if (suggestedBindings[i] != oldDelegate.suggestedBindings[i]) {
        return true;
      }
    }
    return false;
  }
}

class _EraserOverlayPainter extends CustomPainter {
  _EraserOverlayPainter({
    required this.trail,
    required this.pendingElements,
    required this.viewport,
  });

  final List<Point2D> trail;
  final List<ExcalidrawElement> pendingElements;
  final SceneViewport viewport;

  static const Color _eraseHighlightColor = Color(0xffe03131);
  static const Color _trailColor = Color(0x66868e96);

  @override
  void paint(Canvas canvas, Size size) {
    if (trail.isEmpty && pendingElements.isEmpty) {
      return;
    }
    final zoom = viewport.zoom > 0 ? viewport.zoom : 1.0;
    canvas
      ..save()
      ..scale(zoom)
      ..translate(viewport.scrollX, viewport.scrollY);

    if (pendingElements.isNotEmpty) {
      final pad = 4.0 / zoom;
      final fillPaint = Paint()
        ..color = _eraseHighlightColor.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill;
      final strokePaint = Paint()
        ..color = _eraseHighlightColor.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / zoom;
      for (final element in pendingElements) {
        final bounds = getElementBounds(element).expand(pad);
        final rect = Rect.fromLTRB(
          bounds.minX,
          bounds.minY,
          bounds.maxX,
          bounds.maxY,
        );
        final rrect = RRect.fromRectAndRadius(rect, Radius.circular(4 / zoom));
        canvas
          ..drawRRect(rrect, fillPaint)
          ..drawRRect(rrect, strokePaint);
      }
    }

    if (trail.length >= 2) {
      for (var i = 1; i < trail.length; i++) {
        final progress = i / (trail.length - 1);
        final paint = Paint()
          ..color = _trailColor.withValues(alpha: 0.12 + 0.35 * progress)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (2.0 + 10.0 * progress) / zoom
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(trail[i - 1].x, trail[i - 1].y),
          Offset(trail[i].x, trail[i].y),
          paint,
        );
      }
    } else if (trail.length == 1) {
      final dotPaint = Paint()
        ..color = _trailColor
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(trail.first.x, trail.first.y),
        6.0 / zoom,
        dotPaint,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_EraserOverlayPainter oldDelegate) =>
      viewport != oldDelegate.viewport ||
      trail.length != oldDelegate.trail.length ||
      pendingElements.length != oldDelegate.pendingElements.length ||
      (trail.isNotEmpty &&
          oldDelegate.trail.isNotEmpty &&
          trail.last != oldDelegate.trail.last);
}
