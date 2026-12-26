import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

Scene _buildSampleScene() {
  final frame = ExcalidrawFrameElement(
    id: 'frame-1',
    name: 'Card',
    x: 0,
    y: 0,
    width: 200,
    height: 150,
    index: 'a0',
  );
  final child = ExcalidrawRectangleElement(
    id: 'child-1',
    frameId: 'frame-1',
    x: 20,
    y: 30,
    width: 80,
    height: 60,
    seed: 10,
    index: 'a1',
  );
  final outside = ExcalidrawRectangleElement(
    id: 'outside-1',
    x: 400,
    y: 300,
    width: 100,
    height: 80,
    seed: 20,
    index: 'a2',
  );
  return Scene(elements: <ExcalidrawElement>[frame, child, outside]);
}

void main() {
  group('Advanced SVG export options (T4.10)', () {
    test('exportScale scales width/height while preserving viewBox', () {
      final scene = _buildSampleScene();
      final svg = exportSceneToSvg(
        scene,
        elementIds: const <String>{'child-1'},
        exportScale: 2,
        exportPadding: 10,
      );

      expect(svg, contains('data-id="child-1"'));
      expect(svg, isNot(contains('data-id="outside-1"')));

      final viewBox = RegExp('viewBox="0 0 ([^ ]+) ([^"]+)"').firstMatch(svg)!;
      final widthAttr = RegExp('width="([^"]+)"').firstMatch(svg)!;
      final heightAttr = RegExp('height="([^"]+)"').firstMatch(svg)!;

      final vbW = double.parse(viewBox.group(1)!);
      final vbH = double.parse(viewBox.group(2)!);
      expect(double.parse(widthAttr.group(1)!), closeTo(vbW * 2, 0.02));
      expect(double.parse(heightAttr.group(1)!), closeTo(vbH * 2, 0.02));

      expect(
        () => exportSceneToSvg(scene, exportScale: 0),
        throwsArgumentError,
      );
      expect(
        () => exportSceneToSvg(scene, exportScale: double.nan),
        throwsArgumentError,
      );
    });

    test(
      'exportFrame filters to frame and its children with border toggle',
      () {
        final scene = _buildSampleScene();

        final withBorder = exportSceneToSvg(scene, exportFrame: 'frame-1');
        expect(withBorder, contains('data-id="child-1"'));
        expect(withBorder, contains('Card'));
        expect(withBorder, isNot(contains('data-id="outside-1"')));

        final withoutBorder = exportSceneToSvg(
          scene,
          exportFrame: 'frame-1',
          includeFrameBorder: false,
        );
        expect(withoutBorder, contains('data-id="child-1"'));
        expect(withoutBorder, isNot(contains('Card')));
        expect(withoutBorder, isNot(contains('data-id="outside-1"')));
      },
    );

    test('backgroundColor overrides scene viewBackgroundColor', () {
      final scene = _buildSampleScene();
      final svg = exportSceneToSvg(scene, backgroundColor: '#fff4e6');
      expect(svg, contains('fill="#fff4e6"'));

      final darkSvg = exportSceneToSvg(
        scene,
        exportWithDarkMode: true,
        backgroundColor: '#ffffff',
      );
      expect(darkSvg, contains('filter="invert(93%) hue-rotate(180deg)"'));
      expect(darkSvg, contains('fill="#121212"'));
    });

    test('controller exportSvg forwards advanced options', () {
      final controller = MiDrawController(initialScene: _buildSampleScene());
      addTearDown(controller.dispose);

      final svg = controller.exportSvg(
        scale: 1.5,
        elementIds: const <String>{'outside-1'},
        backgroundColor: '#e7f5ff',
      );
      expect(svg, contains('data-id="outside-1"'));
      expect(svg, isNot(contains('data-id="child-1"')));
      expect(svg, contains('fill="#e7f5ff"'));
    });

    test('matches oracle SVG frame fixture ids when present', () {
      final fixtureFile = File(
        'test/fixtures/17_frames_and_clipping.excalidraw',
      );
      final oracleFile = File(
        'test/fixtures/oracle/17_frames_and_clipping.svg',
      );
      if (!fixtureFile.existsSync() || !oracleFile.existsSync()) {
        markTestSkipped('Oracle frame fixture not present.');
        return;
      }

      final scene = Scene.fromJson(
        jsonDecode(fixtureFile.readAsStringSync()) as Map<String, Object?>,
      );
      final actualSvg = exportSceneToSvg(scene);
      final oracleSvg = oracleFile.readAsStringSync();

      final sceneElementIds = scene.elements.map((e) => e.id).toSet();
      final actualIds = RegExp('data-id="([^"]+)"')
          .allMatches(actualSvg)
          .map((m) => m.group(1)!)
          .toSet();
      final oracleIds = RegExp('data-id="([^"]+)"')
          .allMatches(oracleSvg)
          .map((m) => m.group(1)!)
          .toSet();
      // Excalidraw emits a synthetic `data-id` (e.g. `id0`) for the frame
      // label text node; compare all real scene element IDs.
      expect(actualIds, equals(oracleIds.intersection(sceneElementIds)));
    });
  });

  group('Advanced PNG export options (T4.10)', () {
    test(
      'elementIds and scale produce tightly cropped scaled PNG bytes',
      () async {
        final controller = MiDrawController(initialScene: _buildSampleScene());
        addTearDown(controller.dispose);

        final fullPng = await controller.exportPng();
        final subsetPng = await controller.exportPng(
          elementIds: const <String>{'child-1'},
          backgroundColor: '#fff9db',
          scale: 2,
          padding: 5,
        );

        final fullCodec = await ui.instantiateImageCodec(fullPng);
        final fullFrame = await fullCodec.getNextFrame();
        final subCodec = await ui.instantiateImageCodec(subsetPng);
        final subFrame = await subCodec.getNextFrame();

        expect(subFrame.image.width, lessThan(fullFrame.image.width));
        expect(subFrame.image.height, lessThan(fullFrame.image.height));
        // child-1 is ~80x60 plus 5px padding each side -> ~90x70 at 2x -> ~180x140
        expect(subFrame.image.width, greaterThan(150));
        expect(subFrame.image.height, greaterThan(110));

        fullFrame.image.dispose();
        fullCodec.dispose();
        subFrame.image.dispose();
        subCodec.dispose();
      },
    );

    test('exportFrame exports only frame contents', () async {
      final scene = _buildSampleScene();
      final fullPng = await exportSceneToPng(scene);
      final framePng = await exportSceneToPng(
        scene,
        exportFrame: 'frame-1',
        includeFrameBorder: false,
      );

      final fullCodec = await ui.instantiateImageCodec(fullPng);
      final fullFrame = await fullCodec.getNextFrame();
      final frameCodec = await ui.instantiateImageCodec(framePng);
      final frameImage = await frameCodec.getNextFrame();

      expect(frameImage.image.width, lessThan(fullFrame.image.width));
      expect(frameImage.image.height, lessThan(fullFrame.image.height));

      fullFrame.image.dispose();
      fullCodec.dispose();
      frameImage.image.dispose();
      frameCodec.dispose();
    });
  });
}
