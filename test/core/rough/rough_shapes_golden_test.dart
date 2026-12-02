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
    // LEGACY (1) / PROPORTIONAL_RADIUS (2)
    return x * (value ?? defaultProportionalRadius);
  }
  if (type == 3) {
    // ADAPTIVE_RADIUS
    final fixedRadius = value ?? defaultAdaptiveRadius;
    const cutoffSize = defaultAdaptiveRadius / defaultProportionalRadius;
    if (x <= cutoffSize) {
      return x * defaultProportionalRadius;
    }
    return fixedRadius;
  }
  return 0;
}

RoughOptions _shapeOptionsFromJson(
  Map<String, dynamic> raw, {
  required bool isEllipse,
  required bool canChangeRoundness,
}) {
  final seed = (raw['seed'] as num).toInt();
  final roughness = (raw['roughness'] as num).toDouble();
  final strokeWidth = (raw['strokeWidth'] as num).toDouble();
  final strokeStyle = raw['strokeStyle'] as String;
  final width = (raw['width'] as num).toDouble();
  final height = (raw['height'] as num).toDouble();
  final hasRoundness = raw['roundness'] != null;

  final minSize = math.min(width, height);
  final maxSize = math.max(width, height);
  final isSmall = minSize < 20 || maxSize < 50;
  var adjustedRoughness = roughness;
  if (isSmall && !(hasRoundness && minSize >= 15)) {
    adjustedRoughness = math.min(roughness / (maxSize < 10 ? 3 : 2), 2.5);
  }

  return RoughOptions(
    seed: seed,
    disableMultiStroke: strokeStyle != 'solid',
    strokeWidth: strokeStyle != 'solid' ? strokeWidth + 0.5 : strokeWidth,
    fillWeight: strokeWidth / 2,
    hachureGap: strokeWidth * 4,
    roughness: adjustedRoughness,
    preserveVertices: roughness < 2,
    curveFitting: isEllipse ? 1.0 : 0.95,
  );
}

Drawable _generateShapeForFixture(
  RoughGenerator generator,
  Map<String, dynamic> raw,
) {
  final type = raw['type'] as String;
  final w = (raw['width'] as num).toDouble();
  final h = (raw['height'] as num).toDouble();
  final roundness = raw['roundness'] as Map<String, dynamic>?;
  final opts = _shapeOptionsFromJson(
    raw,
    isEllipse: type == 'ellipse',
    canChangeRoundness: type != 'rectangle',
  );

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
      const topY = 0.0;
      final rightX = w;
      final rightY = (h / 2).floorToDouble() + 1;
      final bottomX = topX;
      final bottomY = h;
      const leftX = 0.0;
      final leftY = rightY;
      if (roundness == null) {
        return generator.polygon([
          Point2D(topX, topY),
          Point2D(rightX, rightY),
          Point2D(bottomX, bottomY),
          Point2D(leftX, leftY),
        ], opts);
      }
      final vRad = _getCornerRadius((topX - leftX).abs(), roundness);
      final hRad = _getCornerRadius((rightY - topY).abs(), roundness);
      final d =
          'M ${topX + vRad} ${topY + hRad} '
          'L ${rightX - vRad} ${rightY - hRad} '
          'C $rightX $rightY, $rightX $rightY, '
          '${rightX - vRad} ${rightY + hRad} '
          'L ${bottomX + vRad} ${bottomY - hRad} '
          'C $bottomX $bottomY, $bottomX $bottomY, '
          '${bottomX - vRad} ${bottomY - hRad} '
          'L ${leftX + vRad} ${leftY + hRad} '
          'C $leftX $leftY, $leftX $leftY, '
          '${leftX + vRad} ${leftY - hRad} '
          'L ${topX - vRad} ${topY + hRad} '
          'C $topX $topY, $topX $topY, '
          '${topX + vRad} ${topY + hRad}';
      return generator.path(d, opts);
    default:
      throw UnsupportedError('Unsupported shape type: $type');
  }
}

void main() {
  const generator = RoughGenerator();

  void verifyFixture(String fixtureName, int expectedCount) {
    final oracleFileObj = File('test/fixtures/oracle/$fixtureName.oracle.json');
    if (!oracleFileObj.existsSync()) {
      markTestSkipped('Corpus oracle output not generated.');
      return;
    }
    final sceneJson = jsonDecode(
      File('test/fixtures/$fixtureName.excalidraw').readAsStringSync(),
    ) as Map<String, dynamic>;
    final oracleFile = OracleScene.fromFile(oracleFileObj);

    final rawElements = <String, Map<String, dynamic>>{
      for (final e in sceneJson['elements'] as List<dynamic>)
        (e as Map<String, dynamic>)['id'] as String: e,
    };

    var checked = 0;
    for (final oracleElement in oracleFile.elements) {
      final raw = rawElements[oracleElement.id]!;
      final drawable = _generateShapeForFixture(generator, raw);

      expect(
        [_toOracleDrawable(drawable)],
        matchesOracleDrawables(oracleElement.drawables),
        reason: 'Golden mismatch on $fixtureName/${oracleElement.id}',
      );
      checked++;
    }
    expect(checked, expectedCount);
  }

  group('RoughGenerator ellipse, polygon, and rounded rectangle', () {
    test('golden: 02_rectangles_basic (sharp + adaptive/legacy/rotated)', () {
      verifyFixture('02_rectangles_basic', 4);
    });

    test('golden: 03_ellipses_basic (circle, wide, tall rotated)', () {
      verifyFixture('03_ellipses_basic', 3);
    });

    test('golden: 04_diamonds_basic (sharp + rounded + rotated)', () {
      verifyFixture('04_diamonds_basic', 3);
    });

    test('ellipse with roughness 0 uses coreOnly circle points', () {
      final d = generator.ellipse(
        50,
        50,
        100,
        60,
        RoughOptions(seed: 1, roughness: 0, disableMultiStroke: true),
      );
      expect(d.shape, 'ellipse');
      expect(d.sets.single.ops.first.op, OpType.move);
      expect(
        d.sets.single.ops.skip(1).every((o) => o.op == OpType.bcurveTo),
        isTrue,
      );
    });

    test('path handles empty string and Z close commands', () {
      expect(generator.path('').sets, isEmpty);
      final closed = generator.path(
        'M 0 0 L 40 0 L 40 40 Z',
        RoughOptions(seed: 5),
      );
      expect(closed.shape, 'path');
      expect(closed.sets.single.ops, isNotEmpty);
    });
  });
}
