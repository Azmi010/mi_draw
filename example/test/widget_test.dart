import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/render.dart';

void main() {
  testWidgets('renders MiDrawViewer and supports pan gesture', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('mi_draw viewer'), findsOneWidget);
    expect(find.byType(MiDrawViewer), findsOneWidget);
    expect(find.textContaining('zoom: 100%'), findsOneWidget);

    await tester.drag(find.byType(MiDrawViewer), const Offset(50, 30));
    await tester.pump();

    expect(find.textContaining('scroll: (50, 30)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
