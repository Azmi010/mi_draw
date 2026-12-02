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
}
