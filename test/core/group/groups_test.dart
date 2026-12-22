import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

ExcalidrawRectangleElement _rect(
  String id, {
  List<String> groupIds = const <String>[],
  bool isDeleted = false,
}) => ExcalidrawRectangleElement(
  id: id,
  x: 0,
  y: 0,
  width: 100,
  height: 80,
  groupIds: groupIds,
  isDeleted: isDeleted,
);

void main() {
  group('Core group helpers (T3.07)', () {
    test(
      'getSelectedGroupIdOfElement respects innermost-to-outermost order',
      () {
        final ungrouped = _rect('u');
        final single = _rect('s', groupIds: const <String>['g1']);
        final nested = _rect('n', groupIds: const <String>['inner', 'outer']);

        expect(getSelectedGroupIdOfElement(ungrouped), isNull);
        expect(getSelectedGroupIdOfElement(single), equals('g1'));
        expect(getSelectedGroupIdOfElement(nested), equals('outer'));

        expect(
          getSelectedGroupIdOfElement(nested, editingGroupId: 'outer'),
          equals('inner'),
        );
        expect(
          getSelectedGroupIdOfElement(nested, editingGroupId: 'inner'),
          isNull,
        );
        expect(
          getSelectedGroupIdOfElement(nested, editingGroupId: 'other'),
          isNull,
        );
      },
    );

    test(
      'expandSelectionWithGroups expands siblings at current nesting level',
      () {
        final a = _rect('a', groupIds: const <String>['inner', 'outer']);
        final b = _rect('b', groupIds: const <String>['inner', 'outer']);
        final c = _rect('c', groupIds: const <String>['outer']);
        final d = _rect('d');
        final deleted = _rect(
          'del',
          groupIds: const <String>['outer'],
          isDeleted: true,
        );
        final elements = <ExcalidrawElement>[a, b, c, d, deleted];

        expect(
          expandSelectionWithGroups(elements, const <String>['a']),
          equals(<String>{'a', 'b', 'c'}),
        );
        expect(
          expandSelectionWithGroups(elements, const <String>[
            'a',
          ], editingGroupId: 'outer'),
          equals(<String>{'a', 'b'}),
        );
        expect(
          expandSelectionWithGroups(elements, const <String>[
            'c',
          ], editingGroupId: 'outer'),
          equals(<String>{'c'}),
        );
        expect(
          expandSelectionWithGroups(elements, const <String>[
            'a',
          ], editingGroupId: 'inner'),
          equals(<String>{'a'}),
        );
        expect(
          expandSelectionWithGroups(elements, const <String>['d']),
          equals(<String>{'d'}),
        );
      },
    );

    test('computeSelectedGroupIds marks only fully selected groups', () {
      final a = _rect('a', groupIds: const <String>['g1']);
      final b = _rect('b', groupIds: const <String>['g1']);
      final c = _rect('c', groupIds: const <String>['g2']);
      final elements = <ExcalidrawElement>[a, b, c];

      expect(computeSelectedGroupIds(elements, const <String>{'a'}), isEmpty);
      expect(
        computeSelectedGroupIds(elements, const <String>{'a', 'b'}),
        equals(<String>{'g1'}),
      );
      expect(
        computeSelectedGroupIds(elements, const <String>{'a', 'b', 'c'}),
        equals(<String>{'g1', 'g2'}),
      );
    });

    test('canGroupElements and canUngroupElements handle edge cases', () {
      final a = _rect('a');
      final b = _rect('b');
      final g1a = _rect('g1a', groupIds: const <String>['g1']);
      final g1b = _rect('g1b', groupIds: const <String>['g1']);
      final g2a = _rect('g2a', groupIds: const <String>['g2']);

      expect(canGroupElements(<ExcalidrawElement>[a]), isFalse);
      expect(canGroupElements(<ExcalidrawElement>[a, b]), isTrue);
      expect(canGroupElements(<ExcalidrawElement>[g1a, g1b]), isFalse);
      expect(canGroupElements(<ExcalidrawElement>[g1a, g1b, g2a]), isTrue);

      expect(canUngroupElements(<ExcalidrawElement>[a, b]), isFalse);
      expect(canUngroupElements(<ExcalidrawElement>[g1a]), isTrue);
      expect(
        canUngroupElements(<ExcalidrawElement>[g1a], editingGroupId: 'g1'),
        isFalse,
      );
    });

    test('addElementToGroupIds inserts nested group before editingGroupId', () {
      expect(
        addElementToGroupIds(const <String>[], 'g1'),
        equals(const <String>['g1']),
      );
      expect(
        addElementToGroupIds(const <String>['inner'], 'outer'),
        equals(const <String>['inner', 'outer']),
      );
      expect(
        addElementToGroupIds(
          const <String>['leaf', 'outer'],
          'mid',
          editingGroupId: 'outer',
        ),
        equals(const <String>['leaf', 'mid', 'outer']),
      );
    });

    test('remapGroupIdsForDuplication gives cloned groups independent IDs', () {
      var counter = 0;
      final copies = <ExcalidrawElement>[
        _rect('a2', groupIds: const <String>['inner', 'outer']),
        _rect('b2', groupIds: const <String>['inner', 'outer']),
        _rect('c2', groupIds: const <String>['outer']),
        _rect('d2'),
      ];

      final remapped = remapGroupIdsForDuplication(
        copies,
        generateGroupId: () => 'new_${++counter}',
      );

      expect(remapped[0].groupIds, equals(const <String>['new_1', 'new_2']));
      expect(remapped[1].groupIds, equals(const <String>['new_1', 'new_2']));
      expect(remapped[2].groupIds, equals(const <String>['new_2']));
      expect(remapped[3].groupIds, isEmpty);
    });

    test(
      'getSelectableGroupIdsForElement and getTopLevelGroupIdsToUngroup',
      () {
        final a = _rect('a', groupIds: const <String>['g1', 'g2', 'g3']);
        final b = _rect('b', groupIds: const <String>['g4']);

        expect(
          getSelectableGroupIdsForElement(a),
          equals(const <String>['g1', 'g2', 'g3']),
        );
        expect(
          getSelectableGroupIdsForElement(a, editingGroupId: 'g3'),
          equals(const <String>['g1', 'g2']),
        );
        expect(
          getTopLevelGroupIdsToUngroup(
            <ExcalidrawElement>[a, b],
            const <String>{'a', 'b'},
          ),
          equals(<String>{'g3', 'g4'}),
        );
        expect(
          getTopLevelGroupIdsToUngroup(
            <ExcalidrawElement>[a],
            const <String>{'a'},
            editingGroupId: 'g3',
          ),
          equals(<String>{'g2'}),
        );
      },
    );
  });
}
