import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/binding/binding.dart';
import '../core/frame/frames.dart';
import '../core/geometry/align_distribute.dart';
import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/geometry/element_resize.dart';
import '../core/geometry/element_rotate.dart';
import '../core/geometry/image_crop.dart';
import '../core/geometry/viewport.dart';
import '../core/group/groups.dart';
import '../core/history/history.dart';
import '../core/hit_test/hit_test.dart';
import '../core/model/app_state.dart';
import '../core/model/binary_files.dart';
import '../core/model/editor_state.dart';
import '../core/model/element_enums.dart';
import '../core/model/element_flags.dart';
import '../core/model/element_mutation.dart';
import '../core/model/element_value_objects.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/linear_elements.dart';
import '../core/model/opaque_element.dart';
import '../core/model/point_2d.dart';
import '../core/model/scene.dart';
import '../core/model/shape_drawing.dart';
import '../core/model/special_elements.dart';
import '../core/serialization/clipboard_codec.dart';
import '../core/serialization/library_codec.dart';
import '../core/serialization/scene_embed.dart';
import '../core/serialization/scene_restore.dart';
import '../core/sync/sync.dart';
import '../core/z_order/z_order.dart';
import 'excalidraw_font.dart';
import 'image_painter.dart';
import 'mi_draw_viewer.dart';
import 'png_exporter.dart';
import 'shape_cache.dart';
import 'svg_exporter.dart';
import 'text_painter.dart';

/// Image payload returned by a user-supplied [MiDrawImagePicker] callback.
class MiDrawPickedImage {
  /// Creates a [MiDrawPickedImage] from raw [bytes] and [mimeType], or an
  /// existing [dataUrl].
  const MiDrawPickedImage({
    required this.mimeType,
    this.bytes,
    this.dataUrl,
    this.width,
    this.height,
    this.fileId,
  }) : assert(
         bytes != null || dataUrl != null,
         'Either bytes or dataUrl must be provided.',
       );

  /// MIME type of the image (e.g. `'image/png'`, `'image/svg+xml'`).
  final String mimeType;

  /// Raw encoded image bytes (base64-encoded into a `dataURL` if [dataUrl] is
  /// `null`).
  final Uint8List? bytes;

  /// Pre-encoded `data:<mimeType>;base64,...` URL.
  final String? dataUrl;

  /// Optional target width in scene units (auto-detected if `null`).
  final double? width;

  /// Optional target height in scene units (auto-detected if `null`).
  final double? height;

  /// Optional deterministic `fileId` (auto-generated if `null`).
  final String? fileId;
}

/// Callback invoked by [MiDrawCanvas] when the user inserts an image.
typedef MiDrawImagePicker = Future<MiDrawPickedImage?> Function();

/// Controller for loading, inspecting, viewing, editing, and exporting an
/// Excalidraw [Scene].
///
/// Manages the active [scene], [editorState] (active tool, selection, and
/// default item styles), [viewportController] for pan/zoom/fit operations,
/// and rendering caches ([imageCache] and [shapeCache]).
///
/// Example:
/// ```dart
/// final controller = MiDrawController();
/// controller.loadFromJson(excalidrawJsonString);
/// controller.setTool(MiDrawTool.rectangle);
/// final svg = controller.exportSvg();
/// final png = await controller.exportPng(scale: 2, background: true);
/// ```
class MiDrawController extends ChangeNotifier {
  /// Creates a [MiDrawController] with an optional [initialScene],
  /// [initialViewport], [initialEditorState], and optional [random] / [clock]
  /// overrides for deterministic testing.
  ///
  /// Supply [onChange] (or call [addChangeListener]) to receive versioned
  /// [MiDrawChange] sync deltas throttled by [onChangeThrottle].
  MiDrawController({
    Scene? initialScene,
    SceneViewport? initialViewport,
    EditorState? initialEditorState,
    DecodedImageCache? imageCache,
    ShapeCache? shapeCache,
    math.Random? random,
    int Function()? clock,
    MiDrawChangeCallback? onChange,
    Duration onChangeThrottle = Duration.zero,
    bool includeSnapshotInChanges = false,
  }) : _scene = initialScene ?? Scene(),
       _editorState = initialEditorState ?? EditorState(),
       imageCache = imageCache ?? DecodedImageCache(),
       shapeCache = shapeCache ?? ShapeCache(),
       // ignore: prefer_initializing_formals
       _random = random,
       // ignore: prefer_initializing_formals
       _clock = clock,
       // ignore: prefer_initializing_formals
       _onChange = onChange {
    viewportController = MiDrawViewerController(
      initialViewport:
          initialViewport ?? SceneViewport.fromAppState(_scene.appState),
    );
    _changeThrottler = MiDrawChangeThrottler(
      onEmit: _dispatchChange,
      throttle: onChangeThrottle,
      includeSnapshot: includeSnapshotInChanges,
      clock: _clock,
    );
    _store.updateSnapshot(_scene.elements, _currentObservedAppState());
    _resetSyncBaseline();
    _store.addListener((increment) {
      _history.record(increment.elementsChange, increment.appStateChange);
    });
  }

  Scene _scene;
  EditorState _editorState;
  ExcalidrawClipboardData? _internalClipboard;
  List<ExcalidrawLibraryItem> _libraryItems = const <ExcalidrawLibraryItem>[];
  final math.Random? _random;
  final int Function()? _clock;
  final Store _store = Store();
  late final History _history = History(random: _random, now: _clock);
  final MiDrawChangeCallback? _onChange;
  final List<MiDrawChangeCallback> _changeListeners = <MiDrawChangeCallback>[];
  late final MiDrawChangeThrottler _changeThrottler;
  Map<String, ExcalidrawElement> _lastSyncedElements =
      const <String, ExcalidrawElement>{};
  Map<String, BinaryFileData> _lastSyncedFiles =
      const <String, BinaryFileData>{};
  int _deferredSyncDepth = 0;
  final Set<String> _activeLocalEditIds = <String>{};

  /// Element IDs currently undergoing an in-progress local edit (text editing
  /// or registered via [beginLocalEdit]).
  Set<String> get activeLocalEditIds {
    final editingId = _editorState.editingElementId;
    if (editingId == null && _activeLocalEditIds.isEmpty) {
      return const <String>{};
    }
    return Set<String>.unmodifiable(<String>{
      ..._activeLocalEditIds,
      ?editingId,
    });
  }

  /// Marks [elementIds] as actively edited locally so [applyRemoteElements] /
  /// [applyRemoteChange] defer overwriting them until [endLocalEdit] is called.
  void beginLocalEdit(Iterable<String> elementIds) {
    _activeLocalEditIds.addAll(elementIds);
  }

  /// Releases local edit protection for [elementIds], or all registered IDs
  /// when [elementIds] is omitted.
  void endLocalEdit([Iterable<String>? elementIds]) {
    if (elementIds == null) {
      _activeLocalEditIds.clear();
    } else {
      _activeLocalEditIds.removeAll(elementIds);
    }
  }

  /// Applies a remote [MiDrawChange] envelope using Excalidraw reconciliation
  /// rules while protecting in-progress local edits.
  ///
  /// Returns `true` if the scene or files changed.
  bool applyRemoteChange(
    MiDrawChange change, {
    Set<String> activeLocalElementIds = const <String>{},
  }) => applyRemoteElements(
    <ExcalidrawElement>[for (final delta in change.deltas) delta.element],
    files: change.files,
    activeLocalElementIds: activeLocalElementIds,
  );

  /// Reconciles [remoteElements] (and optional [files]) into the current scene
  /// without pushing to undo history and without echoing back via `onChange`.
  ///
  /// In-progress local edits are protected automatically via:
  /// - [editingElementId] (inline text editing),
  /// - IDs registered with [beginLocalEdit],
  /// - uncommitted local mutations (`CaptureUpdateAction.eventually`) whose
  ///   version exceeds [Store.snapshot], and
  /// - any explicit [activeLocalElementIds] passed by the caller.
  ///
  /// Returns `true` if the scene or files changed.
  bool applyRemoteElements(
    List<ExcalidrawElement> remoteElements, {
    Map<String, BinaryFileData>? files,
    Set<String> activeLocalElementIds = const <String>{},
  }) {
    final prevElements = _scene.elements;
    final prevById = <String, ExcalidrawElement>{
      for (final element in prevElements) element.id: element,
    };

    final protectedIds = <String>{
      ..._activeLocalEditIds,
      ...activeLocalElementIds,
    };
    final editingId = _editorState.editingElementId;
    if (editingId != null) {
      protectedIds.add(editingId);
    }
    for (final entry in prevById.entries) {
      final snapEl = _store.snapshot.elements[entry.key];
      if (snapEl == null || snapEl.version < entry.value.version) {
        protectedIds.add(entry.key);
      }
    }

    final reconciled = reconcileElements(
      prevElements,
      remoteElements,
      activeLocalElementIds: protectedIds,
    );

    final nextById = <String, ExcalidrawElement>{
      for (final element in reconciled) element.id: element,
    };

    var elementsChanged = reconciled.length != prevElements.length;
    if (!elementsChanged) {
      for (var i = 0; i < reconciled.length; i++) {
        final prev = prevElements[i];
        final next = reconciled[i];
        if (prev.id != next.id ||
            prev.version != next.version ||
            prev.versionNonce != next.versionNonce ||
            prev.isDeleted != next.isDeleted ||
            prev.index != next.index) {
          elementsChanged = true;
          break;
        }
      }
    }

    var filesChanged = false;
    var nextFiles = _scene.files;
    if (files != null && files.isNotEmpty) {
      final mergedFiles = Map<String, BinaryFileData>.from(
        _scene.files.entries,
      );
      for (final entry in files.entries) {
        final existing = mergedFiles[entry.key];
        if (existing != entry.value) {
          mergedFiles[entry.key] = entry.value;
          filesChanged = true;
        }
      }
      if (filesChanged) {
        nextFiles = BinaryFiles(mergedFiles);
      }
    }

    if (!elementsChanged && !filesChanged) {
      return false;
    }

    for (final element in reconciled) {
      final prev = prevById[element.id];
      if (prev == null ||
          prev.versionNonce != element.versionNonce ||
          prev.isDeleted != element.isDeleted ||
          prev.index != element.index) {
        shapeCache.invalidateElement(element.id);
      }
    }
    for (final prevId in prevById.keys) {
      if (!nextById.containsKey(prevId)) {
        shapeCache.invalidateElement(prevId);
      }
    }

    _scene = _scene.copyWith(elements: reconciled, files: nextFiles);

    final activeIds = <String>{
      for (final element in reconciled)
        if (!element.isDeleted) element.id,
    };
    final nextSelected = _editorState.selectedElementIds
        .where(activeIds.contains)
        .toSet();
    final nextEditingGroupId =
        _editorState.editingGroupId != null &&
            groupExistsInElements(reconciled, _editorState.editingGroupId!)
        ? _editorState.editingGroupId
        : null;
    if (!_setEquals(nextSelected, _editorState.selectedElementIds) ||
        nextEditingGroupId != _editorState.editingGroupId) {
      _editorState = _editorState.copyWith(
        selectedElementIds: nextSelected,
        selectedGroupIds: computeSelectedGroupIds(
          reconciled,
          nextSelected,
          editingGroupId: nextEditingGroupId,
        ),
        editingGroupId: nextEditingGroupId,
      );
    }

    final filteredSnapshotElements = _store.filterUncomittedElements(
      prevById,
      nextById,
    );
    _store.updateSnapshot(
      filteredSnapshotElements.values,
      _currentObservedAppState(),
    );
    _resetSyncBaseline();
    notifyListeners();
    return true;
  }

  /// Minimum interval between uncommitted [MiDrawChange] emissions.
  Duration get onChangeThrottle => _changeThrottler.throttle;
  set onChangeThrottle(Duration value) {
    _changeThrottler.throttle = value;
  }

  /// Whether emitted [MiDrawChange] envelopes include `snapshotElements`.
  bool get includeSnapshotInChanges => _changeThrottler.includeSnapshot;
  set includeSnapshotInChanges(bool value) {
    _changeThrottler.includeSnapshot = value;
  }

  /// Registers a listener invoked whenever a [MiDrawChange] delta is emitted.
  void addChangeListener(MiDrawChangeCallback listener) {
    _changeListeners.add(listener);
  }

  /// Removes a previously registered [MiDrawChangeCallback] listener.
  void removeChangeListener(MiDrawChangeCallback listener) {
    _changeListeners.remove(listener);
  }

  /// Immediately emits any buffered throttled [MiDrawChange] deltas.
  void flushChanges() {
    _changeThrottler.flush();
  }

  /// Controller managing the viewer's pan, zoom, and fit-to-content state.
  late final MiDrawViewerController viewportController;

  /// Image cache used for rendering and PNG export.
  final DecodedImageCache imageCache;

  /// Shape path cache used for rendering and PNG export.
  final ShapeCache shapeCache;

  /// Current loaded [Scene].
  Scene get scene => _scene;

  /// Current [AppState] of [scene].
  AppState get appState => _scene.appState;

  /// Current immutable [EditorState] snapshot.
  EditorState get editorState => _editorState;

  /// Currently active editor tool.
  MiDrawTool get activeTool => _editorState.activeTool;

  /// Whether [activeTool] remains active after completing a drawing action.
  bool get isToolLocked => _editorState.toolLocked;

  /// IDs of currently selected elements.
  Set<String> get selectedElementIds => _editorState.selectedElementIds;

  /// IDs of groups currently selected in full at the active nesting level.
  Set<String> get selectedGroupIds => _editorState.selectedGroupIds;

  /// ID of the group currently entered for nested selection/editing, or `null`.
  String? get editingGroupId => _editorState.editingGroupId;

  /// Whether the current selection can be grouped into a new group.
  bool get canGroupSelection =>
      !viewModeEnabled &&
      canGroupElements(selectedElements, editingGroupId: editingGroupId);

  /// Whether the current selection contains at least one group that can be
  /// ungrouped at the active nesting level.
  bool get canUngroupSelection =>
      !viewModeEnabled &&
      canUngroupElements(selectedElements, editingGroupId: editingGroupId);

  /// Whether at least one selected element is locked.
  bool get hasLockedSelectedElements =>
      selectedElements.any((element) => element.locked);

  /// Whether the selection is non-empty and all selected elements are locked.
  bool get areSelectedElementsLocked {
    final selected = selectedElements;
    return selected.isNotEmpty && selected.every((element) => element.locked);
  }

  /// Whether at least 2 unlocked selected elements can be aligned.
  bool get canAlignSelection =>
      !viewModeEnabled &&
      selectedElements.where((element) => !element.locked).length >= 2;

  /// Whether at least 3 unlocked selected elements can be distributed.
  bool get canDistributeSelection =>
      !viewModeEnabled &&
      selectedElements.where((element) => !element.locked).length >= 3;

  /// Active (non-deleted) elements currently selected in [scene].
  List<ExcalidrawElement> get selectedElements {
    final ids = _editorState.selectedElementIds;
    if (ids.isEmpty) {
      return const <ExcalidrawElement>[];
    }
    return _scene.activeElements
        .where((element) => ids.contains(element.id))
        .toList();
  }

  /// Whether at least one element is selected.
  bool get hasSelection => _editorState.hasSelection;

  /// Returns `true` if [elementId] is currently selected.
  bool isSelected(String elementId) => _editorState.isSelected(elementId);

  /// ID of the element currently being edited inline, or `null`.
  String? get editingElementId => _editorState.editingElementId;

  /// Whether the editor is in read-only view mode.
  bool get viewModeEnabled => _editorState.viewModeEnabled;

  /// Whether object edge/center and gap snapping is enabled during drags.
  bool get objectsSnapModeEnabled => _editorState.objectsSnapModeEnabled;

  /// Default styling applied to newly created elements.
  EditorStyleState get currentStyle => _editorState.currentStyle;

  /// Most recent [ExcalidrawClipboardData] copied or cut in this controller.
  ExcalidrawClipboardData? get internalClipboard => _internalClipboard;

  /// Currently loaded reusable library items (`.excalidrawlib`).
  List<ExcalidrawLibraryItem> get libraryItems => _libraryItems;

  /// Current viewport state from [viewportController].
  SceneViewport get viewport => viewportController.viewport;

  /// Whether at least one action is available to undo.
  bool get canUndo => !viewModeEnabled && _history.canUndo;

  /// Whether at least one action is available to redo.
  bool get canRedo => !viewModeEnabled && _history.canRedo;

  /// Number of entries currently on the undo stack.
  int get undoStackLength => _history.undoStack.length;

  /// Number of entries currently on the redo stack.
  int get redoStackLength => _history.redoStack.length;

  /// Commits any pending `CaptureUpdateAction.eventually` mutations as a
  /// single undoable history entry.
  void commitHistory() {
    _store.captureIncrement(_scene.elements, _currentObservedAppState());
    _emitSyncDelta(source: MiDrawChangeSource.local, isCommitted: true);
  }

  /// Clears all undo and redo history and re-synchronizes the store snapshot.
  void clearHistory() {
    _history.clear();
    _store.updateSnapshot(_scene.elements, _currentObservedAppState());
    _resetSyncBaseline(resetThrottler: true);
  }

  /// Undoes the most recent visible change.
  ///
  /// Returns `true` if an undo step was applied, or `false` when
  /// [viewModeEnabled] is `true` or [canUndo] is `false`.
  bool undo() {
    if (!canUndo) {
      return false;
    }
    final result = _history.undo(
      _scene.elements,
      _currentObservedAppState(),
      _store.snapshot,
    );
    if (result == null) {
      return false;
    }
    _applyHistoryResult(result);
    return true;
  }

  /// Redoes the most recent undone visible change.
  ///
  /// Returns `true` if a redo step was applied, or `false` when
  /// [viewModeEnabled] is `true` or [canRedo] is `false`.
  bool redo() {
    if (!canRedo) {
      return false;
    }
    final result = _history.redo(
      _scene.elements,
      _currentObservedAppState(),
      _store.snapshot,
    );
    if (result == null) {
      return false;
    }
    _applyHistoryResult(result);
    return true;
  }

  void _applyHistoryResult(HistoryResult result) {
    final prevById = <String, ExcalidrawElement>{
      for (final element in _scene.elements) element.id: element,
    };
    for (final element in result.elements) {
      final prev = prevById[element.id];
      if (prev == null || prev.versionNonce != element.versionNonce) {
        shapeCache.invalidateElement(element.id);
      }
    }
    _scene = _scene.copyWith(
      elements: result.elements,
      appState: _scene.appState.copyWith(
        viewBackgroundColor: result.appState.viewBackgroundColor,
      ),
    );
    final nextSelected = <String>{
      for (final entry in result.appState.selectedElementIds.entries)
        if (entry.value) entry.key,
    };
    final nextEditingGroupId =
        _editorState.editingGroupId != null &&
            groupExistsInElements(result.elements, _editorState.editingGroupId!)
        ? _editorState.editingGroupId
        : null;
    final nextSelectedGroups = computeSelectedGroupIds(
      result.elements,
      nextSelected,
      editingGroupId: nextEditingGroupId,
    );
    _editorState = _editorState.copyWith(
      selectedElementIds: nextSelected,
      selectedGroupIds: nextSelectedGroups,
      editingGroupId: nextEditingGroupId,
      editingElementId: null,
    );
    _store.updateSnapshot(_scene.elements, result.appState);
    _emitSyncDelta(source: MiDrawChangeSource.history, isCommitted: true);
    notifyListeners();
  }

  /// Replaces the current [scene] and notifies listeners.
  ///
  /// Clears any active selection, inline editing state, and undo/redo history.
  /// When [syncViewport] is `true` (the default), updates [viewportController]
  /// scroll and zoom from [Scene.appState] while preserving viewport
  /// dimensions.
  void loadScene(Scene scene, {bool syncViewport = true}) {
    _scene = scene;
    _editorState = _editorState.copyWith(
      selectedElementIds: const <String>{},
      selectedGroupIds: const <String>{},
      editingGroupId: null,
      editingElementId: null,
    );
    _history.clear();
    _store.updateSnapshot(_scene.elements, _currentObservedAppState());
    _resetSyncBaseline(resetThrottler: true);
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

  /// Extracts and restores an embedded Excalidraw scene from an
  /// `.excalidraw.svg` string and replaces the current [scene].
  ///
  /// Throws a [FormatException] if [svgString] does not contain a valid
  /// embedded scene payload.
  void loadFromSvg(
    String svgString, {
    bool restoreLegacy = true,
    bool syncViewport = true,
  }) {
    final loaded = sceneFromEmbeddedSvg(
      svgString,
      restoreLegacy: restoreLegacy,
    );
    loadScene(loaded, syncViewport: syncViewport);
  }

  /// Extracts and restores an embedded Excalidraw scene from `.excalidraw.png`
  /// bytes and replaces the current [scene].
  ///
  /// Throws a [FormatException] if [pngBytes] does not contain a valid
  /// embedded scene payload.
  void loadFromPng(
    Uint8List pngBytes, {
    bool restoreLegacy = true,
    bool syncViewport = true,
  }) {
    final loaded = sceneFromEmbeddedPng(
      pngBytes,
      restoreLegacy: restoreLegacy,
    );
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
  /// - [embedScene]: When `true`, embeds the serialized scene in SVG metadata
  ///   for round-trip editing in Excalidraw or `mi_draw`.
  String exportSvg({
    bool? background,
    double padding = 10,
    bool? darkMode,
    double scale = 1,
    Set<String>? elementIds,
    String? exportFrame,
    bool includeFrameBorder = true,
    String? backgroundColor,
    bool embedScene = false,
  }) => exportSceneToSvg(
    _scene,
    exportBackground: background,
    exportPadding: padding,
    exportWithDarkMode: darkMode,
    exportScale: scale,
    elementIds: elementIds,
    exportFrame: exportFrame,
    includeFrameBorder: includeFrameBorder,
    backgroundColor: backgroundColor,
    embedScene: embedScene,
  );

  /// Exports the current [scene] to a PNG-encoded byte buffer.
  ///
  /// - [scale]: Pixel scale multiplier (must be finite and `> 0`).
  /// - [background]: Whether to paint the scene background (transparent if
  ///   `false`).
  /// - [padding]: Logical pixel padding around scene bounds (defaults to `10`).
  /// - [darkMode]: Overrides dark mode rendering.
  /// - [embedScene]: When `true`, embeds the serialized scene in a PNG `tEXt`
  ///   chunk for round-trip editing in Excalidraw or `mi_draw`.
  Future<Uint8List> exportPng({
    double scale = 1,
    bool? background,
    double padding = 10,
    bool? darkMode,
    Set<String>? elementIds,
    String? exportFrame,
    bool includeFrameBorder = true,
    String? backgroundColor,
    bool embedScene = false,
  }) => exportSceneToPng(
    _scene,
    scale: scale,
    background: background,
    padding: padding,
    darkMode: darkMode,
    elementIds: elementIds,
    exportFrame: exportFrame,
    includeFrameBorder: includeFrameBorder,
    backgroundColor: backgroundColor,
    embedScene: embedScene,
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

  /// Increases zoom by [step] (default `0.1` = 10%) around the viewport center.
  void zoomIn({
    double step = 0.1,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    viewportController.zoomIn(step: step, minZoom: minZoom, maxZoom: maxZoom);
  }

  /// Decreases zoom by [step] (default `0.1` = 10%) around the viewport center.
  void zoomOut({
    double step = 0.1,
    double minZoom = SceneViewport.minZoom,
    double maxZoom = SceneViewport.maxZoom,
  }) {
    viewportController.zoomOut(step: step, minZoom: minZoom, maxZoom: maxZoom);
  }

  /// Resets zoom to `1.0` (100%) around the viewport center.
  void resetZoom() {
    viewportController.resetZoom();
  }

  /// Sets the active editor [tool] and optionally updates [locked].
  ///
  /// In view-only mode, drawing tools and eraser are ignored.
  void setTool(MiDrawTool tool, {bool? locked}) {
    if (_editorState.viewModeEnabled &&
        (tool.isDrawingTool || tool == MiDrawTool.eraser)) {
      return;
    }
    final next = _editorState.copyWith(
      activeTool: tool,
      toolLocked: locked ?? _editorState.toolLocked,
      editingElementId: null,
    );
    _updateEditorState(next);
  }

  /// Sets whether the active tool stays locked after a drawing action.
  void setToolLocked({required bool locked}) {
    _updateEditorState(_editorState.copyWith(toolLocked: locked));
  }

  /// Enables or disables object snapping during interactive drags.
  void setObjectsSnapMode({required bool enabled}) {
    if (_editorState.objectsSnapModeEnabled == enabled) {
      return;
    }
    _updateEditorState(_editorState.copyWith(objectsSnapModeEnabled: enabled));
  }

  /// Toggles object snapping on or off and returns the new value.
  bool toggleObjectsSnapMode() {
    final next = !_editorState.objectsSnapModeEnabled;
    setObjectsSnapMode(enabled: next);
    return next;
  }

  /// Enables or disables read-only view mode.
  ///
  /// Enabling view mode clears selection and inline editing, and switches away
  /// from drawing/eraser tools to [MiDrawTool.hand].
  void setViewMode({required bool enabled}) {
    if (_editorState.viewModeEnabled == enabled) {
      return;
    }
    final nextTool =
        enabled &&
            (_editorState.activeTool.isDrawingTool ||
                _editorState.activeTool == MiDrawTool.eraser)
        ? MiDrawTool.hand
        : _editorState.activeTool;
    _updateEditorState(
      _editorState.copyWith(
        viewModeEnabled: enabled,
        activeTool: nextTool,
        selectedElementIds: enabled
            ? const <String>{}
            : _editorState.selectedElementIds,
        selectedGroupIds: enabled
            ? const <String>{}
            : _editorState.selectedGroupIds,
        editingGroupId: enabled ? null : _editorState.editingGroupId,
        editingElementId: enabled ? null : _editorState.editingElementId,
      ),
    );
  }

  /// Selects a single active element by [elementId].
  ///
  /// When [addToSelection] is `true`, keeps existing selected elements.
  /// Non-existent or soft-deleted element IDs are ignored.
  void selectElement(
    String elementId, {
    bool addToSelection = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (!_isActiveElementId(elementId)) {
      if (!addToSelection) {
        clearSelection(captureUpdate: captureUpdate);
      }
      return;
    }
    final nextIds = addToSelection
        ? <String>{..._editorState.selectedElementIds, elementId}
        : <String>{elementId};
    _updateEditorState(
      _editorState.copyWith(selectedElementIds: nextIds),
      captureUpdate: captureUpdate,
    );
  }

  /// Selects all active elements matching [elementIds].
  ///
  /// When [addToSelection] is `true`, merges with the current selection.
  void selectElements(
    Iterable<String> elementIds, {
    bool addToSelection = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final activeIds = _activeElementIdSet();
    final validIds = elementIds.where(activeIds.contains);
    final nextIds = addToSelection
        ? <String>{..._editorState.selectedElementIds, ...validIds}
        : validIds.toSet();
    _updateEditorState(
      _editorState.copyWith(selectedElementIds: nextIds),
      captureUpdate: captureUpdate,
    );
  }

  /// Removes [elementId] from the current selection.
  void deselectElement(
    String elementId, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (!_editorState.selectedElementIds.contains(elementId)) {
      return;
    }
    final nextIds = Set<String>.from(_editorState.selectedElementIds)
      ..remove(elementId);
    _updateEditorState(
      _editorState.copyWith(selectedElementIds: nextIds),
      captureUpdate: captureUpdate,
    );
  }

  /// Toggles selection membership for [elementId].
  void toggleElementSelection(
    String elementId, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (_editorState.selectedElementIds.contains(elementId)) {
      deselectElement(elementId, captureUpdate: captureUpdate);
    } else {
      selectElement(
        elementId,
        addToSelection: true,
        captureUpdate: captureUpdate,
      );
    }
  }

  /// Selects all active (non-deleted) elements in [scene].
  void selectAll({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    _updateEditorState(
      _editorState.copyWith(
        selectedElementIds: _activeElementIdSet(),
        editingGroupId: null,
      ),
      captureUpdate: captureUpdate,
    );
  }

  /// Clears all selected elements.
  ///
  /// When [exitGroup] is `true` (the default), also exits any active nested
  /// group editing context ([editingGroupId]).
  void clearSelection({
    bool exitGroup = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final nextEditingGroupId = exitGroup ? null : _editorState.editingGroupId;
    if (_editorState.selectedElementIds.isEmpty &&
        _editorState.selectedGroupIds.isEmpty &&
        _editorState.editingGroupId == nextEditingGroupId) {
      return;
    }
    _updateEditorState(
      _editorState.copyWith(
        selectedElementIds: const <String>{},
        selectedGroupIds: const <String>{},
        editingGroupId: nextEditingGroupId,
      ),
      captureUpdate: captureUpdate,
    );
  }

  /// Returns the topmost active element hit at [scenePoint] using the current
  /// viewport zoom and fractional-index z-order, or `null` if no element is
  /// hit.
  ExcalidrawElement? hitTestAtPoint(
    Point2D scenePoint, {
    double threshold = defaultHitTestThreshold,
  }) => hitTestElements(
    sortElementsByZOrder(_scene.activeElements),
    scenePoint,
    threshold: threshold,
    zoom: viewport.zoom,
  );

  /// Hit-tests [scenePoint] and updates selection accordingly, respecting
  /// element groups and [editingGroupId].
  ///
  /// - When an element belonging to a group is hit, expands selection to all
  ///   active siblings in that group (at the current [editingGroupId] level).
  /// - If [editingGroupId] is set and the hit element is outside that group,
  ///   exits [editingGroupId] before selecting the hit element/group.
  /// - When [toggle] is `true` (e.g. Shift+click), toggles selection of the
  ///   hit element (or its group) without clearing selection on empty space.
  /// - When [addToSelection] is `true`, adds the hit element (or its group)
  ///   to the current selection without clearing on empty space.
  /// - Otherwise, selects the hit element/group exclusively, or clears
  ///   selection (and exits [editingGroupId]) when [scenePoint] hits empty
  ///   space.
  ///
  /// Returns the hit [ExcalidrawElement], or `null` if empty space was hit.
  ExcalidrawElement? selectAtPoint(
    Point2D scenePoint, {
    bool addToSelection = false,
    bool toggle = false,
    bool expandGroups = true,
    double threshold = defaultHitTestThreshold,
  }) {
    final hit = hitTestAtPoint(scenePoint, threshold: threshold);
    if (hit == null) {
      if (!toggle && !addToSelection) {
        clearSelection();
      }
      return null;
    }

    var effectiveEditingGroupId = _editorState.editingGroupId;
    if (effectiveEditingGroupId != null &&
        !isElementInGroup(hit, effectiveEditingGroupId)) {
      effectiveEditingGroupId = null;
    }

    final targetIds = expandGroups
        ? expandSelectionWithGroups(_scene.activeElements, <String>[
            hit.id,
          ], editingGroupId: effectiveEditingGroupId)
        : <String>{hit.id};

    final Set<String> nextIds;
    if (toggle) {
      final allSelected = targetIds.every(
        _editorState.selectedElementIds.contains,
      );
      nextIds = Set<String>.from(_editorState.selectedElementIds);
      if (allSelected) {
        nextIds.removeAll(targetIds);
      } else {
        nextIds.addAll(targetIds);
      }
    } else if (addToSelection) {
      nextIds = <String>{..._editorState.selectedElementIds, ...targetIds};
    } else {
      nextIds = targetIds;
    }

    _updateEditorState(
      _editorState.copyWith(
        selectedElementIds: nextIds,
        editingGroupId: effectiveEditingGroupId,
      ),
    );
    return hit;
  }

  /// Selects all active elements intersecting (or contained within) [bounds].
  ///
  /// When [expandGroups] is `true` (the default), expands matched elements to
  /// include all active siblings in the same selectable group (respecting
  /// [editingGroupId]). When [addToSelection] is `true`, merges with the
  /// current selection. Returns the list of elements matched by [bounds].
  List<ExcalidrawElement> selectInBounds(
    Bounds bounds, {
    bool addToSelection = false,
    bool expandGroups = true,
    MarqueeSelectionMode mode = MarqueeSelectionMode.overlap,
  }) {
    final matches = getElementsInBounds(
      _scene.activeElements,
      bounds,
      mode: mode,
    );
    final rawIds = matches.map((element) => element.id);
    final targetIds = expandGroups
        ? expandSelectionWithGroups(
            _scene.activeElements,
            rawIds,
            editingGroupId: _editorState.editingGroupId,
          )
        : rawIds;
    selectElements(targetIds, addToSelection: addToSelection);
    return matches;
  }

  /// Enters [groupId] for nested selection/editing.
  ///
  /// If [focusElementId] is provided and belongs to [groupId], selects that
  /// element (or its immediate subgroup inside [groupId]). Otherwise selects
  /// all active elements in [groupId].
  ///
  /// Does nothing if [groupId] does not exist among active elements.
  void enterGroup(
    String groupId, {
    String? focusElementId,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (!groupExistsInElements(_scene.activeElements, groupId)) {
      return;
    }
    Set<String> nextSelected;
    if (focusElementId != null && _isActiveElementId(focusElementId)) {
      nextSelected = expandSelectionWithGroups(_scene.activeElements, <String>[
        focusElementId,
      ], editingGroupId: groupId);
    } else {
      nextSelected = <String>{
        for (final element in getElementsInGroup(
          _scene.activeElements,
          groupId,
        ))
          element.id,
      };
    }
    _updateEditorState(
      _editorState.copyWith(
        editingGroupId: groupId,
        selectedElementIds: nextSelected,
        editingElementId: null,
      ),
      captureUpdate: captureUpdate,
    );
  }

  /// Exits the current [editingGroupId], stepping up one level if nested.
  ///
  /// Returns `true` if [editingGroupId] changed.
  bool exitGroup({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final current = _editorState.editingGroupId;
    if (current == null) {
      return false;
    }
    String? parentGroupId;
    for (final element in _scene.activeElements) {
      final idx = element.groupIds.indexOf(current);
      if (idx != -1 && idx + 1 < element.groupIds.length) {
        parentGroupId = element.groupIds[idx + 1];
        break;
      }
    }
    final nextSelected = expandSelectionWithGroups(
      _scene.activeElements,
      _editorState.selectedElementIds,
      editingGroupId: parentGroupId,
    );
    _updateEditorState(
      _editorState.copyWith(
        editingGroupId: parentGroupId,
        selectedElementIds: nextSelected,
      ),
      captureUpdate: captureUpdate,
    );
    return true;
  }

  /// Groups all active elements matching [elementIds] into a new group.
  ///
  /// If [editingGroupId] is active, the new group is inserted immediately
  /// inside it so nested hierarchy is preserved. Returns the created group ID,
  /// or `null` if grouping is not possible (e.g. view mode or fewer than 2
  /// eligible elements / already sharing the same single group).
  String? groupElements(
    Iterable<String> elementIds, {
    String? groupId,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    final targetIds = elementIds.toSet();
    final targetElements = <ExcalidrawElement>[
      for (final element in _scene.activeElements)
        if (targetIds.contains(element.id)) element,
    ];
    final currentEditingGroupId = _editorState.editingGroupId;
    if (!canGroupElements(
      targetElements,
      editingGroupId: currentEditingGroupId,
    )) {
      return null;
    }

    final newGroupId = groupId ?? generateElementId(random: _random);
    var changed = false;
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id) &&
            !element.isDeleted &&
            element is! ExcalidrawOpaqueElement)
          () {
            final nextGroupIds = addElementToGroupIds(
              element.groupIds,
              newGroupId,
              editingGroupId: currentEditingGroupId,
            );
            if (nextGroupIds == element.groupIds) {
              return element;
            }
            changed = true;
            return mutateElement(
              element,
              (current) => current.copyWithGroupIds(nextGroupIds),
              random: _random,
              now: _clock,
            );
          }()
        else
          element,
    ];
    if (!changed) {
      return null;
    }

    _scene = _scene.copyWith(elements: nextElements);
    final nextSelected = <String>{
      for (final element in targetElements) element.id,
    };
    _editorState = _editorState.copyWith(
      selectedElementIds: nextSelected,
      selectedGroupIds: computeSelectedGroupIds(
        _scene.activeElements,
        nextSelected,
        editingGroupId: currentEditingGroupId,
      ),
      editingElementId: null,
    );
    _captureHistory(captureUpdate);
    notifyListeners();
    return newGroupId;
  }

  /// Groups all currently selected elements into a new group.
  String? groupSelectedElements({
    String? groupId,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => groupElements(
    _editorState.selectedElementIds,
    groupId: groupId,
    captureUpdate: captureUpdate,
  );

  /// Ungroups the outermost selectable group(s) of [elementIds] (respecting
  /// [editingGroupId]).
  ///
  /// Removes those group IDs from all elements belonging to them. Returns the
  /// set of removed group IDs (empty if nothing was ungrouped).
  Set<String> ungroupElements(
    Iterable<String> elementIds, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <String>{};
    }
    final targetIds = elementIds.toSet();
    final currentEditingGroupId = _editorState.editingGroupId;
    final groupsToRemove = getTopLevelGroupIdsToUngroup(
      _scene.activeElements,
      targetIds,
      editingGroupId: currentEditingGroupId,
    );
    if (groupsToRemove.isEmpty) {
      return const <String>{};
    }

    var changed = false;
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (!element.isDeleted && element.groupIds.any(groupsToRemove.contains))
          () {
            final nextGroupIds = removeGroupIds(
              element.groupIds,
              groupsToRemove,
            );
            changed = true;
            return mutateElement(
              element,
              (current) => current.copyWithGroupIds(nextGroupIds),
              random: _random,
              now: _clock,
            );
          }()
        else
          element,
    ];
    if (!changed) {
      return const <String>{};
    }

    _scene = _scene.copyWith(elements: nextElements);
    final nextEditingGroupId =
        currentEditingGroupId != null &&
            groupExistsInElements(_scene.activeElements, currentEditingGroupId)
        ? currentEditingGroupId
        : null;
    _editorState = _editorState.copyWith(
      editingGroupId: nextEditingGroupId,
      selectedGroupIds: computeSelectedGroupIds(
        _scene.activeElements,
        _editorState.selectedElementIds,
        editingGroupId: nextEditingGroupId,
      ),
    );
    _captureHistory(captureUpdate);
    notifyListeners();
    return groupsToRemove;
  }

  /// Ungroups the outermost selectable group(s) of [selectedElements].
  Set<String> ungroupSelectedElements({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => ungroupElements(
    _editorState.selectedElementIds,
    captureUpdate: captureUpdate,
  );

  /// Reorders [elementIds] in z-order according to [action], updating minimal
  /// Excalidraw fractional `index` values.
  ///
  /// Only elements whose fractional `index` changed have their `version`,
  /// `versionNonce`, and `updated` bumped. Returns the set of changed element
  /// IDs (empty when [viewModeEnabled] is `true` or order is unchanged).
  Set<String> reorderElements(
    Iterable<String> elementIds,
    ZOrderAction action, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <String>{};
    }
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <String>{};
    }
    final result = computeZOrderChange(_scene.elements, targetIds, action);
    if (!result.hasChanges) {
      return const <String>{};
    }
    final bumpedElements = <ExcalidrawElement>[
      for (final element in result.elements)
        if (result.changedIds.contains(element.id))
          bumpElementVersion(element, random: _random, now: _clock)
        else
          element,
    ];
    _scene = _scene.copyWith(elements: bumpedElements);
    _captureHistory(captureUpdate);
    notifyListeners();
    return result.changedIds;
  }

  /// Sends the currently selected elements to the very back (lowest z-order).
  Set<String> sendSelectedToBack({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => reorderElements(
    _editorState.selectedElementIds,
    ZOrderAction.sendToBack,
    captureUpdate: captureUpdate,
  );

  /// Sends the currently selected elements one slot backward in z-order.
  Set<String> sendSelectedBackward({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => reorderElements(
    _editorState.selectedElementIds,
    ZOrderAction.sendBackward,
    captureUpdate: captureUpdate,
  );

  /// Brings the currently selected elements one slot forward in z-order.
  Set<String> bringSelectedForward({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => reorderElements(
    _editorState.selectedElementIds,
    ZOrderAction.bringForward,
    captureUpdate: captureUpdate,
  );

  /// Brings the currently selected elements to the very front (highest
  /// z-order).
  Set<String> bringSelectedToFront({
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => reorderElements(
    _editorState.selectedElementIds,
    ZOrderAction.bringToFront,
    captureUpdate: captureUpdate,
  );

  /// Updates the display [name] of the [ExcalidrawFrameElement] with [frameId].
  ///
  /// Returns the updated frame, or `null` if [frameId] does not reference an
  /// active unlocked frame or [viewModeEnabled] is `true`.
  ExcalidrawFrameElement? renameFrame(
    String frameId,
    String name, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    ExcalidrawFrameElement? updated;
    var changed = false;
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (element.id == frameId &&
            element is ExcalidrawFrameElement &&
            !element.isDeleted &&
            !element.locked)
          () {
            final trimmed = name.trim();
            final next = mutateElement(
              element,
              (current) => current.copyWith(name: trimmed),
              random: _random,
              now: _clock,
            );
            changed = next != element;
            updated = next;
            return next;
          }()
        else
          element,
    ];
    if (changed) {
      _scene = _scene.copyWith(elements: nextElements);
      _captureHistory(captureUpdate);
      notifyListeners();
    }
    return updated;
  }

  /// Assigns or clears `frameId` on all unlocked active non-frame elements
  /// matching [elementIds].
  List<ExcalidrawElement> setElementsFrame(
    Iterable<String> elementIds,
    String? frameId, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <ExcalidrawElement>[];
    }
    if (frameId != null &&
        !_scene.activeElements.any(
          (e) => e.id == frameId && e is ExcalidrawFrameElement,
        )) {
      return const <ExcalidrawElement>[];
    }
    var changed = false;
    final updated = <ExcalidrawElement>[];
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id) &&
            !element.isDeleted &&
            !element.locked &&
            element is! ExcalidrawFrameElement &&
            element.id != frameId &&
            element.frameId != frameId)
          () {
            final next = mutateElement(
              element,
              (current) => copyWithFrameId(current, frameId),
              random: _random,
              now: _clock,
            );
            changed = true;
            updated.add(next);
            return next;
          }()
        else
          element,
    ];
    if (changed) {
      _scene = _scene.copyWith(elements: nextElements);
      _captureHistory(captureUpdate);
      notifyListeners();
    }
    return List<ExcalidrawElement>.unmodifiable(updated);
  }

  /// Adds [frame] to the scene and assigns any unframed active elements whose
  /// centers lie inside [frame]'s bounds to `frame.id`.
  ///
  /// When [select] is `true` (the default), selects the new frame.
  ExcalidrawFrameElement addFrameWithContainedChildren(
    ExcalidrawFrameElement frame, {
    bool select = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final adoptedIds = <String>{
      for (final element in _scene.activeElements)
        if (element.frameId == null && isElementCenterInFrame(element, frame))
          element.id,
    };
    final nextElements = <ExcalidrawElement>[
      frame,
      for (final element in _scene.elements)
        if (adoptedIds.contains(element.id))
          mutateElement(
            element,
            (current) => copyWithFrameId(current, frame.id),
            random: _random,
            now: _clock,
          )
        else
          element,
    ];
    _scene = _scene.copyWith(elements: nextElements);
    if (select) {
      _editorState = _editorState.copyWith(
        selectedElementIds: <String>{frame.id},
        selectedGroupIds: const <String>{},
        editingGroupId: null,
        editingElementId: null,
      );
    }
    _captureHistory(captureUpdate);
    notifyListeners();
    return frame;
  }

  /// Sets the `locked` flag on all active elements matching [elementIds].
  ///
  /// Returns the IDs of elements whose `locked` state changed.
  Set<String> setElementsLocked(
    Iterable<String> elementIds, {
    required bool locked,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <String>{};
    }
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <String>{};
    }
    final changedIds = <String>{};
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id) &&
            !element.isDeleted &&
            element.locked != locked)
          () {
            final next = mutateElement(
              element,
              (current) => copyWithLocked(current, locked: locked),
              random: _random,
              now: _clock,
            );
            changedIds.add(next.id);
            return next;
          }()
        else
          element,
    ];
    if (changedIds.isNotEmpty) {
      _scene = _scene.copyWith(elements: nextElements);
      _captureHistory(captureUpdate);
      notifyListeners();
    }
    return changedIds;
  }

  /// Locks all active elements matching [elementIds].
  Set<String> lockElements(Iterable<String> elementIds) =>
      setElementsLocked(elementIds, locked: true);

  /// Unlocks all active elements matching [elementIds].
  Set<String> unlockElements(Iterable<String> elementIds) =>
      setElementsLocked(elementIds, locked: false);

  /// Locks all currently selected elements.
  Set<String> lockSelectedElements() =>
      lockElements(_editorState.selectedElementIds);

  /// Unlocks all currently selected elements.
  Set<String> unlockSelectedElements() =>
      unlockElements(_editorState.selectedElementIds);

  /// Toggles lock state on all currently selected elements: unlocks if all are
  /// locked, otherwise locks them.
  Set<String> toggleLockSelectedElements() => setElementsLocked(
    _editorState.selectedElementIds,
    locked: !areSelectedElementsLocked,
  );

  /// Sets or clears the `link` URL on the active unlocked element [elementId].
  ///
  /// The [link] value is normalized via [normalizeElementLink]. Empty strings
  /// or disallowed schemes clear the link to `null`. Returns the updated
  /// element, or `null` when unchanged, locked, deleted, or in view mode.
  ExcalidrawElement? setElementLink(
    String elementId,
    String? link, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    final normalized = normalizeElementLink(link);
    ExcalidrawElement? updated;
    var changed = false;
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (element.id == elementId &&
            !element.isDeleted &&
            !element.locked &&
            element.link != normalized)
          () {
            final next = mutateElement(
              element,
              (current) => copyWithLink(current, normalized),
              random: _random,
              now: _clock,
            );
            changed = true;
            updated = next;
            return next;
          }()
        else
          element,
    ];
    if (changed) {
      _scene = _scene.copyWith(elements: nextElements);
      _captureHistory(captureUpdate);
      notifyListeners();
    }
    return updated;
  }

  /// Sets or clears the element ID currently being edited inline.
  void setEditingElement(String? elementId) {
    if (_editorState.viewModeEnabled && elementId != null) {
      return;
    }
    if (elementId != null && !_isActiveElementId(elementId)) {
      return;
    }
    _updateEditorState(_editorState.copyWith(editingElementId: elementId));
  }

  /// Replaces [currentStyle] with [style].
  void setCurrentStyle(EditorStyleState style) {
    _updateEditorState(_editorState.copyWith(currentStyle: style));
  }

  /// Updates [currentStyle] using [updater].
  void updateCurrentStyle(
    EditorStyleState Function(EditorStyleState current) updater,
  ) {
    setCurrentStyle(updater(_editorState.currentStyle));
  }

  /// Updates `strokeColor` on [currentStyle] and applies it to all unlocked,
  /// active [selectedElements].
  List<ExcalidrawElement> setStrokeColor(
    String strokeColor, {
    bool bumpVersion = true,
  }) =>
      applyStyleToSelection(strokeColor: strokeColor, bumpVersion: bumpVersion);

  /// Updates `backgroundColor` on [currentStyle] and applies it to all
  /// unlocked, active [selectedElements].
  List<ExcalidrawElement> setBackgroundColor(
    String backgroundColor, {
    bool bumpVersion = true,
  }) => applyStyleToSelection(
    backgroundColor: backgroundColor,
    bumpVersion: bumpVersion,
  );

  /// Updates `fillStyle` on [currentStyle] and applies it to all unlocked,
  /// active [selectedElements].
  List<ExcalidrawElement> setFillStyle(
    FillStyle fillStyle, {
    bool bumpVersion = true,
  }) => applyStyleToSelection(fillStyle: fillStyle, bumpVersion: bumpVersion);

  /// Updates `strokeWidth` on [currentStyle] and applies it to all unlocked,
  /// active [selectedElements].
  List<ExcalidrawElement> setStrokeWidth(
    double strokeWidth, {
    bool bumpVersion = true,
  }) {
    if (!strokeWidth.isFinite || strokeWidth <= 0) {
      throw ArgumentError.value(
        strokeWidth,
        'strokeWidth',
        'Must be finite and positive.',
      );
    }
    return applyStyleToSelection(
      strokeWidth: strokeWidth,
      bumpVersion: bumpVersion,
    );
  }

  /// Updates `strokeStyle` on [currentStyle] and applies it to all unlocked,
  /// active [selectedElements].
  List<ExcalidrawElement> setStrokeStyle(
    StrokeStyle strokeStyle, {
    bool bumpVersion = true,
  }) =>
      applyStyleToSelection(strokeStyle: strokeStyle, bumpVersion: bumpVersion);

  /// Updates `roughness` on [currentStyle] and applies it to all unlocked,
  /// active [selectedElements].
  List<ExcalidrawElement> setRoughness(
    double roughness, {
    bool bumpVersion = true,
  }) {
    if (!roughness.isFinite || roughness < 0) {
      throw ArgumentError.value(
        roughness,
        'roughness',
        'Must be finite and non-negative.',
      );
    }
    return applyStyleToSelection(
      roughness: roughness,
      bumpVersion: bumpVersion,
    );
  }

  /// Updates `opacity` (`0..100`) on [currentStyle] and applies it to all
  /// unlocked, active [selectedElements].
  List<ExcalidrawElement> setOpacity(
    int opacity, {
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => applyStyleToSelection(
    opacity: opacity.clamp(0, 100),
    bumpVersion: bumpVersion,
    captureUpdate: captureUpdate,
  );

  /// Updates `roundness` on [currentStyle] and applies it to all unlocked,
  /// active [selectedElements].
  ///
  /// Pass `null` for sharp corners/edges.
  List<ExcalidrawElement> setRoundness(
    RoundnessType? roundness, {
    bool bumpVersion = true,
  }) => applyStyleToSelection(roundness: roundness, bumpVersion: bumpVersion);

  /// Updates `fontFamily` on [currentStyle] and applies it (along with the
  /// font's default `lineHeight` and re-measured bounds) to all unlocked,
  /// active [ExcalidrawTextElement]s in [selectedElements].
  List<ExcalidrawElement> setFontFamily(
    int fontFamily, {
    bool bumpVersion = true,
  }) => applyTextStyleToSelection(
    fontFamily: fontFamily,
    bumpVersion: bumpVersion,
  );

  /// Updates `fontSize` on [currentStyle] and applies it (with re-measured
  /// bounds) to all unlocked, active [ExcalidrawTextElement]s in
  /// [selectedElements].
  List<ExcalidrawElement> setFontSize(
    double fontSize, {
    bool bumpVersion = true,
  }) {
    if (!fontSize.isFinite || fontSize <= 0) {
      throw ArgumentError.value(
        fontSize,
        'fontSize',
        'Must be finite and positive.',
      );
    }
    return applyTextStyleToSelection(
      fontSize: fontSize,
      bumpVersion: bumpVersion,
    );
  }

  /// Updates `textAlign` on [currentStyle] and applies it to all unlocked,
  /// active [ExcalidrawTextElement]s in [selectedElements].
  List<ExcalidrawElement> setTextAlign(
    TextAlign textAlign, {
    bool bumpVersion = true,
  }) =>
      applyTextStyleToSelection(textAlign: textAlign, bumpVersion: bumpVersion);

  /// Updates text properties on [currentStyle] and applies them to all
  /// unlocked, active [ExcalidrawTextElement]s in [selectedElements].
  ///
  /// Re-measures element bounds when [fontFamily] or [fontSize] changes. Does
  /// nothing and returns an empty list when [viewModeEnabled] is `true`.
  List<ExcalidrawElement> applyTextStyleToSelection({
    int? fontFamily,
    double? fontSize,
    TextAlign? textAlign,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }

    final nextStyle = _editorState.currentStyle.copyWith(
      fontFamily: fontFamily,
      fontSize: fontSize,
      textAlign: textAlign,
    );
    final styleChanged = nextStyle != _editorState.currentStyle;

    final targetIds = _editorState.selectedElementIds;
    var sceneChanged = false;
    final results = <ExcalidrawElement>[];

    if (targetIds.isNotEmpty) {
      final nextElements = <ExcalidrawElement>[
        for (final element in _scene.elements)
          if (targetIds.contains(element.id))
            () {
              if (element is! ExcalidrawTextElement ||
                  element.locked ||
                  element.isDeleted) {
                results.add(element);
                return element;
              }
              final mutated = mutateElement(
                element,
                (current) {
                  final nextFontFamily = fontFamily ?? current.fontFamily;
                  final nextFontSize = fontSize ?? current.fontSize;
                  final nextTextAlign = textAlign ?? current.textAlign;
                  final nextLineHeight = fontFamily != null
                      ? defaultLineHeightForFontFamily(nextFontFamily)
                      : current.lineHeight;
                  var updated = current.copyWith(
                    fontFamily: nextFontFamily,
                    fontSize: nextFontSize,
                    textAlign: nextTextAlign,
                    lineHeight: nextLineHeight,
                  );
                  if (fontFamily != null || fontSize != null) {
                    final measured = measureExcalidrawTextBounds(
                      updated,
                      updated.text,
                    );
                    updated = updated.copyWith(
                      x: measured.x,
                      width: measured.width,
                      height: measured.height,
                    );
                  }
                  return updated;
                },
                bumpVersion: bumpVersion,
                random: _random,
                now: _clock,
              );
              if (!identical(mutated, element) && mutated != element) {
                sceneChanged = true;
              }
              results.add(mutated);
              return mutated;
            }()
          else
            element,
      ];
      if (sceneChanged) {
        _scene = _scene.copyWith(elements: nextElements);
      }
    }

    if (styleChanged) {
      _editorState = _editorState.copyWith(currentStyle: nextStyle);
    }

    if (styleChanged || sceneChanged) {
      if (sceneChanged) {
        _captureHistory(captureUpdate);
      }
      notifyListeners();
    }

    return List<ExcalidrawElement>.unmodifiable(results);
  }

  /// Updates style properties on [currentStyle] and applies them to all
  /// unlocked, active [selectedElements] in a single notification batch.
  ///
  /// Does nothing and returns an empty list when [viewModeEnabled] is `true`.
  List<ExcalidrawElement> applyStyleToSelection({
    String? strokeColor,
    String? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    double? roughness,
    int? opacity,
    Object? roundness = elementFieldUnset,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }

    final nextStyle = _editorState.currentStyle.copyWith(
      strokeColor: strokeColor,
      backgroundColor: backgroundColor,
      fillStyle: fillStyle,
      strokeWidth: strokeWidth,
      strokeStyle: strokeStyle,
      roughness: roughness,
      opacity: opacity,
      roundness: identical(roundness, elementFieldUnset)
          ? _editorState.currentStyle.roundness
          : roundness as RoundnessType?,
    );
    final styleChanged = nextStyle != _editorState.currentStyle;

    final elementRoundness = identical(roundness, elementFieldUnset)
        ? elementFieldUnset
        : (roundness == null
              ? null
              : Roundness(type: (roundness as RoundnessType).jsonValue));

    final targetIds = _editorState.selectedElementIds;
    var sceneChanged = false;
    final results = <ExcalidrawElement>[];

    if (targetIds.isNotEmpty) {
      final nextElements = <ExcalidrawElement>[
        for (final element in _scene.elements)
          if (targetIds.contains(element.id))
            () {
              if (element.locked || element.isDeleted) {
                results.add(element);
                return element;
              }
              final mutated = mutateElement(
                element,
                (current) => current.copyWithStyle(
                  strokeColor: strokeColor,
                  backgroundColor: backgroundColor,
                  fillStyle: fillStyle,
                  strokeWidth: strokeWidth,
                  strokeStyle: strokeStyle,
                  roughness: roughness,
                  opacity: opacity,
                  roundness: elementRoundness,
                ),
                bumpVersion: bumpVersion,
                random: _random,
                now: _clock,
              );
              if (!identical(mutated, element) && mutated != element) {
                sceneChanged = true;
              }
              results.add(mutated);
              return mutated;
            }()
          else
            element,
      ];
      if (sceneChanged) {
        _scene = _scene.copyWith(elements: nextElements);
      }
    }

    if (styleChanged) {
      _editorState = _editorState.copyWith(currentStyle: nextStyle);
    }

    if (styleChanged || sceneChanged) {
      if (sceneChanged) {
        _captureHistory(captureUpdate);
      }
      notifyListeners();
    }

    return List<ExcalidrawElement>.unmodifiable(results);
  }

  /// Updates [Scene.appState] using [updater] and notifies listeners.
  ///
  /// When [syncViewport] is `true`, updates [viewportController] scroll and
  /// zoom from the resulting [AppState].
  void updateAppState(
    AppState Function(AppState current) updater, {
    bool syncViewport = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final nextAppState = updater(_scene.appState);
    if (nextAppState == _scene.appState) {
      return;
    }
    _scene = _scene.copyWith(appState: nextAppState);
    if (syncViewport) {
      final current = viewportController.viewport;
      viewportController.setViewport(
        SceneViewport.fromAppState(
          nextAppState,
          width: current.width,
          height: current.height,
        ),
      );
    }
    _captureHistory(captureUpdate);
    notifyListeners();
  }

  /// Updates [AppState.theme].
  void setTheme(ExcalidrawTheme theme) {
    updateAppState((current) => current.copyWith(theme: theme));
  }

  /// Updates [AppState.viewBackgroundColor].
  void setViewBackgroundColor(String color) {
    updateAppState((current) => current.copyWith(viewBackgroundColor: color));
  }

  /// Enables or disables the background grid in [AppState.gridModeEnabled].
  void setGridModeEnabled({required bool enabled}) {
    updateAppState((current) => current.copyWith(gridModeEnabled: enabled));
  }

  /// Toggles [AppState.gridModeEnabled] and returns the new value.
  bool toggleGridMode() {
    final next = !appState.gridModeEnabled;
    setGridModeEnabled(enabled: next);
    return next;
  }

  /// Updates [AppState.gridSize] (must be `> 0`).
  void setGridSize(int gridSize) {
    if (gridSize <= 0) {
      throw ArgumentError.value(gridSize, 'gridSize', 'Must be positive.');
    }
    updateAppState((current) => current.copyWith(gridSize: gridSize));
  }

  /// Whether the selection is a single unlocked [ExcalidrawImageElement].
  bool get canCropSelectedImage {
    if (viewModeEnabled || selectedElements.length != 1) {
      return false;
    }
    final element = selectedElements.single;
    return element is ExcalidrawImageElement && !element.locked;
  }

  /// Applies [crop] to the image element with [elementId], keeping the
  /// remaining visible pixels anchored in scene space.
  ///
  /// Returns the updated element, or `null` if [viewModeEnabled] is `true` or
  /// the target element is missing, deleted, locked, or not an image.
  ExcalidrawImageElement? cropImage(
    String elementId,
    ImageCrop crop, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    final target = getElementById(elementId);
    if (target is! ExcalidrawImageElement || target.locked) {
      return null;
    }
    final cropped = applyImageCrop(target, crop: crop);
    if (cropped == target) {
      return target;
    }
    final updated = updateElements(
      <String>[elementId],
      (_) => cropped,
      captureUpdate: captureUpdate,
    );
    return updated.isEmpty ? null : updated.single as ExcalidrawImageElement;
  }

  /// Clears any crop on the image element with [elementId] and restores its
  /// full natural aspect dimensions in scene space.
  ///
  /// Returns the updated element, or `null` if [viewModeEnabled] is `true` or
  /// the target element is missing, deleted, locked, or not an image.
  ExcalidrawImageElement? resetImageCropFor(
    String elementId, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    final target = getElementById(elementId);
    if (target is! ExcalidrawImageElement || target.locked) {
      return null;
    }
    final restored = resetImageCrop(target);
    if (restored == target) {
      return target;
    }
    final updated = updateElements(
      <String>[elementId],
      (_) => restored,
      captureUpdate: captureUpdate,
    );
    return updated.isEmpty ? null : updated.single as ExcalidrawImageElement;
  }

  /// Returns the element with [elementId], or `null` if not found.
  ///
  /// Soft-deleted elements are excluded unless [includeDeleted] is `true`.
  ExcalidrawElement? getElementById(
    String elementId, {
    bool includeDeleted = false,
  }) {
    for (final element in _scene.elements) {
      if (element.id == elementId && (includeDeleted || !element.isDeleted)) {
        return element;
      }
    }
    return null;
  }

  /// Appends [element] to [scene] and notifies listeners.
  ///
  /// When [bumpVersion] is `true`, bumps `version`, `versionNonce`, and
  /// `updated` before inserting. When [select] is `true` and the element is
  /// active, selects it.
  ExcalidrawElement addElement(
    ExcalidrawElement element, {
    bool bumpVersion = false,
    bool select = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => addElements(
    <ExcalidrawElement>[element],
    bumpVersion: bumpVersion,
    select: select,
    captureUpdate: captureUpdate,
  ).first;

  /// Appends [elements] to [scene] in a single batch and notifies listeners.
  ///
  /// When [bumpVersion] is `true`, bumps `version`, `versionNonce`, and
  /// `updated` on each added element. When [select] is `true`, replaces the
  /// current selection with the added active element IDs.
  List<ExcalidrawElement> addElements(
    Iterable<ExcalidrawElement> elements, {
    bool bumpVersion = false,
    bool select = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final added = <ExcalidrawElement>[
      for (final element in elements)
        if (bumpVersion)
          bumpElementVersion(element, random: _random, now: _clock)
        else
          element,
    ];
    if (added.isEmpty) {
      return const <ExcalidrawElement>[];
    }
    _scene = _scene.copyWith(
      elements: <ExcalidrawElement>[..._scene.elements, ...added],
    );
    if (select) {
      final activeAddedIds = <String>{
        for (final element in added)
          if (!element.isDeleted) element.id,
      };
      _editorState = _editorState.copyWith(selectedElementIds: activeAddedIds);
    }
    _captureHistory(captureUpdate);
    notifyListeners();
    return List<ExcalidrawElement>.unmodifiable(added);
  }

  /// Binds [arrow] endpoints to any eligible target elements in [scene],
  /// updates those targets' `boundElements`, and appends the bound arrow in
  /// a single atomic history entry.
  ExcalidrawArrowElement addArrowWithBindings(
    ExcalidrawArrowElement arrow, {
    bool bumpVersion = false,
    bool select = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final result = bindArrowToTargets(
      arrow,
      _scene.elements,
      zoom: viewport.zoom,
    );
    var committedArrow = result.arrow;
    if (bumpVersion) {
      committedArrow = bumpElementVersion(
        committedArrow,
        random: _random,
        now: _clock,
      );
    }

    final nextElements = <ExcalidrawElement>[
      for (final existing in _scene.elements)
        if (result.updatedTargets[existing.id] case final updatedTarget?)
          bumpElementVersion(updatedTarget, random: _random, now: _clock)
        else
          existing,
      committedArrow,
    ];

    _scene = _scene.copyWith(elements: nextElements);
    if (select && !committedArrow.isDeleted) {
      _editorState = _editorState.copyWith(
        selectedElementIds: <String>{committedArrow.id},
      );
    }
    _captureHistory(captureUpdate);
    notifyListeners();
    return committedArrow;
  }

  /// Applies [updater] to the element with [elementId] and updates [scene].
  ///
  /// When [bumpVersion] is `true` (the default) and the element changes,
  /// increments `version`, mints a new `versionNonce`, and updates `updated`.
  /// Returns the resulting element, or `null` if [elementId] was not found.
  ExcalidrawElement? updateElement(
    String elementId,
    ExcalidrawElement Function(ExcalidrawElement current) updater, {
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final updated = updateElements(
      <String>[elementId],
      updater,
      bumpVersion: bumpVersion,
      captureUpdate: captureUpdate,
    );
    return updated.isEmpty ? null : updated.first;
  }

  /// Applies [updater] to all elements matching [elementIds] in a single batch.
  ///
  /// Only notifies listeners when at least one element changes. Returns the
  /// list of updated elements (or unchanged elements if [updater] returned
  /// equal instances).
  List<ExcalidrawElement> updateElements(
    Iterable<String> elementIds,
    ExcalidrawElement Function(ExcalidrawElement current) updater, {
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    var changed = false;
    final results = <ExcalidrawElement>[];
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id))
          () {
            final mutated = mutateElement(
              element,
              updater,
              bumpVersion: bumpVersion,
              random: _random,
              now: _clock,
            );
            if (!identical(mutated, element) && mutated != element) {
              changed = true;
            }
            results.add(mutated);
            return mutated;
          }()
        else
          element,
    ];

    if (changed) {
      _scene = _scene.copyWith(elements: nextElements);
      _captureHistory(captureUpdate);
      notifyListeners();
    }
    return List<ExcalidrawElement>.unmodifiable(results);
  }

  /// Translates all unlocked, active elements matching [elementIds] by
  /// ([dx], [dy]) in scene coordinates.
  ///
  /// Locked or soft-deleted elements are left unchanged. Bound arrows whose
  /// target moved (and that are not themselves in [elementIds]) automatically
  /// track the new target position. When [bumpVersion] is `true` (the default),
  /// increments `version`, mints a new `versionNonce`, and updates `updated` on
  /// each moved element and any updated bound arrow.
  List<ExcalidrawElement> moveElements(
    Iterable<String> elementIds, {
    required double dx,
    required double dy,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final targetIds = elementIds.toSet();
    final movedFrameIds = <String>{
      for (final element in _scene.activeElements)
        if (targetIds.contains(element.id) &&
            element is ExcalidrawFrameElement &&
            !element.locked)
          element.id,
    };
    if (movedFrameIds.isNotEmpty) {
      for (final element in _scene.activeElements) {
        if (element.frameId != null &&
            movedFrameIds.contains(element.frameId) &&
            !element.locked) {
          targetIds.add(element.id);
        }
      }
    }
    return _withDeferredSync(() {
      final moved = updateElements(
        targetIds,
        (element) => element.locked || element.isDeleted
            ? element
            : translateElement(element, dx: dx, dy: dy),
        bumpVersion: bumpVersion,
        captureUpdate: CaptureUpdateAction.eventually,
      );
      if (moved.isNotEmpty) {
        _syncBoundArrowsAfterTransform(
          targetIds,
          bumpVersion: bumpVersion,
          captureUpdate: CaptureUpdateAction.eventually,
        );
        _captureHistory(captureUpdate);
      }
      return moved;
    });
  }

  /// Translates all unlocked [selectedElements] by ([dx], [dy]) in scene
  /// coordinates.
  List<ExcalidrawElement> moveSelectedElements({
    required double dx,
    required double dy,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) => moveElements(
    _editorState.selectedElementIds,
    dx: dx,
    dy: dy,
    bumpVersion: bumpVersion,
    captureUpdate: captureUpdate,
  );

  /// Aligns currently selected unlocked elements according to [alignment],
  /// keeping grouped elements moving as rigid units and updating bound arrows.
  ///
  /// Returns the IDs of elements that moved.
  Set<String> alignSelectedElements(
    ElementAlignment alignment, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <String>{};
    }
    final deltas = computeAlignDeltas(
      selectedElements,
      alignment,
      editingGroupId: editingGroupId,
    );
    return _applyTranslationDeltas(deltas, captureUpdate: captureUpdate);
  }

  /// Distributes currently selected unlocked elements evenly along
  /// [distribution], keeping grouped elements moving as rigid units and
  /// updating bound arrows.
  ///
  /// Returns the IDs of elements that moved.
  Set<String> distributeSelectedElements(
    ElementDistribution distribution, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <String>{};
    }
    final deltas = computeDistributeDeltas(
      selectedElements,
      distribution,
      editingGroupId: editingGroupId,
    );
    return _applyTranslationDeltas(deltas, captureUpdate: captureUpdate);
  }

  Set<String> _applyTranslationDeltas(
    Map<String, (double dx, double dy)> deltas, {
    required CaptureUpdateAction captureUpdate,
  }) {
    if (deltas.isEmpty) {
      return const <String>{};
    }
    return _withDeferredSync(() {
      final moved = updateElements(deltas.keys, (element) {
        final delta = deltas[element.id];
        if (delta == null || element.locked || element.isDeleted) {
          return element;
        }
        return translateElement(element, dx: delta.$1, dy: delta.$2);
      }, captureUpdate: CaptureUpdateAction.eventually);
      if (moved.isNotEmpty) {
        _syncBoundArrowsAfterTransform(
          deltas.keys,
          captureUpdate: CaptureUpdateAction.eventually,
        );
        _captureHistory(captureUpdate);
      }
      return deltas.keys.toSet();
    });
  }

  /// Resizes all unlocked [selectedElements] by dragging [handle] from
  /// [startPointer] to [currentPointer] in scene coordinates.
  List<ExcalidrawElement> resizeSelectedElements({
    required TransformHandleType handle,
    required Point2D startPointer,
    required Point2D currentPointer,
    bool keepAspectRatio = false,
    bool fromCenter = false,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final initial = selectedElements;
    if (initial.isEmpty || !isResizeHandle(handle)) {
      return const <ExcalidrawElement>[];
    }
    final previousSizes = <String, (double, double)>{
      for (final element in initial)
        if (!element.locked) element.id: (element.width, element.height),
    };
    final resized = resizeElements(
      initial,
      handle: handle,
      startPointer: startPointer,
      currentPointer: currentPointer,
      keepAspectRatio: keepAspectRatio,
      fromCenter: fromCenter,
    );
    final byId = <String, ExcalidrawElement>{
      for (final element in resized) element.id: element,
    };
    return _withDeferredSync(() {
      final updated = updateElements(
        byId.keys,
        (current) => byId[current.id] ?? current,
        bumpVersion: bumpVersion,
        captureUpdate: CaptureUpdateAction.eventually,
      );
      if (updated.isNotEmpty) {
        _syncBoundArrowsAfterTransform(
          byId.keys,
          previousSizes: previousSizes,
          bumpVersion: bumpVersion,
          captureUpdate: CaptureUpdateAction.eventually,
        );
        _captureHistory(captureUpdate);
      }
      return updated;
    });
  }

  /// Invalidates cached [ShapeCache] paths for [elementIds].
  void invalidateShapeCache(Iterable<String> elementIds) {
    for (final id in elementIds) {
      shapeCache.invalidateElement(id);
    }
  }

  /// Rotates all unlocked [selectedElements] around their selection center
  /// by the pointer gesture from [startPointer] to [currentPointer].
  List<ExcalidrawElement> rotateSelectedElements({
    required Point2D startPointer,
    required Point2D currentPointer,
    bool snapAngle = false,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final initial = selectedElements;
    if (initial.isEmpty) {
      return const <ExcalidrawElement>[];
    }
    final rotated = rotateElements(
      initial,
      startPointer: startPointer,
      currentPointer: currentPointer,
      snapAngle: snapAngle,
    );
    final byId = <String, ExcalidrawElement>{
      for (final element in rotated) element.id: element,
    };
    return _withDeferredSync(() {
      final updated = updateElements(
        byId.keys,
        (current) => byId[current.id] ?? current,
        bumpVersion: bumpVersion,
        captureUpdate: CaptureUpdateAction.eventually,
      );
      if (updated.isNotEmpty) {
        _syncBoundArrowsAfterTransform(
          byId.keys,
          bumpVersion: bumpVersion,
          captureUpdate: CaptureUpdateAction.eventually,
        );
        _captureHistory(captureUpdate);
      }
      return updated;
    });
  }

  /// Recomputes bound arrows for all elements in [changedIds] and updates the
  /// scene without changing history when [captureUpdate] is
  /// [CaptureUpdateAction.eventually].
  Set<String> updateBoundArrowsFor(
    Iterable<String> changedIds, {
    Set<String>? simultaneouslyUpdated,
    Map<String, (double, double)>? previousSizes,
    bool bumpVersion = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.eventually,
  }) => _syncBoundArrowsAfterTransform(
    changedIds,
    simultaneouslyUpdated: simultaneouslyUpdated,
    previousSizes: previousSizes,
    bumpVersion: bumpVersion,
    captureUpdate: captureUpdate,
  );

  Set<String> _syncBoundArrowsAfterTransform(
    Iterable<String> changedIds, {
    Set<String>? simultaneouslyUpdated,
    Map<String, (double, double)>? previousSizes,
    bool bumpVersion = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final result = applyBoundElementsUpdates(
      _scene.elements,
      changedIds,
      simultaneouslyUpdated: simultaneouslyUpdated,
      previousSizes: previousSizes,
      zoom: viewport.zoom,
    );
    if (result.updatedArrowIds.isEmpty) {
      return const <String>{};
    }

    final nextElements = bumpVersion
        ? <ExcalidrawElement>[
            for (final el in result.elements)
              if (result.updatedArrowIds.contains(el.id))
                bumpElementVersion(el, random: _random, now: _clock)
              else
                el,
          ]
        : result.elements;

    invalidateShapeCache(result.updatedArrowIds);
    _scene = _scene.copyWith(elements: nextElements);
    _captureHistory(captureUpdate);
    notifyListeners();
    return result.updatedArrowIds;
  }

  /// Increments `version`, mints a new `versionNonce`, and updates `updated`
  /// on all active elements matching [elementIds] in a single batch.
  List<ExcalidrawElement> bumpElementsVersion(
    Iterable<String> elementIds, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    var changed = false;
    final results = <ExcalidrawElement>[];
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id) && !element.isDeleted)
          () {
            final bumped = bumpElementVersion(
              element,
              random: _random,
              now: _clock,
            );
            changed = true;
            results.add(bumped);
            return bumped;
          }()
        else
          element,
    ];

    if (changed) {
      _scene = _scene.copyWith(elements: nextElements);
      _captureHistory(captureUpdate);
      notifyListeners();
    }
    return List<ExcalidrawElement>.unmodifiable(results);
  }

  /// Opens an existing bound label text on [containerId], or creates and
  /// attaches a new centered [ExcalidrawTextElement] linked via `containerId`
  /// and `boundElements`.
  ///
  /// Returns the bound text element, or `null` if [containerId] is not eligible.
  ExcalidrawTextElement? openOrCreateContainerText(
    String containerId, {
    String initialText = '',
    double? lineHeight,
    bool startEditing = true,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    final byId = <String, ExcalidrawElement>{
      for (final element in _scene.elements) element.id: element,
    };
    final container = byId[containerId];
    if (container == null || !isTextContainerEligible(container)) {
      return null;
    }

    final existing = getBoundTextElement(container, byId);
    if (existing != null) {
      if (startEditing) {
        selectElement(existing.id);
        setEditingElement(existing.id);
      }
      return existing;
    }

    final style = currentStyle;
    final nowMs = (_clock ?? () => DateTime.now().millisecondsSinceEpoch)();
    final textElement = createBoundTextElement(
      container: container,
      id: generateElementId(random: _random),
      seed: generateElementSeed(random: _random),
      updated: nowMs,
      versionNonce: generateVersionNonce(random: _random),
      text: initialText,
      strokeColor: style.strokeColor,
      fontSize: style.fontSize,
      fontFamily: style.fontFamily,
      lineHeight: lineHeight ?? 1.25,
      opacity: style.opacity,
      index: nextElementIndex(_scene.elements),
    );
    final updatedContainer = bumpElementVersion(
      addBoundTextReference(container, textElement.id),
      random: _random,
      now: _clock,
    );

    final nextElements = <ExcalidrawElement>[
      for (final el in _scene.elements)
        if (el.id == container.id) updatedContainer else el,
      textElement,
    ];
    _scene = _scene.copyWith(elements: nextElements);
    if (startEditing) {
      _editorState = _editorState.copyWith(
        selectedElementIds: <String>{textElement.id},
        editingElementId: textElement.id,
      );
    }
    _captureHistory(CaptureUpdateAction.eventually);
    notifyListeners();
    return textElement;
  }

  /// Soft-deletes all active elements matching [elementIds], bumping their
  /// `version`, `versionNonce`, and `updated`, and removes them from selection.
  ///
  /// Locked elements are skipped unless [includeLocked] is `true`. Does nothing
  /// when [viewModeEnabled] is `true`. Returns the soft-deleted elements.
  List<ExcalidrawElement> deleteElements(
    Iterable<String> elementIds, {
    bool includeLocked = false,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    final deleted = <ExcalidrawElement>[];
    final deletedIds = <String>{};
    final nextElements = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id) &&
            !element.isDeleted &&
            (includeLocked || !element.locked))
          () {
            final next = softDeleteElement(
              element,
              random: _random,
              now: _clock,
            );
            deleted.add(next);
            deletedIds.add(next.id);
            return next;
          }()
        else
          element,
    ];

    if (deleted.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    final deletedFrameIds = <String>{
      for (final element in deleted)
        if (element is ExcalidrawFrameElement) element.id,
    };
    final cleanup = fixBindingsAfterDeletion(nextElements, deletedIds);
    final affectedIds = cleanup.affectedIds;
    final finalElements = (affectedIds.isEmpty && deletedFrameIds.isEmpty)
        ? nextElements
        : <ExcalidrawElement>[
            for (final element in cleanup.elements)
              if (deletedFrameIds.contains(element.frameId) &&
                  !element.isDeleted)
                mutateElement(
                  element,
                  (current) => copyWithFrameId(current, null),
                  random: _random,
                  now: _clock,
                )
              else if (affectedIds.contains(element.id))
                bumpElementVersion(element, random: _random, now: _clock)
              else
                element,
          ];

    _scene = _scene.copyWith(elements: finalElements);
    final nextSelected = Set<String>.from(_editorState.selectedElementIds)
      ..removeAll(deletedIds);
    final nextEditing = deletedIds.contains(_editorState.editingElementId)
        ? null
        : _editorState.editingElementId;
    _editorState = _editorState.copyWith(
      selectedElementIds: nextSelected,
      editingElementId: nextEditing,
    );
    _captureHistory(captureUpdate);
    notifyListeners();
    return List<ExcalidrawElement>.unmodifiable(deleted);
  }

  /// Soft-deletes all unlocked, active [selectedElements].
  List<ExcalidrawElement> deleteSelectedElements() =>
      deleteElements(_editorState.selectedElementIds);

  /// Duplicates all active elements matching [elementIds], offsetting each copy
  /// by ([offsetX], [offsetY]) in scene coordinates.
  ///
  /// When [select] is `true` (the default), selects the newly created copies.
  /// Does nothing and returns an empty list when [viewModeEnabled] is `true`.
  List<ExcalidrawElement> duplicateElements(
    Iterable<String> elementIds, {
    double offsetX = 16,
    double offsetY = 16,
    bool select = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    final workingElements = List<ExcalidrawElement>.from(_scene.elements);
    final originals = <ExcalidrawElement>[];
    final copies = <ExcalidrawElement>[];
    final origToNewId = <String, String>{};
    final nowMs = (_clock ?? () => DateTime.now().millisecondsSinceEpoch)();

    for (final element in _scene.elements) {
      if (!targetIds.contains(element.id) || element.isDeleted) {
        continue;
      }
      final newId = generateElementId(random: _random);
      final copy = element.duplicateWith(
        id: newId,
        x: element.x + offsetX,
        y: element.y + offsetY,
        seed: generateElementSeed(random: _random),
        version: 1,
        versionNonce: generateVersionNonce(random: _random),
        updated: nowMs,
        index: nextElementIndex(workingElements),
      );
      workingElements.add(copy);
      originals.add(element);
      copies.add(copy);
      origToNewId[element.id] = newId;
    }

    if (copies.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    final fixedCopies = remapGroupIdsForDuplication(
      fixBindingsAfterDuplication(originals, copies, origToNewId),
      generateGroupId: () => generateElementId(random: _random),
    );
    final startIdx = workingElements.length - copies.length;
    workingElements.replaceRange(startIdx, workingElements.length, fixedCopies);
    final duplicated = fixedCopies;

    _scene = _scene.copyWith(elements: workingElements);
    if (select) {
      _editorState = _editorState.copyWith(
        selectedElementIds: <String>{
          for (final element in duplicated) element.id,
        },
        editingElementId: null,
      );
    }
    _captureHistory(captureUpdate);
    notifyListeners();
    return List<ExcalidrawElement>.unmodifiable(duplicated);
  }

  /// Duplicates all active [selectedElements] and selects the new copies.
  List<ExcalidrawElement> duplicateSelectedElements({
    double offsetX = 16,
    double offsetY = 16,
  }) => duplicateElements(
    _editorState.selectedElementIds,
    offsetX: offsetX,
    offsetY: offsetY,
  );

  /// Copies all active elements matching [elementIds] into [internalClipboard]
  /// and returns the resulting [ExcalidrawClipboardData], or `null` if empty.
  ExcalidrawClipboardData? copyElements(Iterable<String> elementIds) {
    final targetIds = elementIds.toSet();
    if (targetIds.isEmpty) {
      return null;
    }
    final copied = <ExcalidrawElement>[
      for (final element in _scene.elements)
        if (targetIds.contains(element.id) && !element.isDeleted) element,
    ];
    if (copied.isEmpty) {
      return null;
    }
    final payload = ExcalidrawClipboardData.fromElements(
      copied,
      sceneFiles: _scene.files,
    );
    _internalClipboard = payload;
    return payload;
  }

  /// Copies all active [selectedElements] into [internalClipboard].
  ExcalidrawClipboardData? copySelectedElements() =>
      copyElements(_editorState.selectedElementIds);

  /// Copies all active [selectedElements] into [internalClipboard] and
  /// soft-deletes unlocked ones.
  ///
  /// Returns `null` when [viewModeEnabled] is `true` or nothing is selected.
  ExcalidrawClipboardData? cutSelectedElements() {
    if (viewModeEnabled) {
      return null;
    }
    final payload = copySelectedElements();
    if (payload == null) {
      return null;
    }
    deleteSelectedElements();
    return payload;
  }

  /// Pastes elements from [data] (or [internalClipboard] when [data] is `null`)
  /// into [scene], merging any embedded image files.
  ///
  /// When [centerAt] is provided, centers the pasted bounding box at
  /// [centerAt]; otherwise offsets by ([offsetX], [offsetY]). Selects the
  /// pasted elements when [select] is `true`.
  List<ExcalidrawElement> pasteFromClipboardData(
    ExcalidrawClipboardData? data, {
    double offsetX = 16,
    double offsetY = 16,
    Point2D? centerAt,
    bool select = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled) {
      return const <ExcalidrawElement>[];
    }
    final payload = data ?? _internalClipboard;
    if (payload == null || payload.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    var dx = offsetX;
    var dy = offsetY;
    if (centerAt != null) {
      final bounds = getCommonBounds(payload.elements);
      dx = centerAt.x - bounds.center.x;
      dy = centerAt.y - bounds.center.y;
    }

    final workingElements = List<ExcalidrawElement>.from(_scene.elements);
    final originals = <ExcalidrawElement>[];
    final copies = <ExcalidrawElement>[];
    final origToNewId = <String, String>{};
    final nowMs = (_clock ?? () => DateTime.now().millisecondsSinceEpoch)();

    for (final element in payload.elements) {
      if (element.isDeleted) {
        continue;
      }
      final newId = generateElementId(random: _random);
      final copy = element.duplicateWith(
        id: newId,
        x: element.x + dx,
        y: element.y + dy,
        seed: generateElementSeed(random: _random),
        version: 1,
        versionNonce: generateVersionNonce(random: _random),
        updated: nowMs,
        index: nextElementIndex(workingElements),
      );
      workingElements.add(copy);
      originals.add(element);
      copies.add(copy);
      origToNewId[element.id] = newId;
    }

    if (copies.isEmpty) {
      return const <ExcalidrawElement>[];
    }

    final fixedCopies = remapGroupIdsForDuplication(
      fixBindingsAfterDuplication(originals, copies, origToNewId),
      generateGroupId: () => generateElementId(random: _random),
    );
    final startIdx = workingElements.length - copies.length;
    workingElements.replaceRange(startIdx, workingElements.length, fixedCopies);
    final pasted = fixedCopies;

    var nextFiles = _scene.files;
    if (payload.files.isNotEmpty) {
      for (final file in payload.files.values) {
        nextFiles = nextFiles.withFile(file);
      }
    }

    _scene = _scene.copyWith(elements: workingElements, files: nextFiles);
    if (select) {
      _editorState = _editorState.copyWith(
        selectedElementIds: <String>{for (final element in pasted) element.id},
        editingElementId: null,
      );
    }
    _captureHistory(captureUpdate);
    notifyListeners();
    return List<ExcalidrawElement>.unmodifiable(pasted);
  }

  /// Parses [rawJson] as an `excalidraw/clipboard` payload and pastes its
  /// elements into [scene].
  ///
  /// Returns an empty list if [rawJson] is not a valid `excalidraw/clipboard`
  /// payload or if [viewModeEnabled] is `true`.
  List<ExcalidrawElement> pasteFromClipboardJson(
    String? rawJson, {
    double offsetX = 16,
    double offsetY = 16,
    Point2D? centerAt,
    bool select = true,
  }) {
    final parsed = ExcalidrawClipboardData.tryParse(rawJson);
    if (parsed == null) {
      return const <ExcalidrawElement>[];
    }
    return pasteFromClipboardData(
      parsed,
      offsetX: offsetX,
      offsetY: offsetY,
      centerAt: centerAt,
      select: select,
    );
  }

  /// Replaces (or merges when [merge] is `true`) the loaded [libraryItems]
  /// from [library].
  void loadLibrary(ExcalidrawLibrary library, {bool merge = false}) {
    if (!merge) {
      _libraryItems = List<ExcalidrawLibraryItem>.unmodifiable(
        library.libraryItems,
      );
      notifyListeners();
      return;
    }

    final merged = List<ExcalidrawLibraryItem>.from(_libraryItems);
    final indexById = <String, int>{
      for (var i = 0; i < merged.length; i++) merged[i].id: i,
    };
    for (final item in library.libraryItems) {
      final existingIdx = indexById[item.id];
      if (existingIdx != null) {
        merged[existingIdx] = item;
      } else {
        indexById[item.id] = merged.length;
        merged.add(item);
      }
    }
    _libraryItems = List<ExcalidrawLibraryItem>.unmodifiable(merged);
    notifyListeners();
  }

  /// Parses [rawJson] as an `.excalidrawlib` (v1 or v2) document and loads its
  /// items into [libraryItems].
  ///
  /// Returns the number of items loaded from [rawJson]. Throws a
  /// [FormatException] if [rawJson] is not a valid Excalidraw library file.
  int loadLibraryFromJsonString(String rawJson, {bool merge = false}) {
    final library = ExcalidrawLibrary.fromJsonString(rawJson);
    loadLibrary(library, merge: merge);
    return library.length;
  }

  /// Adds [item] to [libraryItems] (replacing any existing item with the same
  /// `id`).
  void addLibraryItem(ExcalidrawLibraryItem item) {
    final updated = List<ExcalidrawLibraryItem>.from(_libraryItems);
    final existingIdx = updated.indexWhere((e) => e.id == item.id);
    if (existingIdx >= 0) {
      updated[existingIdx] = item;
    } else {
      updated.add(item);
    }
    _libraryItems = List<ExcalidrawLibraryItem>.unmodifiable(updated);
    notifyListeners();
  }

  /// Snapshots the currently selected non-deleted elements into a new
  /// [ExcalidrawLibraryItem] normalized around `(0, 0)` and adds it to
  /// [libraryItems].
  ///
  /// Returns `null` if [viewModeEnabled] is `true` or nothing is selected.
  ExcalidrawLibraryItem? addSelectionToLibrary({
    String? name,
    LibraryItemStatus status = LibraryItemStatus.unpublished,
  }) {
    if (viewModeEnabled) {
      return null;
    }
    final activeSelected = selectedElements.where((e) => !e.isDeleted).toList();
    if (activeSelected.isEmpty) {
      return null;
    }
    final bounds = getCommonBounds(activeSelected);
    final nowMs = (_clock ?? () => DateTime.now().millisecondsSinceEpoch)();
    final normalized = <ExcalidrawElement>[
      for (final element in activeSelected)
        element.duplicateWith(
          id: generateElementId(random: _random),
          x: element.x - bounds.minX,
          y: element.y - bounds.minY,
          seed: element.seed,
          version: 1,
          versionNonce: generateVersionNonce(random: _random),
          updated: nowMs,
        ),
    ];
    final item = ExcalidrawLibraryItem(
      id: generateElementId(random: _random),
      created: nowMs,
      status: status,
      name: name,
      elements: normalized,
    );
    addLibraryItem(item);
    return item;
  }

  /// Removes the library item with [itemId] from [libraryItems].
  ///
  /// Returns `true` if an item was removed.
  bool removeLibraryItem(String itemId) {
    final next = _libraryItems.where((item) => item.id != itemId).toList();
    if (next.length == _libraryItems.length) {
      return false;
    }
    _libraryItems = List<ExcalidrawLibraryItem>.unmodifiable(next);
    notifyListeners();
    return true;
  }

  /// Clears all loaded [libraryItems].
  void clearLibrary() {
    if (_libraryItems.isEmpty) {
      return;
    }
    _libraryItems = const <ExcalidrawLibraryItem>[];
    notifyListeners();
  }

  /// Serializes the current [libraryItems] as an `.excalidrawlib` v2 JSON
  /// string.
  String exportLibraryJson({
    bool pretty = false,
    String source = ExcalidrawLibrary.defaultSource,
  }) => ExcalidrawLibrary(
    source: source,
    libraryItems: _libraryItems,
  ).toJsonString(pretty: pretty);

  /// Inserts [item]'s elements onto [scene] using clipboard-compatible ID,
  /// binding, and group remapping (`T2.24`).
  ///
  /// When [centerAt] is omitted, centers the inserted bounding box at the
  /// current viewport center when available; otherwise inserts near `(0, 0)`.
  List<ExcalidrawElement> insertLibraryItem(
    ExcalidrawLibraryItem item, {
    Point2D? centerAt,
    bool select = true,
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (viewModeEnabled || item.elements.isEmpty) {
      return const <ExcalidrawElement>[];
    }
    final targetCenter =
        centerAt ?? viewportController.viewport.visibleSceneBounds.center;
    final payload = ExcalidrawClipboardData.fromElements(
      item.elements,
      sceneFiles: _scene.files,
    );
    return pasteFromClipboardData(
      payload,
      centerAt: targetCenter,
      select: select,
      captureUpdate: captureUpdate,
    );
  }

  /// Inserts an image from [picked] into [scene] and stores its binary payload
  /// in [Scene.files].
  ///
  /// Pre-decodes the image in [imageCache] so natural dimensions are detected
  /// when [MiDrawPickedImage.width] or [MiDrawPickedImage.height] is omitted,
  /// scaling oversized images down to fit within [maxInitialDimension].
  ///
  /// Returns `null` when [viewModeEnabled] is `true`.
  Future<ExcalidrawImageElement?> insertImage(
    MiDrawPickedImage picked, {
    Point2D? position,
    Point2D? centerAt,
    double maxInitialDimension = 400,
    bool select = true,
    bool switchToSelection = true,
  }) async {
    if (viewModeEnabled) {
      return null;
    }

    final nowMs = (_clock ?? () => DateTime.now().millisecondsSinceEpoch)();
    final fileId = picked.fileId ?? generateElementId(random: _random);
    final dataUrl =
        picked.dataUrl ??
        'data:${picked.mimeType};base64,${base64Encode(picked.bytes!)}';
    final file = BinaryFileData(
      id: fileId,
      mimeType: picked.mimeType,
      dataURL: dataUrl,
      created: nowMs,
      lastRetrieved: nowMs,
    );

    double width;
    double height;
    if (picked.width != null && picked.height != null) {
      width = picked.width!;
      height = picked.height!;
    } else {
      final decoded = await imageCache.decodeAndCache(file);
      if (decoded != null && decoded.width > 0 && decoded.height > 0) {
        final rawW = decoded.width.toDouble();
        final rawH = decoded.height.toDouble();
        final maxSide = math.max(rawW, rawH);
        final scale = maxSide > maxInitialDimension
            ? maxInitialDimension / maxSide
            : 1.0;
        width = rawW * scale;
        height = rawH * scale;
      } else {
        width = 200;
        height = 200;
      }
    }

    final double x;
    final double y;
    if (centerAt != null) {
      x = centerAt.x - width / 2;
      y = centerAt.y - height / 2;
    } else if (position != null) {
      x = position.x;
      y = position.y;
    } else {
      final center = viewportController.viewport.sceneCenter;
      x = center.x - width / 2;
      y = center.y - height / 2;
    }

    final element = ExcalidrawImageElement(
      id: generateElementId(random: _random),
      fileId: fileId,
      status: ImageStatus.saved,
      x: x,
      y: y,
      width: width,
      height: height,
      opacity: _editorState.currentStyle.opacity,
      seed: generateElementSeed(random: _random),
      versionNonce: generateVersionNonce(random: _random),
      updated: nowMs,
      index: nextElementIndex(_scene.elements),
    );

    _scene = _scene.copyWith(
      elements: <ExcalidrawElement>[..._scene.elements, element],
      files: _scene.files.withFile(file),
    );
    _editorState = _editorState.copyWith(
      selectedElementIds: select
          ? <String>{element.id}
          : _editorState.selectedElementIds,
      editingElementId: select ? null : _editorState.editingElementId,
      activeTool: switchToSelection && !_editorState.toolLocked
          ? MiDrawTool.selection
          : _editorState.activeTool,
    );
    _captureHistory(CaptureUpdateAction.immediately);
    notifyListeners();
    return element;
  }

  void _updateEditorState(
    EditorState next, {
    CaptureUpdateAction captureUpdate = CaptureUpdateAction.immediately,
  }) {
    if (next == _editorState) {
      return;
    }
    final selectionChanged =
        !_setEquals(next.selectedElementIds, _editorState.selectedElementIds) ||
        next.editingGroupId != _editorState.editingGroupId;
    final resolvedNext = selectionChanged
        ? next.copyWith(
            selectedGroupIds: computeSelectedGroupIds(
              _scene.activeElements,
              next.selectedElementIds,
              editingGroupId: next.editingGroupId,
            ),
          )
        : next;
    _editorState = resolvedNext;
    if (selectionChanged) {
      _captureHistory(captureUpdate);
    }
    notifyListeners();
  }

  ObservedAppState _currentObservedAppState() => ObservedAppState.fromStates(
    appState: _scene.appState,
    editorState: _editorState,
  );

  T _withDeferredSync<T>(T Function() body) {
    _deferredSyncDepth++;
    try {
      return body();
    } finally {
      _deferredSyncDepth--;
    }
  }

  void _captureHistory(CaptureUpdateAction action) {
    switch (action) {
      case CaptureUpdateAction.immediately:
        _store.captureIncrement(_scene.elements, _currentObservedAppState());
        _emitSyncDelta(source: MiDrawChangeSource.local, isCommitted: true);
      case CaptureUpdateAction.never:
        _store.updateSnapshot(_scene.elements, _currentObservedAppState());
        _resetSyncBaseline();
      case CaptureUpdateAction.eventually:
        if (_deferredSyncDepth == 0) {
          _emitSyncDelta(source: MiDrawChangeSource.local, isCommitted: false);
        }
    }
  }

  bool get _hasChangeListeners =>
      _onChange != null || _changeListeners.isNotEmpty;

  void _dispatchChange(MiDrawChange change) {
    _onChange?.call(change);
    if (_changeListeners.isNotEmpty) {
      for (final listener in List<MiDrawChangeCallback>.of(_changeListeners)) {
        listener(change);
      }
    }
  }

  void _resetSyncBaseline({bool resetThrottler = false}) {
    if (resetThrottler) {
      _changeThrottler.reset();
    }
    _lastSyncedElements = <String, ExcalidrawElement>{
      for (final element in _scene.elements) element.id: element,
    };
    _lastSyncedFiles = Map<String, BinaryFileData>.from(_scene.files.entries);
  }

  void _emitSyncDelta({
    required MiDrawChangeSource source,
    required bool isCommitted,
  }) {
    if (!_hasChangeListeners) {
      _resetSyncBaseline();
      return;
    }

    final nextElements = <String, ExcalidrawElement>{
      for (final element in _scene.elements) element.id: element,
    };
    final nextFiles = Map<String, BinaryFileData>.from(_scene.files.entries);
    final deltas = computeSyncElementDeltas(_lastSyncedElements, nextElements);
    final fileDeltas = computeSyncFileDeltas(_lastSyncedFiles, nextFiles);

    _lastSyncedElements = nextElements;
    _lastSyncedFiles = nextFiles;

    if (deltas.isEmpty && fileDeltas.isEmpty && !isCommitted) {
      return;
    }

    _changeThrottler.add(
      deltas: deltas,
      files: fileDeltas,
      source: source,
      isCommitted: isCommitted,
      snapshotElements: _changeThrottler.includeSnapshot
          ? List<ExcalidrawElement>.of(_scene.elements)
          : null,
    );
  }

  static bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  Set<String> _activeElementIdSet() => <String>{
    for (final element in _scene.activeElements) element.id,
  };

  bool _isActiveElementId(String elementId) =>
      _scene.activeElements.any((element) => element.id == elementId);

  @override
  void dispose() {
    _changeThrottler.dispose();
    _changeListeners.clear();
    viewportController.dispose();
    imageCache.clear();
    shapeCache.clear();
    super.dispose();
  }
}
