// All element classes in this file are immutable (final fields + unmodifiable collections).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';
import 'excalidraw_element.dart';

/// Excalidraw `rectangle` element.
class ExcalidrawRectangleElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawRectangleElement].
  ExcalidrawRectangleElement({
    required super.id,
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
  }) : super(rawType: ExcalidrawElementType.rectangle.jsonValue);

  ExcalidrawRectangleElement._fromBaseData(super.data) : super.fromBaseData();

  /// Parses an [ExcalidrawRectangleElement] from JSON.
  factory ExcalidrawRectangleElement.fromJson(Map<String, Object?> json) =>
      ExcalidrawRectangleElement._fromBaseData(
        ExcalidrawElementBaseData.fromJson(json),
      );

  /// Returns a copy of this rectangle element with the given fields replaced.
  ExcalidrawRectangleElement copyWith({
    String? id,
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
  }) => ExcalidrawRectangleElement._fromBaseData(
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
  );

  @override
  ExcalidrawRectangleElement copyWithVersion({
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
  ExcalidrawRectangleElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawRectangleElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawRectangleElement copyWithIndex(String? index) =>
      copyWith(index: index);

  @override
  ExcalidrawRectangleElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawRectangleElement copyWithStyle({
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
  ExcalidrawRectangleElement duplicateWith({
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawRectangleElement && baseEquals(other));

  @override
  int get hashCode => baseHashCode;
}

/// Excalidraw `ellipse` element.
class ExcalidrawEllipseElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawEllipseElement].
  ExcalidrawEllipseElement({
    required super.id,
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
  }) : super(rawType: ExcalidrawElementType.ellipse.jsonValue);

  ExcalidrawEllipseElement._fromBaseData(super.data) : super.fromBaseData();

  /// Parses an [ExcalidrawEllipseElement] from JSON.
  factory ExcalidrawEllipseElement.fromJson(Map<String, Object?> json) =>
      ExcalidrawEllipseElement._fromBaseData(
        ExcalidrawElementBaseData.fromJson(json),
      );

  /// Returns a copy of this ellipse element with the given fields replaced.
  ExcalidrawEllipseElement copyWith({
    String? id,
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
  }) => ExcalidrawEllipseElement._fromBaseData(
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
  );

  @override
  ExcalidrawEllipseElement copyWithVersion({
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
  ExcalidrawEllipseElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawEllipseElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawEllipseElement copyWithIndex(String? index) =>
      copyWith(index: index);

  @override
  ExcalidrawEllipseElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawEllipseElement copyWithStyle({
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
  ExcalidrawEllipseElement duplicateWith({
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawEllipseElement && baseEquals(other));

  @override
  int get hashCode => baseHashCode;
}

/// Excalidraw `diamond` element.
class ExcalidrawDiamondElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawDiamondElement].
  ExcalidrawDiamondElement({
    required super.id,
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
  }) : super(rawType: ExcalidrawElementType.diamond.jsonValue);

  ExcalidrawDiamondElement._fromBaseData(super.data) : super.fromBaseData();

  /// Parses an [ExcalidrawDiamondElement] from JSON.
  factory ExcalidrawDiamondElement.fromJson(Map<String, Object?> json) =>
      ExcalidrawDiamondElement._fromBaseData(
        ExcalidrawElementBaseData.fromJson(json),
      );

  /// Returns a copy of this diamond element with the given fields replaced.
  ExcalidrawDiamondElement copyWith({
    String? id,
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
  }) => ExcalidrawDiamondElement._fromBaseData(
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
  );

  @override
  ExcalidrawDiamondElement copyWithVersion({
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
  ExcalidrawDiamondElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawDiamondElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawDiamondElement copyWithIndex(String? index) =>
      copyWith(index: index);

  @override
  ExcalidrawDiamondElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawDiamondElement copyWithStyle({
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
  ExcalidrawDiamondElement duplicateWith({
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawDiamondElement && baseEquals(other));

  @override
  int get hashCode => baseHashCode;
}
