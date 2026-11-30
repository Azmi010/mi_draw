/// Known Excalidraw element types in schema v2 (`@excalidraw/excalidraw@0.18.1`).
enum ExcalidrawElementType {
  rectangle('rectangle'),
  ellipse('ellipse'),
  diamond('diamond'),
  line('line'),
  arrow('arrow'),
  freedraw('freedraw'),
  text('text'),
  image('image'),
  frame('frame'),
  magicframe('magicframe'),
  embeddable('embeddable'),
  iframe('iframe'),
  unknown('unknown');

  const ExcalidrawElementType(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses an Excalidraw element `type` string.
  ///
  /// Unrecognized values map to [ExcalidrawElementType.unknown] so unknown
  /// future element types can still be preserved opaquely.
  static ExcalidrawElementType fromJson(String? value) {
    for (final type in ExcalidrawElementType.values) {
      if (type != ExcalidrawElementType.unknown && type.jsonValue == value) {
        return type;
      }
    }
    return ExcalidrawElementType.unknown;
  }
}

/// Fill style options supported by Excalidraw elements.
enum FillStyle {
  hachure('hachure'),
  crossHatch('cross-hatch'),
  solid('solid'),
  zigzag('zigzag');

  const FillStyle(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses a [FillStyle] from JSON, returning [fallback] if unrecognized.
  static FillStyle fromJson(
    String? value, {
    FillStyle fallback = FillStyle.solid,
  }) {
    for (final style in FillStyle.values) {
      if (style.jsonValue == value) {
        return style;
      }
    }
    return fallback;
  }
}

/// Stroke style options supported by Excalidraw elements.
enum StrokeStyle {
  solid('solid'),
  dashed('dashed'),
  dotted('dotted');

  const StrokeStyle(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses a [StrokeStyle] from JSON, returning [fallback] if unrecognized.
  static StrokeStyle fromJson(
    String? value, {
    StrokeStyle fallback = StrokeStyle.solid,
  }) {
    for (final style in StrokeStyle.values) {
      if (style.jsonValue == value) {
        return style;
      }
    }
    return fallback;
  }
}

/// Corner roundness modes in Excalidraw schema v2.
enum RoundnessType {
  /// Legacy roundness (`ROUNDNESS.LEGACY = 1`).
  legacy(1),

  /// Proportional radius (`ROUNDNESS.PROPORTIONAL_RADIUS = 2`).
  proportionalRadius(2),

  /// Adaptive radius (`ROUNDNESS.ADAPTIVE_RADIUS = 3`).
  adaptiveRadius(3);

  const RoundnessType(this.jsonValue);

  /// The integer value stored in `roundness.type`.
  final int jsonValue;

  /// Parses a [RoundnessType] from its integer JSON value, or `null`.
  static RoundnessType? fromJson(int? value) {
    for (final type in RoundnessType.values) {
      if (type.jsonValue == value) {
        return type;
      }
    }
    return null;
  }
}

/// Element types that can appear in `boundElements`.
enum BoundElementType {
  arrow('arrow'),
  text('text'),
  unknown('unknown');

  const BoundElementType(this.jsonValue);

  /// The serialized string value in `boundElements[].type`.
  final String jsonValue;

  /// Parses a [BoundElementType] from JSON, returning [unknown] if unrecognized.
  static BoundElementType fromJson(String? value) {
    for (final type in BoundElementType.values) {
      if (type != BoundElementType.unknown && type.jsonValue == value) {
        return type;
      }
    }
    return BoundElementType.unknown;
  }
}

/// Arrowhead shapes supported by Excalidraw linear elements.
enum Arrowhead {
  arrow('arrow'),
  bar('bar'),
  dot('dot'),
  circle('circle'),
  circleOutline('circle_outline'),
  triangle('triangle'),
  triangleOutline('triangle_outline'),
  diamond('diamond'),
  diamondOutline('diamond_outline'),
  crowfootOne('crowfoot_one'),
  crowfootMany('crowfoot_many'),
  crowfootOneOrMany('crowfoot_one_or_many'),
  unknown('unknown');

  const Arrowhead(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses an [Arrowhead] from JSON, returning [unknown] if unrecognized.
  static Arrowhead fromJson(String? value) {
    for (final head in Arrowhead.values) {
      if (head != Arrowhead.unknown && head.jsonValue == value) {
        return head;
      }
    }
    return Arrowhead.unknown;
  }
}

/// Horizontal text alignment options in Excalidraw.
enum TextAlign {
  left('left'),
  center('center'),
  right('right');

  const TextAlign(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses a [TextAlign] from JSON, returning [fallback] if unrecognized.
  static TextAlign fromJson(
    String? value, {
    TextAlign fallback = TextAlign.left,
  }) {
    for (final align in TextAlign.values) {
      if (align.jsonValue == value) {
        return align;
      }
    }
    return fallback;
  }
}

/// Vertical text alignment options in Excalidraw.
enum VerticalAlign {
  top('top'),
  middle('middle'),
  bottom('bottom');

  const VerticalAlign(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses a [VerticalAlign] from JSON, returning [fallback] if unrecognized.
  static VerticalAlign fromJson(
    String? value, {
    VerticalAlign fallback = VerticalAlign.top,
  }) {
    for (final align in VerticalAlign.values) {
      if (align.jsonValue == value) {
        return align;
      }
    }
    return fallback;
  }
}

/// Load/save status of an embedded image element.
enum ImageStatus {
  pending('pending'),
  saved('saved'),
  error('error');

  const ImageStatus(this.jsonValue);

  /// The serialized string value in `.excalidraw` JSON.
  final String jsonValue;

  /// Parses an [ImageStatus] from JSON, returning [fallback] if unrecognized.
  static ImageStatus fromJson(
    String? value, {
    ImageStatus fallback = ImageStatus.pending,
  }) {
    for (final status in ImageStatus.values) {
      if (status.jsonValue == value) {
        return status;
      }
    }
    return fallback;
  }
}
