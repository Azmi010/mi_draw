// Viewport is immutable (const class with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:math' as math;

import '../math/math.dart';
import '../model/app_state.dart';
import '../model/point_2d.dart';
import '../model/scene.dart';
import 'bounds.dart';
import 'element_bounds.dart';

/// Immutable viewport state mapping between scene and screen/viewport coordinates.
///
/// Follows Excalidraw's coordinate convention:
/// - `viewport = (scene + scroll) * zoom`
/// - `scene = viewport / zoom - scroll`
///
/// Here `viewport` coordinates are in logical pixels relative to the canvas
/// widget's top-left origin `(0, 0)`, and `scrollX`/`scrollY` are in scene units.
class SceneViewport {
  /// Creates a [SceneViewport] with the given scroll offset, [zoom], and size.
  const SceneViewport({
    this.scrollX = 0.0,
    this.scrollY = 0.0,
    this.zoom = 1.0,
    this.width = 0.0,
    this.height = 0.0,
  }) : assert(zoom > 0, 'zoom must be positive'),
       assert(width >= 0 && height >= 0, 'viewport dimensions must be >= 0');

  /// Creates a [SceneViewport] initialized from an Excalidraw [AppState].
  ///
  /// Non-finite or out-of-range zoom values are clamped to
  /// `[minZoom, maxZoom]`.
  factory SceneViewport.fromAppState(
    AppState appState, {
    double width = 0.0,
    double height = 0.0,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    final safeZoom = clampZoom(
      appState.zoom,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
    return SceneViewport(
      scrollX: appState.scrollX.isFinite ? appState.scrollX : 0.0,
      scrollY: appState.scrollY.isFinite ? appState.scrollY : 0.0,
      zoom: safeZoom,
      width: width,
      height: height,
    );
  }

  /// Excalidraw's default minimum zoom factor.
  static const double minZoom = 0.1;

  /// Excalidraw's default maximum zoom factor.
  static const double maxZoom = 30;

  /// Clamps [value] to `[minZoom, maxZoom]`, falling back to `1.0` if non-finite.
  static double clampZoom(
    double value, {
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    assert(minZoom > 0 && minZoom <= maxZoom, 'invalid zoom bounds');
    if (!value.isFinite || value <= 0) {
      return 1.0.clamp(minZoom, maxZoom);
    }
    return value.clamp(minZoom, maxZoom);
  }

  /// Horizontal scroll offset in scene units.
  final double scrollX;

  /// Vertical scroll offset in scene units.
  final double scrollY;

  /// Current zoom scale factor.
  final double zoom;

  /// Viewport width in logical pixels.
  final double width;

  /// Viewport height in logical pixels.
  final double height;

  /// Center of the viewport in logical pixel coordinates.
  Point2D get center => Point2D(width / 2.0, height / 2.0);

  /// Scene coordinate currently at the center of the viewport.
  Point2D get sceneCenter => viewportToScene(center);

  /// Visible area in scene coordinates for `[0, 0, width, height]`.
  Bounds get visibleSceneBounds =>
      viewportBoundsToScene(Bounds(0, 0, width, height));

  /// Affine matrix mapping scene coordinates to viewport coordinates.
  Matrix2D get toViewportMatrix =>
      Matrix2D(zoom, 0, 0, zoom, scrollX * zoom, scrollY * zoom);

  /// Affine matrix mapping viewport coordinates to scene coordinates.
  Matrix2D get toSceneMatrix =>
      Matrix2D(1.0 / zoom, 0, 0, 1.0 / zoom, -scrollX, -scrollY);

  /// Converts a point in scene coordinates to viewport (screen-local) coordinates.
  Point2D sceneToViewport(Point2D scenePoint) =>
      Point2D((scenePoint.x + scrollX) * zoom, (scenePoint.y + scrollY) * zoom);

  /// Converts a point in viewport (screen-local) coordinates to scene coordinates.
  Point2D viewportToScene(Point2D viewportPoint) => Point2D(
    viewportPoint.x / zoom - scrollX,
    viewportPoint.y / zoom - scrollY,
  );

  /// Converts a bounding box in scene coordinates to viewport coordinates.
  Bounds sceneBoundsToViewport(Bounds sceneBounds) {
    final topLeft = sceneToViewport(sceneBounds.topLeft);
    final bottomRight = sceneToViewport(sceneBounds.bottomRight);
    return Bounds(topLeft.x, topLeft.y, bottomRight.x, bottomRight.y);
  }

  /// Converts a bounding box in viewport coordinates to scene coordinates.
  Bounds viewportBoundsToScene(Bounds viewportBounds) {
    final topLeft = viewportToScene(viewportBounds.topLeft);
    final bottomRight = viewportToScene(viewportBounds.bottomRight);
    return Bounds(topLeft.x, topLeft.y, bottomRight.x, bottomRight.y);
  }

  /// Returns a copy of this [SceneViewport] with the specified fields replaced.
  SceneViewport copyWith({
    double? scrollX,
    double? scrollY,
    double? zoom,
    double? width,
    double? height,
  }) => SceneViewport(
    scrollX: scrollX ?? this.scrollX,
    scrollY: scrollY ?? this.scrollY,
    zoom: zoom ?? this.zoom,
    width: width ?? this.width,
    height: height ?? this.height,
  );

  /// Pans the viewport by [screenDelta] in logical pixels.
  ///
  /// Positive deltas move the scene content right/down on screen.
  SceneViewport panBy(Vector2D screenDelta) => copyWith(
    scrollX: scrollX + screenDelta.x / zoom,
    scrollY: scrollY + screenDelta.y / zoom,
  );

  /// Scrolls the viewport by [sceneDelta] in scene units.
  SceneViewport scrollBy(Vector2D sceneDelta) => copyWith(
    scrollX: scrollX + sceneDelta.x,
    scrollY: scrollY + sceneDelta.y,
  );

  /// Zooms to [targetZoom] while keeping [focalPoint] (in viewport coordinates)
  /// anchored to the same scene coordinate.
  ///
  /// Defaults [focalPoint] to [center] when omitted.
  SceneViewport zoomTo(
    double targetZoom, {
    Point2D? focalPoint,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    final clampedZoom = clampZoom(
      targetZoom,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
    if (clampedZoom == zoom) {
      return this;
    }
    final anchor = focalPoint ?? center;
    final invDelta = (1.0 / clampedZoom) - (1.0 / zoom);
    return copyWith(
      scrollX: scrollX + anchor.x * invDelta,
      scrollY: scrollY + anchor.y * invDelta,
      zoom: clampedZoom,
    );
  }

  /// Multiplies the current [zoom] by [factor] around [focalPoint].
  SceneViewport zoomBy(
    double factor, {
    Point2D? focalPoint,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    if (!factor.isFinite || factor <= 0) {
      return this;
    }
    return zoomTo(
      zoom * factor,
      focalPoint: focalPoint,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
  }

  /// Centers the viewport on [scenePoint].
  SceneViewport centerOn(Point2D scenePoint) => copyWith(
    scrollX: width / (2.0 * zoom) - scenePoint.x,
    scrollY: height / (2.0 * zoom) - scenePoint.y,
  );

  /// Fits [bounds] inside the viewport with [padding] logical pixels on each
  /// side, centering [bounds] and clamping zoom to `[minZoom, maxZoom]`.
  ///
  /// Returns `this` unchanged if viewport [width] or [height] is `<= 0`.
  /// If [bounds] has zero area, centers on [bounds.center] at zoom `1.0`
  /// (clamped to `[minZoom, maxZoom]`).
  SceneViewport fitToBounds(
    Bounds bounds, {
    double padding = 24,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = 1,
  }) {
    if (width <= 0 || height <= 0) {
      return this;
    }
    if (bounds.width <= 0 && bounds.height <= 0) {
      final resetZoom = clampZoom(1, minZoom: minZoom, maxZoom: maxZoom);
      return copyWith(zoom: resetZoom).centerOn(bounds.center);
    }
    final safePadding = padding < 0 ? 0.0 : padding;
    final availableWidth = width > safePadding * 2
        ? width - safePadding * 2
        : width;
    final availableHeight = height > safePadding * 2
        ? height - safePadding * 2
        : height;
    final zoomX = bounds.width > 0 ? availableWidth / bounds.width : maxZoom;
    final zoomY = bounds.height > 0 ? availableHeight / bounds.height : maxZoom;
    final targetZoom = clampZoom(
      math.min(zoomX, zoomY),
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
    return copyWith(zoom: targetZoom).centerOn(bounds.center);
  }

  /// Fits all non-deleted elements of [scene] inside the viewport.
  ///
  /// For an empty scene (or one containing only deleted elements), resets zoom
  /// to `1.0` (clamped) and centers on the scene origin `(0, 0)`.
  SceneViewport fitToScene(
    Scene scene, {
    double padding = 24,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = 1,
    bool includeDeleted = false,
  }) {
    if (width <= 0 || height <= 0) {
      return this;
    }
    final hasElements = includeDeleted
        ? scene.elements.isNotEmpty
        : scene.elements.any((element) => !element.isDeleted);
    if (!hasElements) {
      final resetZoom = clampZoom(1, minZoom: minZoom, maxZoom: maxZoom);
      return copyWith(zoom: resetZoom).centerOn(const Point2D(0, 0));
    }
    final bounds = getSceneBounds(scene, includeDeleted: includeDeleted);
    return fitToBounds(
      bounds,
      padding: padding,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
  }

  /// Returns a copy of [appState] updated with this viewport's scroll and zoom.
  AppState applyToAppState(AppState appState) =>
      appState.copyWith(scrollX: scrollX, scrollY: scrollY, zoom: zoom);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SceneViewport &&
          other.scrollX == scrollX &&
          other.scrollY == scrollY &&
          other.zoom == zoom &&
          other.width == width &&
          other.height == height);

  @override
  int get hashCode => Object.hash(scrollX, scrollY, zoom, width, height);

  @override
  String toString() =>
      'SceneViewport(scrollX: $scrollX, scrollY: $scrollY, zoom: $zoom, '
      'width: $width, height: $height)';
}
