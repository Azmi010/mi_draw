// EditorStyleState and EditorState are immutable (final fields + unmodifiable collections).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';

/// Sentinel used in `copyWith` to distinguish an omitted argument from `null`.
const Object _editorFieldUnset = Object();

/// Active tool in the `mi_draw` editor.
enum MiDrawTool {
  /// Select, move, resize, and rotate elements.
  selection,

  /// Pan the canvas viewport.
  hand,

  /// Draw rectangle elements.
  rectangle,

  /// Draw ellipse elements.
  ellipse,

  /// Draw diamond elements.
  diamond,

  /// Draw multi-point line elements.
  line,

  /// Draw multi-point arrow elements.
  arrow,

  /// Draw freehand strokes.
  freedraw,

  /// Create or edit text elements.
  text,

  /// Insert image elements.
  image,

  /// Draw frame containers that clip child elements.
  frame,

  /// Erase elements on pointer drag.
  eraser;

  /// Whether this tool creates new elements on the canvas.
  bool get isDrawingTool =>
      this != MiDrawTool.selection &&
      this != MiDrawTool.hand &&
      this != MiDrawTool.eraser;
}

/// Default styling applied to newly created elements in the editor.
class EditorStyleState {
  /// Creates an [EditorStyleState].
  const EditorStyleState({
    this.strokeColor = '#1e1e1e',
    this.backgroundColor = 'transparent',
    this.fillStyle = FillStyle.solid,
    this.strokeWidth = 2.0,
    this.strokeStyle = StrokeStyle.solid,
    this.roughness = 1.0,
    this.opacity = 100,
    this.roundness = RoundnessType.adaptiveRadius,
    this.fontFamily = 5,
    this.fontSize = 20.0,
    this.textAlign = TextAlign.left,
    this.startArrowhead,
    this.endArrowhead = Arrowhead.arrow,
  });

  /// Stroke color for new elements.
  final String strokeColor;

  /// Background fill color for new elements.
  final String backgroundColor;

  /// Fill pattern for new shape elements.
  final FillStyle fillStyle;

  /// Stroke width in scene units.
  final double strokeWidth;

  /// Stroke line style (`solid`, `dashed`, `dotted`).
  final StrokeStyle strokeStyle;

  /// Hand-drawn roughness factor (`0` = crisp, `1` = artist, `2` = cartoonist).
  final double roughness;

  /// Element opacity (`0` to `100`).
  final int opacity;

  /// Default corner roundness mode, or `null` for sharp corners.
  final RoundnessType? roundness;

  /// Excalidraw `FONT_FAMILY` ID for new text elements.
  final int fontFamily;

  /// Font size in scene units for new text elements.
  final double fontSize;

  /// Horizontal alignment for new text elements.
  final TextAlign textAlign;

  /// Default start arrowhead for new arrow elements.
  final Arrowhead? startArrowhead;

  /// Default end arrowhead for new arrow elements.
  final Arrowhead? endArrowhead;

  /// Returns a copy of this [EditorStyleState] with the given fields replaced.
  EditorStyleState copyWith({
    String? strokeColor,
    String? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    double? roughness,
    int? opacity,
    Object? roundness = _editorFieldUnset,
    int? fontFamily,
    double? fontSize,
    TextAlign? textAlign,
    Object? startArrowhead = _editorFieldUnset,
    Object? endArrowhead = _editorFieldUnset,
  }) => EditorStyleState(
    strokeColor: strokeColor ?? this.strokeColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    fillStyle: fillStyle ?? this.fillStyle,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    strokeStyle: strokeStyle ?? this.strokeStyle,
    roughness: roughness ?? this.roughness,
    opacity: opacity ?? this.opacity,
    roundness: identical(roundness, _editorFieldUnset)
        ? this.roundness
        : roundness as RoundnessType?,
    fontFamily: fontFamily ?? this.fontFamily,
    fontSize: fontSize ?? this.fontSize,
    textAlign: textAlign ?? this.textAlign,
    startArrowhead: identical(startArrowhead, _editorFieldUnset)
        ? this.startArrowhead
        : startArrowhead as Arrowhead?,
    endArrowhead: identical(endArrowhead, _editorFieldUnset)
        ? this.endArrowhead
        : endArrowhead as Arrowhead?,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EditorStyleState &&
          other.strokeColor == strokeColor &&
          other.backgroundColor == backgroundColor &&
          other.fillStyle == fillStyle &&
          other.strokeWidth == strokeWidth &&
          other.strokeStyle == strokeStyle &&
          other.roughness == roughness &&
          other.opacity == opacity &&
          other.roundness == roundness &&
          other.fontFamily == fontFamily &&
          other.fontSize == fontSize &&
          other.textAlign == textAlign &&
          other.startArrowhead == startArrowhead &&
          other.endArrowhead == endArrowhead);

  @override
  int get hashCode => Object.hash(
    strokeColor,
    backgroundColor,
    fillStyle,
    strokeWidth,
    strokeStyle,
    roughness,
    opacity,
    roundness,
    fontFamily,
    fontSize,
    textAlign,
    startArrowhead,
    endArrowhead,
  );
}

/// Immutable snapshot of editor UI/interaction state.
class EditorState {
  /// Creates an [EditorState].
  EditorState({
    this.activeTool = MiDrawTool.selection,
    this.toolLocked = false,
    Set<String> selectedElementIds = const <String>{},
    Set<String> selectedGroupIds = const <String>{},
    this.editingGroupId,
    this.editingElementId,
    this.viewModeEnabled = false,
    this.objectsSnapModeEnabled = true,
    this.currentStyle = const EditorStyleState(),
  }) : selectedElementIds = Set<String>.unmodifiable(selectedElementIds),
       selectedGroupIds = Set<String>.unmodifiable(selectedGroupIds);

  /// Currently active editor tool.
  final MiDrawTool activeTool;

  /// Whether [activeTool] remains selected after completing a drawing action.
  final bool toolLocked;

  /// IDs of currently selected elements in the scene.
  final Set<String> selectedElementIds;

  /// IDs of groups currently selected in full at the active nesting level.
  final Set<String> selectedGroupIds;

  /// ID of the group currently entered for nested selection/editing, or `null`.
  final String? editingGroupId;

  /// ID of the element currently open in an inline editor (e.g. text), or `null`.
  final String? editingElementId;

  /// Whether the canvas is in read-only view mode.
  final bool viewModeEnabled;

  /// Whether object edge/center and gap snapping is enabled during drags.
  final bool objectsSnapModeEnabled;

  /// Default styling applied to newly created elements.
  final EditorStyleState currentStyle;

  /// Whether at least one element is currently selected.
  bool get hasSelection => selectedElementIds.isNotEmpty;

  /// Returns `true` if [elementId] is currently selected.
  bool isSelected(String elementId) => selectedElementIds.contains(elementId);

  /// Returns a copy of this [EditorState] with the given fields replaced.
  EditorState copyWith({
    MiDrawTool? activeTool,
    bool? toolLocked,
    Set<String>? selectedElementIds,
    Set<String>? selectedGroupIds,
    Object? editingGroupId = _editorFieldUnset,
    Object? editingElementId = _editorFieldUnset,
    bool? viewModeEnabled,
    bool? objectsSnapModeEnabled,
    EditorStyleState? currentStyle,
  }) => EditorState(
    activeTool: activeTool ?? this.activeTool,
    toolLocked: toolLocked ?? this.toolLocked,
    selectedElementIds: selectedElementIds ?? this.selectedElementIds,
    selectedGroupIds: selectedGroupIds ?? this.selectedGroupIds,
    editingGroupId: identical(editingGroupId, _editorFieldUnset)
        ? this.editingGroupId
        : editingGroupId as String?,
    editingElementId: identical(editingElementId, _editorFieldUnset)
        ? this.editingElementId
        : editingElementId as String?,
    viewModeEnabled: viewModeEnabled ?? this.viewModeEnabled,
    objectsSnapModeEnabled:
        objectsSnapModeEnabled ?? this.objectsSnapModeEnabled,
    currentStyle: currentStyle ?? this.currentStyle,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EditorState &&
          other.activeTool == activeTool &&
          other.toolLocked == toolLocked &&
          _setEquals(other.selectedElementIds, selectedElementIds) &&
          _setEquals(other.selectedGroupIds, selectedGroupIds) &&
          other.editingGroupId == editingGroupId &&
          other.editingElementId == editingElementId &&
          other.viewModeEnabled == viewModeEnabled &&
          other.objectsSnapModeEnabled == objectsSnapModeEnabled &&
          other.currentStyle == currentStyle);

  @override
  int get hashCode => Object.hash(
    activeTool,
    toolLocked,
    Object.hashAllUnordered(selectedElementIds),
    Object.hashAllUnordered(selectedGroupIds),
    editingGroupId,
    editingElementId,
    viewModeEnabled,
    objectsSnapModeEnabled,
    currentStyle,
  );

  static bool _setEquals(Set<String> a, Set<String> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    return a.containsAll(b);
  }
}
