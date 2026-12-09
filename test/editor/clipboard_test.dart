import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('ExcalidrawClipboardData & cross-session copy/paste (T2.24)', () {
    test('serializes excalidraw/clipboard with referenced files only', () {
      final usedFile = BinaryFileData(
        id: 'file-used',
        mimeType: 'image/png',
        dataURL: 'data:image/png;base64,AAAA',
        created: 1000,
      );
      final unusedFile = BinaryFileData(
        id: 'file-unused',
        mimeType: 'image/png',
        dataURL: 'data:image/png;base64,BBBB',
        created: 1000,
      );

      final payload = ExcalidrawClipboardData.fromElements(
        <ExcalidrawElement>[
          ExcalidrawImageElement(
            id: 'img1',
            x: 10,
            y: 20,
            width: 100,
            height: 80,
            fileId: 'file-used',
          ),
          ExcalidrawRectangleElement(
            id: 'deleted',
            x: 0,
            y: 0,
            width: 10,
            height: 10,
            isDeleted: true,
          ),
        ],
        sceneFiles: BinaryFiles(<String, BinaryFileData>{
          'file-used': usedFile,
          'file-unused': unusedFile,
        }),
      );

      final json = payload.toJson();
      expect(json['type'], 'excalidraw/clipboard');
      expect(json['elements']! as List<Object?>, hasLength(1));
      final filesMap = json['files']! as Map<String, Object?>;
      expect(filesMap.keys, const <String>['file-used']);

      final parsed = ExcalidrawClipboardData.tryParse(payload.toJsonString());
      expect(parsed, isNotNull);
      expect(parsed!.elements, hasLength(1));
      expect(parsed.files['file-used'], usedFile);
    });

    test('tryParse rejects non-clipboard strings safely', () {
      expect(ExcalidrawClipboardData.tryParse(null), isNull);
      expect(ExcalidrawClipboardData.tryParse(''), isNull);
      expect(ExcalidrawClipboardData.tryParse('hello world'), isNull);
      expect(ExcalidrawClipboardData.tryParse('{"type":"excalidraw"}'), isNull);
    });

    test(
      'copies from one controller session and pastes into another with files',
      () {
        var clockA = 1000;
        final controllerA = MiDrawController(
          random: math.Random(1),
          clock: () => clockA += 100,
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 10,
                y: 20,
                width: 100,
                height: 60,
                strokeColor: '#1971c2',
                backgroundColor: '#a5d8ff',
                seed: 55,
                version: 3,
              ),
              ExcalidrawImageElement(
                id: 'img1',
                x: 120,
                y: 20,
                width: 80,
                height: 80,
                fileId: 'img-file-1',
              ),
            ],
            files: BinaryFiles(<String, BinaryFileData>{
              'img-file-1': BinaryFileData(
                id: 'img-file-1',
                mimeType: 'image/png',
                dataURL: 'data:image/png;base64,iVBORw0KGgo=',
                created: 500,
              ),
            }),
          ),
        );
        addTearDown(controllerA.dispose);

        controllerA.selectElements(const <String>['r1', 'img1']);
        final copied = controllerA.copySelectedElements();
        expect(copied, isNotNull);
        final wireJson = copied!.toJsonString();

        var clockB = 9000;
        final controllerB = MiDrawController(
          random: math.Random(2),
          clock: () => clockB += 100,
        );
        addTearDown(controllerB.dispose);

        final pasted = controllerB.pasteFromClipboardJson(
          wireJson,
          centerAt: const Point2D(300, 200),
        );

        expect(pasted, hasLength(2));
        expect(controllerB.scene.activeElements, hasLength(2));
        expect(controllerB.scene.files['img-file-1'], isNotNull);
        expect(pasted[0].id, isNot('r1'));
        expect(pasted[0].seed, isNot(55));
        expect(pasted[0].version, 1);
        expect(pasted[0].updated, 9100);
        expect(controllerB.selectedElementIds, <String>{
          pasted[0].id,
          pasted[1].id,
        });

        final bounds = getCommonBounds(pasted);
        expect(bounds.center.x, closeTo(300, 1e-6));
        expect(bounds.center.y, closeTo(200, 1e-6));
      },
    );

    test('cutSelectedElements copies and soft-deletes unlocked elements', () {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 0,
              y: 0,
              width: 50,
              height: 50,
            ),
            ExcalidrawRectangleElement(
              id: 'r2-locked',
              x: 60,
              y: 0,
              width: 50,
              height: 50,
              locked: true,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElements(const <String>['r1', 'r2-locked']);

      final cut = controller.cutSelectedElements();
      expect(cut, isNotNull);
      expect(cut!.elements, hasLength(2));
      expect(controller.getElementById('r1'), isNull);
      expect(controller.getElementById('r2-locked'), isNotNull);
    });

    testWidgets(
      'MiDrawCanvas handles Ctrl+C, Ctrl+X, and Ctrl+V via system clipboard',
      (tester) async {
        String? systemClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<Object?, Object?>;
                systemClipboardText = args['text'] as String?;
                return null;
              }
              if (call.method == 'Clipboard.getData') {
                return <String, Object?>{'text': systemClipboardText};
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 20,
                y: 20,
                width: 80,
                height: 60,
                strokeColor: '#e03131',
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MiDrawCanvas(controller: controller, autofocus: true),
            ),
          ),
        );
        await tester.pump();

        controller.selectElement('r1');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        expect(systemClipboardText, isNotNull);
        expect(
          ExcalidrawClipboardData.tryParse(systemClipboardText),
          isNotNull,
        );

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        expect(controller.scene.activeElements, hasLength(2));
        expect(controller.selectedElementIds.first, isNot('r1'));

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyX);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyX);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        expect(controller.scene.activeElements, hasLength(1));
      },
    );
  });
}
