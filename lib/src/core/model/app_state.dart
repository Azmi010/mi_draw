// AppState is immutable (final fields + unmodifiable unknownProperties map).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'json_utils.dart';

/// Canvas color theme in Excalidraw `appState`.
enum ExcalidrawTheme {
  light('light'),
  dark('dark');

  const ExcalidrawTheme(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses an [ExcalidrawTheme] from JSON, returning [fallback] if invalid.
  static ExcalidrawTheme fromJson(
    String? value, {
    ExcalidrawTheme fallback = ExcalidrawTheme.light,
  }) {
    for (final theme in ExcalidrawTheme.values) {
      if (theme.jsonValue == value) {
        return theme;
      }
    }
    return fallback;
  }
}

/// Minimal Excalidraw `appState` model for scene loading, viewing, and export.
///
/// Unrecognized fields in `appState` are preserved in [unknownProperties] for
/// lossless round-trip serialization.
class AppState {
  /// Creates an [AppState].
  AppState({
    this.viewBackgroundColor = '#ffffff',
    this.theme = ExcalidrawTheme.light,
    this.gridSize = 20,
    this.gridStep = 5,
    this.gridModeEnabled = false,
    this.scrollX = 0.0,
    this.scrollY = 0.0,
    this.zoom = 1.0,
    this.exportWithDarkMode = false,
    this.exportBackground = true,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses an [AppState] from JSON.
  factory AppState.fromJson(Map<String, Object?> json) {
    final rawZoom = json['zoom'];
    var zoom = 1.0;
    if (rawZoom is num) {
      zoom = rawZoom.toDouble();
    } else if (rawZoom is Map) {
      zoom = parseJsonDouble(rawZoom['value'], fallback: 1);
    }

    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (!knownKeys.contains(entry.key)) {
        unknown[entry.key] = entry.value;
      }
    }

    return AppState(
      viewBackgroundColor: parseJsonString(
        json['viewBackgroundColor'],
        fallback: '#ffffff',
      ),
      theme: ExcalidrawTheme.fromJson(parseJsonNullableString(json['theme'])),
      gridSize: parseJsonInt(json['gridSize'], fallback: 20),
      gridStep: parseJsonInt(json['gridStep'], fallback: 5),
      gridModeEnabled: parseJsonBool(json['gridModeEnabled'], fallback: false),
      scrollX: parseJsonDouble(json['scrollX']),
      scrollY: parseJsonDouble(json['scrollY']),
      zoom: zoom,
      exportWithDarkMode: parseJsonBool(
        json['exportWithDarkMode'],
        fallback: false,
      ),
      exportBackground: parseJsonBool(json['exportBackground'], fallback: true),
      unknownProperties: unknown,
    );
  }

  /// JSON keys recognized by [AppState].
  static const Set<String> knownKeys = <String>{
    'viewBackgroundColor',
    'theme',
    'gridSize',
    'gridStep',
    'gridModeEnabled',
    'scrollX',
    'scrollY',
    'zoom',
    'exportWithDarkMode',
    'exportBackground',
  };

  /// Canvas background color string.
  final String viewBackgroundColor;

  /// Editor/viewer color theme (`light` or `dark`).
  final ExcalidrawTheme theme;

  /// Grid cell size in scene units.
  final int gridSize;

  /// Number of minor steps per major grid line.
  final int gridStep;

  /// Whether the background grid is visible.
  final bool gridModeEnabled;

  /// Horizontal viewport scroll offset in scene units.
  final double scrollX;

  /// Vertical viewport scroll offset in scene units.
  final double scrollY;

  /// Current viewport zoom factor.
  final double zoom;

  /// Whether exports should invert/render in dark mode.
  final bool exportWithDarkMode;

  /// Whether exports should include the canvas background.
  final bool exportBackground;

  /// Additional unrecognized `appState` fields preserved for round-trip.
  final Map<String, Object?> unknownProperties;

  /// Returns a copy of this [AppState] with the given fields replaced.
  AppState copyWith({
    String? viewBackgroundColor,
    ExcalidrawTheme? theme,
    int? gridSize,
    int? gridStep,
    bool? gridModeEnabled,
    double? scrollX,
    double? scrollY,
    double? zoom,
    bool? exportWithDarkMode,
    bool? exportBackground,
    Map<String, Object?>? unknownProperties,
  }) => AppState(
    viewBackgroundColor: viewBackgroundColor ?? this.viewBackgroundColor,
    theme: theme ?? this.theme,
    gridSize: gridSize ?? this.gridSize,
    gridStep: gridStep ?? this.gridStep,
    gridModeEnabled: gridModeEnabled ?? this.gridModeEnabled,
    scrollX: scrollX ?? this.scrollX,
    scrollY: scrollY ?? this.scrollY,
    zoom: zoom ?? this.zoom,
    exportWithDarkMode: exportWithDarkMode ?? this.exportWithDarkMode,
    exportBackground: exportBackground ?? this.exportBackground,
    unknownProperties: unknownProperties ?? this.unknownProperties,
  );

  /// Serializes this [AppState] to JSON.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'viewBackgroundColor': viewBackgroundColor,
      'theme': theme.jsonValue,
      'gridSize': gridSize,
      'gridStep': gridStep,
      'gridModeEnabled': gridModeEnabled,
      'scrollX': scrollX,
      'scrollY': scrollY,
      'zoom': <String, Object?>{'value': zoom},
      'exportWithDarkMode': exportWithDarkMode,
      'exportBackground': exportBackground,
    };
    for (final entry in unknownProperties.entries) {
      result.putIfAbsent(
        entry.key,
        () => deepCopyMutableJsonValue(entry.value),
      );
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppState &&
          other.viewBackgroundColor == viewBackgroundColor &&
          other.theme == theme &&
          other.gridSize == gridSize &&
          other.gridStep == gridStep &&
          other.gridModeEnabled == gridModeEnabled &&
          other.scrollX == scrollX &&
          other.scrollY == scrollY &&
          other.zoom == zoom &&
          other.exportWithDarkMode == exportWithDarkMode &&
          other.exportBackground == exportBackground &&
          deepEqualsJsonValue(other.unknownProperties, unknownProperties));

  @override
  int get hashCode => Object.hash(
    viewBackgroundColor,
    theme,
    gridSize,
    gridStep,
    gridModeEnabled,
    scrollX,
    scrollY,
    zoom,
    exportWithDarkMode,
    exportBackground,
    deepHashJsonValue(unknownProperties),
  );
}
