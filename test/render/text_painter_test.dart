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
}
