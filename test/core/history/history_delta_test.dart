import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

class _SequentialRandom implements math.Random {
  var _next = 1000;

  @override
  int nextInt(int max) => (_next++) % max;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

ExcalidrawRectangleElement _rect(
  String id, {
  double x = 0,
  double y = 0,
  double width = 100,
  double height = 50,
  String strokeColor = '#1e1e1e',
  String backgroundColor = 'transparent',
  int version = 1,
  int versionNonce = 1,
  bool isDeleted = false,
  List<BoundElement>? boundElements,
  Map<String, Object?> unknownProperties = const <String, Object?>{},
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  strokeColor: strokeColor,
  backgroundColor: backgroundColor,
  version: version,
  versionNonce: versionNonce,
  isDeleted: isDeleted,
  boundElements: boundElements,
  unknownProperties: unknownProperties,
);

void main() {
  group('PropDelta', () {
    test('calculates, strips keys, and inverts property deltas', () {
      final prev = <String, Object?>{
        'id': 'r1',
        'version': 1,
        'x': 10.0,
        'backgroundColor': 'transparent',
      };
      final next = <String, Object?>{
        'id': 'r1',
        'version': 2,
        'x': 25.0,
        'backgroundColor': '#ff0000',
      };

      final delta = PropDelta.calculate(
        prev,
        next,
        stripKeys: const <String>{'id', 'version'},
      );
      expect(delta.isNotEmpty, isTrue);
      expect(delta.deleted, <String, Object?>{
        'x': 10.0,
        'backgroundColor': 'transparent',
      });
      expect(delta.inserted, <String, Object?>{
        'x': 25.0,
        'backgroundColor': '#ff0000',
      });

      final inv = delta.inverse();
      expect(inv.deleted, delta.inserted);
      expect(inv.inserted, delta.deleted);
    });

    test(
      'diffs and merges id-keyed boundElements arrays without clobbering',
      () {
        final prev = <Map<String, Object?>>[
          <String, Object?>{'id': 'a1', 'type': 'arrow'},
        ];
        final next = <Map<String, Object?>>[
          <String, Object?>{'id': 'a1', 'type': 'arrow'},
          <String, Object?>{'id': 'a2', 'type': 'arrow'},
        ];

        final (deleted, inserted) = PropDelta.diffIdKeyedArray(prev, next);
        expect(deleted, isEmpty);
        expect(inserted, <Map<String, Object?>>[
          <String, Object?>{'id': 'a2', 'type': 'arrow'},
        ]);

        // Simulate remote peer concurrently adding a3 before local undo of a2.
        final currentWithRemote = <Map<String, Object?>>[
          <String, Object?>{'id': 'a1', 'type': 'arrow'},
          <String, Object?>{'id': 'a2', 'type': 'arrow'},
          <String, Object?>{'id': 'a3', 'type': 'arrow'},
        ];
        final undone = PropDelta.mergeIdKeyedArray(
          currentWithRemote,
          inserted, // undo removes inserted a2
          deleted,
        );
        expect(undone, <Map<String, Object?>>[
          <String, Object?>{'id': 'a1', 'type': 'arrow'},
          <String, Object?>{'id': 'a3', 'type': 'arrow'},
        ]);
      },
    );
  });

  group('Store and History', () {
    late Store store;
    late History history;

    setUp(() {
      store = Store();
      history = History(random: _SequentialRandom(), now: () => 5000);
      store.addListener((increment) {
        history.record(increment.elementsChange, increment.appStateChange);
      });
    });

    test('singleplayer undo/redo preserves redoStack across selection clear', () {
      var elements = <ExcalidrawElement>[_rect('r1', versionNonce: 10)];
      var appState = ObservedAppState(
        selectedElementIds: const <String, bool>{'r1': true},
      );
      store.captureIncrement(elements, appState);

      elements = <ExcalidrawElement>[
        ...elements,
        _rect('r2', x: 100, versionNonce: 20),
      ];
      appState = ObservedAppState(
        selectedElementIds: const <String, bool>{'r2': true},
      );
      store.captureIncrement(elements, appState);

      expect(history.undoStack.length, 2);
      expect(history.isRedoStackEmpty, isTrue);

      // Undo r2 creation.
      final undo1 = history.undo(elements, appState, store.snapshot)!;
      elements = undo1.elements;
      appState = undo1.appState;
      store.updateSnapshot(elements, appState);

      expect(elements.where((e) => !e.isDeleted).map((e) => e.id), <String>[
        'r1',
      ]);
      expect(appState.selectedElementIds, <String, bool>{'r1': true});
      expect(history.redoStack.length, 1);

      // Clear selection (AppState-only change) -> redoStack must remain intact.
      appState = ObservedAppState();
      store.captureIncrement(elements, appState);
      expect(history.redoStack.length, 1);

      // Undo selection clear -> restores r1 selection.
      final undo2 = history.undo(elements, appState, store.snapshot)!;
      elements = undo2.elements;
      appState = undo2.appState;
      store.updateSnapshot(elements, appState);
      expect(appState.selectedElementIds, <String, bool>{'r1': true});
      expect(history.redoStack.length, 2);

      // Redo selection clear, then redo r2 creation.
      final redo1 = history.redo(elements, appState, store.snapshot)!;
      elements = redo1.elements;
      appState = redo1.appState;
      store.updateSnapshot(elements, appState);
      expect(appState.selectedElementIds, isEmpty);

      final redo2 = history.redo(elements, appState, store.snapshot)!;
      elements = redo2.elements;
      appState = redo2.appState;
      store.updateSnapshot(elements, appState);

      final activeIds = elements
          .where((e) => !e.isDeleted)
          .map((e) => e.id)
          .toList();
      expect(activeIds, <String>['r1', 'r2']);
      expect(appState.selectedElementIds, <String, bool>{'r2': true});
    });

    test('multiplayer disjoint edits: local undo leaves remote edits intact', () {
      var elements = <ExcalidrawElement>[_rect('r1', versionNonce: 10)];
      final appState = ObservedAppState();
      store.captureIncrement(elements, appState);

      // Local edits r1.backgroundColor.
      elements = <ExcalidrawElement>[
        _rect('r1', backgroundColor: '#ff0000', version: 2, versionNonce: 11),
      ];
      store.captureIncrement(elements, appState);

      // Remote peer adds r2 and changes r1.strokeColor (CaptureUpdateAction.never).
      elements = <ExcalidrawElement>[
        _rect(
          'r1',
          strokeColor: '#ffff00',
          backgroundColor: '#ff0000',
          version: 3,
          versionNonce: 901,
        ),
        _rect('r2', x: 50, versionNonce: 902),
      ];
      store.updateSnapshot(elements, appState);

      // Local undo reverts only r1.backgroundColor, keeping r2 and strokeColor.
      final undo1 = history.undo(elements, appState, store.snapshot)!;
      elements = undo1.elements;
      store.updateSnapshot(elements, undo1.appState);

      final r1AfterUndo = elements.firstWhere((e) => e.id == 'r1');
      expect(r1AfterUndo.backgroundColor, 'transparent');
      expect(r1AfterUndo.strokeColor, '#ffff00');
      expect(r1AfterUndo.version, 4);
      expect(elements.any((e) => e.id == 'r2' && !e.isDeleted), isTrue);

      // Local redo restores r1.backgroundColor to #ff0000 without touching r2.
      final redo1 = history.redo(elements, undo1.appState, store.snapshot)!;
      elements = redo1.elements;
      store.updateSnapshot(elements, redo1.appState);

      final r1AfterRedo = elements.firstWhere((e) => e.id == 'r1');
      expect(r1AfterRedo.backgroundColor, '#ff0000');
      expect(r1AfterRedo.strokeColor, '#ffff00');
      expect(elements.any((e) => e.id == 'r2' && !e.isDeleted), isTrue);
    });

    test(
      'multiplayer same-property applyLatestChanges matches Figma semantics',
      () {
        var elements = <ExcalidrawElement>[_rect('r1', versionNonce: 10)];
        final appState = ObservedAppState();
        store.captureIncrement(elements, appState);

        // Local: transparent -> #ff0000 -> #0000ff.
        elements = <ExcalidrawElement>[
          _rect('r1', backgroundColor: '#ff0000', version: 2, versionNonce: 11),
        ];
        store.captureIncrement(elements, appState);

        elements = <ExcalidrawElement>[
          _rect('r1', backgroundColor: '#0000ff', version: 3, versionNonce: 12),
        ];
        store.captureIncrement(elements, appState);

        // Remote changes same property to #ffff00.
        elements = <ExcalidrawElement>[
          _rect(
            'r1',
            backgroundColor: '#ffff00',
            version: 4,
            versionNonce: 901,
          ),
        ];
        store.updateSnapshot(elements, appState);

        // Local undo -> #ff0000 (and pushes #ffff00 onto redoStack via applyLatestChanges).
        var res = history.undo(elements, appState, store.snapshot)!;
        elements = res.elements;
        store.updateSnapshot(elements, appState);
        expect(elements.single.backgroundColor, '#ff0000');

        // Remote changes same property to #ee82ee.
        elements = <ExcalidrawElement>[
          _rect(
            'r1',
            backgroundColor: '#ee82ee',
            version: 6,
            versionNonce: 902,
          ),
        ];
        store.updateSnapshot(elements, appState);

        // Local redo -> #ffff00 (and pushes #ee82ee onto undoStack).
        res = history.redo(elements, appState, store.snapshot)!;
        elements = res.elements;
        store.updateSnapshot(elements, appState);
        expect(elements.single.backgroundColor, '#ffff00');

        // Local undo -> #ee82ee.
        res = history.undo(elements, appState, store.snapshot)!;
        elements = res.elements;
        store.updateSnapshot(elements, appState);
        expect(elements.single.backgroundColor, '#ee82ee');

        // Local undo -> transparent.
        res = history.undo(elements, appState, store.snapshot)!;
        elements = res.elements;
        store.updateSnapshot(elements, appState);
        expect(elements.single.backgroundColor, 'transparent');
      },
    );

    test('filterUncomittedElements protects in-progress local edits', () {
      final committed = _rect('r1', versionNonce: 10);
      store.captureIncrement(<ExcalidrawElement>[
        committed,
      ], ObservedAppState());

      // Local starts dragging r1 (version bumped in live scene, not committed)
      // and starts drawing r2 (not in store.snapshot).
      final prevScene = <String, ExcalidrawElement>{
        'r1': _rect('r1', x: 40, version: 2, versionNonce: 11),
        'r2': _rect('r2', x: 10, versionNonce: 12),
      };
      final nextReconciled = <String, ExcalidrawElement>{
        'r1': _rect('r1', x: 40, version: 2, versionNonce: 11),
        'r2': _rect('r2', x: 10, versionNonce: 12),
        'r3': _rect('r3', x: 200, versionNonce: 900),
      };

      final filtered = store.filterUncomittedElements(
        prevScene,
        nextReconciled,
      );
      expect(filtered.containsKey('r2'), isFalse);
      expect(filtered['r1']?.x, 0);
      expect(filtered['r3']?.x, 200);
    });

    test(
      'preserves unknown properties and opaque elements across undo/redo',
      () {
        final opaque = ExcalidrawOpaqueElement.fromJson(<String, Object?>{
          'id': 'emb-1',
          'type': 'embeddable',
          'x': 10.0,
          'y': 20.0,
          'width': 300.0,
          'height': 200.0,
          'version': 1,
          'versionNonce': 50,
          'customUrl': 'https://a.b',
        });
        var elements = <ExcalidrawElement>[opaque];
        final appState = ObservedAppState();
        store.captureIncrement(elements, appState);

        elements = <ExcalidrawElement>[
          opaque
              .copyWithPosition(x: 80)
              .copyWithVersion(version: 2, versionNonce: 51),
        ];
        store.captureIncrement(elements, appState);

        final undone = history.undo(elements, appState, store.snapshot)!;
        expect(undone.elements.single, isA<ExcalidrawOpaqueElement>());
        expect(undone.elements.single.x, 10);
        expect(
          undone.elements.single.unknownProperties['customUrl'],
          'https://a.b',
        );
      },
    );

    test('skips invisible entries automatically on undo', () {
      var elements = <ExcalidrawElement>[_rect('r1', versionNonce: 10)];
      var appState = ObservedAppState();
      store.captureIncrement(elements, appState);

      // Select r1.
      appState = ObservedAppState(
        selectedElementIds: const <String, bool>{'r1': true},
      );
      store.captureIncrement(elements, appState);

      // Clear selection, then remotely delete r1 so the earlier selection entry
      // becomes invisible when undone.
      appState = ObservedAppState();
      store.captureIncrement(elements, appState);

      elements = <ExcalidrawElement>[
        _rect('r1', version: 2, versionNonce: 99, isDeleted: true),
      ];
      store.updateSnapshot(elements, appState);

      // Undo should skip both invisible selection entries (r1 is deleted) and
      // undo the initial r1 creation (or reach empty stack cleanly).
      final res = history.undo(elements, appState, store.snapshot);
      expect(res, isNotNull);
      expect(history.isUndoStackEmpty, isTrue);
    });

    test('restores element that was hard-removed from scene list', () {
      var elements = <ExcalidrawElement>[_rect('r1', versionNonce: 10)];
      final appState = ObservedAppState();
      store.captureIncrement(elements, appState);

      // Hard-remove r1 from the list passed to captureIncrement.
      elements = const <ExcalidrawElement>[];
      store.captureIncrement(elements, appState);

      final undone = history.undo(elements, appState, store.snapshot)!;
      expect(undone.elements.length, 1);
      expect(undone.elements.single.id, 'r1');
      expect(undone.elements.single.isDeleted, isFalse);
    });
  });

  group('ObservedAppState.fromStates', () {
    test('extracts viewBackgroundColor and selectedElementIds', () {
      final appState = AppState(viewBackgroundColor: '#121212');
      final editorState = EditorState(
        selectedElementIds: const <String>{'a', 'b'},
      );
      final observed = ObservedAppState.fromStates(
        appState: appState,
        editorState: editorState,
        name: 'My Drawing',
      );
      expect(observed.name, 'My Drawing');
      expect(observed.viewBackgroundColor, '#121212');
      expect(observed.selectedElementIds, <String, bool>{'a': true, 'b': true});
    });
  });
}
