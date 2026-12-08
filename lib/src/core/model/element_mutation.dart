import 'dart:math' as math;

import 'excalidraw_element.dart';

final math.Random _defaultRandom = math.Random();

int _defaultNow() => DateTime.now().millisecondsSinceEpoch;

/// Generates a 31-bit non-negative `versionNonce` integer compatible with
/// Excalidraw's `randomInteger()`.
///
/// If [exclude] is provided and the drawn value matches it, adjusts the result
/// so consecutive version bumps always produce a distinct `versionNonce`.
int generateVersionNonce({math.Random? random, int? exclude}) {
  final rng = random ?? _defaultRandom;
  var value = rng.nextInt(0x7fffffff);
  if (exclude != null && value == exclude) {
    value = (value + 1) & 0x7fffffff;
    if (value == exclude) {
      value = (value + 1) & 0x7fffffff;
    }
  }
  return value;
}

/// Returns a copy of [element] with an incremented `version` (or explicit
/// [version]), a fresh `versionNonce`, and `updated` set to [now] (or current
/// epoch milliseconds).
T bumpElementVersion<T extends ExcalidrawElement>(
  T element, {
  int? version,
  math.Random? random,
  int Function()? now,
}) {
  final nextVersion = version ?? (element.version + 1);
  final nextNonce = generateVersionNonce(
    random: random,
    exclude: element.versionNonce,
  );
  final nextUpdated = (now ?? _defaultNow)();
  return element.copyWithVersion(
    version: nextVersion,
    versionNonce: nextNonce,
    updated: nextUpdated,
  ) as T;
}

/// Applies [updater] to [element] and, when the element changes and
/// [bumpVersion] is `true`, increments `version`, mints a new `versionNonce`,
/// and updates `updated`.
///
/// Returns [element] unchanged if [updater] produces an equal instance.
T mutateElement<T extends ExcalidrawElement>(
  T element,
  T Function(T current) updater, {
  bool bumpVersion = true,
  math.Random? random,
  int Function()? now,
}) {
  final next = updater(element);
  if (identical(next, element) || next == element) {
    return element;
  }
  if (!bumpVersion) {
    return next;
  }
  final targetVersion = next.version > element.version
      ? next.version
      : element.version + 1;
  return bumpElementVersion(
    next,
    version: targetVersion,
    random: random,
    now: now,
  );
}

/// Marks [element] as soft-deleted (`isDeleted = true`) while bumping its
/// `version`, `versionNonce`, and `updated` timestamp.
///
/// Returns [element] unchanged if it is already deleted.
T softDeleteElement<T extends ExcalidrawElement>(
  T element, {
  math.Random? random,
  int Function()? now,
}) {
  if (element.isDeleted) {
    return element;
  }
  final nextNonce = generateVersionNonce(
    random: random,
    exclude: element.versionNonce,
  );
  final nextUpdated = (now ?? _defaultNow)();
  return element.copyWithVersion(
    version: element.version + 1,
    versionNonce: nextNonce,
    updated: nextUpdated,
    isDeleted: true,
  ) as T;
}

/// Returns a copy of [element] translated by ([dx], [dy]) in scene coordinates.
///
/// Returns [element] unchanged if `dx == 0 && dy == 0`.
T translateElement<T extends ExcalidrawElement>(
  T element, {
  required double dx,
  required double dy,
}) {
  if (dx == 0 && dy == 0) {
    return element;
  }
  return element.copyWithPosition(x: element.x + dx, y: element.y + dy) as T;
}
