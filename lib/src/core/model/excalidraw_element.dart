// All element classes in this file are immutable (final fields + unmodifiable collections).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';
import 'element_value_objects.dart';
import 'json_utils.dart';
import 'linear_elements.dart';
import 'opaque_element.dart';
import 'shape_elements.dart';
import 'special_elements.dart';

/// Sentinel used in `copyWith` to distinguish an omitted argument from `null`.
const Object elementFieldUnset = Object();

/// Parsed common fields shared by all Excalidraw v2 elements.
///
/// Subtypes use [ExcalidrawElementBaseData.fromJson] to extract common
/// properties and capture unrecognized keys in [unknownProperties] without
/// duplicating parsing logic.
class ExcalidrawElementBaseData {
  /// Creates a container of common Excalidraw element properties.
  ExcalidrawElementBaseData({
    required this.id,
    required this.rawType,
    this.x = 0.0,
    this.y = 0.0,
    this.width = 0.0,
    this.height = 0.0,
    this.angle = 0.0,
    this.strokeColor = '#1e1e1e',
    this.backgroundColor = 'transparent',
    this.fillStyle = FillStyle.solid,
    this.strokeWidth = 2.0,
    this.strokeStyle = StrokeStyle.solid,
    this.roughness = 1.0,
    this.opacity = 100,
    List<String> groupIds = const <String>[],
    this.frameId,
    this.index,
    this.roundness,
    this.seed = 1,
    this.version = 1,
    this.versionNonce = 0,
    this.isDeleted = false,
    List<BoundElement>? boundElements,
    this.updated = 0,
    this.link,
    this.locked = false,
    Map<String, Object?>? customData,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : type = ExcalidrawElementType.fromJson(rawType),
       groupIds = List<String>.unmodifiable(groupIds),
       boundElements = boundElements == null
           ? null
           : List<BoundElement>.unmodifiable(boundElements),
       customData = customData == null ? null : deepFreezeJsonMap(customData),
       unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses common properties from [json].
  ///
  /// Keys in [ExcalidrawElement.knownBaseKeys] and [extraKnownKeys] are
  /// excluded from [unknownProperties].
  factory ExcalidrawElementBaseData.fromJson(
    Map<String, Object?> json, {
    Set<String> extraKnownKeys = const <String>{},
  }) {
    final rawGroupIds = json['groupIds'];
    final groupIds = <String>[
      if (rawGroupIds is List)
        for (final item in rawGroupIds)
          if (item is String) item,
    ];

    final rawRoundness = json['roundness'];
    Roundness? roundness;
    if (rawRoundness is Map) {
      roundness = Roundness.fromJson(
        rawRoundness.map((key, value) => MapEntry(key.toString(), value)),
      );
    }

    final rawBoundElements = json['boundElements'];
    List<BoundElement>? boundElements;
    if (rawBoundElements is List) {
      boundElements = <BoundElement>[
        for (final item in rawBoundElements)
          if (item is Map)
            BoundElement.fromJson(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ),
      ];
    }

    final rawCustomData = json['customData'];
    Map<String, Object?>? customData;
    if (rawCustomData is Map) {
      customData = rawCustomData.map(
        (key, value) => MapEntry(key.toString(), value),
      );
    }

    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (!ExcalidrawElement.knownBaseKeys.contains(entry.key) &&
          !extraKnownKeys.contains(entry.key)) {
        unknown[entry.key] = entry.value;
      }
    }

    return ExcalidrawElementBaseData(
      id: parseJsonString(json['id']),
      rawType: parseJsonString(json['type'], fallback: 'unknown'),
      x: parseJsonDouble(json['x']),
      y: parseJsonDouble(json['y']),
      width: parseJsonDouble(json['width']),
      height: parseJsonDouble(json['height']),
      angle: parseJsonDouble(json['angle']),
      strokeColor: parseJsonString(json['strokeColor'], fallback: '#1e1e1e'),
      backgroundColor: parseJsonString(
        json['backgroundColor'],
        fallback: 'transparent',
      ),
      fillStyle: FillStyle.fromJson(parseJsonNullableString(json['fillStyle'])),
      strokeWidth: parseJsonDouble(json['strokeWidth'], fallback: 2),
      strokeStyle: StrokeStyle.fromJson(
        parseJsonNullableString(json['strokeStyle']),
      ),
      roughness: parseJsonDouble(json['roughness'], fallback: 1),
      opacity: parseJsonInt(json['opacity'], fallback: 100),
      groupIds: groupIds,
      frameId: parseJsonNullableString(json['frameId']),
      index: parseJsonNullableString(json['index']),
      roundness: roundness,
      seed: parseJsonInt(json['seed'], fallback: 1),
      version: parseJsonInt(json['version'], fallback: 1),
      versionNonce: parseJsonInt(json['versionNonce']),
      isDeleted: parseJsonBool(json['isDeleted'], fallback: false),
      boundElements: boundElements,
      updated: parseJsonInt(json['updated']),
      link: parseJsonNullableString(json['link']),
      locked: parseJsonBool(json['locked'], fallback: false),
      customData: customData,
      unknownProperties: unknown,
    );
  }

  final String id;
  final ExcalidrawElementType type;
  final String rawType;
  final double x;
  final double y;
  final double width;
  final double height;
  final double angle;
  final String strokeColor;
  final String backgroundColor;
  final FillStyle fillStyle;
  final double strokeWidth;
  final StrokeStyle strokeStyle;
  final double roughness;
  final int opacity;
  final List<String> groupIds;
  final String? frameId;
  final String? index;
  final Roundness? roundness;
  final int seed;
  final int version;
  final int versionNonce;
  final bool isDeleted;
  final List<BoundElement>? boundElements;
  final int updated;
  final String? link;
  final bool locked;
  final Map<String, Object?>? customData;
  final Map<String, Object?> unknownProperties;
}

/// Base class for all Excalidraw elements in schema v2.
///
/// Preserves both standard Excalidraw v2 properties and any unrecognized
/// top-level fields in [unknownProperties] for lossless round-trip serialization.
abstract class ExcalidrawElement {
  /// Creates an [ExcalidrawElement] with all common Excalidraw properties.
  ExcalidrawElement({
    required this.id,
    required this.rawType,
    this.x = 0.0,
    this.y = 0.0,
    this.width = 0.0,
    this.height = 0.0,
    this.angle = 0.0,
    this.strokeColor = '#1e1e1e',
    this.backgroundColor = 'transparent',
    this.fillStyle = FillStyle.solid,
    this.strokeWidth = 2.0,
    this.strokeStyle = StrokeStyle.solid,
    this.roughness = 1.0,
    this.opacity = 100,
    List<String> groupIds = const <String>[],
    this.frameId,
    this.index,
    this.roundness,
    this.seed = 1,
    this.version = 1,
    this.versionNonce = 0,
    this.isDeleted = false,
    List<BoundElement>? boundElements,
    this.updated = 0,
    this.link,
    this.locked = false,
    Map<String, Object?>? customData,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : type = ExcalidrawElementType.fromJson(rawType),
       groupIds = List<String>.unmodifiable(groupIds),
       boundElements = boundElements == null
           ? null
           : List<BoundElement>.unmodifiable(boundElements),
       customData = customData == null ? null : deepFreezeJsonMap(customData),
       unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Creates an [ExcalidrawElement] from pre-parsed [ExcalidrawElementBaseData].
  ExcalidrawElement.fromBaseData(ExcalidrawElementBaseData data)
    : id = data.id,
      type = data.type,
      rawType = data.rawType,
      x = data.x,
      y = data.y,
      width = data.width,
      height = data.height,
      angle = data.angle,
      strokeColor = data.strokeColor,
      backgroundColor = data.backgroundColor,
      fillStyle = data.fillStyle,
      strokeWidth = data.strokeWidth,
      strokeStyle = data.strokeStyle,
      roughness = data.roughness,
      opacity = data.opacity,
      groupIds = data.groupIds,
      frameId = data.frameId,
      index = data.index,
      roundness = data.roundness,
      seed = data.seed,
      version = data.version,
      versionNonce = data.versionNonce,
      isDeleted = data.isDeleted,
      boundElements = data.boundElements,
      updated = data.updated,
      link = data.link,
      locked = data.locked,
      customData = data.customData,
      unknownProperties = data.unknownProperties;

  /// Parses an [ExcalidrawElement] subtype from [json] based on `type`.
  factory ExcalidrawElement.fromJson(Map<String, Object?> json) {
    final type = ExcalidrawElementType.fromJson(
      parseJsonNullableString(json['type']),
    );
    switch (type) {
      case ExcalidrawElementType.rectangle:
        return ExcalidrawRectangleElement.fromJson(json);
      case ExcalidrawElementType.ellipse:
        return ExcalidrawEllipseElement.fromJson(json);
      case ExcalidrawElementType.diamond:
        return ExcalidrawDiamondElement.fromJson(json);
      case ExcalidrawElementType.line:
        return ExcalidrawLineElement.fromJson(json);
      case ExcalidrawElementType.arrow:
        return ExcalidrawArrowElement.fromJson(json);
      case ExcalidrawElementType.freedraw:
        return ExcalidrawFreedrawElement.fromJson(json);
      case ExcalidrawElementType.text:
        return ExcalidrawTextElement.fromJson(json);
      case ExcalidrawElementType.image:
        return ExcalidrawImageElement.fromJson(json);
      case ExcalidrawElementType.frame:
        return ExcalidrawFrameElement.fromJson(json);
      case ExcalidrawElementType.magicframe:
      case ExcalidrawElementType.embeddable:
      case ExcalidrawElementType.iframe:
      case ExcalidrawElementType.unknown:
        return ExcalidrawOpaqueElement.fromJson(json);
    }
  }

  /// Top-level JSON keys recognized by the base Excalidraw element schema.
  static const Set<String> knownBaseKeys = <String>{
    'id',
    'type',
    'x',
    'y',
    'width',
    'height',
    'angle',
    'strokeColor',
    'backgroundColor',
    'fillStyle',
    'strokeWidth',
    'strokeStyle',
    'roughness',
    'opacity',
    'groupIds',
    'frameId',
    'index',
    'roundness',
    'seed',
    'version',
    'versionNonce',
    'isDeleted',
    'boundElements',
    'updated',
    'link',
    'locked',
    'customData',
  };

  /// Unique element identifier.
  final String id;

  /// Parsed [ExcalidrawElementType] enum value.
  final ExcalidrawElementType type;

  /// Raw `type` string from JSON, preserved for unknown/future element types.
  final String rawType;

  /// X coordinate of the element origin in scene space.
  final double x;

  /// Y coordinate of the element origin in scene space.
  final double y;

  /// Element width in scene units.
  final double width;

  /// Element height in scene units.
  final double height;

  /// Rotation angle in radians around the element center.
  final double angle;

  /// Stroke color CSS/hex string.
  final String strokeColor;

  /// Fill color CSS/hex string (or `'transparent'`).
  final String backgroundColor;

  /// Fill pattern style.
  final FillStyle fillStyle;

  /// Stroke thickness in scene units.
  final double strokeWidth;

  /// Stroke dash style.
  final StrokeStyle strokeStyle;

  /// Sketch roughness factor (0 = crisp, 1 = artist, 2 = cartoonist).
  final double roughness;

  /// Opacity in `[0, 100]`.
  final int opacity;

  /// Ordered list of group IDs containing this element.
  final List<String> groupIds;

  /// Identifier of the enclosing frame element, if any.
  final String? frameId;

  /// Fractional index string for z-ordering.
  final String? index;

  /// Corner roundness configuration, or `null` for sharp corners.
  final Roundness? roundness;

  /// Deterministic PRNG seed for rough/sketch rendering.
  final int seed;

  /// Monotonically increasing version counter for reconciliation.
  final int version;

  /// Random tie-breaker nonce for reconciliation.
  final int versionNonce;

  /// Whether this element is soft-deleted.
  final bool isDeleted;

  /// References to bound arrows or container text elements.
  final List<BoundElement>? boundElements;

  /// Last update timestamp in milliseconds since epoch.
  final int updated;

  /// Optional hyperlink attached to the element.
  final String? link;

  /// Whether editing/moving this element is locked.
  final bool locked;

  /// Optional host-defined custom metadata map.
  final Map<String, Object?>? customData;

  /// Unrecognized top-level properties preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Whether this element should be rendered on the canvas.
  ///
  /// Returns `false` for opaque unrendered elements (`embeddable`, `iframe`,
  /// `magicframe`, and unknown future element types).
  bool get isRenderable => true;

  /// Creates a copy of the common base fields with optional overrides.
  ExcalidrawElementBaseData copyBaseData({
    String? id,
    String? rawType,
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
    String? strokeColor,
    String? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    double? roughness,
    int? opacity,
    List<String>? groupIds,
    Object? frameId = elementFieldUnset,
    Object? index = elementFieldUnset,
    Object? roundness = elementFieldUnset,
    int? seed,
    int? version,
    int? versionNonce,
    bool? isDeleted,
    Object? boundElements = elementFieldUnset,
    int? updated,
    Object? link = elementFieldUnset,
    bool? locked,
    Object? customData = elementFieldUnset,
    Map<String, Object?>? unknownProperties,
  }) => ExcalidrawElementBaseData(
    id: id ?? this.id,
    rawType: rawType ?? this.rawType,
    x: x ?? this.x,
    y: y ?? this.y,
    width: width ?? this.width,
    height: height ?? this.height,
    angle: angle ?? this.angle,
    strokeColor: strokeColor ?? this.strokeColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    fillStyle: fillStyle ?? this.fillStyle,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    strokeStyle: strokeStyle ?? this.strokeStyle,
    roughness: roughness ?? this.roughness,
    opacity: opacity ?? this.opacity,
    groupIds: groupIds ?? this.groupIds,
    frameId: identical(frameId, elementFieldUnset)
        ? this.frameId
        : frameId as String?,
    index: identical(index, elementFieldUnset) ? this.index : index as String?,
    roundness: identical(roundness, elementFieldUnset)
        ? this.roundness
        : roundness as Roundness?,
    seed: seed ?? this.seed,
    version: version ?? this.version,
    versionNonce: versionNonce ?? this.versionNonce,
    isDeleted: isDeleted ?? this.isDeleted,
    boundElements: identical(boundElements, elementFieldUnset)
        ? this.boundElements
        : boundElements as List<BoundElement>?,
    updated: updated ?? this.updated,
    link: identical(link, elementFieldUnset) ? this.link : link as String?,
    locked: locked ?? this.locked,
    customData: identical(customData, elementFieldUnset)
        ? this.customData
        : customData as Map<String, Object?>?,
    unknownProperties: unknownProperties ?? this.unknownProperties,
  );

  /// Returns a copy of this element with updated version/sync metadata.
  ExcalidrawElement copyWithVersion({
    int? version,
    int? versionNonce,
    int? updated,
    bool? isDeleted,
  });

  /// Returns a copy of this element with updated scene position ([x], [y]).
  ExcalidrawElement copyWithPosition({double? x, double? y});

  /// Returns a copy of this element with updated [groupIds].
  ExcalidrawElement copyWithGroupIds(List<String> groupIds);

  /// Returns a copy of this element with updated fractional [index].
  ExcalidrawElement copyWithIndex(String? index);

  /// Returns a copy of this element with updated geometry ([x], [y], [width],
  /// [height], [angle]).
  ExcalidrawElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  });

  /// Returns a copy of this element with updated styling properties.
  ExcalidrawElement copyWithStyle({
    String? strokeColor,
    String? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    double? roughness,
    int? opacity,
    Object? roundness = elementFieldUnset,
  });

  /// Returns a duplicated copy of this element with a fresh [id], [seed],
  /// [index], translated position ([x], [y]), and reset sync metadata.
  ExcalidrawElement duplicateWith({
    required String id,
    required double x,
    required double y,
    required int seed,
    required int version,
    required int versionNonce,
    required int updated,
    String? index,
  });

  /// Serializes this element to a JSON-compatible map.
  Map<String, Object?> toJson();

  /// Serializes all common base properties and [unknownProperties] to JSON.
  Map<String, Object?> toBaseJson() {
    final result = <String, Object?>{
      'id': id,
      'type': rawType,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'angle': angle,
      'strokeColor': strokeColor,
      'backgroundColor': backgroundColor,
      'fillStyle': fillStyle.jsonValue,
      'strokeWidth': strokeWidth,
      'strokeStyle': strokeStyle.jsonValue,
      'roughness': roughness,
      'opacity': opacity,
      'groupIds': List<String>.from(groupIds),
      'frameId': frameId,
      'index': index,
      'roundness': roundness?.toJson(),
      'seed': seed,
      'version': version,
      'versionNonce': versionNonce,
      'isDeleted': isDeleted,
      'boundElements': boundElements?.map((item) => item.toJson()).toList(),
      'updated': updated,
      'link': link,
      'locked': locked,
      if (customData != null)
        'customData': deepCopyMutableJsonValue(customData),
    };
    for (final entry in unknownProperties.entries) {
      result.putIfAbsent(
        entry.key,
        () => deepCopyMutableJsonValue(entry.value),
      );
    }
    return result;
  }

  /// Checks equality on all common base properties.
  bool baseEquals(ExcalidrawElement other) =>
      other.id == id &&
      other.type == type &&
      other.rawType == rawType &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.angle == angle &&
      other.strokeColor == strokeColor &&
      other.backgroundColor == backgroundColor &&
      other.fillStyle == fillStyle &&
      other.strokeWidth == strokeWidth &&
      other.strokeStyle == strokeStyle &&
      other.roughness == roughness &&
      other.opacity == opacity &&
      _listEquals(other.groupIds, groupIds) &&
      other.frameId == frameId &&
      other.index == index &&
      other.roundness == roundness &&
      other.seed == seed &&
      other.version == version &&
      other.versionNonce == versionNonce &&
      other.isDeleted == isDeleted &&
      _nullableListEquals(other.boundElements, boundElements) &&
      other.updated == updated &&
      other.link == link &&
      other.locked == locked &&
      deepEqualsJsonValue(other.customData, customData) &&
      deepEqualsJsonValue(other.unknownProperties, unknownProperties);

  /// Computes hash code for all common base properties.
  int get baseHashCode => Object.hashAll(<Object?>[
    id,
    type,
    rawType,
    x,
    y,
    width,
    height,
    angle,
    strokeColor,
    backgroundColor,
    fillStyle,
    strokeWidth,
    strokeStyle,
    roughness,
    opacity,
    Object.hashAll(groupIds),
    frameId,
    index,
    roundness,
    seed,
    version,
    versionNonce,
    isDeleted,
    if (boundElements == null) null else Object.hashAll(boundElements!),
    updated,
    link,
    locked,
    deepHashJsonValue(customData),
    deepHashJsonValue(unknownProperties),
  ]);

  static bool _listEquals<T>(List<T> a, List<T> b) {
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

  static bool _nullableListEquals<T>(List<T>? a, List<T>? b) {
    if (identical(a, b)) {
      return true;
    }
    if (a == null || b == null) {
      return a == b;
    }
    return _listEquals(a, b);
  }
}

/// Concrete [ExcalidrawElement] holding common base properties and any
/// unrecognized fields in [unknownProperties].
class RawExcalidrawElement extends ExcalidrawElement {
  /// Creates a [RawExcalidrawElement].
  RawExcalidrawElement({
    required super.id,
    required super.rawType,
    super.x,
    super.y,
    super.width,
    super.height,
    super.angle,
    super.strokeColor,
    super.backgroundColor,
    super.fillStyle,
    super.strokeWidth,
    super.strokeStyle,
    super.roughness,
    super.opacity,
    super.groupIds,
    super.frameId,
    super.index,
    super.roundness,
    super.seed,
    super.version,
    super.versionNonce,
    super.isDeleted,
    super.boundElements,
    super.updated,
    super.link,
    super.locked,
    super.customData,
    super.unknownProperties,
  });

  RawExcalidrawElement._fromBaseData(super.data) : super.fromBaseData();

  /// Parses a [RawExcalidrawElement] from a JSON map.
  factory RawExcalidrawElement.fromJson(Map<String, Object?> json) =>
      RawExcalidrawElement._fromBaseData(
        ExcalidrawElementBaseData.fromJson(json),
      );

  /// Returns a copy of this element with the given fields replaced.
  RawExcalidrawElement copyWith({
    String? id,
    String? rawType,
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
    String? strokeColor,
    String? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    double? roughness,
    int? opacity,
    List<String>? groupIds,
    Object? frameId = elementFieldUnset,
    Object? index = elementFieldUnset,
    Object? roundness = elementFieldUnset,
    int? seed,
    int? version,
    int? versionNonce,
    bool? isDeleted,
    Object? boundElements = elementFieldUnset,
    int? updated,
    Object? link = elementFieldUnset,
    bool? locked,
    Object? customData = elementFieldUnset,
    Map<String, Object?>? unknownProperties,
  }) => RawExcalidrawElement._fromBaseData(
    copyBaseData(
      id: id,
      rawType: rawType,
      x: x,
      y: y,
      width: width,
      height: height,
      angle: angle,
      strokeColor: strokeColor,
      backgroundColor: backgroundColor,
      fillStyle: fillStyle,
      strokeWidth: strokeWidth,
      strokeStyle: strokeStyle,
      roughness: roughness,
      opacity: opacity,
      groupIds: groupIds,
      frameId: frameId,
      index: index,
      roundness: roundness,
      seed: seed,
      version: version,
      versionNonce: versionNonce,
      isDeleted: isDeleted,
      boundElements: boundElements,
      updated: updated,
      link: link,
      locked: locked,
      customData: customData,
      unknownProperties: unknownProperties,
    ),
  );

  @override
  RawExcalidrawElement copyWithVersion({
    int? version,
    int? versionNonce,
    int? updated,
    bool? isDeleted,
  }) => copyWith(
    version: version,
    versionNonce: versionNonce,
    updated: updated,
    isDeleted: isDeleted,
  );

  @override
  RawExcalidrawElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  RawExcalidrawElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  RawExcalidrawElement copyWithIndex(String? index) => copyWith(index: index);

  @override
  RawExcalidrawElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  RawExcalidrawElement copyWithStyle({
    String? strokeColor,
    String? backgroundColor,
    FillStyle? fillStyle,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    double? roughness,
    int? opacity,
    Object? roundness = elementFieldUnset,
  }) => copyWith(
    strokeColor: strokeColor,
    backgroundColor: backgroundColor,
    fillStyle: fillStyle,
    strokeWidth: strokeWidth,
    strokeStyle: strokeStyle,
    roughness: roughness,
    opacity: opacity,
    roundness: roundness,
  );

  @override
  RawExcalidrawElement duplicateWith({
    required String id,
    required double x,
    required double y,
    required int seed,
    required int version,
    required int versionNonce,
    required int updated,
    String? index,
  }) => copyWith(
    id: id,
    x: x,
    y: y,
    seed: seed,
    version: version,
    versionNonce: versionNonce,
    updated: updated,
    index: index,
    isDeleted: false,
    locked: false,
    boundElements: null,
  );

  @override
  Map<String, Object?> toJson() => toBaseJson();

  // All fields are final and collections are unmodifiable.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RawExcalidrawElement && baseEquals(other));

  @override
  int get hashCode => baseHashCode;
}
