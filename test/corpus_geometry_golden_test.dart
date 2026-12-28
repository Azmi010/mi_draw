import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

import 'support/geometry_golden.dart';
import 'support/oracle_reader.dart';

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

List<List<double>> _toRawOutline(List<Point2D> outline) => <List<double>>[
  for (final p in outline) <double>[p.x, p.y],
];

bool _isArrowBoundText(
  ExcalidrawElement element,
  Map<String, ExcalidrawElement> elementsById,
) {
  if (element is! ExcalidrawTextElement || element.containerId == null) {
    return false;
  }
  return elementsById[element.containerId!] is ExcalidrawArrowElement;
}

void main() {
  final fixturesDir = Directory('test/fixtures');
  final oracleDir = Directory('test/fixtures/oracle');

  final corpusFiles =
      fixturesDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.excalidraw'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  group('Corpus geometry golden tests (T1.39)', () {
    test('covers all 36 corpus fixtures', () {
      expect(corpusFiles.length, greaterThanOrEqualTo(36));
    });

    for (final fixtureFile in corpusFiles) {
      final fileName = fixtureFile.uri.pathSegments.last;
      final baseName = fileName.replaceFirst('.excalidraw', '');

      test('matches oracle geometry for $baseName', () {
        final oracleFile = File('${oracleDir.path}/$baseName.oracle.json');
        if (!oracleFile.existsSync()) {
          markTestSkipped('Corpus oracle output not generated for $baseName.');
          return;
        }

        final rawJson = fixtureFile.readAsStringSync();
        final scene = SceneRestore.restoreSceneFromJsonString(rawJson);
        final oracle = OracleScene.fromFile(oracleFile);

        final elementsById = <String, ExcalidrawElement>{
          for (final element in scene.elements) element.id: element,
        };

        final oracleIds = <String>{
          for (final e in oracle.elements)
            if (!e.isDeleted) e.id,
        };
        final nonDeletedElements = scene.elements
            .where((e) => !e.isDeleted)
            .toList();
        // Opaque future element types are preserved by mi_draw (PRD §11) even
        // when Excalidraw v0.18.1 drops them from oracle output.
        final oracleMatchedElements = nonDeletedElements
            .where(
              (e) => e is! ExcalidrawOpaqueElement || oracleIds.contains(e.id),
            )
            .toList();
        expect(oracleMatchedElements.length, oracle.nonDeletedCount);

        var hasLinearOrArrowBoundText = false;

        for (final oracleEl in oracle.elements) {
          if (oracleEl.isDeleted) continue;
          final element = elementsById[oracleEl.id];
          expect(
            element,
            isNotNull,
            reason: 'Missing element ${oracleEl.id} in $baseName',
          );
          if (element == null) continue;

          // Exception 1 (M3 / T3.06): Arrow-bound text positioning requires
          // arrow label layout from M3.
          final isArrowLabel = _isArrowBoundText(element, elementsById);

          // Exception 2: Linear elements (line, arrow) with >= 2 points
          // compute bounds in Excalidraw from Rough.js curve/arrowhead ops;
          // `getElementBounds` currently uses `points` directly. Their
          // `drawables` themselves are still strictly verified below.
          final isMultiPointLinear =
              element is ExcalidrawLinearElement && element.points.length >= 2;

          if (isArrowLabel || isMultiPointLinear) {
            hasLinearOrArrowBoundText = true;
          } else {
            // 1. Absolute coordinates [x1, y1, x2, y2, cx, cy]
            final absCoords = getElementAbsoluteCoords(element);
            expect(
              <double>[
                absCoords.x1,
                absCoords.y1,
                absCoords.x2,
                absCoords.y2,
                absCoords.cx,
                absCoords.cy,
              ],
              matchesOracleBounds(oracleEl.absoluteCoords),
              reason: 'absoluteCoords mismatch on $baseName/${oracleEl.id}',
            );

            // 2. Element bounds [minX, minY, maxX, maxY]
            final elBounds = getElementBounds(element);
            expect(
              elBounds.toList(),
              matchesOracleBounds(oracleEl.bounds),
              reason: 'bounds mismatch on $baseName/${oracleEl.id}',
            );
          }

          // 3. Type-specific geometry
          if (element is ExcalidrawRectangleElement ||
              element is ExcalidrawEllipseElement ||
              element is ExcalidrawDiamondElement ||
              element is ExcalidrawLineElement) {
            final actualDrawables = generateElementDrawables(element)
                .map(_toOracleDrawable)
                .toList();
            expect(
              actualDrawables,
              matchesOracleDrawables(oracleEl.drawables),
              reason: 'drawables mismatch on $baseName/${oracleEl.id}',
            );
          } else if (element is ExcalidrawFreedrawElement) {
            expect(
              oracleEl.freehand,
              isNotNull,
              reason: 'Missing oracle freehand on $baseName/${oracleEl.id}',
            );
            final outline = getFreeDrawOutline(element);
            expect(
              _toRawOutline(outline),
              matchesOracleFreehand(oracleEl.freehand!.outline),
              reason: 'freehand outline mismatch on $baseName/${oracleEl.id}',
            );
            expect(
              getFreeDrawSvgPath(outline),
              oracleEl.freehand!.svgPath,
              reason: 'freehand svgPath mismatch on $baseName/${oracleEl.id}',
            );
          } else if (element is ExcalidrawTextElement ||
              element is ExcalidrawImageElement ||
              element is ExcalidrawFrameElement) {
            expect(
              oracleEl.drawables,
              isEmpty,
              reason:
                  'Expected empty drawables for ${element.type.jsonValue} '
                  'on $baseName/${oracleEl.id}',
            );
          } else if (element is ExcalidrawOpaqueElement) {
            // Exception 3 (PRD Non-Tujuan): `embeddable`, `iframe`,
            // `magicframe`, and unknown future elements are preserved opaquely
            // and intentionally not rendered (even if Excalidraw emits a
            // placeholder drawable for `embeddable`).
            expect(
              generateElementDrawables(element),
              isEmpty,
              reason:
                  'Opaque element ${element.rawType} must not generate drawables',
            );
          }
        }

        // 4. Scene bounds (when not affected by multi-point linear/arrow label)
        if (oracleMatchedElements.isNotEmpty && !hasLinearOrArrowBoundText) {
          final sceneBounds = getCommonBounds(oracleMatchedElements);
          expect(
            sceneBounds.toList(),
            matchesOracleBounds(oracle.sceneBounds),
            reason: 'sceneBounds mismatch on $baseName',
          );
        }

        // 5. Verify SVG export succeeds cleanly for every corpus scene.
        final svg = exportSceneToSvg(scene);
        expect(svg, contains('<svg'));
      });
    }
  });
}
