import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

Future<Uint8List> _createSolidPng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xff1971c2),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return byteData!.buffer.asUint8List();
}

void main() {
  group('Image insertion via picker callback (T2.25)', () {
    test('insertImage stores BinaryFileData in scene.files and scales oversized images', () async {
      final pngBytes = await _createSolidPng(800, 400);
      var nowMs = 10000;
      final controller = MiDrawController(
        initialViewport: const SceneViewport(width: 400, height: 300),
        random: math.Random(5),
        clock: () => nowMs += 100,
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.image);

      final inserted = await controller.insertImage(
        MiDrawPickedImage(mimeType: 'image/png', bytes: pngBytes),
      );

      expect(inserted, isNotNull);
      expect(inserted!.status, ImageStatus.saved);
      // 800x400 scaled to maxInitialDimension=400 -> 400x200.
      expect(inserted.width, closeTo(400, 1e-6));
      expect(inserted.height, closeTo(200, 1e-6));
      expect(inserted.x, closeTo(200 - 200, 1e-6));
      expect(inserted.y, closeTo(150 - 100, 1e-6));
      expect(inserted.fileId, isNotNull);

      final file = controller.scene.files[inserted.fileId!];
      expect(file, isNotNull);
      expect(file!.mimeType, 'image/png');
      expect(file.dataURL, 'data:image/png;base64,${base64Encode(pngBytes)}');

      expect(controller.selectedElementIds, <String>{inserted.id});
      expect(controller.activeTool, MiDrawTool.selection);

      // Verify JSON round-trip preserves image element and files entry.
      final reloaded = MiDrawController()..loadFromJson(controller.toJson());
      addTearDown(reloaded.dispose);
      expect(reloaded.scene.activeElements, hasLength(1));
      expect(reloaded.scene.files[inserted.fileId!], isNotNull);
    });

    testWidgets(
      'MiDrawCanvas invokes onPickImage on tap in MiDrawTool.image and handles cancel',
      (tester) async {
        final pngBytes = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAADklEQVR4nGP4z8BQDwAEgAF/QualIQAAAABJRU5ErkJggg==',
        );
        final controller = MiDrawController(
          initialViewport: const SceneViewport(width: 400, height: 300),
        );
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.image);

        var returnNull = true;
        var callCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MiDrawCanvas(
                controller: controller,
                onPickImage: () async {
                  callCount++;
                  if (returnNull) {
                    return null;
                  }
                  return MiDrawPickedImage(
                    mimeType: 'image/png',
                    bytes: pngBytes,
                    width: 60,
                    height: 40,
                  );
                },
              ),
            ),
          ),
        );

        // Tap 1: user cancels picker.
        await tester.tapAt(const Offset(200, 150));
        await tester.pumpAndSettle();
        expect(callCount, 1);
        expect(controller.scene.activeElements, isEmpty);
        expect(controller.activeTool, MiDrawTool.image);

        // Tap 2: user picks image.
        returnNull = false;
        await tester.tapAt(const Offset(200, 150));
        await tester.pumpAndSettle();
        expect(callCount, 2);
        expect(controller.scene.activeElements, hasLength(1));
        final img =
            controller.scene.activeElements.first as ExcalidrawImageElement;
        expect(img.width, 60);
        expect(img.height, 40);
        expect(img.x, closeTo(170, 1e-6));
        expect(img.y, closeTo(130, 1e-6));
        expect(controller.activeTool, MiDrawTool.selection);

        // Clear selection, then tap to select and drag to move the image.
        controller.clearSelection();
        await tester.tapAt(const Offset(200, 150));
        await tester.pump();
        expect(controller.selectedElementIds, <String>{img.id});

        await tester.dragFrom(const Offset(200, 150), const Offset(40, 30));
        await tester.pump();
        final moved = controller.getElementById(img.id)!;
        expect(moved.x, closeTo(210, 1e-6));
        expect(moved.y, closeTo(160, 1e-6));
      },
    );

    test('insertImage is a no-op in viewModeEnabled', () async {
      final pngBytes = await _createSolidPng(20, 20);
      final controller = MiDrawController(
        initialEditorState: EditorState(viewModeEnabled: true),
      );
      addTearDown(controller.dispose);

      final result = await controller.insertImage(
        MiDrawPickedImage(mimeType: 'image/png', bytes: pngBytes),
      );
      expect(result, isNull);
      expect(controller.scene.activeElements, isEmpty);
      expect(controller.scene.files.isEmpty, isTrue);
    });
  });
}
