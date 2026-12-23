// Library models are immutable (final fields + unmodifiable lists/maps).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:convert';
import 'dart:math' as math;

import '../model/excalidraw_element.dart';
import '../model/json_utils.dart';
import 'scene_restore.dart';

/// Publication status of an [ExcalidrawLibraryItem].
enum LibraryItemStatus {
  /// Item is published to a shared/public library.
  published('published'),

  /// Item is local/unpublished.
  unpublished('unpublished');

  const LibraryItemStatus(this.wireValue);

  /// JSON string representation used in `.excalidrawlib` files.
  final String wireValue;

  /// Parses a [LibraryItemStatus] from a JSON value, returning [fallback]
  /// if absent or unrecognized.
  static LibraryItemStatus fromWire(
    Object? value, {
    LibraryItemStatus fallback = LibraryItemStatus.unpublished,
  }) => switch (value) {
    'published' => LibraryItemStatus.published,
    'unpublished' => LibraryItemStatus.unpublished,
    _ => fallback,
  };
}

/// Immutable representation of a single item in an `.excalidrawlib` v2 file.
class ExcalidrawLibraryItem {
  /// Creates an [ExcalidrawLibraryItem].
  ExcalidrawLibraryItem({
    required this.id,
    required this.created,
    this.status = LibraryItemStatus.unpublished,
    this.name,
    List<ExcalidrawElement> elements = const <ExcalidrawElement>[],
    this.error,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : elements = List<ExcalidrawElement>.unmodifiable(elements),
       unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Known top-level JSON keys for a v2 library item.
  static const Set<String> knownKeys = <String>{
    'id',
    'status',
    'created',
    'name',
    'elements',
    'error',
  };

  /// Unique identifier of this library item.
  final String id;

  /// Publication status (`published` or `unpublished`).
  final LibraryItemStatus status;

  /// Creation timestamp in Unix epoch milliseconds.
  final int created;

  /// Optional human-readable name for the item.
  final String? name;

  /// Elements composing this reusable library item.
  final List<ExcalidrawElement> elements;

  /// Optional error message preserved from Excalidraw metadata.
  final String? error;

  /// Unknown JSON properties preserved verbatim for round-trip safety.
  final Map<String, Object?> unknownProperties;

  /// Returns a copy of this item with the specified fields replaced.
  ExcalidrawLibraryItem copyWith({
    String? id,
    LibraryItemStatus? status,
    int? created,
    String? name,
    bool clearName = false,
    List<ExcalidrawElement>? elements,
    String? error,
    bool clearError = false,
    Map<String, Object?>? unknownProperties,
  }) => ExcalidrawLibraryItem(
    id: id ?? this.id,
    status: status ?? this.status,
    created: created ?? this.created,
    name: clearName ? null : (name ?? this.name),
    elements: elements ?? this.elements,
    error: clearError ? null : (error ?? this.error),
    unknownProperties: unknownProperties ?? this.unknownProperties,
  );

  /// Serializes this library item to a JSON-compatible map.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{
      'id': id,
      'status': status.wireValue,
      'created': created,
      if (name != null) 'name': name,
      'elements': <Map<String, Object?>>[
        for (final element in elements) element.toJson(),
      ],
      if (error != null) 'error': error,
    };
    for (final entry in unknownProperties.entries) {
      if (!knownKeys.contains(entry.key)) {
        json[entry.key] = deepCopyMutableJsonValue(entry.value);
      }
    }
    return json;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ExcalidrawLibraryItem &&
        other.id == id &&
        other.status == status &&
        other.created == created &&
        other.name == name &&
        other.error == error &&
        other.elements.length == elements.length &&
        ExcalidrawLibrary._listEquals(other.elements, elements) &&
        deepEqualsJsonValue(other.unknownProperties, unknownProperties);
  }

  @override
  int get hashCode => Object.hash(
    id,
    status,
    created,
    name,
    error,
    Object.hashAll(elements),
    deepHashJsonValue(unknownProperties),
  );
}

/// Immutable representation of an Excalidraw `.excalidrawlib` file (v2).
///
/// Supports parsing both v2 (`libraryItems`) and legacy v1 (`library`)
/// files, normalizing legacy files to v2 matching Excalidraw `v0.18.1`
/// (`S0.13` #27) while preserving unknown properties and unknown element types.
class ExcalidrawLibrary {
  /// Creates an [ExcalidrawLibrary].
  ExcalidrawLibrary({
    this.type = libraryType,
    this.version = currentVersion,
    this.source = defaultSource,
    List<ExcalidrawLibraryItem> libraryItems = const <ExcalidrawLibraryItem>[],
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : libraryItems = List<ExcalidrawLibraryItem>.unmodifiable(libraryItems),
       unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses an [ExcalidrawLibrary] from a decoded JSON map.
  ///
  /// Throws a [FormatException] if `type` is not [libraryType] or if neither
  /// a valid `libraryItems` (v2) nor `library` (v1) array is present.
  factory ExcalidrawLibrary.fromJson(
    Map<String, Object?> json, {
    LibraryItemStatus defaultStatus = LibraryItemStatus.unpublished,
    int? nowMs,
    bool filterDeletedElements = true,
  }) {
    if (json['type'] != libraryType) {
      throw FormatException(
        'Invalid library type: expected "$libraryType", '
        'got "${json['type']}".',
      );
    }

    final rawVersion = parseJsonInt(json['version'], fallback: currentVersion);
    final source = parseJsonString(json['source'], fallback: defaultSource);
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    final rawV2 = json['libraryItems'];
    final rawV1 = json['library'];

    final items = <ExcalidrawLibraryItem>[];
    if (rawVersion == 1 || (rawV2 is! List && rawV1 is List)) {
      if (rawV1 is! List) {
        throw const FormatException(
          'Invalid v1 library payload: "library" must be a JSON array.',
        );
      }
      for (final entry in rawV1) {
        if (entry is! List) {
          continue;
        }
        final restored = _restoreItemElements(
          entry.cast<Object?>(),
          filterDeleted: filterDeletedElements,
        );
        if (restored.isEmpty) {
          continue;
        }
        items.add(
          ExcalidrawLibraryItem(
            id: _generateId(),
            status: defaultStatus,
            created: timestamp,
            elements: restored,
          ),
        );
      }
    } else if (rawV2 is List) {
      for (final entry in rawV2) {
        if (entry is! Map) {
          continue;
        }
        final map = entry.map((k, v) => MapEntry(k.toString(), v));
        final rawElements = map['elements'];
        if (rawElements is! List) {
          continue;
        }
        final restored = _restoreItemElements(
          rawElements.cast<Object?>(),
          filterDeleted: filterDeletedElements,
        );
        if (restored.isEmpty) {
          continue;
        }

        final rawId = map['id'];
        final id = (rawId is String && rawId.trim().isNotEmpty)
            ? rawId
            : _generateId();
        final status = LibraryItemStatus.fromWire(
          map['status'],
          fallback: defaultStatus,
        );
        final created = parseJsonInt(map['created'], fallback: timestamp);
        final name = parseJsonNullableString(map['name']);
        final error = parseJsonNullableString(map['error']);

        final itemUnknown = <String, Object?>{};
        for (final kv in map.entries) {
          if (!ExcalidrawLibraryItem.knownKeys.contains(kv.key)) {
            itemUnknown[kv.key] = kv.value;
          }
        }

        items.add(
          ExcalidrawLibraryItem(
            id: id,
            status: status,
            created: created,
            name: name,
            elements: restored,
            error: error,
            unknownProperties: itemUnknown,
          ),
        );
      }
    } else {
      throw const FormatException(
        'Invalid library payload: expected "libraryItems" (v2) or '
        '"library" (v1) JSON array.',
      );
    }

    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (!knownKeys.contains(entry.key)) {
        unknown[entry.key] = entry.value;
      }
    }

    return ExcalidrawLibrary(
      source: source,
      libraryItems: items,
      unknownProperties: unknown,
    );
  }

  /// Parses an [ExcalidrawLibrary] from a raw `.excalidrawlib` JSON string.
  ///
  /// Throws a [FormatException] if the JSON is invalid, the root is not an
  /// object, or the library structure is invalid.
  factory ExcalidrawLibrary.fromJsonString(
    String jsonString, {
    LibraryItemStatus defaultStatus = LibraryItemStatus.unpublished,
    int? nowMs,
    bool filterDeletedElements = true,
  }) {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map) {
      throw const FormatException(
        'Expected Excalidraw library root to be a JSON object.',
      );
    }
    return ExcalidrawLibrary.fromJson(
      decoded.map((k, v) => MapEntry(k.toString(), v)),
      defaultStatus: defaultStatus,
      nowMs: nowMs,
      filterDeletedElements: filterDeletedElements,
    );
  }

  /// Standard Excalidraw library format discriminator.
  static const String libraryType = 'excalidrawlib';

  /// Current Excalidraw library schema version (`VERSIONS.excalidrawLibrary`).
  static const int currentVersion = 2;

  /// Default `source` value emitted when serializing a library.
  static const String defaultSource = 'https://excalidraw.com';

  /// Known top-level JSON keys for `.excalidrawlib` documents (v1 and v2).
  static const Set<String> knownKeys = <String>{
    'type',
    'version',
    'source',
    'libraryItems',
    'library',
  };

  static const String _idAlphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';

  static final math.Random _random = math.Random();

  /// Document type discriminator (normally `'excalidrawlib'`).
  final String type;

  /// Schema version (normalized to [currentVersion] = `2` on parse).
  final int version;

  /// Source URL recorded in the library header.
  final String source;

  /// Ordered list of reusable library items.
  final List<ExcalidrawLibraryItem> libraryItems;

  /// Unknown top-level JSON properties preserved verbatim for round-trip.
  final Map<String, Object?> unknownProperties;

  /// Whether [libraryItems] is empty.
  bool get isEmpty => libraryItems.isEmpty;

  /// Whether [libraryItems] contains at least one item.
  bool get isNotEmpty => libraryItems.isNotEmpty;

  /// Number of items in [libraryItems].
  int get length => libraryItems.length;

  /// Attempts to parse [raw] as an `.excalidrawlib` JSON string.
  ///
  /// Returns `null` if [raw] is null, empty, invalid JSON, or not a valid
  /// Excalidraw library document.
  static ExcalidrawLibrary? tryParse(
    String? raw, {
    LibraryItemStatus defaultStatus = LibraryItemStatus.unpublished,
    int? nowMs,
    bool filterDeletedElements = true,
  }) {
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('{')) {
      return null;
    }
    try {
      return ExcalidrawLibrary.fromJsonString(
        trimmed,
        defaultStatus: defaultStatus,
        nowMs: nowMs,
        filterDeletedElements: filterDeletedElements,
      );
    } on Object {
      return null;
    }
  }

  /// Returns a copy of this library with the specified fields replaced.
  ExcalidrawLibrary copyWith({
    String? type,
    int? version,
    String? source,
    List<ExcalidrawLibraryItem>? libraryItems,
    Map<String, Object?>? unknownProperties,
  }) => ExcalidrawLibrary(
    type: type ?? this.type,
    version: version ?? this.version,
    source: source ?? this.source,
    libraryItems: libraryItems ?? this.libraryItems,
    unknownProperties: unknownProperties ?? this.unknownProperties,
  );

  /// Serializes this library to a v2 `.excalidrawlib` JSON map.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{
      'type': type,
      'version': version,
      'source': source,
      'libraryItems': <Map<String, Object?>>[
        for (final item in libraryItems) item.toJson(),
      ],
    };
    for (final entry in unknownProperties.entries) {
      if (!knownKeys.contains(entry.key)) {
        json[entry.key] = deepCopyMutableJsonValue(entry.value);
      }
    }
    return json;
  }

  /// Serializes this library to a v2 `.excalidrawlib` JSON string.
  String toJsonString({bool pretty = false}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());

  static List<ExcalidrawElement> _restoreItemElements(
    List<Object?> rawElements, {
    required bool filterDeleted,
  }) {
    final restored = SceneRestore.restoreElements(rawElements);
    if (!filterDeleted) {
      return restored;
    }
    return restored.where((element) => !element.isDeleted).toList();
  }

  static String _generateId({int length = 21}) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_idAlphabet[_random.nextInt(_idAlphabet.length)]);
    }
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ExcalidrawLibrary &&
        other.type == type &&
        other.version == version &&
        other.source == source &&
        other.libraryItems.length == libraryItems.length &&
        _listEquals(other.libraryItems, libraryItems) &&
        deepEqualsJsonValue(other.unknownProperties, unknownProperties);
  }

  @override
  int get hashCode => Object.hash(
    type,
    version,
    source,
    Object.hashAll(libraryItems),
    deepHashJsonValue(unknownProperties),
  );

  static bool _listEquals<T>(List<T> a, List<T> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}
