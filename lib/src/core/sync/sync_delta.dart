import '../model/binary_files.dart';
import '../model/excalidraw_element.dart';
import '../model/json_utils.dart';

/// Operation kind for a single element inside a [MiDrawChange] sync delta.
enum MiDrawElementDeltaOp {
  /// Element was newly created or restored (`isDeleted: true -> false`).
  added,

  /// Element was modified while remaining active (`isDeleted: false`).
  updated,

  /// Element was soft-deleted (`isDeleted: false -> true`) or sent as a
  /// tombstone.
  removed,
}

/// Origin of a [MiDrawChange] emission.
enum MiDrawChangeSource {
  /// Direct local user mutation (drawing, dragging, styling, delete, paste).
  local,

  /// Local undo or redo operation (mints new version/versionNonce for peers).
  history,

  /// Remote change applied via reconciliation (must not echo outbound).
  remote,
}

/// Versioned post-mutation element delta ready for cross-client sync.
///
/// Unlike internal `ElementsChange` property deltas (which strip version
/// metadata for undo/redo), [MiDrawElementDelta] preserves `id`, `version`,
/// `versionNonce`, `isDeleted`, `index`, and the full serialized element.
class MiDrawElementDelta {
  /// Creates a [MiDrawElementDelta].
  const MiDrawElementDelta({
    required this.op,
    required this.id,
    required this.version,
    required this.versionNonce,
    required this.isDeleted,
    required this.element,
    this.index,
  });

  /// Creates a [MiDrawElementDelta] directly from [op] and [element], deriving
  /// header metadata from [element].
  factory MiDrawElementDelta.fromElement(
    MiDrawElementDeltaOp op,
    ExcalidrawElement element,
  ) => MiDrawElementDelta(
    op: op,
    id: element.id,
    version: element.version,
    versionNonce: element.versionNonce,
    isDeleted: element.isDeleted,
    index: element.index,
    element: element,
  );

  /// Parses and validates a [MiDrawElementDelta] from JSON.
  ///
  /// Throws a [FormatException] when required fields are missing or when header
  /// metadata (`id`, `version`, `versionNonce`, `isDeleted`, `index`) disagrees
  /// with the embedded `element` payload.
  factory MiDrawElementDelta.fromJson(Map<String, Object?> json) {
    final opRaw = json['op'];
    final op = _parseOp(opRaw);

    final rawElement = json['element'];
    if (rawElement is! Map) {
      throw const FormatException(
        'MiDrawElementDelta.element must be a JSON object.',
      );
    }
    final elementJson = rawElement.map((k, v) => MapEntry(k.toString(), v));
    final element = ExcalidrawElement.fromJson(elementJson);

    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException(
        'MiDrawElementDelta.id must be a non-empty string.',
      );
    }
    if (id != element.id) {
      throw FormatException(
        'MiDrawElementDelta header id "$id" does not match element.id '
        '"${element.id}".',
      );
    }

    final version = json['version'];
    if (version is! int) {
      throw const FormatException(
        'MiDrawElementDelta.version must be an integer.',
      );
    }
    if (version != element.version) {
      throw FormatException(
        'MiDrawElementDelta header version $version does not match '
        'element.version ${element.version}.',
      );
    }

    final versionNonce = json['versionNonce'];
    if (versionNonce is! int) {
      throw const FormatException(
        'MiDrawElementDelta.versionNonce must be an integer.',
      );
    }
    if (versionNonce != element.versionNonce) {
      throw FormatException(
        'MiDrawElementDelta header versionNonce $versionNonce does not match '
        'element.versionNonce ${element.versionNonce}.',
      );
    }

    final isDeleted = json['isDeleted'];
    if (isDeleted is! bool) {
      throw const FormatException(
        'MiDrawElementDelta.isDeleted must be a boolean.',
      );
    }
    if (isDeleted != element.isDeleted) {
      throw FormatException(
        'MiDrawElementDelta header isDeleted $isDeleted does not match '
        'element.isDeleted ${element.isDeleted}.',
      );
    }

    final index = json['index'];
    if (index != null && index is! String) {
      throw const FormatException(
        'MiDrawElementDelta.index must be a string or null.',
      );
    }
    if (index != element.index) {
      throw FormatException(
        'MiDrawElementDelta header index "$index" does not match '
        'element.index "${element.index}".',
      );
    }

    return MiDrawElementDelta(
      op: op,
      id: id,
      version: version,
      versionNonce: versionNonce,
      isDeleted: isDeleted,
      index: index as String?,
      element: element,
    );
  }

  /// Delta operation classification.
  final MiDrawElementDeltaOp op;

  /// Stable element identifier (matches [ExcalidrawElement.id]).
  final String id;

  /// Monotonic element version (matches [ExcalidrawElement.version]).
  final int version;

  /// 31-bit non-negative tie-break nonce (matches
  /// [ExcalidrawElement.versionNonce]).
  final int versionNonce;

  /// Soft-delete tombstone flag (matches [ExcalidrawElement.isDeleted]).
  final bool isDeleted;

  /// Optional base-62 fractional z-order key (matches
  /// [ExcalidrawElement.index]).
  final String? index;

  /// Full post-mutation element snapshot.
  final ExcalidrawElement element;

  /// Serializes this delta to a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'op': op.name,
    'id': id,
    'version': version,
    'versionNonce': versionNonce,
    'isDeleted': isDeleted,
    'index': index,
    'element': element.toJson(),
  };

  static MiDrawElementDeltaOp _parseOp(Object? raw) {
    if (raw is String) {
      for (final value in MiDrawElementDeltaOp.values) {
        if (value.name == raw) {
          return value;
        }
      }
    }
    throw FormatException('Invalid MiDrawElementDelta.op: $raw.');
  }
}

/// Top-level synchronization delta envelope emitted by `MiDrawController` and
/// `MiDrawCanvas`.
class MiDrawChange {
  /// Creates a [MiDrawChange] envelope.
  MiDrawChange({
    required this.source,
    required this.timestamp,
    required this.isCommitted,
    required List<MiDrawElementDelta> deltas,
    List<ExcalidrawElement>? snapshotElements,
    Map<String, BinaryFileData>? files,
    this.type = formatType,
    this.schemaVersion = currentSchemaVersion,
  }) : deltas = List<MiDrawElementDelta>.unmodifiable(deltas),
       snapshotElements = snapshotElements == null
           ? null
           : List<ExcalidrawElement>.unmodifiable(snapshotElements),
       files = files == null
           ? null
           : Map<String, BinaryFileData>.unmodifiable(files);

  /// Parses a [MiDrawChange] envelope from JSON.
  factory MiDrawChange.fromJson(Map<String, Object?> json) {
    final type = json['type'];
    if (type != formatType) {
      throw FormatException(
        'Invalid MiDrawChange.type: expected "$formatType", got "$type".',
      );
    }

    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int) {
      throw const FormatException(
        'MiDrawChange.schemaVersion must be an integer.',
      );
    }

    final source = _parseSource(json['source']);

    final timestamp = json['timestamp'];
    if (timestamp is! int) {
      throw const FormatException('MiDrawChange.timestamp must be an integer.');
    }

    final isCommitted = json['isCommitted'];
    if (isCommitted is! bool) {
      throw const FormatException(
        'MiDrawChange.isCommitted must be a boolean.',
      );
    }

    final rawDeltas = json['deltas'];
    if (rawDeltas is! List) {
      throw const FormatException('MiDrawChange.deltas must be a JSON array.');
    }
    final deltas = <MiDrawElementDelta>[
      for (final item in rawDeltas)
        if (item is Map)
          MiDrawElementDelta.fromJson(
            item.map((k, v) => MapEntry(k.toString(), v)),
          )
        else
          throw const FormatException(
            'Each item in MiDrawChange.deltas must be a JSON object.',
          ),
    ];

    List<ExcalidrawElement>? snapshotElements;
    final rawElements = json['elements'];
    if (rawElements != null) {
      if (rawElements is! List) {
        throw const FormatException(
          'MiDrawChange.elements must be a JSON array when present.',
        );
      }
      snapshotElements = <ExcalidrawElement>[
        for (final item in rawElements)
          if (item is Map)
            ExcalidrawElement.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            )
          else
            throw const FormatException(
              'Each item in MiDrawChange.elements must be a JSON object.',
            ),
      ];
    }

    Map<String, BinaryFileData>? files;
    final rawFiles = json['files'];
    if (rawFiles != null) {
      if (rawFiles is! Map) {
        throw const FormatException(
          'MiDrawChange.files must be a JSON object when present.',
        );
      }
      files = <String, BinaryFileData>{
        for (final entry in rawFiles.entries)
          entry.key.toString(): entry.value is Map
              ? BinaryFileData.fromJson(
                  (entry.value as Map).map((k, v) => MapEntry(k.toString(), v)),
                )
              : throw const FormatException(
                  'Each entry in MiDrawChange.files must be a JSON object.',
                ),
      };
    }

    return MiDrawChange(
      schemaVersion: schemaVersion,
      source: source,
      timestamp: timestamp,
      isCommitted: isCommitted,
      deltas: deltas,
      snapshotElements: snapshotElements,
      files: files,
    );
  }

  /// Envelope type identifier.
  static const String formatType = 'mi_draw/delta';

  /// Current delta envelope schema version.
  static const int currentSchemaVersion = 1;

  /// Format type string (always [formatType]).
  final String type;

  /// Schema version of this envelope.
  final int schemaVersion;

  /// Origin of this change batch.
  final MiDrawChangeSource source;

  /// Informational epoch-millisecond timestamp when this batch was emitted.
  final int timestamp;

  /// Whether this batch represents a committed state (`true`) or an
  /// intermediate interactive frame (`false`).
  final bool isCommitted;

  /// Coalesced per-element deltas (at most one entry per `id`).
  final List<MiDrawElementDelta> deltas;

  /// Optional full scene element snapshot accompanying [deltas].
  final List<ExcalidrawElement>? snapshotElements;

  /// Optional binary file additions/updates referenced by image elements.
  final Map<String, BinaryFileData>? files;

  /// Whether this change carries no element deltas and no file updates.
  bool get isEmpty => deltas.isEmpty && (files == null || files!.isEmpty);

  /// Whether at least one element delta or file update is present.
  bool get isNotEmpty => !isEmpty;

  /// Serializes this envelope to a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'schemaVersion': schemaVersion,
    'source': source.name,
    'timestamp': timestamp,
    'isCommitted': isCommitted,
    'deltas': <Map<String, Object?>>[
      for (final delta in deltas) delta.toJson(),
    ],
    if (snapshotElements != null)
      'elements': <Map<String, Object?>>[
        for (final element in snapshotElements!) element.toJson(),
      ],
    if (files != null)
      'files': <String, Map<String, Object?>>{
        for (final entry in files!.entries) entry.key: entry.value.toJson(),
      },
  };

  static MiDrawChangeSource _parseSource(Object? raw) {
    if (raw is String) {
      for (final value in MiDrawChangeSource.values) {
        if (value.name == raw) {
          return value;
        }
      }
    }
    throw FormatException('Invalid MiDrawChange.source: $raw.');
  }
}

/// Computes versioned post-mutation [MiDrawElementDelta] entries between
/// [previous] and [next] element maps keyed by element `id`.
List<MiDrawElementDelta> computeSyncElementDeltas(
  Map<String, ExcalidrawElement> previous,
  Map<String, ExcalidrawElement> next,
) {
  final deltas = <MiDrawElementDelta>[];

  for (final prevEntry in previous.entries) {
    final id = prevEntry.key;
    final prevEl = prevEntry.value;
    if (!next.containsKey(id) && !prevEl.isDeleted) {
      final tombstone = prevEl.copyWithVersion(
        version: prevEl.version + 1,
        isDeleted: true,
      );
      deltas.add(
        MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.removed, tombstone),
      );
    }
  }

  for (final nextEntry in next.entries) {
    final id = nextEntry.key;
    final nextEl = nextEntry.value;
    final prevEl = previous[id];

    if (prevEl == null) {
      deltas.add(
        MiDrawElementDelta.fromElement(
          nextEl.isDeleted
              ? MiDrawElementDeltaOp.removed
              : MiDrawElementDeltaOp.added,
          nextEl,
        ),
      );
      continue;
    }

    if (prevEl.isDeleted != nextEl.isDeleted) {
      deltas.add(
        MiDrawElementDelta.fromElement(
          nextEl.isDeleted
              ? MiDrawElementDeltaOp.removed
              : MiDrawElementDeltaOp.added,
          nextEl,
        ),
      );
      continue;
    }

    if (prevEl.versionNonce != nextEl.versionNonce ||
        prevEl.version != nextEl.version) {
      deltas.add(
        MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.updated, nextEl),
      );
    }
  }

  return deltas;
}

/// Computes added or updated [BinaryFileData] entries between [previous] and
/// [next] maps keyed by `fileId`.
Map<String, BinaryFileData> computeSyncFileDeltas(
  Map<String, BinaryFileData> previous,
  Map<String, BinaryFileData> next,
) {
  final changed = <String, BinaryFileData>{};
  for (final entry in next.entries) {
    final prev = previous[entry.key];
    if (prev == null ||
        prev.dataURL != entry.value.dataURL ||
        prev.mimeType != entry.value.mimeType ||
        prev.lastRetrieved != entry.value.lastRetrieved ||
        !deepEqualsJsonValue(prev.toJson(), entry.value.toJson())) {
      changed[entry.key] = entry.value;
    }
  }
  return changed;
}
