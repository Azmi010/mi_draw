import 'dart:convert';

import '../model/binary_files.dart';
import '../model/excalidraw_element.dart';
import '../model/special_elements.dart';
import 'scene_restore.dart';

/// Immutable representation of Excalidraw's `excalidraw/clipboard` payload.
///
/// Compatible with Excalidraw web's JSON clipboard format for copy/paste
/// across sessions and apps.
class ExcalidrawClipboardData {
  /// Creates an [ExcalidrawClipboardData] payload.
  ExcalidrawClipboardData({
    List<ExcalidrawElement> elements = const <ExcalidrawElement>[],
    BinaryFiles? files,
  }) : elements = List<ExcalidrawElement>.unmodifiable(elements),
       files = files ?? BinaryFiles();

  /// Builds a clipboard payload from [elements], including only the entries
  /// in [sceneFiles] referenced by [ExcalidrawImageElement]s.
  factory ExcalidrawClipboardData.fromElements(
    Iterable<ExcalidrawElement> elements, {
    BinaryFiles? sceneFiles,
  }) {
    final copiedElements = <ExcalidrawElement>[
      for (final element in elements)
        if (!element.isDeleted) element,
    ];
    final referencedFiles = <String, BinaryFileData>{};
    if (sceneFiles != null && sceneFiles.isNotEmpty) {
      for (final element in copiedElements) {
        if (element is ExcalidrawImageElement && element.fileId != null) {
          final file = sceneFiles[element.fileId!];
          if (file != null) {
            referencedFiles[file.id] = file;
          }
        }
      }
    }
    return ExcalidrawClipboardData(
      elements: copiedElements,
      files: referencedFiles.isEmpty
          ? BinaryFiles()
          : BinaryFiles(referencedFiles),
    );
  }

  /// Parses an [ExcalidrawClipboardData] from a decoded JSON map.
  ///
  /// Throws a [FormatException] if `type` is not [clipboardType] or `elements`
  /// is missing/invalid.
  factory ExcalidrawClipboardData.fromJson(Map<String, Object?> json) {
    if (json['type'] != clipboardType) {
      throw FormatException(
        'Invalid clipboard type: expected "$clipboardType", '
        'got "${json['type']}".',
      );
    }
    final rawElements = json['elements'];
    if (rawElements is! List) {
      throw const FormatException(
        'Invalid clipboard payload: "elements" must be a JSON array.',
      );
    }
    final restoredElements = SceneRestore.restoreElements(rawElements);

    final rawFiles = json['files'];
    var files = BinaryFiles();
    if (rawFiles is Map) {
      files = BinaryFiles.fromJson(
        rawFiles.map((key, value) => MapEntry(key.toString(), value)),
      );
    }

    return ExcalidrawClipboardData(elements: restoredElements, files: files);
  }

  /// Standard Excalidraw clipboard format discriminator.
  static const String clipboardType = 'excalidraw/clipboard';

  /// Elements carried by this clipboard payload.
  final List<ExcalidrawElement> elements;

  /// Embedded binary files referenced by image elements in [elements].
  final BinaryFiles files;

  /// Whether [elements] is empty.
  bool get isEmpty => elements.isEmpty;

  /// Whether [elements] contains at least one element.
  bool get isNotEmpty => elements.isNotEmpty;

  /// Attempts to parse [raw] as an `excalidraw/clipboard` JSON string.
  ///
  /// Returns `null` if [raw] is empty, not valid JSON, or not an
  /// `excalidraw/clipboard` payload.
  static ExcalidrawClipboardData? tryParse(String? raw) {
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('{')) {
      return null;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) {
        return null;
      }
      final map = decoded.map((key, value) => MapEntry(key.toString(), value));
      if (map['type'] != clipboardType) {
        return null;
      }
      return ExcalidrawClipboardData.fromJson(map);
    } on Object {
      return null;
    }
  }

  /// Serializes this payload to a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'type': clipboardType,
    'elements': <Map<String, Object?>>[
      for (final element in elements) element.toJson(),
    ],
    if (files.isNotEmpty) 'files': files.toJson(),
  };

  /// Serializes this payload to an `excalidraw/clipboard` JSON string.
  String toJsonString({bool pretty = false}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());
}
