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
