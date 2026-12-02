import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

import '../../support/geometry_golden.dart';
import '../../support/oracle_reader.dart';

List<List<double>> _toRawOutline(List<Point2D> outline) => <List<double>>[
  for (final p in outline) <double>[p.x, p.y],
];

void main() {
  group('Freehand perfect-freehand port (T1.20)', () {
    test('golden: matches 9 active elements in freedraw_suite oracle', () {
      final oracleFileObj = File(
        'spikes/s06_freehand/oracle_out/freedraw_suite.oracle.json',
      );
      if (!oracleFileObj.existsSync()) {
        markTestSkipped('Spike oracle output not present.');
        return;
      }
      final raw = File('spikes/s06_freehand/freedraw_suite.excalidraw')
          .readAsStringSync();
      final scene = SceneRestore.restoreSceneFromJsonString(raw);
      final oracle = OracleScene.fromFile(oracleFileObj);

      final elementsById = <String, ExcalidrawElement>{
        for (final e in scene.elements) e.id: e,
      };

      var checked = 0;
      for (final oracleElement in oracle.elements) {
        final element = elementsById[oracleElement.id];
        expect(element, isA<ExcalidrawFreedrawElement>());
        final freedraw = element! as ExcalidrawFreedrawElement;

        final outline = getFreeDrawOutline(freedraw);
        expect(
          _toRawOutline(outline),
          matchesOracleFreehand(oracleElement.freehand!.outline),
          reason: 'Outline mismatch on ${oracleElement.id}',
        );
        expect(
          getFreeDrawSvgPath(outline),
          oracleElement.freehand!.svgPath,
          reason: 'SVG path mismatch on ${oracleElement.id}',
        );
        checked++;
      }

      expect(checked, 9);
    });

    test('golden: matches direct perfect-freehand@1.2.0 with last=true', () {
      final refFile = File('spikes/s06_freehand/direct_last_true_ref.json');
      if (!refFile.existsSync()) {
        markTestSkipped('Spike direct reference file not present.');
        return;
      }
      final rawJson = jsonDecode(
        File('spikes/s06_freehand/freedraw_suite.excalidraw')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final refJson =
          jsonDecode(refFile.readAsStringSync()) as Map<String, dynamic>;

      var checked = 0;
      for (final rawEl in rawJson['elements'] as List<dynamic>) {
        final map = rawEl as Map<String, dynamic>;
        final id = map['id'] as String;
        final element = ExcalidrawElement.fromJson(
          map.cast<String, Object?>(),
        ) as ExcalidrawFreedrawElement;
        final expectedOutline = (refJson[id] as List<dynamic>)
            .map(
              (p) => (p as List<dynamic>)
                  .map((n) => (n as num).toDouble())
                  .toList(),
            )
            .toList();

        final outline = getFreeDrawOutline(element);
        expect(
          _toRawOutline(outline),
          matchesOracleFreehand(expectedOutline),
          reason: 'Direct last=true mismatch on $id',
        );
        checked++;
      }

      expect(checked, 10);
    });

    for (final name in const <String>[
      '11_freedraw_simulated_pressure',
      '12_freedraw_real_pressure',
    ]) {
      test('golden: matches corpus $name outline and SVG path', () {
        final oracleFileObj = File('test/fixtures/oracle/$name.oracle.json');
        if (!oracleFileObj.existsSync()) {
          markTestSkipped('Corpus oracle output not generated.');
          return;
        }
        final raw = File('test/fixtures/$name.excalidraw').readAsStringSync();
        final scene = SceneRestore.restoreSceneFromJsonString(raw);
        final oracle = OracleScene.fromFile(oracleFileObj);

        final elementsById = <String, ExcalidrawElement>{
          for (final e in scene.elements) e.id: e,
        };

        var checked = 0;
        for (final oracleElement in oracle.elements) {
          final freedraw =
              elementsById[oracleElement.id]! as ExcalidrawFreedrawElement;
          final outline = getFreeDrawOutline(freedraw);

          expect(
            _toRawOutline(outline),
            matchesOracleFreehand(oracleElement.freehand!.outline),
            reason: 'Corpus outline mismatch on $name/${oracleElement.id}',
          );
          expect(
            getFreeDrawSvgPath(outline),
            oracleElement.freehand!.svgPath,
            reason: 'Corpus SVG mismatch on $name/${oracleElement.id}',
          );
          checked++;
        }

        expect(checked, greaterThan(0));
      });
    }

    test('handles empty points safely', () {
      expect(getStroke(const <FreehandInputPoint>[]), isEmpty);
      expect(getFreeDrawSvgPath(const <Point2D>[]), '');
    });
  });
}
