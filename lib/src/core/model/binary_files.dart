// BinaryFileData and BinaryFiles are immutable (final fields + unmodifiable maps).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:collection';

import 'json_utils.dart';

const Object _unset = Object();

/// Metadata and data URL payload for an embedded binary file in `Scene.files`.
class BinaryFileData {
  /// Creates a [BinaryFileData] entry.
  BinaryFileData({
    required this.id,
    required this.mimeType,
    required this.dataURL,
    this.created,
    this.lastRetrieved,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses a [BinaryFileData] entry from JSON.
  factory BinaryFileData.fromJson(
    Map<String, Object?> json, {
    String? fallbackId,
  }) {
    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key != 'id' &&
          entry.key != 'mimeType' &&
          entry.key != 'dataURL' &&
          entry.key != 'created' &&
          entry.key != 'lastRetrieved') {
        unknown[entry.key] = entry.value;
      }
    }

    final rawCreated = json['created'];
    final rawLastRetrieved = json['lastRetrieved'];

    return BinaryFileData(
      id: parseJsonNullableString(json['id']) ?? fallbackId ?? '',
      mimeType: parseJsonString(json['mimeType']),
      dataURL: parseJsonString(json['dataURL']),
      created: rawCreated is num ? rawCreated.toInt() : null,
      lastRetrieved: rawLastRetrieved is num ? rawLastRetrieved.toInt() : null,
      unknownProperties: unknown,
    );
  }

  /// Unique file identifier referenced by `ExcalidrawImageElement.fileId`.
  final String id;

  /// MIME type of the file (e.g. `'image/png'`, `'image/svg+xml'`).
  final String mimeType;

  /// Base64 or URL-encoded `data:` URI payload.
  final String dataURL;

  /// Creation timestamp in milliseconds since epoch, if present.
  final int? created;

  /// Last retrieval timestamp in milliseconds since epoch, if present.
  final int? lastRetrieved;

  /// Additional unrecognized fields preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Returns a copy of this [BinaryFileData] with the given fields replaced.
  BinaryFileData copyWith({
    String? id,
    String? mimeType,
    String? dataURL,
    Object? created = _unset,
    Object? lastRetrieved = _unset,
    Map<String, Object?>? unknownProperties,
  }) => BinaryFileData(
    id: id ?? this.id,
    mimeType: mimeType ?? this.mimeType,
    dataURL: dataURL ?? this.dataURL,
    created: identical(created, _unset) ? this.created : created as int?,
    lastRetrieved: identical(lastRetrieved, _unset)
        ? this.lastRetrieved
        : lastRetrieved as int?,
    unknownProperties: unknownProperties ?? this.unknownProperties,
  );

  /// Serializes this [BinaryFileData] to JSON.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'mimeType': mimeType,
      'id': id,
      'dataURL': dataURL,
      if (created != null) 'created': created,
      if (lastRetrieved != null) 'lastRetrieved': lastRetrieved,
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
      (other is BinaryFileData &&
          other.id == id &&
          other.mimeType == mimeType &&
          other.dataURL == dataURL &&
          other.created == created &&
          other.lastRetrieved == lastRetrieved &&
          deepEqualsJsonValue(other.unknownProperties, unknownProperties));

  @override
  int get hashCode => Object.hash(
    id,
    mimeType,
    dataURL,
    created,
    lastRetrieved,
    deepHashJsonValue(unknownProperties),
  );
}

/// Immutable collection of [BinaryFileData] entries keyed by `fileId`.
class BinaryFiles {
  /// Creates a [BinaryFiles] collection.
  BinaryFiles([
    Map<String, BinaryFileData> files = const <String, BinaryFileData>{},
  ]) : entries = UnmodifiableMapView<String, BinaryFileData>(
         Map<String, BinaryFileData>.from(files),
       );

  /// Creates an empty [BinaryFiles] collection.
  const BinaryFiles.empty() : entries = const <String, BinaryFileData>{};

  /// Parses [BinaryFiles] from the top-level `files` JSON map.
  factory BinaryFiles.fromJson(Map<String, Object?> json) {
    final parsed = <String, BinaryFileData>{};
    for (final entry in json.entries) {
      final value = entry.value;
      if (value is Map) {
        final file = BinaryFileData.fromJson(
          value.map((k, v) => MapEntry(k.toString(), v)),
          fallbackId: entry.key,
        );
        parsed[entry.key] = file;
      }
    }
    return BinaryFiles(parsed);
  }

  /// Unmodifiable map of `fileId` to [BinaryFileData].
  final Map<String, BinaryFileData> entries;

  /// Whether there are no files in this collection.
  bool get isEmpty => entries.isEmpty;

  /// Whether there is at least one file in this collection.
  bool get isNotEmpty => entries.isNotEmpty;

  /// Number of files stored in this collection.
  int get length => entries.length;

  /// All file identifiers.
  Iterable<String> get keys => entries.keys;

  /// All file entries.
  Iterable<BinaryFileData> get values => entries.values;

  /// Looks up a file by [fileId].
  BinaryFileData? operator [](String fileId) => entries[fileId];

  /// Whether [fileId] exists in this collection.
  bool containsKey(String fileId) => entries.containsKey(fileId);

  /// Returns a new [BinaryFiles] with [file] added or replaced.
  BinaryFiles withFile(BinaryFileData file) {
    final next = Map<String, BinaryFileData>.from(entries);
    next[file.id] = file;
    return BinaryFiles(next);
  }

  /// Returns a new [BinaryFiles] without [fileId].
  BinaryFiles withoutFile(String fileId) {
    if (!entries.containsKey(fileId)) {
      return this;
    }
    final next = Map<String, BinaryFileData>.from(entries)..remove(fileId);
    return BinaryFiles(next);
  }

  /// Serializes this [BinaryFiles] map to JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    for (final entry in entries.entries) entry.key: entry.value.toJson(),
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! BinaryFiles || other.entries.length != entries.length) {
      return false;
    }
    for (final entry in entries.entries) {
      if (other.entries[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAllUnordered(
    entries.entries.map((entry) => Object.hash(entry.key, entry.value)),
  );
}
