import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/geometry_golden.dart';
import 'support/oracle_reader.dart';

List<OracleDrawable> _sampleDrawables({
  double delta = 0.0,
  String opType = 'bcurveTo',
}) => [
  OracleDrawable(
    shape: 'rectangle',
    sets: [
      OracleOpSet(
        type: 'path',
        ops: [
          const OracleOp(op: 'move', data: [10.0, 20.0]),
          OracleOp(
            op: opType,
            data: [15.0, 20.0, 95.0, 20.0, 100.0 + delta, 20.0],
          ),
        ],
        svgPathExact: 'M10 20 C15 20, 95 20, 100 20',
        svgPathRounded: 'M10 20 C15 20, 95 20, 100 20',
      ),
    ],
  ),
];

void main() {
  group('Geometry golden infrastructure', () {
    test('passes on exact match and sub-tolerance IEEE-754 jitter', () {
      final expected = _sampleDrawables();
      final exact = _sampleDrawables();
      final jittered = _sampleDrawables(delta: 2.84e-14);

      expect(exact, matchesOracleDrawables(expected));
      expect(jittered, matchesOracleDrawables(expected));

      final result = compareDrawables(jittered, expected);
      expect(result.isMatch, isTrue);
      expect(result.maxDiff, closeTo(2.84e-14, 1e-16));
    });

    test('fails when coordinate diff exceeds configured tolerance', () {
      final expected = _sampleDrawables();
      final drifted = _sampleDrawables(delta: 2e-6);

      final strictResult = compareDrawables(drifted, expected);
      expect(strictResult.isMatch, isFalse);
      expect(strictResult.mismatches, hasLength(1));
      expect(
        strictResult.mismatches.first.location,
        'drawables[0].sets[0].ops[1].data[4]',
      );
      expect(strictResult.maxDiff, closeTo(2e-6, 1e-12));

      expect(
        () => expect(drifted, matchesOracleDrawables(expected)),
        throwsA(isA<TestFailure>()),
      );

      // Passes when tolerance is relaxed (e.g. numericalSolver 1e-2).
      expect(
        drifted,
        matchesOracleDrawables(
          expected,
          tolerance: GeometryTolerance.numericalSolver,
        ),
      );
    });

    test('detects op type, count, and NaN mismatches', () {
      final expected = _sampleDrawables();
      final wrongOp = _sampleDrawables(opType: 'lineTo');
      final extraOp = [
        OracleDrawable(
          shape: 'rectangle',
          sets: [
            OracleOpSet(
              type: 'path',
              ops: [
                ...expected.first.sets.first.ops,
                const OracleOp(op: 'lineTo', data: [100.0, 50.0]),
              ],
              svgPathExact: '',
              svgPathRounded: '',
            ),
          ],
        ),
      ];
      final nanOp = _sampleDrawables(delta: double.nan);

      expect(compareDrawables(wrongOp, expected).isMatch, isFalse);
      expect(compareDrawables(extraOp, expected).isMatch, isFalse);
      expect(compareDrawables(nanOp, expected).isMatch, isFalse);
    });

    test(
      'compares bounds and freehand outlines with configurable tolerance',
      () {
        const expectedBounds = [10.0, 20.0, 110.0, 70.0];
        expect(const [
          10.0,
          20.0,
          110.0 + 5e-7,
          70.0,
        ], matchesOracleBounds(expectedBounds));
        expect(
          () => expect(const [
            10.0,
            20.0,
            110.5,
            70.0,
          ], matchesOracleBounds(expectedBounds)),
          throwsA(isA<TestFailure>()),
        );

        const expectedFreehand = [
          [0.0, 0.0],
          [5.0, 12.5],
        ];
        expect(const [
          [0.0, 0.0],
          [5.0, 12.5 + 1e-8],
        ], matchesOracleFreehand(expectedFreehand));
        expect(
          () => expect(const [
            [0.0, 0.0],
            [5.0, 12.6],
          ], matchesOracleFreehand(expectedFreehand)),
          throwsA(isA<TestFailure>()),
        );
      },
    );

    test('compares against real corpus oracle fixture when generated', () {
      final oracleFile = File(
        'test/fixtures/oracle/02_rectangles_basic.oracle.json',
      );
      if (!oracleFile.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }

      final scene = OracleScene.fromFile(oracleFile);
      final rect = scene.elements.firstWhere((e) => !e.isDeleted);

      expect(rect.drawables, matchesOracleDrawables(rect.drawables));
      expect(rect.bounds, matchesOracleBounds(rect.bounds));
    });
  });
}
