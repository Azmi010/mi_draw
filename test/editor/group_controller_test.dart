import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect(
  String id, {
  required double x,
  required double y,
  double width = 80,
  double height = 60,
  String backgroundColor = '#a5d8ff',
  List<String> groupIds = const <String>[],
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  backgroundColor: backgroundColor,
  groupIds: groupIds,
);

void main() {
  group('MiDrawController group operations & nested selection (T3.07)', () {
    test('groupSelectedElements, ungroupSelectedElements, and undo/redo', () {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            _rect('a', x: 0, y: 0),
            _rect('b', x: 120, y: 0),
            _rect('c', x: 240, y: 0),
          ],
        ),
      )..selectElements(const <String>['a', 'b']);
      expect(controller.canGroupSelection, isTrue);
      expect(controller.canUngroupSelection, isFalse);

      final groupId = controller.groupSelectedElements(groupId: 'g1');
      expect(groupId, equals('g1'));
      expect(controller.selectedGroupIds, equals(<String>{'g1'}));
      expect(controller.canGroupSelection, isFalse);
      expect(controller.canUngroupSelection, isTrue);
      expect(
        controller.getElementById('a')!.groupIds,
        equals(const <String>['g1']),
      );
      expect(
        controller.getElementById('b')!.groupIds,
        equals(const <String>['g1']),
      );
      expect(controller.getElementById('c')!.groupIds, isEmpty);

      // Ungroup restores elements to ungrouped.
      final removed = controller.ungroupSelectedElements();
      expect(removed, equals(<String>{'g1'}));
      expect(controller.selectedGroupIds, isEmpty);
      expect(controller.getElementById('a')!.groupIds, isEmpty);
      expect(controller.getElementById('b')!.groupIds, isEmpty);

      // Undo ungroup -> grouped again.
      expect(controller.undo(), isTrue);
      expect(
        controller.getElementById('a')!.groupIds,
        equals(const <String>['g1']),
      );
      expect(controller.selectedGroupIds, equals(<String>{'g1'}));

      // Undo group -> ungrouped again.
      expect(controller.undo(), isTrue);
      expect(controller.getElementById('a')!.groupIds, isEmpty);
      expect(controller.selectedGroupIds, isEmpty);

      // Redo group -> grouped again.
      expect(controller.redo(), isTrue);
      expect(
        controller.getElementById('a')!.groupIds,
        equals(const <String>['g1']),
      );
    });

    test('nested grouping, enterGroup, exitGroup, and selectAtPoint', () {
      final controller =
          MiDrawController(
              initialScene: Scene(
                elements: <ExcalidrawElement>[
                  _rect(
                    'a',
                    x: 0,
                    y: 0,
                    groupIds: const <String>['inner', 'outer'],
                  ),
                  _rect(
                    'b',
                    x: 100,
                    y: 0,
                    groupIds: const <String>['inner', 'outer'],
                  ),
                  _rect('c', x: 200, y: 0, groupIds: const <String>['outer']),
                  _rect('outside', x: 400, y: 0),
                ],
              ),
            )
            // Single click on 'a' selects the entire outermost group ('outer').
            ..selectAtPoint(const Point2D(40, 30));
      expect(controller.selectedElementIds, equals(<String>{'a', 'b', 'c'}));
      expect(controller.selectedGroupIds, equals(<String>{'outer'}));

      // Enter 'outer' focusing 'a' -> selects 'inner' subgroup ('a', 'b').
      controller.enterGroup('outer', focusElementId: 'a');
      expect(controller.editingGroupId, equals('outer'));
      expect(controller.selectedElementIds, equals(<String>{'a', 'b'}));
      expect(controller.selectedGroupIds, equals(<String>{'inner'}));

      // Enter 'inner' focusing 'a' -> selects leaf 'a'.
      controller.enterGroup('inner', focusElementId: 'a');
      expect(controller.editingGroupId, equals('inner'));
      expect(controller.selectedElementIds, equals(<String>{'a'}));
      expect(controller.selectedGroupIds, isEmpty);

      // exitGroup steps up one level: 'inner' -> 'outer'.
      expect(controller.exitGroup(), isTrue);
      expect(controller.editingGroupId, equals('outer'));
      expect(controller.selectedElementIds, equals(<String>{'a', 'b'}));

      // Clicking outside 'outer' exits group editing and selects 'outside'.
      controller.selectAtPoint(const Point2D(440, 30));
      expect(controller.editingGroupId, isNull);
      expect(controller.selectedElementIds, equals(<String>{'outside'}));
    });

    test('marquee selection expands to whole group', () {
      final controller =
          MiDrawController(
              initialScene: Scene(
                elements: <ExcalidrawElement>[
                  _rect('a', x: 0, y: 0, groupIds: const <String>['g1']),
                  _rect('b', x: 300, y: 0, groupIds: const <String>['g1']),
                  _rect('c', x: 600, y: 0),
                ],
              ),
            )
            // Marquee touches only 'a', yet selects both 'a' and 'b'.
            ..selectInBounds(const Bounds(-10, -10, 50, 50));
      expect(controller.selectedElementIds, equals(<String>{'a', 'b'}));
      expect(controller.selectedGroupIds, equals(<String>{'g1'}));
    });

    test('group move, resize, and rotate transform all members together', () {
      final controller =
          MiDrawController(
              initialScene: Scene(
                elements: <ExcalidrawElement>[
                  _rect('a', x: 0, y: 0, width: 100, height: 100),
                  _rect('b', x: 100, y: 0, width: 100, height: 100),
                ],
              ),
            )
            ..selectElements(const <String>['a', 'b'])
            ..groupSelectedElements(groupId: 'g1')
            // Move group by (50, 25).
            ..moveSelectedElements(dx: 50, dy: 25);
      expect(controller.getElementById('a')!.x, closeTo(50, 1e-6));
      expect(controller.getElementById('a')!.y, closeTo(25, 1e-6));
      expect(controller.getElementById('b')!.x, closeTo(150, 1e-6));
      expect(controller.getElementById('b')!.y, closeTo(25, 1e-6));

      // Resize group via SE handle to double width (200 -> 400).
      final initial = controller.selectedElements;
      final resized = resizeElements(
        initial,
        handle: TransformHandleType.se,
        startPointer: const Point2D(250, 125),
        currentPointer: const Point2D(450, 125),
      );
      final resizedById = <String, ExcalidrawElement>{
        for (final el in resized) el.id: el,
      };
      controller.updateElements(
        resizedById.keys,
        (cur) => resizedById[cur.id] ?? cur,
      );
      expect(controller.getElementById('a')!.width, closeTo(200, 1e-6));
      expect(controller.getElementById('b')!.width, closeTo(200, 1e-6));
      expect(controller.getElementById('b')!.x, closeTo(250, 1e-6));

      // Rotate group 90 degrees around its common center.
      final beforeRotate = controller.selectedElements;
      final center = getCommonBounds(beforeRotate).center;
      final rotated = rotateElements(
        beforeRotate,
        startPointer: Point2D(center.x + 100, center.y),
        currentPointer: Point2D(center.x, center.y + 100),
      );
      final rotatedById = <String, ExcalidrawElement>{
        for (final el in rotated) el.id: el,
      };
      controller.updateElements(
        rotatedById.keys,
        (cur) => rotatedById[cur.id] ?? cur,
      );
      expect(controller.getElementById('a')!.angle, closeTo(math.pi / 2, 1e-6));
      expect(controller.getElementById('b')!.angle, closeTo(math.pi / 2, 1e-6));
      // After rotating +90°, 'a' (left) and 'b' (right) are now stacked vertically.
      final centerA = getElementAbsoluteCoords(controller.getElementById('a')!)
          .center;
      final centerB = getElementAbsoluteCoords(controller.getElementById('b')!)
          .center;
      expect(centerA.x, closeTo(centerB.x, 1e-6));
      expect(centerB.y, greaterThan(centerA.y));
    });

    test('duplicateSelectedElements creates an independent group copy', () {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            _rect('a', x: 0, y: 0, groupIds: const <String>['g1']),
            _rect('b', x: 100, y: 0, groupIds: const <String>['g1']),
          ],
        ),
      )..selectElements(const <String>['a', 'b']);
      final copies = controller.duplicateSelectedElements(
        offsetX: 20,
        offsetY: 20,
      );
      expect(copies.length, equals(2));
      expect(copies[0].groupIds.length, equals(1));
      expect(copies[0].groupIds.single, equals(copies[1].groupIds.single));
      expect(copies[0].groupIds.single, isNot(equals('g1')));
    });

    test('fixture 18_groups_nested.excalidraw supports nested selection', () {
      final file = File('test/fixtures/18_groups_nested.excalidraw');
      if (!file.existsSync()) {
        markTestSkipped('Fixture 18_groups_nested.excalidraw not found.');
        return;
      }
      final controller = MiDrawController()
        ..loadFromJson(file.readAsStringSync());

      final grouped = controller.scene.activeElements
          .where((e) => e.groupIds.length >= 2)
          .toList();
      expect(grouped, isNotEmpty);

      final target = grouped.first;
      final outerGroupId = target.groupIds.last;
      final innerGroupId = target.groupIds[target.groupIds.length - 2];

      controller
        ..selectElements(<String>[target.id])
        ..enterGroup(outerGroupId, focusElementId: target.id);
      expect(controller.editingGroupId, equals(outerGroupId));
      expect(controller.selectedGroupIds, contains(innerGroupId));

      final removed = controller.ungroupSelectedElements();
      expect(removed, contains(innerGroupId));
      expect(controller.editingGroupId, equals(outerGroupId));
    });
  });

  group('MiDrawCanvas group shortcuts & toolbar (T3.07)', () {
    testWidgets('Ctrl+G groups and Ctrl+Shift+G ungroups selected elements', (
      WidgetTester tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            _rect('a', x: 20, y: 20),
            _rect('b', x: 140, y: 20),
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(controller: controller, autofocus: true),
            ),
          ),
        ),
      );
      await tester.pump();

      controller.selectElements(const <String>['a', 'b']);
      await tester.pump();

      // Send Ctrl+G to group.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(controller.selectedGroupIds.length, equals(1));
      final gid = controller.selectedGroupIds.single;
      expect(controller.getElementById('a')!.groupIds, equals(<String>[gid]));

      // Send Ctrl+Shift+G to ungroup.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(controller.selectedGroupIds, isEmpty);
      expect(controller.getElementById('a')!.groupIds, isEmpty);
    });

    testWidgets(
      'double-tap enters group and mobile toolbar shows Group/Ungroup',
      (WidgetTester tester) async {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              _rect('a', x: 100, y: 100, groupIds: const <String>['g1']),
              _rect('b', x: 240, y: 100, groupIds: const <String>['g1']),
            ],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: <Widget>[
                  SizedBox(
                    width: 800,
                    height: 600,
                    child: MiDrawCanvas(
                      controller: controller,
                      autofocus: true,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: MiDrawMobileToolbar(controller: controller),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        // Tap element 'a' selects whole group 'g1'.
        await tester.tapAt(const Offset(140, 130));
        await tester.pump(const Duration(milliseconds: 500));
        expect(controller.selectedElementIds, equals(<String>{'a', 'b'}));
        expect(controller.selectedGroupIds, equals(<String>{'g1'}));

        // Toolbar shows Ungroup button.
        expect(find.byTooltip('Ungroup'), findsOneWidget);

        // Double-tap element 'a' enters group 'g1' and selects just 'a'.
        await tester.tapAt(const Offset(140, 130));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(const Offset(140, 130));
        await tester.pump(const Duration(milliseconds: 400));

        expect(controller.editingGroupId, equals('g1'));
        expect(controller.selectedElementIds, equals(<String>{'a'}));
        expect(find.byTooltip('Exit group'), findsOneWidget);

        // Tap Exit group button.
        await tester.tap(find.byTooltip('Exit group'));
        await tester.pump();
        expect(controller.editingGroupId, isNull);
        expect(controller.selectedElementIds, equals(<String>{'a', 'b'}));
      },
    );
  });
}
