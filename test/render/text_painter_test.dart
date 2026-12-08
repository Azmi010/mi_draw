import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/src/core/model/element_enums.dart';
import 'package:mi_draw/src/core/model/special_elements.dart';
import 'package:mi_draw/src/render/text_painter.dart';

void main() {
  testWidgets('paints wrapped aligned and rotated text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(240, 160),
          painter: ExcalidrawTextPainter(<ExcalidrawTextElement>[
            ExcalidrawTextElement(
              id: 'text',
              text: 'First line\nSecond line',
              x: 20,
              y: 20,
              width: 120,
              height: 80,
              fontSize: 20,
              fontFamily: 6,
              textAlign: TextAlign.center,
              verticalAlign: VerticalAlign.middle,
              lineHeight: 1.35,
              angle: 0.2,
              strokeColor: '#ff0000',
            ),
          ]),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is ExcalidrawTextPainter,
      ),
      findsOneWidget,
    );
  });

  testWidgets('skips deleted text', (tester) async {
    await tester.pumpWidget(
      CustomPaint(
        size: const Size(100, 100),
        painter: ExcalidrawTextPainter(<ExcalidrawTextElement>[
          ExcalidrawTextElement(id: 'deleted', text: 'hidden', isDeleted: true),
        ]),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('does not wrap or clip autoResize fallback font text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(200, 100),
          painter: ExcalidrawTextPainter(<ExcalidrawTextElement>[
            ExcalidrawTextElement(
              id: 'ok-label',
              text: 'OK',
              x: 40,
              y: 30,
              width: 27.6,
              height: 25,
              fontSize: 20,
              textAlign: TextAlign.center,
              verticalAlign: VerticalAlign.middle,
            ),
          ]),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('preserves center alignment when autoResize is false', (
    tester,
  ) async {
    final element = ExcalidrawTextElement(
      id: 'centered-fixed',
      text: 'Hi',
      x: 0,
      y: 0,
      width: 200,
      height: 40,
      fontSize: 20,
      textAlign: TextAlign.center,
      autoResize: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(200, 40),
          painter: ExcalidrawTextPainter(<ExcalidrawTextElement>[element]),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    // Verify rendered pixels are centered (none in the left quarter [0..40]).
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      ExcalidrawTextPainter(<ExcalidrawTextElement>[element])
          .paint(canvas, const Size(200, 40));
      final picture = recorder.endRecording();
      final image = await picture.toImage(200, 40);
      final data = await image.toByteData();
      image.dispose();
      picture.dispose();
      return data;
    });

    var hasLeftPixel = false;
    var hasCenterPixel = false;
    for (var y = 0; y < 40; y++) {
      for (var x = 0; x < 40; x++) {
        if (bytes!.getUint8((y * 200 + x) * 4 + 3) > 0) {
          hasLeftPixel = true;
        }
      }
      for (var x = 80; x < 120; x++) {
        if (bytes!.getUint8((y * 200 + x) * 4 + 3) > 0) {
          hasCenterPixel = true;
        }
      }
    }
    expect(hasLeftPixel, isFalse);
    expect(hasCenterPixel, isTrue);
  });
}
