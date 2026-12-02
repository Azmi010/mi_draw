import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/src/core/model/binary_files.dart';
import 'package:mi_draw/src/core/model/element_enums.dart';
import 'package:mi_draw/src/core/model/special_elements.dart';
import 'package:mi_draw/src/render/image_painter.dart';

void main() {
  testWidgets('decodes, caches, crops, and paints raster and SVG images', (
    tester,
  ) async {
    final cache = DecodedImageCache();
    final files = BinaryFiles(<String, BinaryFileData>{
      'png': BinaryFileData(
        id: 'png',
        mimeType: 'image/png',
        dataURL: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAHUlEQVR4nGO4Y3PnPwhrQDEDpsACoAAQa0AxhgAAwicssa10VEQAAAAASUVORK5CYII=',
      ),
      'svg': BinaryFileData(
        id: 'svg',
        mimeType: 'image/svg+xml',
        dataURL: 'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIzMiIgaGVpZ2h0PSIzMiI+PGNpcmNsZSBjeD0iMTYiIGN5PSIxNiIgcj0iMTQiIGZpbGw9IiM0ZGFiZjciLz48L3N2Zz4=',
      ),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(120, 60),
          painter: ExcalidrawImagePainter(
            <ExcalidrawImageElement>[
              ExcalidrawImageElement(
                id: 'png-element',
                fileId: 'png',
                x: 0,
                y: 0,
                width: 40,
                height: 40,
                angle: 0.2,
                opacity: 80,
              ),
              ExcalidrawImageElement(
                id: 'svg-element',
                fileId: 'svg',
                x: 50,
                y: 0,
                width: 40,
                height: 40,
                scale: const <double>[-1, 1],
                crop: ImageCrop(
                  x: 4,
                  y: 4,
                  width: 24,
                  height: 24,
                  naturalWidth: 32,
                  naturalHeight: 32,
                ),
              ),
            ],
            files,
            cache: cache,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(cache.length, 2);
    cache.clear();
  });

  testWidgets('skips deleted, error, and missing-file images', (tester) async {
    final cache = DecodedImageCache();
    final file = BinaryFileData(
      id: 'image',
      mimeType: 'image/png',
      dataURL: 'data:image/png;base64,not-valid',
    );
    await tester.pumpWidget(
      CustomPaint(
        size: const Size(100, 100),
        painter: ExcalidrawImagePainter(
          <ExcalidrawImageElement>[
            ExcalidrawImageElement(
              id: 'deleted',
              fileId: 'image',
              isDeleted: true,
            ),
            ExcalidrawImageElement(
              id: 'error',
              fileId: 'image',
              status: ImageStatus.error,
            ),
            ExcalidrawImageElement(id: 'missing', fileId: 'absent'),
          ],
          BinaryFiles(<String, BinaryFileData>{'image': file}),
          cache: cache,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(cache.length, 0);
  });
}
