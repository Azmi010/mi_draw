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
  group('Arrowhead geometry (T1.21)', () {
    test('golden: matches all 12 arrowhead types in 08_arrows_arrowheads', () {
      final oracleFileObj = File(
        'test/fixtures/oracle/08_arrows_arrowheads.oracle.json',
      );
      if (!oracleFileObj.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }
      final raw = File('test/fixtures/08_arrows_arrowheads.excalidraw')
          .readAsStringSync();
      final scene = SceneRestore.restoreSceneFromJsonString(raw);
      final oracle = OracleScene.fromFile(oracleFileObj);

      final elementsById = <String, ExcalidrawElement>{
        for (final element in scene.elements) element.id: element,
      };

      var checked = 0;
      for (final oracleElement in oracle.elements) {
        final element = elementsById[oracleElement.id]!;
        final actual = generateElementDrawables(element)
            .map(_toOracleDrawable)
            .toList();

        expect(
          actual,
          matchesOracleDrawables(oracleElement.drawables),
          reason: 'Arrowhead mismatch on ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, 6);
    });

    test(
      'golden: matches arrows and bound shapes in 09_arrows_bound_simple',
      () {
        final oracleFileObj = File(
          'test/fixtures/oracle/09_arrows_bound_simple.oracle.json',
        );
        if (!oracleFileObj.existsSync()) {
          markTestSkipped('Corpus oracle output not generated.');
          return;
        }
        final raw = File('test/fixtures/09_arrows_bound_simple.excalidraw')
            .readAsStringSync();
        final scene = SceneRestore.restoreSceneFromJsonString(raw);
        final oracle = OracleScene.fromFile(oracleFileObj);

        final elementsById = <String, ExcalidrawElement>{
          for (final element in scene.elements) element.id: element,
        };

        var checked = 0;
        for (final oracleElement in oracle.elements) {
          final element = elementsById[oracleElement.id]!;
          final actual = generateElementDrawables(element)
              .map(_toOracleDrawable)
              .toList();

          expect(
            actual,
            matchesOracleDrawables(oracleElement.drawables),
            reason: 'Mismatch on 09_arrows_bound_simple/${oracleElement.id}',
          );
          checked++;
        }

        expect(checked, greaterThan(0));
      },
    );
  });
}
