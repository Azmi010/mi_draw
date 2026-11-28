// All model value objects in this file are immutable (final fields + unmodifiable maps).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'element_enums.dart';
import 'json_utils.dart';

/// Corner roundness configuration on an Excalidraw element.
class Roundness {
  /// Creates a [Roundness] configuration.
  Roundness({
    required this.type,
    this.value,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses a [Roundness] object from JSON.
  factory Roundness.fromJson(Map<String, Object?> json) {
    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key != 'type' && entry.key != 'value') {
        unknown[entry.key] = entry.value;
      }
    }
    final rawValue = json['value'];
    return Roundness(
      type: parseJsonInt(
        json['type'],
        fallback: RoundnessType.adaptiveRadius.jsonValue,
      ),
      value: rawValue is num ? rawValue.toDouble() : null,
      unknownProperties: unknown,
    );
  }

  /// Numeric roundness type (`1` legacy, `2` proportional, `3` adaptive).
  final int type;

  /// Optional explicit radius value.
  final double? value;

  /// Additional unrecognized fields preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Typed [RoundnessType] if [type] matches a known Excalidraw mode.
  RoundnessType? get roundnessType => RoundnessType.fromJson(type);

  /// Serializes this [Roundness] to a JSON-compatible map.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{
      'type': type,
      if (value != null) 'value': value,
    };
    for (final entry in unknownProperties.entries) {
      result.putIfAbsent(
        entry.key,
        () => deepCopyMutableJsonValue(entry.value),
      );
    }
    return result;
  }

  // All fields are final and unknownProperties is unmodifiable.
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Roundness &&
        other.type == type &&
        other.value == value &&
        deepEqualsJsonValue(other.unknownProperties, unknownProperties);
  }

  @override
  int get hashCode =>
      Object.hash(type, value, deepHashJsonValue(unknownProperties));
}

/// Reference to an element bound to a container or linear element.
class BoundElement {
  /// Creates a [BoundElement] reference.
  BoundElement({
    required this.id,
    required this.type,
    Map<String, Object?> unknownProperties = const <String, Object?>{},
  }) : unknownProperties = deepFreezeJsonMap(unknownProperties);

  /// Parses a [BoundElement] reference from JSON.
  factory BoundElement.fromJson(Map<String, Object?> json) {
    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key != 'id' && entry.key != 'type') {
        unknown[entry.key] = entry.value;
      }
    }
    return BoundElement(
      id: parseJsonString(json['id']),
      type: parseJsonString(json['type']),
      unknownProperties: unknown,
    );
  }

  /// Identifier of the bound element.
  final String id;

  /// Raw bound element type string (e.g. `'arrow'` or `'text'`).
  final String type;

  /// Additional unrecognized fields preserved for round-trip fidelity.
  final Map<String, Object?> unknownProperties;

  /// Typed [BoundElementType] for [type].
  BoundElementType get boundType => BoundElementType.fromJson(type);

  /// Serializes this [BoundElement] to a JSON-compatible map.
  Map<String, Object?> toJson() {
    final result = <String, Object?>{'id': id, 'type': type};
    for (final entry in unknownProperties.entries) {
      result.putIfAbsent(
        entry.key,
        () => deepCopyMutableJsonValue(entry.value),
      );
    }
    return result;
  }

  // All fields are final and unknownProperties is unmodifiable.
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is BoundElement &&
        other.id == id &&
        other.type == type &&
        deepEqualsJsonValue(other.unknownProperties, unknownProperties);
  }

  @override
  int get hashCode =>
      Object.hash(id, type, deepHashJsonValue(unknownProperties));
}
