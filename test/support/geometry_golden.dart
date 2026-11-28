import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'oracle_reader.dart';

/// Configurable coordinate tolerances for geometry golden comparisons.
///
/// Defaults align with ADR-0002 (`<= 1e-6 px` for rough/freehand/bounds).
class GeometryTolerance {
  const GeometryTolerance({
    this.coord = 1e-6,
    this.bounds = 1e-6,
    this.freehand = 1e-6,
  });

  /// Strict ADR-0002 tolerance (`1e-6 px`).
  static const GeometryTolerance strict = GeometryTolerance();

  /// Relaxed tolerance (`1e-2 px`) for iterative bezier/ellipse solvers.
  static const GeometryTolerance numericalSolver = GeometryTolerance(
    coord: 1e-2,
    bounds: 1e-2,
  );

  final double coord;
  final double bounds;
  final double freehand;
}

/// A single structural or numeric mismatch found during golden comparison.
class GeometryMismatch {
  const GeometryMismatch({
    required this.location,
    required this.message,
    this.diff,
  });

  final String location;
  final String message;
  final double? diff;

  @override
  String toString() => diff == null
      ? '$location: $message'
      : '$location: $message (diff: $diff)';
}

/// Result of comparing actual geometry against oracle reference data.
class GeometryComparisonResult {
  const GeometryComparisonResult({
    required this.maxDiff,
    required this.mismatches,
  });

  final double maxDiff;
  final List<GeometryMismatch> mismatches;

  bool get isMatch => mismatches.isEmpty;

  String formatReport({int maxItems = 10}) {
    if (isMatch) {
      return 'Geometry match (maxDiff: $maxDiff)';
    }
    final shown = mismatches.take(maxItems).map((m) => '  - $m').join('\n');
    final extra = mismatches.length > maxItems
        ? '\n  ... and ${mismatches.length - maxItems} more mismatch(es)'
        : '';
    return 'Geometry mismatch (${mismatches.length} issue(s), maxDiff: $maxDiff):\n'
        '$shown$extra';
  }
}

/// Compares two lists of [OracleOp]s within [tolerance].
GeometryComparisonResult compareOps(
  List<OracleOp> actual,
  List<OracleOp> expected, {
  double tolerance = 1e-6,
  String prefix = 'ops',
}) {
  final mismatches = <GeometryMismatch>[];
  var maxDiff = 0.0;

  if (actual.length != expected.length) {
    mismatches.add(
      GeometryMismatch(
        location: prefix,
        message:
            'op count mismatch: expected ${expected.length}, got ${actual.length}',
      ),
    );
  }

  final count = math.min(actual.length, expected.length);
  for (var i = 0; i < count; i++) {
    final a = actual[i];
    final e = expected[i];
    final opLoc = '$prefix[$i]';

    if (a.op != e.op) {
      mismatches.add(
        GeometryMismatch(
          location: opLoc,
          message: 'op type mismatch: expected "${e.op}", got "${a.op}"',
        ),
      );
    }

    if (a.data.length != e.data.length) {
      mismatches.add(
        GeometryMismatch(
          location: '$opLoc.data',
          message:
              'data length mismatch: expected ${e.data.length}, got ${a.data.length}',
        ),
      );
    }

    final dataCount = math.min(a.data.length, e.data.length);
    for (var j = 0; j < dataCount; j++) {
      final diff = _compareDouble(
        a.data[j],
        e.data[j],
        tolerance: tolerance,
        location: '$opLoc.data[$j]',
        mismatches: mismatches,
      );
      if (diff > maxDiff) maxDiff = diff;
    }
  }

  return GeometryComparisonResult(maxDiff: maxDiff, mismatches: mismatches);
}

/// Compares two lists of [OracleOpSet]s within [tolerance].
GeometryComparisonResult compareOpSets(
  List<OracleOpSet> actual,
  List<OracleOpSet> expected, {
  double tolerance = 1e-6,
  String prefix = 'sets',
}) {
  final mismatches = <GeometryMismatch>[];
  var maxDiff = 0.0;

  if (actual.length != expected.length) {
    mismatches.add(
      GeometryMismatch(
        location: prefix,
        message:
            'set count mismatch: expected ${expected.length}, got ${actual.length}',
      ),
    );
  }

  final count = math.min(actual.length, expected.length);
  for (var i = 0; i < count; i++) {
    final a = actual[i];
    final e = expected[i];
    final setLoc = '$prefix[$i]';

    if (a.type != e.type) {
      mismatches.add(
        GeometryMismatch(
          location: setLoc,
          message: 'set type mismatch: expected "${e.type}", got "${a.type}"',
        ),
      );
    }

    final opsResult = compareOps(
      a.ops,
      e.ops,
      tolerance: tolerance,
      prefix: '$setLoc.ops',
    );
    if (opsResult.maxDiff > maxDiff) maxDiff = opsResult.maxDiff;
    mismatches.addAll(opsResult.mismatches);
  }

  return GeometryComparisonResult(maxDiff: maxDiff, mismatches: mismatches);
}

/// Compares two lists of [OracleDrawable]s using [tolerance].
GeometryComparisonResult compareDrawables(
  List<OracleDrawable> actual,
  List<OracleDrawable> expected, {
  GeometryTolerance tolerance = GeometryTolerance.strict,
  String prefix = 'drawables',
}) {
  final mismatches = <GeometryMismatch>[];
  var maxDiff = 0.0;

  if (actual.length != expected.length) {
    mismatches.add(
      GeometryMismatch(
        location: prefix,
        message:
            'drawable count mismatch: expected ${expected.length}, got ${actual.length}',
      ),
    );
  }

  final count = math.min(actual.length, expected.length);
  for (var i = 0; i < count; i++) {
    final a = actual[i];
    final e = expected[i];
    final loc = '$prefix[$i]';

    if (a.shape != e.shape) {
      mismatches.add(
        GeometryMismatch(
          location: loc,
          message:
              'drawable shape mismatch: expected "${e.shape}", got "${a.shape}"',
        ),
      );
    }

    final setsResult = compareOpSets(
      a.sets,
      e.sets,
      tolerance: tolerance.coord,
      prefix: '$loc.sets',
    );
    if (setsResult.maxDiff > maxDiff) maxDiff = setsResult.maxDiff;
    mismatches.addAll(setsResult.mismatches);
  }

  return GeometryComparisonResult(maxDiff: maxDiff, mismatches: mismatches);
}

/// Compares two freehand outlines (`List<[x, y]>`) within [tolerance].
GeometryComparisonResult compareFreehandOutline(
  List<List<double>> actual,
  List<List<double>> expected, {
  double tolerance = 1e-6,
  String prefix = 'freehand.outline',
}) {
  final mismatches = <GeometryMismatch>[];
  var maxDiff = 0.0;

  if (actual.length != expected.length) {
    mismatches.add(
      GeometryMismatch(
        location: prefix,
        message:
            'point count mismatch: expected ${expected.length}, got ${actual.length}',
      ),
    );
  }

  final count = math.min(actual.length, expected.length);
  for (var i = 0; i < count; i++) {
    final a = actual[i];
    final e = expected[i];
    final ptLoc = '$prefix[$i]';

    if (a.length != e.length) {
      mismatches.add(
        GeometryMismatch(
          location: ptLoc,
          message:
              'point dimension mismatch: expected ${e.length}, got ${a.length}',
        ),
      );
    }

    final dims = math.min(a.length, e.length);
    for (var j = 0; j < dims; j++) {
      final diff = _compareDouble(
        a[j],
        e[j],
        tolerance: tolerance,
        location: '$ptLoc[$j]',
        mismatches: mismatches,
      );
      if (diff > maxDiff) maxDiff = diff;
    }
  }

  return GeometryComparisonResult(maxDiff: maxDiff, mismatches: mismatches);
}

/// Compares two numeric coordinate vectors (e.g. `bounds` or `absoluteCoords`).
GeometryComparisonResult compareDoubleList(
  List<double> actual,
  List<double> expected, {
  double tolerance = 1e-6,
  String prefix = 'bounds',
}) {
  final mismatches = <GeometryMismatch>[];
  var maxDiff = 0.0;

  if (actual.length != expected.length) {
    mismatches.add(
      GeometryMismatch(
        location: prefix,
        message:
            'length mismatch: expected ${expected.length}, got ${actual.length}',
      ),
    );
  }

  final count = math.min(actual.length, expected.length);
  for (var i = 0; i < count; i++) {
    final diff = _compareDouble(
      actual[i],
      expected[i],
      tolerance: tolerance,
      location: '$prefix[$i]',
      mismatches: mismatches,
    );
    if (diff > maxDiff) maxDiff = diff;
  }

  return GeometryComparisonResult(maxDiff: maxDiff, mismatches: mismatches);
}

double _compareDouble(
  double actual,
  double expected, {
  required double tolerance,
  required String location,
  required List<GeometryMismatch> mismatches,
}) {
  if (actual.isNaN ||
      expected.isNaN ||
      actual.isInfinite ||
      expected.isInfinite) {
    if (actual != expected) {
      mismatches.add(
        GeometryMismatch(
          location: location,
          message: 'non-finite value: expected $expected, got $actual',
        ),
      );
    }
    return 0;
  }

  final diff = (actual - expected).abs();
  if (diff > tolerance) {
    mismatches.add(
      GeometryMismatch(
        location: location,
        message: 'expected $expected ± $tolerance, got $actual',
        diff: diff,
      ),
    );
  }
  return diff;
}

/// Matcher asserting that `List<OracleDrawable>` matches [expected] within [tolerance].
Matcher matchesOracleDrawables(
  List<OracleDrawable> expected, {
  GeometryTolerance tolerance = GeometryTolerance.strict,
}) => _GeometryMatcher<List<OracleDrawable>>(
  description: 'drawables matching oracle (coord <= ${tolerance.coord})',
  compare: (actual) => compareDrawables(actual, expected, tolerance: tolerance),
);

/// Matcher asserting that `List<OracleOpSet>` matches [expected] within [tolerance].
Matcher matchesOracleOpSets(
  List<OracleOpSet> expected, {
  double tolerance = 1e-6,
}) => _GeometryMatcher<List<OracleOpSet>>(
  description: 'opSets matching oracle (<= $tolerance)',
  compare: (actual) => compareOpSets(actual, expected, tolerance: tolerance),
);

/// Matcher asserting that a freehand outline matches [expected] within [tolerance].
Matcher matchesOracleFreehand(
  List<List<double>> expected, {
  double tolerance = 1e-6,
}) => _GeometryMatcher<List<List<double>>>(
  description: 'freehand outline matching oracle (<= $tolerance)',
  compare: (actual) =>
      compareFreehandOutline(actual, expected, tolerance: tolerance),
);

/// Matcher asserting that bounds/coordinate list matches [expected] within [tolerance].
Matcher matchesOracleBounds(List<double> expected, {double tolerance = 1e-6}) =>
    _GeometryMatcher<List<double>>(
      description: 'bounds matching oracle (<= $tolerance)',
      compare: (actual) =>
          compareDoubleList(actual, expected, tolerance: tolerance),
    );

class _GeometryMatcher<T> extends Matcher {
  const _GeometryMatcher({required this._description, required this.compare});

  final String _description;
  final GeometryComparisonResult Function(T actual) compare;

  @override
  bool matches(Object? item, Map<dynamic, dynamic> matchState) {
    if (item is! T) {
      matchState['typeError'] = 'Expected $T, got ${item.runtimeType}';
      return false;
    }
    final result = compare(item);
    matchState['result'] = result;
    return result.isMatch;
  }

  @override
  Description describe(Description description) =>
      description.add(_description);

  @override
  Description describeMismatch(
    Object? item,
    Description mismatchDescription,
    Map<dynamic, dynamic> matchState,
    bool verbose,
  ) {
    final typeError = matchState['typeError'] as String?;
    if (typeError != null) {
      return mismatchDescription.add(typeError);
    }
    final result = matchState['result'] as GeometryComparisonResult?;
    if (result != null) {
      return mismatchDescription.add(result.formatReport());
    }
    return mismatchDescription;
  }
}
