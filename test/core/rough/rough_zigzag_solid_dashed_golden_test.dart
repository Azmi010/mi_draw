import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

import '../../support/geometry_golden.dart';
import '../../support/oracle_reader.dart';

OracleDrawable _toOracleDrawable(Drawable drawable) => OracleDrawable(
  shape: drawable.shape,
  sets: drawable.sets
      .map(
        (s) => OracleOpSet(
          type: s.type.name,
          ops: s.ops.map((o) => OracleOp(op: o.op.name, data: o.data)).toList(),
          svgPathExact: '',
          svgPathRounded: '',
        ),
      )
      .toList(),
);

double _getCornerRadius(double x, Map<String, dynamic> roundness) {
  final type = (roundness['type'] as num).toInt();
  const defaultProportionalRadius = 0.25;
  const defaultAdaptiveRadius = 32.0;
  final value = (roundness['value'] as num?)?.toDouble();

  if (type == 1 || type == 2) {
    return x * (value ?? defaultProportionalRadius);
  }
  if (type == 3) {
    final fixedRadius = value ?? defaultAdaptiveRadius;
    const cutoffSize = defaultAdaptiveRadius / defaultProportionalRadius;
    if (x <= cutoffSize) {
      return x * defaultProportionalRadius;
    }
    return fixedRadius;
  }
  return 0;
}

RoughOptions _shapeOptionsFromJson(Map<String, dynamic> raw) {
  final type = raw['type'] as String;
  final seed = (raw['seed'] as num).toInt();
  final roughness = (raw['roughness'] as num).toDouble();
  final strokeWidth = (raw['strokeWidth'] as num).toDouble();
  final strokeStyle = raw['strokeStyle'] as String;
  final fillStyle = raw['fillStyle'] as String;
  final bg = raw['backgroundColor'] as String;
  final width = (raw['width'] as num).toDouble();
  final height = (raw['height'] as num).toDouble();
  final hasRoundness = raw['roundness'] != null;
  final canChangeRoundness = type != 'rectangle';
  final isEllipse = type == 'ellipse';

  final maxSize = math.max(width, height);
  final minSize = math.min(width, height);
  final double adjustedRoughness;
  if ((minSize >= 20 && maxSize >= 50) ||
      (minSize >= 15 && hasRoundness && canChangeRoundness)) {
    adjustedRoughness = roughness;
  } else {
    adjustedRoughness = math.min(roughness / (maxSize < 10 ? 3 : 2), 2.5);
  }

  return RoughOptions(
    seed: seed,
    disableMultiStroke: strokeStyle != 'solid',
    strokeWidth: strokeStyle != 'solid' ? strokeWidth + 0.5 : strokeWidth,
    fillWeight: strokeWidth / 2,
    hachureGap: strokeWidth * 4,
    roughness: adjustedRoughness,
    fill: bg == 'transparent' ? null : bg,
    fillStyle: fillStyle,
    curveFitting: isEllipse ? 1.0 : 0.95,
    preserveVertices: roughness < 2,
  );
}

Drawable _generateElement(RoughGenerator generator, Map<String, dynamic> raw) {
  final type = raw['type'] as String;
  final w = (raw['width'] as num).toDouble();
  final h = (raw['height'] as num).toDouble();
  final roundness = raw['roundness'] as Map<String, dynamic>?;
  final opts = _shapeOptionsFromJson(raw);

  switch (type) {
    case 'rectangle':
      if (roundness == null) {
        return generator.rectangle(0, 0, w, h, opts);
      }
      final r = _getCornerRadius(math.min(w, h), roundness);
      final d =
          'M $r 0 L ${w - r} 0 Q $w 0, $w $r L $w ${h - r} '
          'Q $w $h, ${w - r} $h L $r $h Q 0 $h, 0 ${h - r} '
          'L 0 $r Q 0 0, $r 0';
      return generator.path(d, opts);
    case 'ellipse':
      return generator.ellipse(w / 2, h / 2, w, h, opts);
    case 'diamond':
      final topX = (w / 2).floorToDouble() + 1;
      final rightY = (h / 2).floorToDouble() + 1;
      return generator.polygon([
        Point2D(topX, 0),
        Point2D(w, rightY),
        Point2D(topX, h),
        Point2D(0, rightY),
      ], opts);
    case 'line':
      final pts = (raw['points'] as List<dynamic>)
          .map((p) => Point2D.fromJson(p as List<Object?>))
          .toList();
      return generator.curve(pts, opts);
    default:
      throw UnsupportedError('Unsupported type: $type');
  }
}

void main() {
  const generator = RoughGenerator();

  group('RoughGenerator zigzag, solid, dashed, and dotted', () {
    test('golden: 60 zigzag/solid elements across 10 seeds', () {
      final oracleFileObj = File(
        'spikes/s05_rough_part2/oracle_out/fills_10seeds.oracle.json',
      );
      if (!oracleFileObj.existsSync()) {
        markTestSkipped('Spike oracle output not present.');
        return;
      }
      final sceneJson = jsonDecode(
        File('spikes/s05_rough_part2/fills_10seeds.excalidraw')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final oracleFile = OracleScene.fromFile(oracleFileObj);

      final rawElements = <String, Map<String, dynamic>>{
        for (final e in sceneJson['elements'] as List<dynamic>)
          (e as Map<String, dynamic>)['id'] as String: e,
      };

      var checked = 0;
      for (final oracleElement in oracleFile.elements) {
        final raw = rawElements[oracleElement.id]!;
        final fillStyle = raw['fillStyle'] as String;
        if (fillStyle != 'zigzag' && fillStyle != 'solid') {
          continue;
        }

        final drawable = _generateElement(generator, raw);
        expect(
          [_toOracleDrawable(drawable)],
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Golden mismatch on ${oracleElement.id} ($fillStyle)',
        );
        checked++;
      }

      expect(checked, 60);
    });

    test('golden: corpus 05_fills_all_styles zigzag & solid', () {
      final oracleFileObj = File(
        'test/fixtures/oracle/05_fills_all_styles.oracle.json',
      );
      if (!oracleFileObj.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }
      final sceneJson = jsonDecode(
        File('test/fixtures/05_fills_all_styles.excalidraw').readAsStringSync(),
      ) as Map<String, dynamic>;
      final oracleFile = OracleScene.fromFile(oracleFileObj);

      final rawElements = <String, Map<String, dynamic>>{
        for (final e in sceneJson['elements'] as List<dynamic>)
          (e as Map<String, dynamic>)['id'] as String: e,
      };

      var checked = 0;
      for (final oracleElement in oracleFile.elements) {
        final raw = rawElements[oracleElement.id]!;
        final fillStyle = raw['fillStyle'] as String;
        final bg = raw['backgroundColor'] as String;
        if (bg == 'transparent' ||
            (fillStyle != 'zigzag' && fillStyle != 'solid')) {
          continue;
        }

        final drawable = _generateElement(generator, raw);
        expect(
          [_toOracleDrawable(drawable)],
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Golden mismatch on corpus ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, greaterThanOrEqualTo(2));
    });

    test('golden: corpus 06_strokes_and_roughness (dashed, dotted, tiny)', () {
      final oracleFileObj = File(
        'test/fixtures/oracle/06_strokes_and_roughness.oracle.json',
      );
      if (!oracleFileObj.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }
      final sceneJson = jsonDecode(
        File('test/fixtures/06_strokes_and_roughness.excalidraw')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final oracleFile = OracleScene.fromFile(oracleFileObj);

      final rawElements = <String, Map<String, dynamic>>{
        for (final e in sceneJson['elements'] as List<dynamic>)
          (e as Map<String, dynamic>)['id'] as String: e,
      };

      var checked = 0;
      for (final oracleElement in oracleFile.elements) {
        final raw = rawElements[oracleElement.id]!;
        final drawable = _generateElement(generator, raw);
        expect(
          [_toOracleDrawable(drawable)],
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Golden mismatch on corpus ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, 4);
    });
  });
}
