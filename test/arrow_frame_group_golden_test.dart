import 'dart:io';
import 'dart:math' as math;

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

List<double> _envelopeBounds(Iterable<OracleElement> elements) {
  var minX = double.infinity;
  var minY = double.infinity;
  var maxX = double.negativeInfinity;
  var maxY = double.negativeInfinity;
  for (final el in elements) {
    minX = math.min(minX, el.bounds[0]);
    minY = math.min(minY, el.bounds[1]);
    maxX = math.max(maxX, el.bounds[2]);
    maxY = math.max(maxY, el.bounds[3]);
  }
  return <double>[minX, minY, maxX, maxY];
}

void main() {
  final fixturesDir = Directory('test/fixtures');
  final oracleDir = Directory('test/fixtures/oracle');

  (Scene, OracleScene)? loadPair(String baseName) {
    final oracleFile = File('${oracleDir.path}/$baseName.oracle.json');
    if (!oracleFile.existsSync()) {
      markTestSkipped('Corpus oracle output not generated for $baseName.');
      return null;
    }
    final fixtureFile = File('${fixturesDir.path}/$baseName.excalidraw');
    final scene = SceneRestore.restoreSceneFromJsonString(
      fixtureFile.readAsStringSync(),
    );
    final oracle = OracleScene.fromFile(oracleFile);
    return (scene, oracle);
  }

  group('T3.18 Arrow geometry golden tests', () {
    const arrowFixtures = <String>[
      '08_arrows_arrowheads',
      '09_arrows_bound_simple',
      '10_arrows_elbow_bound',
      '15_text_containers_and_arrow_labels',
      '27_flowchart_complex',
      '28_architecture_diagram',
    ];

    for (final baseName in arrowFixtures) {
      test('arrow drawables match oracle for $baseName', () {
        final pair = loadPair(baseName);
        if (pair == null) return;
        final (scene, oracle) = pair;

        final byId = <String, ExcalidrawElement>{
          for (final element in scene.elements) element.id: element,
        };

        var arrowCount = 0;
        for (final oracleEl in oracle.elements) {
          if (oracleEl.isDeleted || oracleEl.type != 'arrow') continue;
          final element = byId[oracleEl.id];
          expect(element, isA<ExcalidrawArrowElement>());
          final arrow = element! as ExcalidrawArrowElement;
          arrowCount++;

          final actualDrawables = generateElementDrawables(arrow)
              .map(_toOracleDrawable)
              .toList();
          expect(
            actualDrawables,
            matchesOracleDrawables(oracleEl.drawables),
            reason: 'arrow drawables mismatch on $baseName/${oracleEl.id}',
          );
        }

        expect(
          arrowCount,
          greaterThan(0),
          reason: 'Expected at least one arrow in $baseName',
        );
      });
    }

    test(
      'elbow arrow points preserve oracle route for 10_arrows_elbow_bound',
      () {
        final pair = loadPair('10_arrows_elbow_bound');
        if (pair == null) return;
        final (scene, oracle) = pair;

        final byId = <String, ExcalidrawElement>{
          for (final element in scene.elements) element.id: element,
        };

        var elbowCount = 0;
        for (final oracleEl in oracle.elements) {
          if (oracleEl.isDeleted || oracleEl.type != 'arrow') continue;
          final arrow = byId[oracleEl.id]! as ExcalidrawArrowElement;
          if (arrow.elbowed != true) continue;
          elbowCount++;

          final actualDrawables = generateElementDrawables(arrow)
              .map(_toOracleDrawable)
              .toList();
          expect(
            actualDrawables,
            matchesOracleDrawables(oracleEl.drawables),
            reason:
                'elbow arrow drawables mismatch on '
                '10_arrows_elbow_bound/${oracleEl.id}',
          );
        }

        expect(elbowCount, greaterThan(0));
      },
    );
  });

  group('T3.18 Frame geometry golden tests', () {
    const frameFixtures = <String>['17_frames_and_clipping'];

    for (final baseName in frameFixtures) {
      test(
        'frame bounds and member containment match oracle for $baseName',
        () {
          final pair = loadPair(baseName);
          if (pair == null) return;
          final (scene, oracle) = pair;

          final byId = <String, ExcalidrawElement>{
            for (final element in scene.elements) element.id: element,
          };
          final oracleById = <String, OracleElement>{
            for (final element in oracle.elements) element.id: element,
          };

          var frameCount = 0;
          for (final oracleEl in oracle.elements) {
            if (oracleEl.isDeleted || oracleEl.type != 'frame') continue;
            final frame = byId[oracleEl.id];
            expect(frame, isA<ExcalidrawFrameElement>());
            final frameEl = frame! as ExcalidrawFrameElement;
            frameCount++;

            final absCoords = getElementAbsoluteCoords(frameEl);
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
              reason:
                  'frame absoluteCoords mismatch on $baseName/${oracleEl.id}',
            );

            final elBounds = getElementBounds(frameEl);
            expect(
              elBounds.toList(),
              matchesOracleBounds(oracleEl.bounds),
              reason: 'frame bounds mismatch on $baseName/${oracleEl.id}',
            );

            final children = getElementsInFrame(
              scene.activeElements,
              frameEl.id,
            );
            for (final child in children) {
              expect(child.frameId, frameEl.id);
              final childOracle = oracleById[child.id];
              expect(childOracle, isNotNull);
              if (child is! ExcalidrawLinearElement) {
                expect(
                  getElementBounds(child).toList(),
                  matchesOracleBounds(childOracle!.bounds),
                  reason:
                      'frame child bounds mismatch on '
                      '$baseName/${frameEl.id}/${child.id}',
                );
              }
            }
          }

          expect(frameCount, greaterThan(0));
        },
      );
    }
  });

  group('T3.18 Group geometry golden tests', () {
    const groupFixtures = <String>[
      '18_groups_nested',
      '28_architecture_diagram',
    ];

    for (final baseName in groupFixtures) {
      test('group common bounds match oracle envelopes for $baseName', () {
        final pair = loadPair(baseName);
        if (pair == null) return;
        final (scene, oracle) = pair;

        final oracleById = <String, OracleElement>{
          for (final element in oracle.elements) element.id: element,
        };

        final groupIds = <String>{
          for (final element in scene.activeElements) ...element.groupIds,
        };
        expect(
          groupIds,
          isNotEmpty,
          reason: 'Expected at least one group in $baseName',
        );

        for (final groupId in groupIds) {
          final members = getElementsInGroup(scene.activeElements, groupId);
          expect(members, isNotEmpty);

          // Skip groups containing multi-point linear elements because
          // Excalidraw expands their bounds using Rough.js ops.
          final hasLinear = members.any(
            (e) => e is ExcalidrawLinearElement && e.points.length >= 2,
          );
          if (hasLinear) continue;

          final oracleMembers = <OracleElement>[
            for (final m in members) oracleById[m.id]!,
          ];
          final expectedEnvelope = _envelopeBounds(oracleMembers);
          final actualCommon = getCommonBounds(members);
          expect(
            actualCommon.toList(),
            matchesOracleBounds(expectedEnvelope),
            reason: 'group $groupId common bounds mismatch on $baseName',
          );
        }
      });
    }
  });
}
