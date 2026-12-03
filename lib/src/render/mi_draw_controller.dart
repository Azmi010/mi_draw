import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/geometry/viewport.dart';
import '../core/model/scene.dart';
import '../core/serialization/scene_restore.dart';
import 'image_painter.dart';
import 'mi_draw_viewer.dart';
import 'png_exporter.dart';
import 'shape_cache.dart';
import 'svg_exporter.dart';

/// Read-only controller for loading, inspecting, viewing, and exporting an
/// Excalidraw [Scene].
///
/// Manages the active [scene], its [viewportController] for pan/zoom/fit
/// operations, and rendering caches ([imageCache] and [shapeCache]).
///
/// Example:
/// ```dart
/// final controller = MiDrawController();
/// controller.loadFromJson(excalidrawJsonString);
/// final svg = controller.exportSvg();
/// final png = await controller.exportPng(scale: 2, background: true);
/// ```
class MiDrawController extends ChangeNotifier {
  /// Creates a [MiDrawController] with an optional [initialScene] and
  /// [initialViewport].
  MiDrawController({
    Scene? initialScene,
    SceneViewport? initialViewport,
    DecodedImageCache? imageCache,
    ShapeCache? shapeCache,
  }) : _scene = initialScene ?? Scene(),
       imageCache = imageCache ?? DecodedImageCache(),
       shapeCache = shapeCache ?? ShapeCache() {
    viewportController = MiDrawViewerController(
      initialViewport:
          initialViewport ?? SceneViewport.fromAppState(_scene.appState),
    );
  }

  Scene _scene;

  /// Controller managing the viewer's pan, zoom, and fit-to-content state.
  late final MiDrawViewerController viewportController;

  /// Image cache used for rendering and PNG export.
  final DecodedImageCache imageCache;

  /// Shape path cache used for rendering and PNG export.
  final ShapeCache shapeCache;

  /// Current loaded [Scene].
  Scene get scene => _scene;

  /// Current viewport state from [viewportController].
  SceneViewport get viewport => viewportController.viewport;

  /// Replaces the current [scene] and notifies listeners.
  ///
  /// When [syncViewport] is `true` (the default), updates [viewportController]
  /// scroll and zoom from [Scene.appState] while preserving viewport dimensions.
  void loadScene(Scene scene, {bool syncViewport = true}) {
    _scene = scene;
    if (syncViewport) {
      final current = viewportController.viewport;
      viewportController.setViewport(
        SceneViewport.fromAppState(
          scene.appState,
          width: current.width,
          height: current.height,
        ),
      );
    }
    notifyListeners();
  }

  /// Parses an `.excalidraw` JSON string and replaces the current [scene].
  ///
  /// When [restoreLegacy] is `true` (the default), applies
  /// [SceneRestore.restoreSceneFromJsonString] to normalize legacy v1/v2
  /// fields and repair dangling references.
  void loadFromJson(
    String jsonString, {
    bool restoreLegacy = true,
    bool syncViewport = true,
  }) {
    final loaded = restoreLegacy
        ? SceneRestore.restoreSceneFromJsonString(jsonString)
        : Scene.fromJson(jsonDecode(jsonString) as Map<String, Object?>);
    loadScene(loaded, syncViewport: syncViewport);
  }

  /// Parses a decoded `.excalidraw` JSON map and replaces the current [scene].
  ///
  /// When [restoreLegacy] is `true` (the default), applies
  /// [SceneRestore.restoreSceneFromJson].
  void loadFromMap(
    Map<String, Object?> json, {
    bool restoreLegacy = true,
    bool syncViewport = true,
  }) {
    final loaded = restoreLegacy
        ? SceneRestore.restoreSceneFromJson(json)
        : Scene.fromJson(json);
    loadScene(loaded, syncViewport: syncViewport);
  }

  /// Serializes the current [scene] to an `.excalidraw` JSON string.
  ///
  /// Set [pretty] to `true` for indented output.
  String toJson({bool pretty = false}) => _scene.toJsonString(pretty: pretty);

  /// Serializes the current [scene] to a JSON-compatible map.
  Map<String, Object?> toJsonMap() => _scene.toJson();

  /// Exports the current [scene] to an SVG document string.
  ///
  /// - [background]: Whether to include the background rectangle (defaults to
  ///   [AppState.exportBackground]).
  /// - [padding]: Logical pixel padding around scene bounds (defaults to `10`).
  /// - [darkMode]: Overrides dark mode rendering.
  String exportSvg({bool? background, double padding = 10, bool? darkMode}) =>
      exportSceneToSvg(
        _scene,
        exportBackground: background,
        exportPadding: padding,
        exportWithDarkMode: darkMode,
      );

  /// Exports the current [scene] to a PNG-encoded byte buffer.
  ///
  /// - [scale]: Pixel scale multiplier (must be finite and `> 0`).
  /// - [background]: Whether to paint the scene background (transparent if
  ///   `false`).
  /// - [padding]: Logical pixel padding around scene bounds (defaults to `10`).
  /// - [darkMode]: Overrides dark mode rendering.
  Future<Uint8List> exportPng({
    double scale = 1,
    bool? background,
    double padding = 10,
    bool? darkMode,
  }) => exportSceneToPng(
    _scene,
    scale: scale,
    background: background,
    padding: padding,
    darkMode: darkMode,
    imageCache: imageCache,
    shapeCache: shapeCache,
  );

  /// Fits all non-deleted elements of [scene] within the current viewport.
  void fitToContent({
    double padding = 24,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = 1,
  }) {
    viewportController.fitToContent(
      _scene,
      padding: padding,
      minZoom: minZoom,
      maxZoom: maxZoom,
    );
  }

  /// Resets the viewport scroll and zoom to `(0, 0)` and `1.0`.
  void resetViewport() {
    viewportController.reset();
  }

  @override
  void dispose() {
    viewportController.dispose();
    imageCache.clear();
    shapeCache.clear();
    super.dispose();
  }
}
