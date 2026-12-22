// All element & value object classes in this file are immutable.
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';
import 'excalidraw_element.dart';
import 'json_utils.dart';
import 'point_2d.dart';

/// Crop rectangle metadata on an [ExcalidrawImageElement].
class ImageCrop {
  /// Creates an [ImageCrop].
  ImageCrop({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.naturalWidth,
    required this.naturalHeight,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses an [ImageCrop] from JSON.
  factory ImageCrop.fromJson(Map<String, Object?> json) {
    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key != 'x' &&
          entry.key != 'y' &&
          entry.key != 'width' &&
          entry.key != 'height' &&
          entry.key != 'naturalWidth' &&
          entry.key != 'naturalHeight') {
        unknown[entry.key] = entry.value;
      }
    }
    return ImageCrop(
      x: parseJsonDouble(json['x']),
      y: parseJsonDouble(json['y']),
      width: parseJsonDouble(json['width']),
      height: parseJsonDouble(json['height']),
      naturalWidth: parseJsonDouble(json['naturalWidth']),
      naturalHeight: parseJsonDouble(json['naturalHeight']),
      unknownProperties: unknown,
    );
  }

  /// Crop origin X in natural image pixels.
  final double x;

  /// Crop origin Y in natural image pixels.
  final double y;

  /// Cropped width in natural image pixels.
  final double width;

  /// Cropped height in natural image pixels.
  final double height;

  /// Original uncropped image width in pixels.
  final double naturalWidth;

  /// Original uncropped image height in pixels.
  final double naturalHeight;

  /// Additional unrecognized fields preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Serializes this [ImageCrop] to JSON.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'naturalWidth': naturalWidth,
      'naturalHeight': naturalHeight,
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
      (other is ImageCrop &&
          other.x == x &&
          other.y == y &&
          other.width == width &&
          other.height == height &&
          other.naturalWidth == naturalWidth &&
          other.naturalHeight == naturalHeight &&
          deepEqualsJsonValue(other.unknownProperties, unknownProperties));

  @override
  int get hashCode => Object.hash(
    x,
    y,
    width,
    height,
    naturalWidth,
    naturalHeight,
    deepHashJsonValue(unknownProperties),
  );
}

/// Excalidraw `freedraw` element.
class ExcalidrawFreedrawElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawFreedrawElement].
  ExcalidrawFreedrawElement({
    required super.id,
    List<Point2D> points = const <Point2D>[],
    List<double> pressures = const <double>[],
    this.simulatePressure = true,
    this.lastCommittedPoint,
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
       pressures = List<double>.unmodifiable(pressures),
       super(rawType: ExcalidrawElementType.freedraw.jsonValue);

  ExcalidrawFreedrawElement._fromBaseData(
    super.data, {
    required List<Point2D> points,
    required List<double> pressures,
    required this.simulatePressure,
    this.lastCommittedPoint,
  }) : points = List<Point2D>.unmodifiable(points),
       pressures = List<double>.unmodifiable(pressures),
       super.fromBaseData();

  /// Parses an [ExcalidrawFreedrawElement] from JSON.
  factory ExcalidrawFreedrawElement.fromJson(Map<String, Object?> json) {
    final baseData = ExcalidrawElementBaseData.fromJson(
      json,
      extraKnownKeys: knownFreedrawKeys,
    );
    final rawPoints = json['points'];
    final points = <Point2D>[
      if (rawPoints is List)
        for (final item in rawPoints)
          if (item is List) Point2D.fromJson(item.cast<Object?>()),
    ];
    final rawPressures = json['pressures'];
    final pressures = <double>[
      if (rawPressures is List)
        for (final item in rawPressures)
          if (item is num) item.toDouble(),
    ];
    final rawLast = json['lastCommittedPoint'];
    return ExcalidrawFreedrawElement._fromBaseData(
      baseData,
      points: points,
      pressures: pressures,
      simulatePressure: parseJsonBool(json['simulatePressure'], fallback: true),
      lastCommittedPoint: rawLast is List
          ? Point2D.fromJson(rawLast.cast<Object?>())
          : null,
    );
  }

  /// JSON keys specific to `freedraw` elements.
  static const Set<String> knownFreedrawKeys = <String>{
    'points',
    'pressures',
    'simulatePressure',
    'lastCommittedPoint',
  };

  /// Sampled stroke points in element-local coordinates.
  final List<Point2D> points;

  /// Per-point stylus pressure values in `[0, 1]`.
  final List<double> pressures;

  /// Whether velocity-based pressure simulation is enabled.
  final bool simulatePressure;

  /// Last committed point during drawing, if any.
  final Point2D? lastCommittedPoint;

  /// Returns a copy of this freedraw element with the given fields replaced.
  ExcalidrawFreedrawElement copyWith({
    String? id,
    List<Point2D>? points,
    List<double>? pressures,
    bool? simulatePressure,
    Object? lastCommittedPoint = elementFieldUnset,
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
  }) => ExcalidrawFreedrawElement._fromBaseData(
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
    pressures: pressures ?? this.pressures,
    simulatePressure: simulatePressure ?? this.simulatePressure,
    lastCommittedPoint: identical(lastCommittedPoint, elementFieldUnset)
        ? this.lastCommittedPoint
        : lastCommittedPoint as Point2D?,
  );

  @override
  ExcalidrawFreedrawElement copyWithVersion({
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
  ExcalidrawFreedrawElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawFreedrawElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawFreedrawElement copyWithIndex(String? index) =>
      copyWith(index: index);

  @override
  ExcalidrawFreedrawElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawFreedrawElement copyWithStyle({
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
  ExcalidrawFreedrawElement duplicateWith({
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
  Map<String, Object?> toJson() {
    final result = toBaseJson();
    result['points'] = points.map((p) => p.toJson()).toList();
    result['pressures'] = List<double>.from(pressures);
    result['simulatePressure'] = simulatePressure;
    result['lastCommittedPoint'] = lastCommittedPoint?.toJson();
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawFreedrawElement &&
          baseEquals(other) &&
          _listEquals(other.points, points) &&
          _listEquals(other.pressures, pressures) &&
          other.simulatePressure == simulatePressure &&
          other.lastCommittedPoint == lastCommittedPoint);

  @override
  int get hashCode => Object.hash(
    baseHashCode,
    Object.hashAll(points),
    Object.hashAll(pressures),
    simulatePressure,
    lastCommittedPoint,
  );
}

/// Excalidraw `text` element.
class ExcalidrawTextElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawTextElement].
  ExcalidrawTextElement({
    required super.id,
    this.text = '',
    this.fontSize = 20.0,
    this.fontFamily = 5,
    this.textAlign = TextAlign.left,
    this.verticalAlign = VerticalAlign.top,
    this.containerId,
    String? originalText,
    this.autoResize = true,
    this.lineHeight = 1.25,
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
  }) : originalText = originalText ?? text,
       super(rawType: ExcalidrawElementType.text.jsonValue);

  ExcalidrawTextElement._fromBaseData(
    super.data, {
    required this.text,
    required this.fontSize,
    required this.fontFamily,
    required this.textAlign,
    required this.verticalAlign,
    required this.originalText,
    required this.autoResize,
    required this.lineHeight,
    this.containerId,
  }) : super.fromBaseData();

  /// Parses an [ExcalidrawTextElement] from JSON.
  factory ExcalidrawTextElement.fromJson(Map<String, Object?> json) {
    final baseData = ExcalidrawElementBaseData.fromJson(
      json,
      extraKnownKeys: knownTextKeys,
    );
    final text = parseJsonString(json['text']);
    return ExcalidrawTextElement._fromBaseData(
      baseData,
      text: text,
      fontSize: parseJsonDouble(json['fontSize'], fallback: 20),
      fontFamily: parseJsonInt(json['fontFamily'], fallback: 5),
      textAlign: TextAlign.fromJson(parseJsonNullableString(json['textAlign'])),
      verticalAlign: VerticalAlign.fromJson(
        parseJsonNullableString(json['verticalAlign']),
      ),
      containerId: parseJsonNullableString(json['containerId']),
      originalText: parseJsonNullableString(json['originalText']) ?? text,
      autoResize: parseJsonBool(json['autoResize'], fallback: true),
      lineHeight: parseJsonDouble(json['lineHeight'], fallback: 1.25),
    );
  }

  /// JSON keys specific to `text` elements.
  static const Set<String> knownTextKeys = <String>{
    'text',
    'fontSize',
    'fontFamily',
    'textAlign',
    'verticalAlign',
    'containerId',
    'originalText',
    'autoResize',
    'lineHeight',
  };

  /// Wrapped/rendered text string.
  final String text;

  /// Font size in scene units.
  final double fontSize;

  /// Excalidraw `FONT_FAMILY` numeric identifier.
  final int fontFamily;

  /// Horizontal text alignment.
  final TextAlign textAlign;

  /// Vertical text alignment (used inside containers).
  final VerticalAlign verticalAlign;

  /// Identifier of the enclosing container element, if bound as a label.
  final String? containerId;

  /// Unwrapped original text before automatic container wrapping.
  final String originalText;

  /// Whether width auto-expands to fit unwrapped text.
  final bool autoResize;

  /// Unitless line height multiplier.
  final double lineHeight;

  /// Returns a copy of this text element with the given fields replaced.
  ExcalidrawTextElement copyWith({
    String? id,
    String? text,
    double? fontSize,
    int? fontFamily,
    TextAlign? textAlign,
    VerticalAlign? verticalAlign,
    Object? containerId = elementFieldUnset,
    String? originalText,
    bool? autoResize,
    double? lineHeight,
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
  }) => ExcalidrawTextElement._fromBaseData(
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
    text: text ?? this.text,
    fontSize: fontSize ?? this.fontSize,
    fontFamily: fontFamily ?? this.fontFamily,
    textAlign: textAlign ?? this.textAlign,
    verticalAlign: verticalAlign ?? this.verticalAlign,
    containerId: identical(containerId, elementFieldUnset)
        ? this.containerId
        : containerId as String?,
    originalText: originalText ?? this.originalText,
    autoResize: autoResize ?? this.autoResize,
    lineHeight: lineHeight ?? this.lineHeight,
  );

  @override
  ExcalidrawTextElement copyWithVersion({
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
  ExcalidrawTextElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawTextElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawTextElement copyWithIndex(String? index) => copyWith(index: index);

  @override
  ExcalidrawTextElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawTextElement copyWithStyle({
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
  ExcalidrawTextElement duplicateWith({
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
    containerId: null,
  );

  @override
  Map<String, Object?> toJson() {
    final result = toBaseJson();
    result['text'] = text;
    result['fontSize'] = fontSize;
    result['fontFamily'] = fontFamily;
    result['textAlign'] = textAlign.jsonValue;
    result['verticalAlign'] = verticalAlign.jsonValue;
    result['containerId'] = containerId;
    result['originalText'] = originalText;
    result['autoResize'] = autoResize;
    result['lineHeight'] = lineHeight;
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawTextElement &&
          baseEquals(other) &&
          other.text == text &&
          other.fontSize == fontSize &&
          other.fontFamily == fontFamily &&
          other.textAlign == textAlign &&
          other.verticalAlign == verticalAlign &&
          other.containerId == containerId &&
          other.originalText == originalText &&
          other.autoResize == autoResize &&
          other.lineHeight == lineHeight);

  @override
  int get hashCode => Object.hash(
    baseHashCode,
    text,
    fontSize,
    fontFamily,
    textAlign,
    verticalAlign,
    containerId,
    originalText,
    autoResize,
    lineHeight,
  );
}

/// Excalidraw `image` element.
class ExcalidrawImageElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawImageElement].
  ExcalidrawImageElement({
    required super.id,
    this.fileId,
    this.status = ImageStatus.pending,
    List<double> scale = const <double>[1, 1],
    this.crop,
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
  }) : scale = List<double>.unmodifiable(scale),
       super(rawType: ExcalidrawElementType.image.jsonValue);

  ExcalidrawImageElement._fromBaseData(
    super.data, {
    required this.status,
    required List<double> scale,
    this.fileId,
    this.crop,
  }) : scale = List<double>.unmodifiable(scale),
       super.fromBaseData();

  /// Parses an [ExcalidrawImageElement] from JSON.
  factory ExcalidrawImageElement.fromJson(Map<String, Object?> json) {
    final baseData = ExcalidrawElementBaseData.fromJson(
      json,
      extraKnownKeys: knownImageKeys,
    );
    final rawScale = json['scale'];
    final scale = <double>[
      if (rawScale is List && rawScale.length >= 2) ...<double>[
        parseJsonDouble(rawScale[0], fallback: 1),
        parseJsonDouble(rawScale[1], fallback: 1),
      ] else ...<double>[1, 1],
    ];
    final rawCrop = json['crop'];
    final crop = rawCrop is Map
        ? ImageCrop.fromJson(rawCrop.map((k, v) => MapEntry(k.toString(), v)))
        : null;

    return ExcalidrawImageElement._fromBaseData(
      baseData,
      fileId: parseJsonNullableString(json['fileId']),
      status: ImageStatus.fromJson(parseJsonNullableString(json['status'])),
      scale: scale,
      crop: crop,
    );
  }

  /// JSON keys specific to `image` elements.
  static const Set<String> knownImageKeys = <String>{
    'fileId',
    'status',
    'scale',
    'crop',
  };

  /// Identifier of the binary file entry in `Scene.files`.
  final String? fileId;

  /// Current persistence status of the referenced file.
  final ImageStatus status;

  /// `[scaleX, scaleY]` flip/scale factors (usually `1` or `-1`).
  final List<double> scale;

  /// Optional crop rectangle in natural image pixels.
  final ImageCrop? crop;

  /// Returns a copy of this image element with the given fields replaced.
  ExcalidrawImageElement copyWith({
    String? id,
    Object? fileId = elementFieldUnset,
    ImageStatus? status,
    List<double>? scale,
    Object? crop = elementFieldUnset,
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
  }) => ExcalidrawImageElement._fromBaseData(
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
    fileId: identical(fileId, elementFieldUnset)
        ? this.fileId
        : fileId as String?,
    status: status ?? this.status,
    scale: scale ?? this.scale,
    crop: identical(crop, elementFieldUnset) ? this.crop : crop as ImageCrop?,
  );

  @override
  ExcalidrawImageElement copyWithVersion({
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
  ExcalidrawImageElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawImageElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawImageElement copyWithIndex(String? index) => copyWith(index: index);

  @override
  ExcalidrawImageElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawImageElement copyWithStyle({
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
  ExcalidrawImageElement duplicateWith({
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
  Map<String, Object?> toJson() {
    final result = toBaseJson();
    result['fileId'] = fileId;
    result['status'] = status.jsonValue;
    result['scale'] = List<double>.from(scale);
    result['crop'] = crop?.toJson();
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawImageElement &&
          baseEquals(other) &&
          other.fileId == fileId &&
          other.status == status &&
          _listEquals(other.scale, scale) &&
          other.crop == crop);

  @override
  int get hashCode =>
      Object.hash(baseHashCode, fileId, status, Object.hashAll(scale), crop);
}

/// Excalidraw `frame` element.
class ExcalidrawFrameElement extends ExcalidrawElement {
  /// Creates an [ExcalidrawFrameElement].
  ExcalidrawFrameElement({
    required super.id,
    this.name,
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
  }) : super(rawType: ExcalidrawElementType.frame.jsonValue);

  ExcalidrawFrameElement._fromBaseData(super.data, {this.name})
    : super.fromBaseData();

  /// Parses an [ExcalidrawFrameElement] from JSON.
  factory ExcalidrawFrameElement.fromJson(Map<String, Object?> json) {
    final baseData = ExcalidrawElementBaseData.fromJson(
      json,
      extraKnownKeys: knownFrameKeys,
    );
    return ExcalidrawFrameElement._fromBaseData(
      baseData,
      name: parseJsonNullableString(json['name']),
    );
  }

  /// JSON keys specific to `frame` elements.
  static const Set<String> knownFrameKeys = <String>{'name'};

  /// Optional display name of the frame.
  final String? name;

  /// Returns a copy of this frame element with the given fields replaced.
  ExcalidrawFrameElement copyWith({
    String? id,
    Object? name = elementFieldUnset,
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
  }) => ExcalidrawFrameElement._fromBaseData(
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
    name: identical(name, elementFieldUnset) ? this.name : name as String?,
  );

  @override
  ExcalidrawFrameElement copyWithVersion({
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
  ExcalidrawFrameElement copyWithPosition({double? x, double? y}) =>
      copyWith(x: x, y: y);

  @override
  ExcalidrawFrameElement copyWithGroupIds(List<String> groupIds) =>
      copyWith(groupIds: groupIds);

  @override
  ExcalidrawFrameElement copyWithIndex(String? index) => copyWith(index: index);

  @override
  ExcalidrawFrameElement copyWithGeometry({
    double? x,
    double? y,
    double? width,
    double? height,
    double? angle,
  }) => copyWith(x: x, y: y, width: width, height: height, angle: angle);

  @override
  ExcalidrawFrameElement copyWithStyle({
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
  ExcalidrawFrameElement duplicateWith({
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
  Map<String, Object?> toJson() {
    final result = toBaseJson();
    result['name'] = name;
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExcalidrawFrameElement &&
          baseEquals(other) &&
          other.name == name);

  @override
  int get hashCode => Object.hash(baseHashCode, name);
}

bool _listEquals<T>(List<T> a, List<T> b) {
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
