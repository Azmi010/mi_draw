import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/geometry/viewport.dart';
import '../core/math/vector_2d.dart';
import '../core/model/point_2d.dart';
import '../core/model/scene.dart';
import 'image_painter.dart';
import 'scene_painter.dart';
import 'shape_cache.dart';

/// Controller for imperatively reading or updating a [MiDrawViewer]'s
/// [SceneViewport] (pan, zoom, reset, and fit-to-content).
class MiDrawViewerController extends ChangeNotifier {
  /// Creates a [MiDrawViewerController] with an optional [initialViewport].
  MiDrawViewerController({
    SceneViewport initialViewport = const SceneViewport(),
  }) : _viewport = initialViewport;

  SceneViewport _viewport;

  /// Current viewport state.
  SceneViewport get viewport => _viewport;

  /// Replaces the current viewport and notifies listeners if changed.
  void setViewport(SceneViewport next) {
    if (next == _viewport) return;
    _viewport = next;
    notifyListeners();
  }

  /// Resets scroll and zoom to `(0, 0)` and `1.0`, preserving viewport size.
  void reset() {
    setViewport(
      SceneViewport(width: _viewport.width, height: _viewport.height),
    );
  }

  /// Fits all non-deleted elements of [scene] within the current viewport.
  void fitToContent(
    Scene scene, {
    double padding = 24,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = 1,
  }) {
    setViewport(
      _viewport.fitToScene(
        scene,
        padding: padding,
        minZoom: minZoom,
        maxZoom: maxZoom,
      ),
    );
  }

  /// Zooms to [targetZoom] around [focalPoint] (defaults to viewport center).
  void zoomTo(
    double targetZoom, {
    Point2D? focalPoint,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    setViewport(
      _viewport.zoomTo(
        targetZoom,
        focalPoint: focalPoint,
        minZoom: minZoom,
        maxZoom: maxZoom,
      ),
    );
  }

  /// Increases zoom by [step] (default `0.1` = 10%) around [focalPoint]
  /// (defaults to viewport center), clamped to `[minZoom, maxZoom]`.
  void zoomIn({
    double step = 0.1,
    Point2D? focalPoint,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    final rounded = ((_viewport.zoom + step) * 100).round() / 100;
    final raw = rounded <= _viewport.zoom ? _viewport.zoom + step : rounded;
    zoomTo(
      math.min(maxZoom, raw),
      focalPoint: focalPoint,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
  }

  /// Decreases zoom by [step] (default `0.1` = 10%) around [focalPoint]
  /// (defaults to viewport center), clamped to `[minZoom, maxZoom]`.
  void zoomOut({
    double step = 0.1,
    Point2D? focalPoint,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    final rounded = ((_viewport.zoom - step) * 100).round() / 100;
    final raw = rounded >= _viewport.zoom ? _viewport.zoom - step : rounded;
    zoomTo(
      math.max(minZoom, raw),
      focalPoint: focalPoint,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
  }

  /// Resets zoom to `1.0` (100%) around [focalPoint] (defaults to viewport
  /// center) without resetting scroll position.
  void resetZoom({Point2D? focalPoint}) {
    zoomTo(1, focalPoint: focalPoint);
  }

  /// Pans the viewport by [screenDelta] logical pixels.
  void panBy(Vector2D screenDelta) {
    setViewport(_viewport.panBy(screenDelta));
  }

  /// Synchronizes the viewport's logical dimensions without notifying listeners.
  void syncViewportSize(double width, double height) {
    if (_viewport.width != width || _viewport.height != height) {
      _viewport = _viewport.copyWith(width: width, height: height);
    }
  }

  void _syncSize(double width, double height) =>
      syncViewportSize(width, height);
}

/// Read-only interactive viewer for an Excalidraw [Scene] with pan and zoom.
///
/// Supports touch drag and pinch-to-zoom, mouse drag and wheel pan/zoom
/// (`Ctrl`/`Cmd` + wheel for focal zoom), and native/web trackpad pan and
/// pinch gestures.
class MiDrawViewer extends StatefulWidget {
  /// Creates a [MiDrawViewer] displaying [scene].
  const MiDrawViewer({
    required this.scene,
    this.controller,
    this.initialViewport,
    this.onViewportChanged,
    this.imageCache,
    this.shapeCache,
    this.minZoom = SceneViewport.minZoom,
    this.maxZoom = SceneViewport.maxZoom,
    this.enablePan = true,
    this.enableZoom = true,
    this.fitToContentOnInit = false,
    this.fitToContentPadding = 24,
    this.clipBehavior = Clip.hardEdge,
    super.key,
  });

  /// Scene to render.
  final Scene scene;

  /// Optional controller for imperative viewport operations such as
  /// [MiDrawViewerController.fitToContent] and [MiDrawViewerController.reset].
  final MiDrawViewerController? controller;

  /// Optional initial viewport; defaults to [Scene.appState] scroll and zoom.
  final SceneViewport? initialViewport;

  /// Called whenever the viewport changes via user pan, zoom, or controller.
  final ValueChanged<SceneViewport>? onViewportChanged;

  /// Optional image cache override.
  final DecodedImageCache? imageCache;

  /// Optional shape path cache override.
  final ShapeCache? shapeCache;

  /// Minimum allowed zoom factor.
  final double minZoom;

  /// Maximum allowed zoom factor.
  final double maxZoom;

  /// Whether panning gestures are enabled.
  final bool enablePan;

  /// Whether zooming gestures are enabled.
  final bool enableZoom;

  /// Whether to automatically fit [scene] inside the viewport on initial layout.
  final bool fitToContentOnInit;

  /// Padding in logical pixels used when [fitToContentOnInit] is `true`.
  final double fitToContentPadding;

  /// How to clip the canvas content.
  final Clip clipBehavior;

  @override
  State<MiDrawViewer> createState() => _MiDrawViewerState();
}

class _MiDrawViewerState extends State<MiDrawViewer> {
  MiDrawViewerController? _ownedController;
  bool _didFitOnInit = false;

  MiDrawViewerController get _controller =>
      widget.controller ?? _ownedController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = MiDrawViewerController(
        initialViewport:
            widget.initialViewport ??
            SceneViewport.fromAppState(
              widget.scene.appState,
              minZoom: widget.minZoom,
              maxZoom: widget.maxZoom,
            ),
      );
    }
    _controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(MiDrawViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownedController)?.removeListener(
        _onControllerChanged,
      );
      if (widget.controller == null && _ownedController == null) {
        _ownedController = MiDrawViewerController(
          initialViewport:
              widget.initialViewport ??
              SceneViewport.fromAppState(
                widget.scene.appState,
                minZoom: widget.minZoom,
                maxZoom: widget.maxZoom,
              ),
        );
      } else if (widget.controller != null) {
        _ownedController?.dispose();
        _ownedController = null;
      }
      _controller.addListener(_onControllerChanged);
    }

    if (widget.initialViewport != oldWidget.initialViewport &&
        widget.initialViewport != null) {
      _controller._viewport = widget.initialViewport!.copyWith(
        width: _controller.viewport.width,
        height: _controller.viewport.height,
      );
    } else if (widget.initialViewport == null &&
        widget.controller == null &&
        widget.scene.appState != oldWidget.scene.appState &&
        (widget.scene.appState.scrollX != oldWidget.scene.appState.scrollX ||
            widget.scene.appState.scrollY != oldWidget.scene.appState.scrollY ||
            widget.scene.appState.zoom != oldWidget.scene.appState.zoom)) {
      _controller._viewport = SceneViewport.fromAppState(
        widget.scene.appState,
        width: _controller.viewport.width,
        height: _controller.viewport.height,
        minZoom: widget.minZoom,
        maxZoom: widget.maxZoom,
      );
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _ownedController?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    widget.onViewportChanged?.call(_controller.viewport);
  }

  void _updateViewport(SceneViewport next) {
    _controller.setViewport(next);
  }

  void _handlePan(Offset screenDelta) {
    if (!widget.enablePan || screenDelta == Offset.zero) return;
    _updateViewport(
      _controller.viewport.panBy(Vector2D(screenDelta.dx, screenDelta.dy)),
    );
  }

  void _handleZoom(double factor, Offset focalPoint) {
    if (!widget.enableZoom || !factor.isFinite || factor <= 0) return;
    _updateViewport(
      _controller.viewport.zoomBy(
        factor,
        focalPoint: Point2D(focalPoint.dx, focalPoint.dy),
        minZoom: widget.minZoom,
        maxZoom: widget.maxZoom,
      ),
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final isZoomModifier =
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (isZoomModifier) {
        if (!widget.enableZoom) return;
        final factor = math.exp(-event.scrollDelta.dy * 0.005);
        _handleZoom(factor, event.localPosition);
      } else {
        _handlePan(-event.scrollDelta);
      }
    } else if (event is PointerScaleEvent) {
      _handleZoom(event.scale, event.localPosition);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
      final height = constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : 0.0;
      _controller._syncSize(width, height);
      if (widget.fitToContentOnInit &&
          !_didFitOnInit &&
          width > 0 &&
          height > 0) {
        _didFitOnInit = true;
        final fitted = _controller.viewport.fitToScene(
          widget.scene,
          padding: widget.fitToContentPadding,
          minZoom: widget.minZoom,
          maxZoom: widget.maxZoom,
        );
        _controller._viewport = fitted;
        if (widget.onViewportChanged != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              widget.onViewportChanged?.call(fitted);
            }
          });
        }
      }

      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: _handlePointerSignal,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            _ViewerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<_ViewerGestureRecognizer>(
                  _ViewerGestureRecognizer.new,
                  (instance) {
                    instance
                      ..onPan = _handlePan
                      ..onZoom = _handleZoom;
                  },
                ),
          },
          child: ClipRect(
            clipBehavior: widget.clipBehavior,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(width, height),
                painter: ScenePainter(
                  widget.scene,
                  cache: widget.imageCache,
                  shapeCache: widget.shapeCache,
                  viewport: _controller.viewport,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _ViewerGestureRecognizer extends OneSequenceGestureRecognizer {
  void Function(Offset delta)? onPan;
  void Function(double factor, Offset focalPoint)? onZoom;

  final Map<int, Offset> _pointers = <int, Offset>{};
  double _lastPanZoomScale = 1;
  double? _previousSpan;
  Offset? _previousFocalPoint;

  @override
  String get debugDescription => 'mi_draw_viewer_pan_zoom';

  @override
  bool isPointerAllowed(PointerEvent event) => true;

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => true;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _pointers[event.pointer] = event.localPosition;
    _recomputeMultiTouchBaseline();
    resolve(GestureDisposition.accepted);
  }

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _lastPanZoomScale = 1;
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _pointers[event.pointer] = event.localPosition;
      if (_pointers.length == 1) {
        onPan?.call(event.localDelta);
        _previousFocalPoint = event.localPosition;
        _previousSpan = null;
      } else if (_pointers.length >= 2) {
        final focal = _computeFocalPoint();
        final span = _computeSpan(focal);
        if (_previousFocalPoint != null) {
          onPan?.call(focal - _previousFocalPoint!);
        }
        if (_previousSpan != null && _previousSpan! > 0 && span > 0) {
          onZoom?.call(span / _previousSpan!, focal);
        }
        _previousFocalPoint = focal;
        _previousSpan = span;
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointers.remove(event.pointer);
      stopTrackingPointer(event.pointer);
      _recomputeMultiTouchBaseline();
    } else if (event is PointerPanZoomUpdateEvent) {
      if (event.localPanDelta != Offset.zero) {
        onPan?.call(event.localPanDelta);
      }
      if (event.scale != _lastPanZoomScale && _lastPanZoomScale > 0) {
        final factor = event.scale / _lastPanZoomScale;
        _lastPanZoomScale = event.scale;
        onZoom?.call(factor, event.localPosition);
      }
    } else if (event is PointerPanZoomEndEvent) {
      _lastPanZoomScale = 1;
      stopTrackingPointer(event.pointer);
    }
  }

  void _recomputeMultiTouchBaseline() {
    if (_pointers.isEmpty) {
      _previousFocalPoint = null;
      _previousSpan = null;
      return;
    }
    final focal = _computeFocalPoint();
    _previousFocalPoint = focal;
    _previousSpan = _pointers.length >= 2 ? _computeSpan(focal) : null;
  }

  Offset _computeFocalPoint() {
    var sum = Offset.zero;
    for (final position in _pointers.values) {
      sum += position;
    }
    return sum / _pointers.length.toDouble();
  }

  double _computeSpan(Offset focal) {
    var totalDistance = 0.0;
    for (final position in _pointers.values) {
      totalDistance += (position - focal).distance;
    }
    return totalDistance / _pointers.length.toDouble();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  void dispose() {
    _pointers.clear();
    super.dispose();
  }
}
