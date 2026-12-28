import 'dart:io';
import 'dart:math' as math;

import 'package:mi_draw/src/core/core.dart';

import '../test/support/oracle_reader.dart';

/// Measures exact geometry parity errors across all corpus fixtures against
/// Excalidraw `v0.18.1` oracle outputs (`T5.04`).
///
/// Usage:
///   dart run tool/measure_geometry_parity.dart
void main() {
  final fixturesDir = Directory('test/fixtures');
  final oracleDir = Directory('test/fixtures/oracle');

  if (!oracleDir.existsSync()) {
    stderr.writeln(
      'Oracle directory not found: ${oracleDir.path}\n'
      'Run: node tool/oracle/oracle.mjs',
    );
    exitCode = 1;
    return;
  }

  final corpusFiles =
      fixturesDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.excalidraw'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  var totalFixtures = 0;
  var totalElements = 0;
  var opaquePreservedCount = 0;
  var absCoordSamples = 0;
  var boundsSamples = 0;
  var drawableOpSamples = 0;
  var freehandPointSamples = 0;
  var freehandSvgExactMatches = 0;
  var freehandSvgTotal = 0;
  var arrowElementCount = 0;
  var elbowArrowCount = 0;
  var sceneBoundsSamples = 0;

  var maxAbsCoordsErr = 0.0;
  var maxBoundsErr = 0.0;
  var maxDrawableOpErr = 0.0;
  var maxArrowOpErr = 0.0;
  var maxElbowOpErr = 0.0;
  var maxFreehandErr = 0.0;
  var maxSceneBoundsErr = 0.0;

  var maxAbsCoordsRef = '';
  var maxBoundsRef = '';
  var maxDrawableOpRef = '';
  var maxArrowOpRef = '';
  var maxElbowOpRef = '';
  var maxFreehandRef = '';
  var maxSceneBoundsRef = '';

  final drawableErrsByType = <String, double>{};
  final drawableOpCountByType = <String, int>{};

  for (final fixtureFile in corpusFiles) {
    final fileName = fixtureFile.uri.pathSegments.last;
    final baseName = fileName.replaceFirst('.excalidraw', '');
    final oracleFile = File('${oracleDir.path}/$baseName.oracle.json');
    if (!oracleFile.existsSync()) {
      stderr.writeln('Skipping $baseName (missing oracle json).');
      continue;
    }
    totalFixtures++;

    final scene = SceneRestore.restoreSceneFromJsonString(
      fixtureFile.readAsStringSync(),
    );
    final oracle = OracleScene.fromFile(oracleFile);
    final byId = <String, ExcalidrawElement>{
      for (final e in scene.elements) e.id: e,
    };
    final oracleIds = <String>{
      for (final e in oracle.elements)
        if (!e.isDeleted) e.id,
    };

    for (final e in scene.elements) {
      if (!e.isDeleted &&
          e is ExcalidrawOpaqueElement &&
          !oracleIds.contains(e.id)) {
        opaquePreservedCount++;
      }
    }

    var hasLinearOrArrowLabel = false;

    for (final oracleEl in oracle.elements) {
      if (oracleEl.isDeleted) continue;
      final element = byId[oracleEl.id];
      if (element == null) continue;
      totalElements++;

      final isArrowLabel =
          element is ExcalidrawTextElement &&
          element.containerId != null &&
          byId[element.containerId!] is ExcalidrawArrowElement;
      final isMultiPointLinear =
          element is ExcalidrawLinearElement && element.points.length >= 2;

      if (isArrowLabel || isMultiPointLinear) {
        hasLinearOrArrowLabel = true;
      } else {
        final ac = getElementAbsoluteCoords(element);
        final actualAc = <double>[ac.x1, ac.y1, ac.x2, ac.y2, ac.cx, ac.cy];
        for (var i = 0; i < 6; i++) {
          final err = (actualAc[i] - oracleEl.absoluteCoords[i]).abs();
          absCoordSamples++;
          if (err > maxAbsCoordsErr) {
            maxAbsCoordsErr = err;
            maxAbsCoordsRef = '$baseName/${oracleEl.id}';
          }
        }

        final b = getElementBounds(element).toList();
        for (var i = 0; i < 4; i++) {
          final err = (b[i] - oracleEl.bounds[i]).abs();
          boundsSamples++;
          if (err > maxBoundsErr) {
            maxBoundsErr = err;
            maxBoundsRef = '$baseName/${oracleEl.id}';
          }
        }
      }

      if (element is ExcalidrawRectangleElement ||
          element is ExcalidrawEllipseElement ||
          element is ExcalidrawDiamondElement ||
          element is ExcalidrawLinearElement) {
        final actualDrawables = generateElementDrawables(element);
        final typeKey = element.type.jsonValue;
        final isArrow = element is ExcalidrawArrowElement;
        final isElbow =
            element is ExcalidrawArrowElement && element.elbowed == true;
        if (isArrow) arrowElementCount++;
        if (isElbow) elbowArrowCount++;

        final mismatchReasons = <String>[];
        if (actualDrawables.length != oracleEl.drawables.length) {
          mismatchReasons.add(
            'drawables len ${actualDrawables.length} != ${oracleEl.drawables.length}',
          );
        }
        final dCount = math.min(
          actualDrawables.length,
          oracleEl.drawables.length,
        );
        for (var d = 0; d < dCount; d++) {
          final ad = actualDrawables[d];
          final od = oracleEl.drawables[d];
          if (ad.sets.length != od.sets.length) {
            mismatchReasons.add(
              'd[$d].sets len ${ad.sets.length} != ${od.sets.length}',
            );
          }
          final sCount = math.min(ad.sets.length, od.sets.length);
          for (var s = 0; s < sCount; s++) {
            final aSet = ad.sets[s];
            final oSet = od.sets[s];
            if (aSet.ops.length != oSet.ops.length) {
              mismatchReasons.add(
                'd[$d].s[$s].ops len ${aSet.ops.length} != ${oSet.ops.length}',
              );
            }
            final oCount = math.min(aSet.ops.length, oSet.ops.length);
            for (var o = 0; o < oCount; o++) {
              final aOp = aSet.ops[o];
              final oOp = oSet.ops[o];
              final kCount = math.min(aOp.data.length, oOp.data.length);
              for (var k = 0; k < kCount; k++) {
                final err = (aOp.data[k] - oOp.data[k]).abs();
                drawableOpSamples++;
                drawableOpCountByType[typeKey] =
                    (drawableOpCountByType[typeKey] ?? 0) + 1;
                final prevTypeErr = drawableErrsByType[typeKey] ?? 0.0;
                if (err > prevTypeErr) {
                  drawableErrsByType[typeKey] = err;
                }
                if (err > maxDrawableOpErr) {
                  maxDrawableOpErr = err;
                  maxDrawableOpRef = '$baseName/${oracleEl.id}';
                }
                if (isArrow && err > maxArrowOpErr) {
                  maxArrowOpErr = err;
                  maxArrowOpRef = '$baseName/${oracleEl.id}';
                }
                if (isElbow && err > maxElbowOpErr) {
                  maxElbowOpErr = err;
                  maxElbowOpRef = '$baseName/${oracleEl.id}';
                }
              }
            }
          }
        }
        if (mismatchReasons.isNotEmpty) {
          stderr.writeln(
            'STRUCTURAL MISMATCH $baseName/${oracleEl.id}: '
            '${mismatchReasons.join(", ")}',
          );
        }
      } else if (element is ExcalidrawFreedrawElement &&
          oracleEl.freehand != null) {
        final outline = getFreeDrawOutline(element);
        final expected = oracleEl.freehand!.outline;
        final count = math.min(outline.length, expected.length);
        for (var i = 0; i < count; i++) {
          final dx = (outline[i].x - expected[i][0]).abs();
          final dy = (outline[i].y - expected[i][1]).abs();
          final err = math.max(dx, dy);
          freehandPointSamples++;
          if (err > maxFreehandErr) {
            maxFreehandErr = err;
            maxFreehandRef = '$baseName/${oracleEl.id}';
          }
        }
        freehandSvgTotal++;
        if (getFreeDrawSvgPath(outline) == oracleEl.freehand!.svgPath) {
          freehandSvgExactMatches++;
        }
      }
    }

    final activeOracleMatched = scene.elements
        .where((e) => !e.isDeleted && oracleIds.contains(e.id))
        .toList();
    if (activeOracleMatched.isNotEmpty && !hasLinearOrArrowLabel) {
      final sb = getCommonBounds(activeOracleMatched).toList();
      for (var i = 0; i < 4; i++) {
        final err = (sb[i] - oracle.sceneBounds[i]).abs();
        sceneBoundsSamples++;
        if (err > maxSceneBoundsErr) {
          maxSceneBoundsErr = err;
          maxSceneBoundsRef = baseName;
        }
      }
    }
  }

  stdout
    ..writeln('=== mi_draw Geometry Parity Summary (T5.04) ===')
    ..writeln('Fixtures checked      : $totalFixtures')
    ..writeln('Oracle elements       : $totalElements')
    ..writeln('Opaque preserved only : $opaquePreservedCount')
    ..writeln('Arrows / Elbow arrows : $arrowElementCount / $elbowArrowCount')
    ..writeln(
      'absoluteCoords maxErr : ${maxAbsCoordsErr.toStringAsExponential(3)} px '
      '($absCoordSamples values, worst: $maxAbsCoordsRef)',
    )
    ..writeln(
      'elementBounds maxErr  : ${maxBoundsErr.toStringAsExponential(3)} px '
      '($boundsSamples values, worst: $maxBoundsRef)',
    )
    ..writeln(
      'sceneBounds maxErr    : ${maxSceneBoundsErr.toStringAsExponential(3)} px '
      '($sceneBoundsSamples values, worst: $maxSceneBoundsRef)',
    )
    ..writeln(
      'drawableOp maxErr     : ${maxDrawableOpErr.toStringAsExponential(3)} px '
      '($drawableOpSamples coords, worst: $maxDrawableOpRef)',
    )
    ..writeln(
      'arrowOp maxErr        : ${maxArrowOpErr.toStringAsExponential(3)} px '
      '(worst: $maxArrowOpRef)',
    )
    ..writeln(
      'elbowOp maxErr        : ${maxElbowOpErr.toStringAsExponential(3)} px '
      '(worst: $maxElbowOpRef)',
    )
    ..writeln(
      'freehand maxErr       : ${maxFreehandErr.toStringAsExponential(3)} px '
      '($freehandPointSamples points, worst: $maxFreehandRef)',
    )
    ..writeln(
      'freehand SVG exact    : $freehandSvgExactMatches / $freehandSvgTotal',
    )
    ..writeln('\nPer-type drawable op max error:');

  final sortedTypes = drawableErrsByType.keys.toList()..sort();
  for (final t in sortedTypes) {
    final err = drawableErrsByType[t]!;
    final cnt = drawableOpCountByType[t]!;
    stdout.writeln(
      '  - ${t.padRight(10)}: ${err.toStringAsExponential(3)} px ($cnt coords)',
    );
  }
}
