import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  Future<ui.Image> decodePng(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  Future<({int r, int g, int b, int a})> readPixel(
    ui.Image image,
    int x,
    int y,
  ) async {
    final data = await image.toByteData();
    final offset = (y * image.width + x) * 4;
    return (
      r: data!.getUint8(offset),
      g: data.getUint8(offset + 1),
      b: data.getUint8(offset + 2),
      a: data.getUint8(offset + 3),
    );
  }

  group('exportSceneToPng', () {
    testWidgets('exports empty scene with padding and PNG signature', (
      tester,
    ) async {
      final bytes = await tester.runAsync(() => exportSceneToPng(Scene()));
      expect(bytes, isNotNull);
      expect(bytes!.sublist(0, 4), <int>[0x89, 0x50, 0x4E, 0x47]);

      final image = await tester.runAsync(() => decodePng(bytes));
      expect(image!.width, 20);
      expect(image.height, 20);
      final corner = await tester.runAsync(() => readPixel(image, 0, 0));
      expect(corner!.r, 255);
      expect(corner.g, 255);
      expect(corner.b, 255);
      expect(corner.a, 255);
      image.dispose();
    });

    testWidgets('applies scale, padding, and crops to element bounds', (
      tester,
    ) async {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'red-box',
            x: 100,
            y: 200,
            width: 80,
            height: 40,
            roughness: 0,
            backgroundColor: '#ff0000',
            strokeColor: '#ff0000',
          ),
        ],
      );

      final bytes = await tester.runAsync(
        () => exportSceneToPng(scene, scale: 2),
      );
      final image = await tester.runAsync(() => decodePng(bytes!));
      // (80 + 20) * 2 = 200, (40 + 20) * 2 = 120
      expect(image!.width, 200);
      expect(image.height, 120);

      // Center should be red, corner should be white background.
      final center = await tester.runAsync(() => readPixel(image, 100, 60));
      expect(center!.r, greaterThan(230));
      expect(center.g, lessThan(30));
      expect(center.b, lessThan(30));

      final corner = await tester.runAsync(() => readPixel(image, 2, 2));
      expect(corner!.r, 255);
      expect(corner.g, 255);
      expect(corner.b, 255);
      expect(corner.a, 255);
      image.dispose();
    });

    testWidgets('supports transparent background when background is false', (
      tester,
    ) async {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'blue-box',
            x: 0,
            y: 0,
            width: 40,
            height: 40,
            roughness: 0,
            backgroundColor: '#0000ff',
            strokeColor: '#0000ff',
          ),
        ],
      );

      final bytes = await tester.runAsync(
        () => exportSceneToPng(scene, background: false),
      );
      final image = await tester.runAsync(() => decodePng(bytes!));
      expect(image!.width, 60);
      expect(image.height, 60);

      final corner = await tester.runAsync(() => readPixel(image, 2, 2));
      expect(corner!.a, 0);

      final center = await tester.runAsync(() => readPixel(image, 30, 30));
      expect(center!.a, 255);
      expect(center.b, greaterThan(230));
      image.dispose();
    });

    testWidgets('supports dark mode and skips deleted/opaque elements', (
      tester,
    ) async {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'keep',
            x: 0,
            y: 0,
            width: 30,
            height: 20,
            roughness: 0,
          ),
          ExcalidrawRectangleElement(
            id: 'deleted',
            x: 500,
            y: 500,
            width: 100,
            height: 100,
            isDeleted: true,
          ),
          RawExcalidrawElement.fromJson(<String, Object?>{
            'id': 'embed-1',
            'type': 'embeddable',
            'x': 500,
            'y': 500,
            'width': 100,
            'height': 100,
          }),
        ],
      );

      final bytes = await tester.runAsync(
        () => exportSceneToPng(scene, darkMode: true, padding: 5),
      );
      final image = await tester.runAsync(() => decodePng(bytes!));
      expect(image!.width, 40);
      expect(image.height, 30);

      final corner = await tester.runAsync(() => readPixel(image, 1, 1));
      expect(corner!.r, 0x12);
      expect(corner.g, 0x12);
      expect(corner.b, 0x12);
      image.dispose();
    });

    testWidgets('predecodes and renders embedded SVG image element', (
      tester,
    ) async {
      final cache = DecodedImageCache();
      addTearDown(cache.clear);
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawImageElement(
            id: 'img-1',
            fileId: 'file-svg',
            x: 0,
            y: 0,
            width: 40,
            height: 40,
          ),
        ],
        files: BinaryFiles(<String, BinaryFileData>{
          'file-svg': BinaryFileData(
            id: 'file-svg',
            mimeType: 'image/svg+xml',
            dataURL: 'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSI0MCIgaGVpZ2h0PSI0MCI+PHJlY3Qgd2lkdGg9IjQwIiBoZWlnaHQ9IjQwIiBmaWxsPSIjMDBmZjAwIi8+PC9zdmc+',
          ),
        }),
      );

      final bytes = await tester.runAsync(
        () => exportSceneToPng(scene, padding: 10, imageCache: cache),
      );
      final image = await tester.runAsync(() => decodePng(bytes!));
      expect(image!.width, 60);
      expect(image.height, 60);

      final center = await tester.runAsync(() => readPixel(image, 30, 30));
      expect(center!.g, greaterThan(230));
      expect(center.r, lessThan(30));
      image.dispose();
    });

    test('throws ArgumentError on invalid scale', () {
      expect(() => exportSceneToPng(Scene(), scale: 0), throwsArgumentError);
      expect(() => exportSceneToPng(Scene(), scale: -1), throwsArgumentError);
      expect(
        () => exportSceneToPng(Scene(), scale: double.nan),
        throwsArgumentError,
      );
    });
  });
}
