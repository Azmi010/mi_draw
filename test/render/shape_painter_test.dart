import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/src/core/model/element_enums.dart';
import 'package:mi_draw/src/core/model/excalidraw_element.dart';
import 'package:mi_draw/src/core/model/linear_elements.dart';
import 'package:mi_draw/src/core/model/point_2d.dart';
import 'package:mi_draw/src/core/model/shape_elements.dart';
import 'package:mi_draw/src/core/model/special_elements.dart';
import 'package:mi_draw/src/render/free_draw_painter.dart';
import 'package:mi_draw/src/render/linear_painter.dart';
import 'package:mi_draw/src/render/shape_painter.dart';

void main() {
  testWidgets('paints rectangle, ellipse, and diamond elements', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 240,
          height: 100,
          child: CustomPaint(
            painter: ShapePainter(<ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'rectangle',
                x: 10,
                y: 10,
                width: 50,
                height: 50,
                roughness: 0,
                backgroundColor: '#ff0000',
              ),
              ExcalidrawEllipseElement(
                id: 'ellipse',
                x: 80,
                y: 10,
                width: 50,
                height: 50,
                roughness: 0,
                backgroundColor: '#00ff00',
              ),
              ExcalidrawDiamondElement(
                id: 'diamond',
                x: 150,
                y: 10,
                width: 50,
                height: 50,
                roughness: 0,
                backgroundColor: '#0000ff',
              ),
            ]),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is ShapePainter,
      ),
      findsOneWidget,
    );
  });

  testWidgets('paints line and arrow with arrowhead', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(240, 100),
          painter: LinearPainter(<ExcalidrawLinearElement>[
            ExcalidrawLineElement(
              id: 'line',
              x: 10,
              y: 20,
              points: const [Point2D(0, 0), Point2D(60, 0)],
              roughness: 0,
            ),
            ExcalidrawArrowElement(
              id: 'arrow',
              x: 90,
              y: 20,
              points: const [Point2D(0, 0), Point2D(70, 0)],
              endArrowhead: Arrowhead.triangle,
              roughness: 0,
            ),
          ]),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is LinearPainter,
      ),
      findsOneWidget,
    );
  });

  testWidgets('paints freehand outline', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(120, 80),
          painter: FreeDrawPainter(<ExcalidrawFreedrawElement>[
            ExcalidrawFreedrawElement(
              id: 'freedraw',
              x: 10,
              y: 10,
              points: const [
                Point2D(0, 10),
                Point2D(20, 0),
                Point2D(40, 15),
                Point2D(60, 5),
              ],
              strokeColor: '#ff0000',
            ),
          ]),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is FreeDrawPainter,
      ),
      findsOneWidget,
    );
  });

  test('paints dashed and dotted strokes with transparent gaps', () async {
    Future<int> countOpaquePixelsOnRow(StrokeStyle strokeStyle) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      LinearPainter(<ExcalidrawLinearElement>[
        ExcalidrawLineElement(
          id: 'line-${strokeStyle.name}',
          x: 0,
          y: 10,
          width: 100,
          points: const <Point2D>[Point2D(0, 0), Point2D(100, 0)],
          roughness: 0,
          strokeStyle: strokeStyle,
        ),
      ]).paint(canvas, const Size(100, 20));
      final picture = recorder.endRecording();
      final image = await picture.toImage(100, 20);
      final bytes = await image.toByteData();
      picture.dispose();
      image.dispose();
      var opaqueCount = 0;
      for (var x = 5; x < 95; x++) {
        final offset = (10 * 100 + x) * 4;
        if (bytes!.getUint8(offset + 3) > 0) {
          opaqueCount++;
        }
      }
      return opaqueCount;
    }

    final solidCount = await countOpaquePixelsOnRow(StrokeStyle.solid);
    final dashedCount = await countOpaquePixelsOnRow(StrokeStyle.dashed);
    final dottedCount = await countOpaquePixelsOnRow(StrokeStyle.dotted);

    expect(solidCount, greaterThan(85));
    expect(dashedCount, inInclusiveRange(20, 65));
    expect(dottedCount, inInclusiveRange(5, 45));
    expect(dottedCount, lessThan(dashedCount));
  });
}
