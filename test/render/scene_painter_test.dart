import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/src/core/model/app_state.dart';
import 'package:mi_draw/src/core/model/element_value_objects.dart';
import 'package:mi_draw/src/core/model/excalidraw_element.dart';
import 'package:mi_draw/src/core/model/scene.dart';
import 'package:mi_draw/src/core/model/shape_elements.dart';
import 'package:mi_draw/src/render/scene_painter.dart';
import 'package:mi_draw/src/render/shape_cache.dart';
import 'package:mi_draw/src/render/shape_painter.dart';

void main() {
  testWidgets('applies rotation, opacity, and rounded corners', (tester) async {
    final image = await tester.runAsync(
      () => _render(
        ShapePainter(<ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'rotated',
            x: 10,
            y: 10,
            width: 40,
            height: 20,
            angle: 1.5707963267948966,
            opacity: 50,
            roughness: 0,
            backgroundColor: '#ff0000',
            strokeColor: '#ff0000',
            index: 'a0',
          ),
          ExcalidrawRectangleElement(
            id: 'rounded',
            x: 60,
            y: 10,
            width: 40,
            height: 40,
            roughness: 0,
            backgroundColor: '#00ff00',
            strokeColor: '#00ff00',
            roundness: Roundness(type: 2, value: 0.25),
            index: 'a1',
          ),
        ]),
        const Size(120, 80),
      ),
    );
    expect(image, isNotNull);
    final rendered = image!;

    expect(
      (await tester.runAsync(() => _pixel(rendered, 30, 5)))!.a,
      closeTo(0.5, 0.02),
    );
    expect((await tester.runAsync(() => _pixel(rendered, 15, 15)))!.a, 0);
    expect((await tester.runAsync(() => _pixel(rendered, 60, 10)))!.a, 0);
    expect(
      (await tester.runAsync(() => _pixel(rendered, 80, 30)))!.g,
      greaterThan(0.9),
    );
    rendered.dispose();
  });

  testWidgets('paints scene elements by fractional z-index', (tester) async {
    final painter = ScenePainter(
      Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'top',
            x: 10,
            y: 10,
            width: 40,
            height: 40,
            roughness: 0,
            backgroundColor: '#ff0000',
            strokeColor: '#ff0000',
            index: 'a1',
          ),
          ExcalidrawRectangleElement(
            id: 'bottom',
            x: 10,
            y: 10,
            width: 40,
            height: 40,
            roughness: 0,
            backgroundColor: '#0000ff',
            strokeColor: '#0000ff',
            index: 'a0',
          ),
        ],
      ),
    );
    final image = await tester.runAsync(
      () => _render(painter, const Size(60, 60)),
    );
    expect(image, isNotNull);
    final rendered = image!;

    final pixel = await tester.runAsync(() => _pixel(rendered, 30, 30));
    expect(pixel, isNotNull);
    expect(pixel!.r, greaterThan(0.9));
    expect(pixel.b, lessThan(0.1));
    rendered.dispose();
  });

  test('culls elements outside viewport but paints intersecting bounds', () {
    final cache = ShapeCache();
    final painter = ScenePainter(
      Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'visible',
            x: 10,
            y: 10,
            width: 20,
            height: 20,
            roughness: 0,
          ),
          ExcalidrawRectangleElement(
            id: 'partial',
            x: 55,
            y: 10,
            width: 20,
            height: 20,
            angle: 0.7853981633974483,
            roughness: 0,
          ),
          ExcalidrawRectangleElement(
            id: 'outside',
            x: 1000,
            y: 1000,
            width: 20,
            height: 20,
            roughness: 0,
          ),
        ],
      ),
      shapeCache: cache,
    );
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Size(60, 60));
    recorder.endRecording().dispose();

    expect(cache.length, 2);
  });

  testWidgets('paints scene background and theme-aware grid', (tester) async {
    final light = await tester.runAsync(
      () => _render(
        ScenePainter(
          Scene(
            appState: AppState(
              gridSize: 16,
              gridStep: 4,
              gridModeEnabled: true,
            ),
          ),
        ),
        const Size(32, 32),
      ),
    );
    expect(light, isNotNull);
    final lightBackground = await tester.runAsync(() => _pixel(light!, 2, 2));
    final lightGrid = await tester.runAsync(() => _pixel(light!, 4, 2));
    expect(lightBackground!.r, 1);
    expect(lightGrid!.r, lessThan(lightBackground.r));
    light!.dispose();

    final dark = await tester.runAsync(
      () => _render(
        ScenePainter(
          Scene(
            appState: AppState(
              theme: ExcalidrawTheme.dark,
              gridSize: 16,
              gridStep: 4,
              gridModeEnabled: true,
            ),
          ),
        ),
        const Size(32, 32),
      ),
    );
    expect(dark, isNotNull);
    final darkBackground = await tester.runAsync(() => _pixel(dark!, 2, 2));
    final darkGrid = await tester.runAsync(() => _pixel(dark!, 4, 2));
    expect(darkBackground!.r, closeTo(18 / 255, 0.01));
    expect(darkGrid!.r, greaterThan(darkBackground.r));
    dark!.dispose();
  });
}

Future<ui.Image> _render(CustomPainter painter, Size size) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(size.width.ceil(), size.height.ceil());
  } finally {
    picture.dispose();
  }
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = await image.toByteData();
  final index = (y * image.width + x) * 4;
  return Color.fromARGB(
    data!.getUint8(index + 3),
    data.getUint8(index),
    data.getUint8(index + 1),
    data.getUint8(index + 2),
  );
}
