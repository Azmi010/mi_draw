import 'dart:collection';

/// Deep-copies and freezes JSON-compatible values ([Map], [List], or primitives)
/// so model instances remain immutable and isolated from external mutation.
Object? deepFreezeJsonValue(Object? value) {
  if (value is Map) {
    final copy = <String, Object?>{};
    for (final entry in value.entries) {
      copy[entry.key.toString()] = deepFreezeJsonValue(entry.value);
    }
    return UnmodifiableMapView<String, Object?>(copy);
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(deepFreezeJsonValue));
  }
  return value;
}

/// Deep-copies a JSON-compatible [Map] into an unmodifiable map view.
Map<String, Object?> deepFreezeJsonMap(Map<String, Object?> map) {
  final copy = <String, Object?>{};
  for (final entry in map.entries) {
    copy[entry.key] = deepFreezeJsonValue(entry.value);
  }
  return UnmodifiableMapView<String, Object?>(copy);
}

/// Deep-copies JSON-compatible values into mutable [Map] and [List] instances
/// suitable for JSON serialization output.
Object? deepCopyMutableJsonValue(Object? value) {
  if (value is Map) {
    final copy = <String, Object?>{};
    for (final entry in value.entries) {
      copy[entry.key.toString()] = deepCopyMutableJsonValue(entry.value);
    }
    return copy;
  }
  if (value is List) {
    return value.map(deepCopyMutableJsonValue).toList();
  }
  return value;
}

/// Deep structural equality for JSON-compatible values.
bool deepEqualsJsonValue(Object? a, Object? b) {
  if (identical(a, b)) {
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) {
      return false;
    }
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !deepEqualsJsonValue(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (!deepEqualsJsonValue(a[i], b[i])) {
        return false;
      }
    }
    return true;
  }
  return a == b;
}

/// Deep structural hash code for JSON-compatible values.
int deepHashJsonValue(Object? value) {
  if (value is Map) {
    return Object.hashAllUnordered(
      value.entries.map(
        (entry) => Object.hash(entry.key, deepHashJsonValue(entry.value)),
      ),
    );
  }
  if (value is List) {
    return Object.hashAll(value.map(deepHashJsonValue));
  }
  return value.hashCode;
}

/// Parses a JSON number as [double], returning [fallback] if absent or invalid.
double parseJsonDouble(Object? value, {double fallback = 0.0}) {
  if (value is num) {
    return value.toDouble();
  }
  return fallback;
}

/// Parses a JSON number as [int], returning [fallback] if absent or invalid.
int parseJsonInt(Object? value, {int fallback = 0}) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return fallback;
}

/// Parses a JSON value as [String], returning [fallback] if absent or invalid.
String parseJsonString(Object? value, {String fallback = ''}) {
  if (value is String) {
    return value;
  }
  return fallback;
}

/// Parses a JSON value as nullable [String].
String? parseJsonNullableString(Object? value) {
  if (value is String) {
    return value;
  }
  return null;
}

/// Parses a JSON value as [bool], returning [fallback] if absent or invalid.
bool parseJsonBool(Object? value, {required bool fallback}) {
  if (value is bool) {
    return value;
  }
  return fallback;
}
