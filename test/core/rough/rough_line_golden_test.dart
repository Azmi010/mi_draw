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

RoughOptions _linearOptionsFromJson(Map<String, dynamic> raw) {
  final seed = (raw['seed'] as num).toInt();
  final roughness = (raw['roughness'] as num).toDouble();
  final strokeWidth = (raw['strokeWidth'] as num).toDouble();
  final strokeStyle = raw['strokeStyle'] as String;
  final width = (raw['width'] as num).toDouble();
  final height = (raw['height'] as num).toDouble();

  final maxSize = math.max(width, height);
  final adjustedRoughness = maxSize >= 50
      ? roughness
      : math.min(roughness / (maxSize < 10 ? 3 : 2), 2.5);

  return RoughOptions(
    seed: seed,
    disableMultiStroke: strokeStyle != 'solid',
    strokeWidth: strokeStyle != 'solid' ? strokeWidth + 0.5 : strokeWidth,
    fillWeight: strokeWidth / 2,
    hachureGap: strokeWidth * 4,
    roughness: adjustedRoughness,
    preserveVertices: roughness < 2,
  );
}

void main() {
  const generator = RoughGenerator();

  group('RoughGenerator line and linearPath', () {
    test(
      'golden: matches 24 sharp line/linearPath elements across 12 seeds',
      () {
        final oracleFileObj = File(
          'spikes/s04_rough_part1/oracle_out/seeds_12.oracle.json',
        );
        if (!oracleFileObj.existsSync()) {
          markTestSkipped('Spike oracle output not present.');
          return;
        }
        final sceneJson = jsonDecode(
          File('spikes/s04_rough_part1/seeds_12.excalidraw').readAsStringSync(),
        ) as Map<String, dynamic>;
        final oracleFile = OracleScene.fromFile(oracleFileObj);

        final rawElements = <String, Map<String, dynamic>>{
          for (final e in sceneJson['elements'] as List<dynamic>)
            (e as Map<String, dynamic>)['id'] as String: e,
        };

        var checked = 0;
        for (final oracleElement in oracleFile.elements) {
          final raw = rawElements[oracleElement.id]!;
          if (raw['roundness'] != null) {
            continue;
          }

          final points = (raw['points'] as List<dynamic>)
              .map((p) => Point2D.fromJson(p as List<Object?>))
              .toList();

          final drawable = generator.linearPath(
            points,
            _linearOptionsFromJson(raw),
          );

          expect(
            [_toOracleDrawable(drawable)],
            matchesOracleDrawables(oracleElement.drawables),
            reason: 'Golden mismatch on ${oracleElement.id}',
          );
          checked++;
        }

        expect(checked, 24);
      },
    );

    test('golden: matches corpus 07_lines_multi_point sharp lines', () {
      final oracleFileObj = File(
        'test/fixtures/oracle/07_lines_multi_point.oracle.json',
      );
      if (!oracleFileObj.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }
      final sceneJson = jsonDecode(
        File('test/fixtures/07_lines_multi_point.excalidraw')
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
        if (raw['roundness'] != null) {
          continue;
        }

        final points = (raw['points'] as List<dynamic>)
            .map((p) => Point2D.fromJson(p as List<Object?>))
            .toList();

        final drawable = generator.linearPath(
          points,
          _linearOptionsFromJson(raw),
        );

        expect(
          [_toOracleDrawable(drawable)],
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Golden mismatch on corpus ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, 2);
    });

    test('line and 2-point linearPath emit identical ops', () {
      final lineDrawable = generator.line(
        10,
        20,
        150,
        80,
        RoughOptions(seed: 42),
      );
      final pathDrawable = generator.linearPath(const [
        Point2D(10, 20),
        Point2D(150, 80),
      ], RoughOptions(seed: 42));

      expect(lineDrawable.shape, 'line');
      expect(pathDrawable.shape, 'linearPath');
      final comparison = compareOps(
        _toOracleDrawable(lineDrawable).sets.single.ops,
        _toOracleDrawable(pathDrawable).sets.single.ops,
      );
      expect(comparison.isMatch, isTrue, reason: comparison.formatReport());
    });

    test('linearPath handles empty and single-point inputs safely', () {
      final empty = generator.linearPath(const []);
      final single = generator.linearPath(const [Point2D(5, 5)]);

      expect(empty.sets.single.ops, isEmpty);
      expect(single.sets.single.ops, isEmpty);
    });

    test('does not mutate caller RoughOptions randomizer', () {
      final options = RoughOptions(seed: 7);
      expect(options.randomizer, isNull);

      final first = generator.line(0, 0, 100, 100, options);
      final second = generator.line(0, 0, 100, 100, options);

      expect(options.randomizer, isNull);
      expect([
        _toOracleDrawable(first),
      ], matchesOracleDrawables([_toOracleDrawable(second)]));
    });
  });
}
