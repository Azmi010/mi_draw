import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/render.dart';

void main() {
  testWidgets('renders rectangle, ellipse, and diamond', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('mi_draw shape rendering'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is ShapePainter,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
