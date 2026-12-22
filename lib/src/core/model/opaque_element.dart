// ExcalidrawOpaqueElement is immutable (final fields + unmodifiable rawJson).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';
import 'element_value_objects.dart';
import 'excalidraw_element.dart';
import 'json_utils.dart';

/// Opaque [ExcalidrawElement] for element types that `mi_draw` does not render
/// (`embeddable`, `iframe`, `magicframe`, and unrecognized future types).
///
/// Preserves the exact original JSON payload in [rawJson] so load/save
/// round-trips never drop or alter unrecognized fields.
class ExcalidrawOpaqueElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawOpaqueElement] from a raw JSON map.
  factory ExcalidrawOpaqueElement.fromJson(Map<String, Object?> json) =>
      ExcalidrawOpaqueElement._fromBaseData(
        ExcalidrawElementBaseData.fromJson(json),
        rawJson: json,
      );

  ExcalidrawOpaqueElement._fromBaseData(
    super.data, {
    required Map<String, Object?> rawJson,
  }) : rawJson = deepFreezeJsonMap(rawJson),
       super.fromBaseData();

  /// Exact frozen JSON representation of this opaque element.
  final Map<String, Object?> rawJson;

  @override
  bool get isRenderable => false;

  /// Returns a copy of this opaque element with updated base fields reflected
  /// in both the typed properties and [rawJson].
  ExcalidrawOpaqueElement copyWith({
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
  }) {
    final nextBase = copyBaseData(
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
    );

    final nextRaw = deepCopyMutableJsonValue(rawJson)! as Map<String, Object?>;
    if (id != null) {
      nextRaw['id'] = id;
    }
    if (rawType != null) {
      nextRaw['type'] = rawType;
    }
    if (x != null) {
      nextRaw['x'] = x;
    }
    if (y != null) {
      nextRaw['y'] = y;
    }
    if (width != null) {
      nextRaw['width'] = width;
    }
    if (height != null) {
      nextRaw['height'] = height;
    }
    if (angle != null) {
      nextRaw['angle'] = angle;
    }
    if (strokeColor != null) {
      nextRaw['strokeColor'] = strokeColor;
    }
    if (backgroundColor != null) {
      nextRaw['backgroundColor'] = backgroundColor;
    }
    if (fillStyle != null) {
      nextRaw['fillStyle'] = fillStyle.jsonValue;
    }
    if (strokeWidth != null) {
      nextRaw['strokeWidth'] = strokeWidth;
    }
    if (strokeStyle != null) {
      nextRaw['strokeStyle'] = strokeStyle.jsonValue;
    }
    if (roughness != null) {
      nextRaw['roughness'] = roughness;
    }
    if (opacity != null) {
      nextRaw['opacity'] = opacity;
    }
    if (groupIds != null) {
      nextRaw['groupIds'] = List<String>.from(groupIds);
    }
    if (!identical(frameId, elementFieldUnset)) {
      nextRaw['frameId'] = frameId;
    }
    if (!identical(index, elementFieldUnset)) {
      nextRaw['index'] = index;
    }
    if (!identical(roundness, elementFieldUnset)) {
      nextRaw['roundness'] = (roundness as Roundness?)?.toJson();
    }
    if (seed != null) {
      nextRaw['seed'] = seed;
    }
    if (version != null) {
      nextRaw['version'] = version;
    }
    if (versionNonce != null) {
      nextRaw['versionNonce'] = versionNonce;
    }
    if (isDeleted != null) {
      nextRaw['isDeleted'] = isDeleted;
    }
    if (!identical(boundElements, elementFieldUnset)) {
      nextRaw['boundElements'] = (boundElements as List<BoundElement>?)
          ?.map((item) => item.toJson())
          .toList();
    }
    if (updated != null) {
      nextRaw['updated'] = updated;
    }
    if (!identical(link, elementFieldUnset)) {
      nextRaw['link'] = link;
    }
    if (locked != null) {
      nextRaw['locked'] = locked;
    }
    if (!identical(customData, elementFieldUnset)) {
      if (customData == null) {
        nextRaw.remove('customData');
      } else {
        nextRaw['customData'] = deepCopyMutableJsonValue(customData);
      }
    }

    return ExcalidrawOpaqueElement._fromBaseData(nextBase, rawJson: nextRaw);
  }

  @override
  ExcalidrawOpaqueElement copyWithVersion({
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
  ExcalidrawOpaqueElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawOpaqueElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawOpaqueElement copyWithIndex(String? index) =>
      copyWith(index: index);

  @override
  ExcalidrawOpaqueElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawOpaqueElement copyWithStyle({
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
  ExcalidrawOpaqueElement duplicateWith({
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
  Map<String, Object?> toJson() =>
      deepCopyMutableJsonValue(rawJson)! as Map<String, Object?>;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawOpaqueElement &&
          baseEquals(other) &&
          deepEqualsJsonValue(other.rawJson, rawJson));

  @override
  int get hashCode => Object.hash(baseHashCode, deepHashJsonValue(rawJson));
}
