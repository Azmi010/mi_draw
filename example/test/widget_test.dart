import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  testWidgets('renders MiDrawCanvas and supports pan gesture in hand tool', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('mi_draw editor'), findsOneWidget);
    expect(find.byType(MiDrawCanvas), findsOneWidget);
    expect(find.textContaining('zoom: 100%'), findsOneWidget);

    await tester.drag(find.byType(MiDrawCanvas), const Offset(50, 30));
    await tester.pump();

    expect(find.textContaining('scroll: (50, 30)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('draws rectangle from toolbar and increments elements count', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    expect(find.textContaining('elements: 10'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.crop_square));
    await tester.pump();

    final g = await tester.startGesture(const Offset(120, 180));
    await tester.pump(const Duration(milliseconds: 60));
    await g.moveBy(const Offset(90, 60));
    await tester.pump();
    await g.up();
    await tester.pump();

    expect(find.textContaining('elements: 11'), findsOneWidget);
    expect(find.textContaining('tool: selection'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('draws multi-point arrow and completes via Selesai button', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    expect(find.textContaining('elements: 10'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_right_alt));
    await tester.pump();

    await tester.tapAt(const Offset(100, 200));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Multi-titik: 1 titik'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 350));
    await tester.tapAt(const Offset(220, 200));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Multi-titik: 2 titik'), findsOneWidget);

    await tester.tap(find.text('Selesai'));
    await tester.pump();

    expect(find.text('Selesai'), findsNothing);
    expect(find.textContaining('elements: 11'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zoom controls adjust and reset zoom percentage', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.byType(MiDrawZoomControls), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('110%'), findsOneWidget);
    expect(find.textContaining('zoom: 110%'), findsOneWidget);

    await tester.tap(find.text('110%'));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens sample scene and exports SVG and JSON', (tester) async {
    await tester.pumpWidget(const MyApp());

    // Open Flowchart sample
    await tester.tap(find.byTooltip('Menu lainnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka .excalidraw'));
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
