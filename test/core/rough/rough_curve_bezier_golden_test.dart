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

  group('RoughGenerator curve and bezier', () {
    test('golden: matches 12 curve elements across 12 seeds', () {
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
        if (raw['roundness'] == null) {
          continue;
        }

        final points = (raw['points'] as List<dynamic>)
            .map((p) => Point2D.fromJson(p as List<Object?>))
            .toList();

        final drawable = generator.curve(points, _linearOptionsFromJson(raw));

        expect(
          [_toOracleDrawable(drawable)],
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Golden mismatch on ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, 12);
    });

    test('golden: matches corpus 07_lines_multi_point line-curved', () {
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
        if (raw['roundness'] == null) {
          continue;
        }

        final points = (raw['points'] as List<dynamic>)
            .map((p) => Point2D.fromJson(p as List<Object?>))
            .toList();

        final drawable = generator.curve(points, _linearOptionsFromJson(raw));

        expect(
          [_toOracleDrawable(drawable)],
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Golden mismatch on corpus ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, 1);
    });

    test('golden: bezier matches roughjs@4.6.4 across option variants', () {
      final defaultDrawable = generator.bezier(
        const Point2D(10, 20),
        const Point2D(30, 5),
        const Point2D(70, 35),
        const Point2D(90, 20),
        RoughOptions(seed: 42),
      );
      expect(
        [_toOracleDrawable(defaultDrawable)],
        matchesOracleDrawables(const [
          OracleDrawable(
            shape: 'path',
            sets: [
              OracleOpSet(
                type: 'path',
                ops: [
                  OracleOp(op: 'move', data: [10, 20]),
                  OracleOp(
                    op: 'bcurveTo',
                    data: [
                      29.0231402926147,
                      3.0050648041069508,
                      68.48315904662013,
                      35.570339400321245,
                      88.00377629324794,
                      20.285451371222734,
                    ],
                  ),
                  OracleOp(
                    op: 'move',
                    data: [8.853192906826735, 18.474805433303118],
                  ),
                  OracleOp(
                    op: 'bcurveTo',
                    data: [
                      28.249804767407475,
                      4.925927526317537,
                      68.64762287382037,
                      33.00374218281358,
                      91.53303162101656,
                      20.76937809046358,
                    ],
                  ),
                ],
                svgPathExact: '',
                svgPathRounded: '',
              ),
            ],
          ),
        ]),
      );

      final singleStrokeDrawable = generator.bezier(
        const Point2D(0, 0),
        const Point2D(40, 100),
        const Point2D(80, -50),
        const Point2D(120, 40),
        RoughOptions(seed: 1337, disableMultiStroke: true, roughness: 1.5),
      );
      expect(
        [_toOracleDrawable(singleStrokeDrawable)],
        matchesOracleDrawables(const [
          OracleDrawable(
            shape: 'path',
            sets: [
              OracleOpSet(
                type: 'path',
                ops: [
                  OracleOp(op: 'move', data: [0, 0]),
                  OracleOp(
                    op: 'bcurveTo',
                    data: [
                      42.85494897235185,
                      97.2418443961069,
                      81.07084447611123,
                      -49.26629363466054,
                      117.18031800258905,
                      41.13030297588557,
                    ],
                  ),
                ],
                svgPathExact: '',
                svgPathRounded: '',
              ),
            ],
          ),
        ]),
      );

      final preserveDrawable = generator.bezier(
        const Point2D(5, 10),
        const Point2D(25, 40),
        const Point2D(75, 40),
        const Point2D(95, 10),
        RoughOptions(seed: 7, preserveVertices: true, roughness: 2),
      );
      expect(
        [_toOracleDrawable(preserveDrawable)],
        matchesOracleDrawables(const [
          OracleDrawable(
            shape: 'path',
            sets: [
              OracleOpSet(
                type: 'path',
                ops: [
                  OracleOp(op: 'move', data: [5, 10]),
                  OracleOp(
                    op: 'bcurveTo',
                    data: [
                      21.00125876441598,
                      40.76181712374091,
                      72.67438009753823,
                      36.00168826803565,
                      95,
                      10,
                    ],
                  ),
                  OracleOp(op: 'move', data: [5, 10]),
                  OracleOp(
                    op: 'bcurveTo',
                    data: [
                      22.118544301204384,
                      44.05196343678981,
                      75.32705728095024,
                      40.18200874943286,
                      95,
                      10,
                    ],
                  ),
                ],
                svgPathExact: '',
                svgPathRounded: '',
              ),
            ],
          ),
        ]),
      );
    });

    test('curve handles empty, 1-point, and 2-point inputs safely', () {
      expect(generator.curve(const []).sets.single.ops, isEmpty);
      expect(generator.curve(const [Point2D(5, 5)]).sets.single.ops, isEmpty);

      final twoPt = generator.curve(const [
        Point2D(0, 0),
        Point2D(100, 50),
      ], RoughOptions(seed: 1, disableMultiStroke: true));
      expect(twoPt.sets.single.ops, hasLength(2));
      expect(twoPt.sets.single.ops[0].op, OpType.move);
      expect(twoPt.sets.single.ops[1].op, OpType.bcurveTo);
    });
  });
}
