// Scene is immutable (final fields + unmodifiable lists/maps).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:convert';

import 'app_state.dart';
import 'binary_files.dart';
import 'excalidraw_element.dart';
import 'json_utils.dart';

/// Top-level Excalidraw document model (`elements`, `appState`, `files`).
class Scene {
  /// Creates a [Scene].
  Scene({
    this.type = 'excalidraw',
    this.version = 2,
    this.source = 'https://excalidraw.com',
    List<ExcalidrawElement> elements = const <ExcalidrawElement>[],
    AppState? appState,
    this.files = const BinaryFiles.empty(),
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : elements = List<ExcalidrawElement>.unmodifiable(elements),
       appState = appState ?? AppState(),
       unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses a [Scene] from a JSON map, tolerating missing or null fields.
  factory Scene.fromJson(Map<String, Object?> json) {
    final rawElements = json['elements'];
    final elements = <ExcalidrawElement>[
      if (rawElements is List)
        for (final item in rawElements)
          if (item is Map)
            ExcalidrawElement.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
    ];

    final rawAppState = json['appState'];
    final appState = rawAppState is Map
        ? AppState.fromJson(
            rawAppState.map((k, v) => MapEntry(k.toString(), v)),
          )
        : AppState();

    final rawFiles = json['files'];
    final files = rawFiles is Map
        ? BinaryFiles.fromJson(
            rawFiles.map((k, v) => MapEntry(k.toString(), v)),
          )
        : const BinaryFiles.empty();

    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (!knownKeys.contains(entry.key)) {
        unknown[entry.key] = entry.value;
      }
    }

    return Scene(
      type: parseJsonString(json['type'], fallback: 'excalidraw'),
      version: parseJsonInt(json['version'], fallback: 2),
      source: parseJsonString(
        json['source'],
        fallback: 'https://excalidraw.com',
      ),
      elements: elements,
      appState: appState,
      files: files,
      unknownProperties: unknown,
    );
  }

  /// Parses a [Scene] from a raw JSON string.
  ///
  /// Throws [FormatException] if [jsonString] is not valid JSON or its root
  /// value is not a JSON object.
  factory Scene.fromJsonString(String jsonString) {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map) {
      throw const FormatException(
        'Expected Excalidraw scene root to be a JSON object.',
      );
    }
    return Scene.fromJson(decoded.map((k, v) => MapEntry(k.toString(), v)));
  }

  /// JSON keys recognized at the top level of an `.excalidraw` document.
  static const Set<String> knownKeys = <String>{
    'type',
    'version',
    'source',
    'elements',
    'appState',
    'files',
  };

  /// Document type identifier (typically `'excalidraw'`).
  final String type;

  /// Document schema version (`2` for current Excalidraw format).
  final int version;

  /// Origin URL or application identifier that created the document.
  final String source;

  /// Ordered list of elements in the scene (including soft-deleted elements).
  final List<ExcalidrawElement> elements;

  /// Scene-level editor and view state.
  final AppState appState;

  /// Embedded binary files referenced by image elements.
  final BinaryFiles files;

  /// Additional unrecognized top-level document keys preserved for round-trip.
  final Map<String, Object?> unknownProperties;

  /// Elements that are not soft-deleted (`isDeleted == false`).
  List<ExcalidrawElement> get activeElements =>
      elements.where((element) => !element.isDeleted).toList();

  /// Elements that are both active (`!isDeleted`) and renderable.
  List<ExcalidrawElement> get renderableElements => elements
      .where((element) => !element.isDeleted && element.isRenderable)
      .toList();

  /// Returns a copy of this [Scene] with the given fields replaced.
  Scene copyWith({
    String? type,
    int? version,
    String? source,
    List<ExcalidrawElement>? elements,
    AppState? appState,
    BinaryFiles? files,
    Map<String, Object?>? unknownProperties,
  }) => Scene(
    type: type ?? this.type,
    version: version ?? this.version,
    source: source ?? this.source,
    elements: elements ?? this.elements,
    appState: appState ?? this.appState,
    files: files ?? this.files,
    unknownProperties: unknownProperties ?? this.unknownProperties,
  );

  /// Serializes this [Scene] to a JSON-compatible map.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'type': type,
      'version': version,
      'source': source,
      'elements': elements.map((element) => element.toJson()).toList(),
      'appState': appState.toJson(),
      'files': files.toJson(),
    };
    for (final entry in unknownProperties.entries) {
      result.putIfAbsent(
        entry.key,
        () => deepCopyMutableJsonValue(entry.value),
      );
    }
    return result;
  }

  /// Serializes this [Scene] to a JSON string.
  String toJsonString({bool pretty = false}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Scene &&
          other.type == type &&
          other.version == version &&
          other.source == source &&
          _elementListEquals(other.elements, elements) &&
          other.appState == appState &&
          other.files == files &&
          deepEqualsJsonValue(other.unknownProperties, unknownProperties));

  @override
  int get hashCode => Object.hash(
    type,
    version,
    source,
    Object.hashAll(elements),
    appState,
    files,
    deepHashJsonValue(unknownProperties),
  );

  static bool _elementListEquals(
    List<ExcalidrawElement> a,
    List<ExcalidrawElement> b,
  ) {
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
}
