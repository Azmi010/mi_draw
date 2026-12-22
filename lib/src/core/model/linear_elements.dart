// All linear element & binding classes in this file are immutable.
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';
import 'excalidraw_element.dart';
import 'json_utils.dart';
import 'point_2d.dart';

/// Binding metadata linking an arrow endpoint to a target element.
class PointBinding {
  /// Creates a [PointBinding].
  PointBinding({
    required this.elementId,
    this.focus = 0.0,
    this.gap = 0.0,
    this.fixedPoint,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses a [PointBinding] from JSON.
  factory PointBinding.fromJson(Map<String, Object?> json) {
    final rawFixedPoint = json['fixedPoint'];
    Point2D? fixedPoint;
    if (rawFixedPoint is List) {
      fixedPoint = Point2D.fromJson(rawFixedPoint.cast<Object?>());
    }

    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key != 'elementId' &&
          entry.key != 'focus' &&
          entry.key != 'gap' &&
          entry.key != 'fixedPoint') {
        unknown[entry.key] = entry.value;
      }
    }

    return PointBinding(
      elementId: parseJsonString(json['elementId']),
      focus: parseJsonDouble(json['focus']),
      gap: parseJsonDouble(json['gap']),
      fixedPoint: fixedPoint,
      unknownProperties: unknown,
    );
  }

  /// Identifier of the bound target element.
  final String elementId;

  /// Relative position along the target element's perimeter (`[-1, 1]`).
  final double focus;

  /// Gap between the arrow endpoint and the target element's edge.
  final double gap;

  /// Normalized `[0..1, 0..1]` fixed attachment point (used by elbow arrows).
  final Point2D? fixedPoint;

  /// Additional unrecognized fields preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Serializes this binding to JSON.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'elementId': elementId,
      'focus': focus,
      'gap': gap,
      if (fixedPoint != null) 'fixedPoint': fixedPoint!.toJson(),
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
      (other is PointBinding &&
          other.elementId == elementId &&
          other.focus == focus &&
          other.gap == gap &&
          other.fixedPoint == fixedPoint &&
          deepEqualsJsonValue(other.unknownProperties, unknownProperties));

  @override
  int get hashCode => Object.hash(
    elementId,
    focus,
    gap,
    fixedPoint,
    deepHashJsonValue(unknownProperties),
  );
}

/// A manually pinned segment on an elbow arrow.
class FixedSegment {
  /// Creates a [FixedSegment].
  FixedSegment({
    required this.index,
    required this.start,
    required this.end,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses a [FixedSegment] from JSON.
  factory FixedSegment.fromJson(Map<String, Object?> json) {
    final rawStart = json['start'];
    final rawEnd = json['end'];
    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key != 'index' && entry.key != 'start' && entry.key != 'end') {
        unknown[entry.key] = entry.value;
      }
    }

    return FixedSegment(
      index: parseJsonInt(json['index']),
      start: rawStart is List
          ? Point2D.fromJson(rawStart.cast<Object?>())
          : const Point2D(0, 0),
      end: rawEnd is List
          ? Point2D.fromJson(rawEnd.cast<Object?>())
          : const Point2D(0, 0),
      unknownProperties: unknown,
    );
  }

  /// Segment index in the elbow arrow polyline.
  final int index;

  /// Segment start point in element-local coordinates.
  final Point2D start;

  /// Segment end point in element-local coordinates.
  final Point2D end;

  /// Additional unrecognized fields preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Serializes this fixed segment to JSON.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'index': index,
      'start': start.toJson(),
      'end': end.toJson(),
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
      (other is FixedSegment &&
          other.index == index &&
          other.start == start &&
          other.end == end &&
          deepEqualsJsonValue(other.unknownProperties, unknownProperties));

  @override
  int get hashCode =>
      Object.hash(index, start, end, deepHashJsonValue(unknownProperties));
}

/// Shared base class for Excalidraw `line` and `arrow` elements.
abstract class ExcalidrawLinearElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawLinearElement].
  ExcalidrawLinearElement({
    required super.id,
    required super.rawType,
    List<Point2D> points = const <Point2D>[],
    this.lastCommittedPoint,
    this.startBinding,
    this.endBinding,
    Arrowhead? startArrowhead,
    String? rawStartArrowhead,
    Arrowhead? endArrowhead,
    String? rawEndArrowhead,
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
  }) : points = List<Point2D>.unmodifiable(points),
       rawStartArrowhead = rawStartArrowhead ?? startArrowhead?.jsonValue,
       startArrowhead =
           startArrowhead ??
           (rawStartArrowhead == null
               ? null
               : Arrowhead.fromJson(rawStartArrowhead)),
       rawEndArrowhead = rawEndArrowhead ?? endArrowhead?.jsonValue,
       endArrowhead =
           endArrowhead ??
           (rawEndArrowhead == null
               ? null
               : Arrowhead.fromJson(rawEndArrowhead));

  /// Creates an [ExcalidrawLinearElement] from pre-parsed base data.
  ExcalidrawLinearElement.fromBaseData(
    super.data, {
    required List<Point2D> points,
    this.lastCommittedPoint,
    this.startBinding,
    this.endBinding,
    Arrowhead? startArrowhead,
    String? rawStartArrowhead,
    Arrowhead? endArrowhead,
    String? rawEndArrowhead,
  }) : points = List<Point2D>.unmodifiable(points),
       rawStartArrowhead = rawStartArrowhead ?? startArrowhead?.jsonValue,
       startArrowhead =
           startArrowhead ??
           (rawStartArrowhead == null
               ? null
               : Arrowhead.fromJson(rawStartArrowhead)),
       rawEndArrowhead = rawEndArrowhead ?? endArrowhead?.jsonValue,
       endArrowhead =
           endArrowhead ??
           (rawEndArrowhead == null
               ? null
               : Arrowhead.fromJson(rawEndArrowhead)),
       super.fromBaseData();

  /// JSON keys recognized by all linear elements (`line` and `arrow`).
  static const Set<String> knownLinearKeys = <String>{
    'points',
    'lastCommittedPoint',
    'startBinding',
    'endBinding',
    'startArrowhead',
    'endArrowhead',
  };

  /// Element-local polyline vertices relative to `(x, y)`.
  final List<Point2D> points;

  /// Last committed point during multi-point creation, if any.
  final Point2D? lastCommittedPoint;

  /// Binding at the start of the linear element, if any.
  final PointBinding? startBinding;

  /// Binding at the end of the linear element, if any.
  final PointBinding? endBinding;

  /// Start arrowhead style, or `null` if none.
  final Arrowhead? startArrowhead;

  /// Raw `startArrowhead` string preserved for unknown arrowhead types.
  final String? rawStartArrowhead;

  /// End arrowhead style, or `null` if none.
  final Arrowhead? endArrowhead;

  /// Raw `endArrowhead` string preserved for unknown arrowhead types.
  final String? rawEndArrowhead;

  /// Parses the linear-specific properties from [json].
  static ({
    List<Point2D> points,
    Point2D? lastCommittedPoint,
    PointBinding? startBinding,
    PointBinding? endBinding,
    String? rawStartArrowhead,
    String? rawEndArrowhead,
  })
  parseLinearFields(Map<String, Object?> json) {
    final rawPoints = json['points'];
    final points = <Point2D>[
      if (rawPoints is List)
        for (final item in rawPoints)
          if (item is List) Point2D.fromJson(item.cast<Object?>()),
    ];

    final rawLastPoint = json['lastCommittedPoint'];
    final lastCommittedPoint = rawLastPoint is List
        ? Point2D.fromJson(rawLastPoint.cast<Object?>())
        : null;

    final rawStartBinding = json['startBinding'];
    final startBinding = rawStartBinding is Map
        ? PointBinding.fromJson(
            rawStartBinding.map((k, v) => MapEntry(k.toString(), v)),
          )
        : null;

    final rawEndBinding = json['endBinding'];
    final endBinding = rawEndBinding is Map
        ? PointBinding.fromJson(
            rawEndBinding.map((k, v) => MapEntry(k.toString(), v)),
          )
        : null;

    return (
      points: points,
      lastCommittedPoint: lastCommittedPoint,
      startBinding: startBinding,
      endBinding: endBinding,
      rawStartArrowhead: parseJsonNullableString(json['startArrowhead']),
      rawEndArrowhead: parseJsonNullableString(json['endArrowhead']),
    );
  }

  /// Serializes base + linear fields to JSON.
  Map<String, Object?> toLinearJson() {
    final result = toBaseJson();
    result['points'] = points.map((p) => p.toJson()).toList();
    result['lastCommittedPoint'] = lastCommittedPoint?.toJson();
    result['startBinding'] = startBinding?.toJson();
    result['endBinding'] = endBinding?.toJson();
    result['startArrowhead'] = rawStartArrowhead;
    result['endArrowhead'] = rawEndArrowhead;
    return result;
  }

  /// Checks equality on base + linear properties.
  bool linearEquals(ExcalidrawLinearElement other) =>
      baseEquals(other) &&
      _pointListEquals(points, other.points) &&
      other.lastCommittedPoint == lastCommittedPoint &&
      other.startBinding == startBinding &&
      other.endBinding == endBinding &&
      other.rawStartArrowhead == rawStartArrowhead &&
      other.rawEndArrowhead == rawEndArrowhead;

  /// Hash code combining base + linear properties.
  int get linearHashCode => Object.hash(
    baseHashCode,
    Object.hashAll(points),
    lastCommittedPoint,
    startBinding,
    endBinding,
    rawStartArrowhead,
    rawEndArrowhead,
  );

  static bool _pointListEquals(List<Point2D> a, List<Point2D> b) {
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

/// Excalidraw `line` element.
class ExcalidrawLineElement extends ExcalidrawLinearElement {
  /// Creates an [ExcalidrawLineElement].
  ExcalidrawLineElement({
    required super.id,
    super.points,
    super.lastCommittedPoint,
    super.startBinding,
    super.endBinding,
    super.startArrowhead,
    super.rawStartArrowhead,
    super.endArrowhead,
    super.rawEndArrowhead,
    this.polygon,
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
  }) : super(rawType: ExcalidrawElementType.line.jsonValue);

  ExcalidrawLineElement._fromBaseData(
    super.data, {
    required super.points,
    super.lastCommittedPoint,
    super.startBinding,
    super.endBinding,
    super.startArrowhead,
    super.rawStartArrowhead,
    super.endArrowhead,
    super.rawEndArrowhead,
    this.polygon,
  }) : super.fromBaseData();

  /// Parses an [ExcalidrawLineElement] from JSON.
  factory ExcalidrawLineElement.fromJson(Map<String, Object?> json) {
    final baseData = ExcalidrawElementBaseData.fromJson(
      json,
      extraKnownKeys: knownLineKeys,
    );
    final linear = ExcalidrawLinearElement.parseLinearFields(json);
    final rawPolygon = json['polygon'];
    return ExcalidrawLineElement._fromBaseData(
      baseData,
      points: linear.points,
      lastCommittedPoint: linear.lastCommittedPoint,
      startBinding: linear.startBinding,
      endBinding: linear.endBinding,
      rawStartArrowhead: linear.rawStartArrowhead,
      rawEndArrowhead: linear.rawEndArrowhead,
      polygon: rawPolygon is bool ? rawPolygon : null,
    );
  }

  /// JSON keys specific to `line` elements.
  static const Set<String> knownLineKeys = <String>{
    ...ExcalidrawLinearElement.knownLinearKeys,
    'polygon',
  };

  /// Whether this line forms a closed polygon, if explicitly specified.
  final bool? polygon;

  /// Returns a copy of this line element with the given fields replaced.
  ExcalidrawLineElement copyWith({
    String? id,
    List<Point2D>? points,
    Object? lastCommittedPoint = elementFieldUnset,
    Object? startBinding = elementFieldUnset,
    Object? endBinding = elementFieldUnset,
    Object? startArrowhead = elementFieldUnset,
    Object? endArrowhead = elementFieldUnset,
    Object? polygon = elementFieldUnset,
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
  }) {
    final nextStartHead = identical(startArrowhead, elementFieldUnset)
        ? this.startArrowhead
        : startArrowhead as Arrowhead?;
    final nextRawStartHead = identical(startArrowhead, elementFieldUnset)
        ? rawStartArrowhead
        : nextStartHead?.jsonValue;
    final nextEndHead = identical(endArrowhead, elementFieldUnset)
        ? this.endArrowhead
        : endArrowhead as Arrowhead?;
    final nextRawEndHead = identical(endArrowhead, elementFieldUnset)
        ? rawEndArrowhead
        : nextEndHead?.jsonValue;

    return ExcalidrawLineElement._fromBaseData(
      copyBaseData(
        id: id,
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
      points: points ?? this.points,
      lastCommittedPoint: identical(lastCommittedPoint, elementFieldUnset)
          ? this.lastCommittedPoint
          : lastCommittedPoint as Point2D?,
      startBinding: identical(startBinding, elementFieldUnset)
          ? this.startBinding
          : startBinding as PointBinding?,
      endBinding: identical(endBinding, elementFieldUnset)
          ? this.endBinding
          : endBinding as PointBinding?,
      startArrowhead: nextStartHead,
      rawStartArrowhead: nextRawStartHead,
      endArrowhead: nextEndHead,
      rawEndArrowhead: nextRawEndHead,
      polygon: identical(polygon, elementFieldUnset)
          ? this.polygon
          : polygon as bool?,
    );
  }

  @override
  ExcalidrawLineElement copyWithVersion({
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
  ExcalidrawLineElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawLineElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawLineElement copyWithIndex(String? index) => copyWith(index: index);

  @override
  ExcalidrawLineElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawLineElement copyWithStyle({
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
  ExcalidrawLineElement duplicateWith({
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
    startBinding: null,
    endBinding: null,
  );

  @override
  Map<String, Object?> toJson() {
    final result = toLinearJson();
    if (polygon != null) {
      result['polygon'] = polygon;
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawLineElement &&
          linearEquals(other) &&
          other.polygon == polygon);

  @override
  int get hashCode => Object.hash(linearHashCode, polygon);
}

/// Excalidraw `arrow` element (including elbow arrow properties).
class ExcalidrawArrowElement extends ExcalidrawLinearElement {
  /// Creates an [ExcalidrawArrowElement].
  ExcalidrawArrowElement({
    required super.id,
    super.points,
    super.lastCommittedPoint,
    super.startBinding,
    super.endBinding,
    super.startArrowhead,
    super.rawStartArrowhead,
    super.endArrowhead = Arrowhead.arrow,
    super.rawEndArrowhead,
    this.elbowed,
    List<FixedSegment>? fixedSegments,
    this.startIsSpecial,
    this.endIsSpecial,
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
  }) : fixedSegments = fixedSegments == null
           ? null
           : List<FixedSegment>.unmodifiable(fixedSegments),
       super(rawType: ExcalidrawElementType.arrow.jsonValue);

  ExcalidrawArrowElement._fromBaseData(
    super.data, {
    required super.points,
    super.lastCommittedPoint,
    super.startBinding,
    super.endBinding,
    super.startArrowhead,
    super.rawStartArrowhead,
    super.endArrowhead,
    super.rawEndArrowhead,
    this.elbowed,
    List<FixedSegment>? fixedSegments,
    this.startIsSpecial,
    this.endIsSpecial,
  }) : fixedSegments = fixedSegments == null
           ? null
           : List<FixedSegment>.unmodifiable(fixedSegments),
       super.fromBaseData();

  /// Parses an [ExcalidrawArrowElement] from JSON.
  factory ExcalidrawArrowElement.fromJson(Map<String, Object?> json) {
    final baseData = ExcalidrawElementBaseData.fromJson(
      json,
      extraKnownKeys: knownArrowKeys,
    );
    final linear = ExcalidrawLinearElement.parseLinearFields(json);

    final rawElbowed = json['elbowed'];
    final rawFixedSegments = json['fixedSegments'];
    List<FixedSegment>? fixedSegments;
    if (rawFixedSegments is List) {
      fixedSegments = <FixedSegment>[
        for (final item in rawFixedSegments)
          if (item is Map)
            FixedSegment.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
      ];
    }

    final rawStartSpecial = json['startIsSpecial'];
    final rawEndSpecial = json['endIsSpecial'];

    // Preserve explicit `null` for `endArrowhead`; default to `'arrow'` only
    // when the key is absent.
    final hasEndArrowheadKey = json.containsKey('endArrowhead');
    final effectiveRawEndArrowhead = hasEndArrowheadKey
        ? linear.rawEndArrowhead
        : Arrowhead.arrow.jsonValue;

    return ExcalidrawArrowElement._fromBaseData(
      baseData,
      points: linear.points,
      lastCommittedPoint: linear.lastCommittedPoint,
      startBinding: linear.startBinding,
      endBinding: linear.endBinding,
      rawStartArrowhead: linear.rawStartArrowhead,
      rawEndArrowhead: effectiveRawEndArrowhead,
      elbowed: rawElbowed is bool ? rawElbowed : null,
      fixedSegments: fixedSegments,
      startIsSpecial: rawStartSpecial is bool ? rawStartSpecial : null,
      endIsSpecial: rawEndSpecial is bool ? rawEndSpecial : null,
    );
  }

  /// JSON keys specific to `arrow` elements.
  static const Set<String> knownArrowKeys = <String>{
    ...ExcalidrawLinearElement.knownLinearKeys,
    'elbowed',
    'fixedSegments',
    'startIsSpecial',
    'endIsSpecial',
  };

  /// Whether this arrow uses orthogonal elbow routing, if specified.
  final bool? elbowed;

  /// Convenience getter returning `true` only when [elbowed] is `true`.
  bool get isElbowed => elbowed ?? false;

  /// Manually pinned segments for elbow arrows.
  final List<FixedSegment>? fixedSegments;

  /// Special start-segment flag for elbow arrows.
  final bool? startIsSpecial;

  /// Special end-segment flag for elbow arrows.
  final bool? endIsSpecial;

  /// Returns a copy of this arrow element with the given fields replaced.
  ExcalidrawArrowElement copyWith({
    String? id,
    List<Point2D>? points,
    Object? lastCommittedPoint = elementFieldUnset,
    Object? startBinding = elementFieldUnset,
    Object? endBinding = elementFieldUnset,
    Object? startArrowhead = elementFieldUnset,
    Object? endArrowhead = elementFieldUnset,
    Object? elbowed = elementFieldUnset,
    Object? fixedSegments = elementFieldUnset,
    Object? startIsSpecial = elementFieldUnset,
    Object? endIsSpecial = elementFieldUnset,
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
  }) {
    final nextStartHead = identical(startArrowhead, elementFieldUnset)
        ? this.startArrowhead
        : startArrowhead as Arrowhead?;
    final nextRawStartHead = identical(startArrowhead, elementFieldUnset)
        ? rawStartArrowhead
        : nextStartHead?.jsonValue;
    final nextEndHead = identical(endArrowhead, elementFieldUnset)
        ? this.endArrowhead
        : endArrowhead as Arrowhead?;
    final nextRawEndHead = identical(endArrowhead, elementFieldUnset)
        ? rawEndArrowhead
        : nextEndHead?.jsonValue;

    return ExcalidrawArrowElement._fromBaseData(
      copyBaseData(
        id: id,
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
      points: points ?? this.points,
      lastCommittedPoint: identical(lastCommittedPoint, elementFieldUnset)
          ? this.lastCommittedPoint
          : lastCommittedPoint as Point2D?,
      startBinding: identical(startBinding, elementFieldUnset)
          ? this.startBinding
          : startBinding as PointBinding?,
      endBinding: identical(endBinding, elementFieldUnset)
          ? this.endBinding
          : endBinding as PointBinding?,
      startArrowhead: nextStartHead,
      rawStartArrowhead: nextRawStartHead,
      endArrowhead: nextEndHead,
      rawEndArrowhead: nextRawEndHead,
      elbowed: identical(elbowed, elementFieldUnset)
          ? this.elbowed
          : elbowed as bool?,
      fixedSegments: identical(fixedSegments, elementFieldUnset)
          ? this.fixedSegments
          : fixedSegments as List<FixedSegment>?,
      startIsSpecial: identical(startIsSpecial, elementFieldUnset)
          ? this.startIsSpecial
          : startIsSpecial as bool?,
      endIsSpecial: identical(endIsSpecial, elementFieldUnset)
          ? this.endIsSpecial
          : endIsSpecial as bool?,
    );
  }

  @override
  ExcalidrawArrowElement copyWithVersion({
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
  ExcalidrawArrowElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawArrowElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawArrowElement copyWithIndex(String? index) => copyWith(index: index);

  @override
  ExcalidrawArrowElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawArrowElement copyWithStyle({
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
  ExcalidrawArrowElement duplicateWith({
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
    startBinding: null,
    endBinding: null,
  );

  @override
  Map<String, Object?> toJson() {
    final result = toLinearJson();
    if (elbowed != null) {
      result['elbowed'] = elbowed;
    }
    if (fixedSegments != null) {
      result['fixedSegments'] = fixedSegments!
          .map((segment) => segment.toJson())
          .toList();
    }
    if (startIsSpecial != null) {
      result['startIsSpecial'] = startIsSpecial;
    }
    if (endIsSpecial != null) {
      result['endIsSpecial'] = endIsSpecial;
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawArrowElement &&
          linearEquals(other) &&
          other.elbowed == elbowed &&
          _fixedSegmentListEquals(other.fixedSegments, fixedSegments) &&
          other.startIsSpecial == startIsSpecial &&
          other.endIsSpecial == endIsSpecial);

  @override
  int get hashCode => Object.hash(
    linearHashCode,
    elbowed,
    fixedSegments == null ? null : Object.hashAll(fixedSegments!),
    startIsSpecial,
    endIsSpecial,
  );

  static bool _fixedSegmentListEquals(
    List<FixedSegment>? a,
    List<FixedSegment>? b,
  ) {
    if (identical(a, b)) {
      return true;
    }
    if (a == null || b == null) {
      return a == b;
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
