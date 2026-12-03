import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('opens sample scene and exports SVG and JSON', (tester) async {
    await tester.pumpWidget(const MyApp());

    // Open Flowchart sample
    await tester.tap(find.byIcon(Icons.folder_open));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flowchart'));
    await tester.pumpAndSettle();
    expect(find.textContaining('elements: 5'), findsOneWidget);

    // Export SVG
    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export SVG'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Export SVG'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    // Export JSON
    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export .excalidraw JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Export .excalidraw'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
