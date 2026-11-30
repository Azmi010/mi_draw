import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

import '../../support/oracle_reader.dart';

void main() {
  group('Bounds & ElementAbsoluteCoords', () {
    test('Bounds constructors and basic operations', () {
      const b = Bounds(10, 20, 50, 80);
      expect(b.width, 40);
      expect(b.height, 60);
      expect(b.center, const Point2D(30, 50));
      expect(b.topLeft, const Point2D(10, 20));
      expect(b.bottomRight, const Point2D(50, 80));
      expect(b.isEmpty, isFalse);
      expect(b.toList(), const <double>[10, 20, 50, 80]);

      expect(Bounds.fromLTWH(10, 20, 40, 60), b);
      expect(Bounds.fromLTWH(50, 80, -40, -60), b);
      expect(Bounds.fromPoints(const <Point2D>[]), Bounds.zero);
      expect(Bounds.unionAll(const <Bounds>[]), Bounds.zero);

      expect(b.containsPoint(const Point2D(10, 20)), isTrue);
      expect(b.containsPoint(const Point2D(30, 50)), isTrue);
      expect(b.containsPoint(const Point2D(9.9, 50)), isFalse);

      expect(b.intersects(const Bounds(40, 70, 100, 120)), isTrue);
      expect(b.intersects(const Bounds(51, 70, 100, 120)), isFalse);

      expect(b.union(const Bounds(0, 30, 60, 40)), const Bounds(0, 20, 60, 80));
      expect(b.expand(5), const Bounds(5, 15, 55, 85));
      expect(b.translate(10, -5), const Bounds(20, 15, 60, 75));
      expect(
        b.almostEquals(const Bounds(10 + 1e-7, 20, 50, 80 - 1e-7)),
        isTrue,
      );
    });

    test(
      'getElementBounds handles rotated rectangle, diamond, and ellipse',
      () {
        // Square 100x100 rotated 45 deg -> half-diagonal = 50 * sqrt(2)
        final rect = ExcalidrawRectangleElement(
          id: 'r1',
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          angle: math.pi / 4,
        );
        const halfDiag = 50 * math.sqrt2;
        final rectBounds = getElementBounds(rect);
        expect(
          rectBounds.almostEquals(
            const Bounds(
              50 - halfDiag,
              50 - halfDiag,
              50 + halfDiag,
              50 + halfDiag,
            ),
          ),
          isTrue,
        );

        // Diamond 100x100 rotated 45 deg -> vertices at +-50*cos/sin -> 100x100
        // rotated diamond has vertices at (50 +- 50/sqrt(2), 50 +- 50/sqrt(2))
        final diamond = ExcalidrawDiamondElement(
          id: 'd1',
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          angle: math.pi / 4,
        );
        const dOffset = 50 / math.sqrt2;
        expect(
          getElementBounds(diamond).almostEquals(
            const Bounds(
              50 - dOffset,
              50 - dOffset,
              50 + dOffset,
              50 + dOffset,
            ),
          ),
          isTrue,
        );

        // Circle (100x100 ellipse) rotated by any angle keeps 100x100 bounds
        final circle = ExcalidrawEllipseElement(
          id: 'e1',
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          angle: math.pi / 3,
        );
        expect(
          getElementBounds(circle).almostEquals(const Bounds(0, 0, 100, 100)),
          isTrue,
        );
      },
    );

    test('getElementBounds handles freedraw and linear edge cases', () {
      final emptyFreedraw = ExcalidrawFreedrawElement(
        id: 'fd-empty',
        x: 15,
        y: 25,
      );
      expect(getElementBounds(emptyFreedraw), const Bounds(15, 25, 15, 25));

      final emptyLine = ExcalidrawLineElement(id: 'line-empty', x: 10, y: 20);
      expect(getElementBounds(emptyLine), const Bounds(10, 20, 10, 20));

      final singlePtLine = ExcalidrawLineElement(
        id: 'line-1pt',
        x: 10,
        y: 20,
        points: const <Point2D>[Point2D(5, 5)],
        angle: math.pi / 2,
      );
      expect(getElementBounds(singlePtLine), const Bounds(15, 25, 15, 25));
    });

    test(
      'getSceneBounds excludes deleted elements and handles empty scene',
      () {
        final emptyScene = Scene();
        expect(getSceneBounds(emptyScene), Bounds.zero);

        final scene = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'visible',
              x: 10,
              y: 20,
              width: 30,
              height: 40,
            ),
            ExcalidrawRectangleElement(
              id: 'deleted',
              x: -500,
              y: -500,
              width: 100,
              height: 100,
              isDeleted: true,
            ),
          ],
        );
        expect(getSceneBounds(scene), const Bounds(10, 20, 40, 60));
        expect(
          getSceneBounds(scene, includeDeleted: true),
          const Bounds(-500, -500, 40, 60),
        );
      },
    );

    test('matches oracle absoluteCoords, bounds, and sceneBounds across corpus', () {
      final fixturesDir = Directory('test/fixtures');
      final oracleDir = Directory('test/fixtures/oracle');
      if (!oracleDir.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }
      final fixtureFiles =
          fixturesDir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.excalidraw'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));

      expect(fixtureFiles.length, greaterThanOrEqualTo(30));

      for (final fixtureFile in fixtureFiles) {
        final baseName = fixtureFile.uri.pathSegments.last.replaceAll(
          '.excalidraw',
          '',
        );
        final oracleFile = File('${oracleDir.path}/$baseName.oracle.json');
        final oracle = OracleScene.fromFile(oracleFile);
        final scene = Scene.fromJsonString(fixtureFile.readAsStringSync());

        final elementsById = <String, ExcalidrawElement>{
          for (final element in scene.elements) element.id: element,
        };
        var sceneHasLinearOrArrowBoundText = false;

        for (final oracleElement in oracle.elements) {
          final element = elementsById[oracleElement.id]!;

          // Arrow-bound text positioning requires M3 (T3.06).
          if (element is ExcalidrawTextElement && element.containerId != null) {
            final container = elementsById[element.containerId!];
            if (container is ExcalidrawArrowElement) {
              sceneHasLinearOrArrowBoundText = true;
              continue;
            }
          }

          // Linear elements with >= 2 points use Rough.js curve ops in
          // Excalidraw (implemented in T1.14-T1.15). Check exact match for
          // non-linear elements here.
          if (element is ExcalidrawLinearElement) {
            sceneHasLinearOrArrowBoundText = true;
            continue;
          }

          final coords = getElementAbsoluteCoords(element);
          final expectedCoords = ElementAbsoluteCoords(
            x1: oracleElement.absoluteCoords[0],
            y1: oracleElement.absoluteCoords[1],
            x2: oracleElement.absoluteCoords[2],
            y2: oracleElement.absoluteCoords[3],
            cx: oracleElement.absoluteCoords[4],
            cy: oracleElement.absoluteCoords[5],
          );
          expect(
            coords.almostEquals(expectedCoords),
            isTrue,
            reason:
                '$baseName / ${element.id} (${element.rawType}) absoluteCoords '
                'mismatch: got $coords, expected $expectedCoords',
          );

          final bounds = getElementBounds(element);
          final expectedBounds = Bounds(
            oracleElement.bounds[0],
            oracleElement.bounds[1],
            oracleElement.bounds[2],
            oracleElement.bounds[3],
          );
          expect(
            bounds.almostEquals(expectedBounds),
            isTrue,
            reason:
                '$baseName / ${element.id} (${element.rawType}) bounds '
                'mismatch: got $bounds, expected $expectedBounds',
          );
        }

        if (!sceneHasLinearOrArrowBoundText) {
          final sceneBounds = getSceneBounds(scene);
          final expectedSceneBounds = Bounds(
            oracle.sceneBounds[0],
            oracle.sceneBounds[1],
            oracle.sceneBounds[2],
            oracle.sceneBounds[3],
          );
          expect(
            sceneBounds.almostEquals(expectedSceneBounds),
            isTrue,
            reason:
                '$baseName sceneBounds mismatch: got $sceneBounds, '
                'expected $expectedSceneBounds',
          );
        }
      }
    });
  });
}
