import 'dart:io';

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

void main() {
  group('Excalidraw rough adapter (T1.19)', () {
    const fixtures = <String>[
      '02_rectangles_basic',
      '03_ellipses_basic',
      '04_diamonds_basic',
      '05_fills_all_styles',
      '06_strokes_and_roughness',
      '07_lines_multi_point',
      '24_legacy_v1_stroke_sharpness',
      '25_legacy_non_zero_linear_origin',
      '26_rotations_and_negative_coords',
      '30_extreme_sizes_and_edge_cases',
    ];

    for (final name in fixtures) {
      test('matches oracle for restored elements in $name', () {
        final oracleFileObj = File('test/fixtures/oracle/$name.oracle.json');
        if (!oracleFileObj.existsSync()) {
          markTestSkipped('Corpus oracle output not generated.');
          return;
        }
        final raw = File('test/fixtures/$name.excalidraw').readAsStringSync();
        final scene = SceneRestore.restoreSceneFromJsonString(raw);
        final oracle = OracleScene.fromFile(oracleFileObj);

        final elementsById = <String, ExcalidrawElement>{
          for (final element in scene.elements) element.id: element,
        };

        var checked = 0;
        for (final oracleElement in oracle.elements) {
          if (oracleElement.isDeleted) {
            continue;
          }
          final element = elementsById[oracleElement.id]!;
          if (element is ExcalidrawRectangleElement ||
              element is ExcalidrawEllipseElement ||
              element is ExcalidrawDiamondElement ||
              element is ExcalidrawLineElement) {
            final actual = generateElementDrawables(element)
                .map(_toOracleDrawable)
                .toList();
            expect(
              actual,
              matchesOracleDrawables(oracleElement.drawables),
              reason: 'Mismatch on $name/${oracleElement.id}',
            );
            checked++;
          }
        }
        expect(checked, greaterThan(0));
      });
    }

    test('getStrokeLineDash matches Excalidraw dashed & dotted formulas', () {
      expect(getStrokeLineDash(StrokeStyle.solid, 2), isEmpty);
      expect(getStrokeLineDash(StrokeStyle.dashed, 2), [8.0, 10.0]);
      expect(getStrokeLineDash(StrokeStyle.dotted, 4), [1.5, 10.0]);
    });

    test('generateRoughOptions maps strokeWidth, fillWeight, hachureGap', () {
      final el = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        strokeWidth: 2,
        strokeStyle: StrokeStyle.dashed,
        backgroundColor: '#a5d8ff',
        fillStyle: FillStyle.crossHatch,
        roughness: 1,
        seed: 42,
      );

      final opts = generateRoughOptions(el);
      expect(opts.seed, 42);
      expect(opts.disableMultiStroke, isTrue);
      expect(opts.strokeWidth, 2.5);
      expect(opts.fillWeight, 1.0);
      expect(opts.hachureGap, 8.0);
      expect(opts.fill, '#a5d8ff');
      expect(opts.fillStyle, 'cross-hatch');
      expect(opts.preserveVertices, isTrue);
    });
  });
}
