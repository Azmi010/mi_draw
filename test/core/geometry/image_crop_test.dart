import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawImageElement _image({
  String id = 'img1',
  double x = 100,
  double y = 50,
  double width = 200,
  double height = 100,
  List<double> scale = const <double>[1, 1],
  ImageCrop? crop,
  bool locked = false,
}) => ExcalidrawImageElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  fileId: 'file1',
  scale: scale,
  crop: crop,
  locked: locked,
);

void main() {
  group('normalizeImageCrop', () {
    test('clamps coordinates and dimensions within natural bounds', () {
      final normalized = normalizeImageCrop(
        ImageCrop(
          x: -20,
          y: 80,
          width: 900,
          height: 500,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );
      expect(normalized.x, 0);
      expect(normalized.y, 80);
      expect(normalized.width, 400);
      expect(normalized.height, 120);
    });

    test('identifies full image crop', () {
      expect(
        isFullImageCrop(
          ImageCrop(
            x: 0,
            y: 0,
            width: 400,
            height: 200,
            naturalWidth: 400,
            naturalHeight: 200,
          ),
        ),
        isTrue,
      );
      expect(
        isFullImageCrop(
          ImageCrop(
            x: 10,
            y: 0,
            width: 390,
            height: 200,
            naturalWidth: 400,
            naturalHeight: 200,
          ),
        ),
        isFalse,
      );
    });
  });

  group('applyImageCrop & resetImageCrop', () {
    test('anchors remaining cropped region in scene space', () {
      // Scene rect 200x100 represents natural 400x200 (scale 0.5).
      final element = _image();
      final cropped = applyImageCrop(
        element,
        crop: ImageCrop(
          x: 100,
          y: 40,
          width: 200,
          height: 100,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );

      expect(cropped.x, closeTo(150, 1e-6));
      expect(cropped.y, closeTo(70, 1e-6));
      expect(cropped.width, closeTo(100, 1e-6));
      expect(cropped.height, closeTo(50, 1e-6));
      expect(cropped.crop, isNotNull);

      final restored = resetImageCrop(cropped);
      expect(restored.x, closeTo(100, 1e-6));
      expect(restored.y, closeTo(50, 1e-6));
      expect(restored.width, closeTo(200, 1e-6));
      expect(restored.height, closeTo(100, 1e-6));
      expect(restored.crop, isNull);
    });

    test('handles flipped images (negative scale X)', () {
      final element = _image(scale: const <double>[-1, 1]);
      final cropped = applyImageCrop(
        element,
        crop: ImageCrop(
          x: 0,
          y: 0,
          width: 200,
          height: 200,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );
      // Flipped horizontally: left crop side corresponds to right scene edge.
      expect(cropped.x, closeTo(200, 1e-6));
      expect(cropped.width, closeTo(100, 1e-6));
    });

    test('clears crop when cropping to full natural dimensions', () {
      final element = _image(
        crop: ImageCrop(
          x: 100,
          y: 40,
          width: 200,
          height: 100,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );
      final full = applyImageCrop(
        element,
        crop: ImageCrop(
          x: 0,
          y: 0,
          width: 400,
          height: 200,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );
      expect(full.crop, isNull);
    });
  });

  group('SVG export & controller crop API', () {
    test('exports cropped image using clipPath with shifted use bounds', () {
      final cropped = applyImageCrop(
        _image(x: 0, y: 0),
        crop: ImageCrop(
          x: 100,
          y: 50,
          width: 200,
          height: 100,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );
      final scene = Scene(
        elements: <ExcalidrawElement>[cropped],
        files: BinaryFiles(<String, BinaryFileData>{
          'file1': BinaryFileData(
            id: 'file1',
            mimeType: 'image/png',
            dataURL: 'data:image/png;base64,AAAA',
          ),
        }),
      );
      final svg = exportSceneToSvg(scene);
      expect(svg, contains('<clipPath id="clip-image-crop-img1">'));
      expect(svg, contains('clip-path="url(#clip-image-crop-img1)"'));
      expect(svg, contains('x="-50"'));
      expect(svg, contains('y="-25"'));
      expect(svg, contains('width="200"'));
      expect(svg, contains('height="100"'));
    });

    test('controller cropImage and resetImageCropFor support undo/redo', () {
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[_image()]),
      )..selectElements(<String>{'img1'});
      expect(controller.canCropSelectedImage, isTrue);

      final cropped = controller.cropImage(
        'img1',
        ImageCrop(
          x: 100,
          y: 40,
          width: 200,
          height: 100,
          naturalWidth: 400,
          naturalHeight: 200,
        ),
      );
      expect(cropped, isNotNull);
      expect(cropped!.width, closeTo(100, 1e-6));

      expect(controller.undo(), isTrue);
      expect(
        (controller.getElementById('img1')! as ExcalidrawImageElement).crop,
        isNull,
      );
      expect(controller.redo(), isTrue);
      expect(
        (controller.getElementById('img1')! as ExcalidrawImageElement).crop,
        isNotNull,
      );

      final reset = controller.resetImageCropFor('img1');
      expect(reset!.crop, isNull);
      expect(reset.width, closeTo(200, 1e-6));
    });
  });
}
