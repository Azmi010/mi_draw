import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  testWidgets(
    'renders built-in menu, toolbar, and zoom controls without Stack',
    (tester) async {
      await tester.pumpWidget(const MyApp());

      expect(find.byType(MiDrawCanvas), findsOneWidget);
      expect(find.byType(MiDrawMenuButton), findsOneWidget);
      expect(find.byType(MiDrawMobileToolbar), findsOneWidget);
      expect(find.byType(MiDrawZoomControls), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);

      await tester.drag(find.byType(MiDrawCanvas), const Offset(50, 30));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('draws rectangle from built-in toolbar', (tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byTooltip('Rectangle'));
    await tester.pump();

    final g = await tester.startGesture(const Offset(240, 260));
    await tester.pump(const Duration(milliseconds: 60));
    await g.moveBy(const Offset(90, 60));
    await tester.pump();
    await g.up();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('draws multi-point arrow and completes via Selesai button', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byTooltip('Arrow'));
    await tester.pump();

    await tester.tapAt(const Offset(240, 280));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Multi-titik: 1 titik'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 350));
    await tester.tapAt(const Offset(360, 280));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Multi-titik: 2 titik'), findsOneWidget);

    await tester.tap(find.text('Selesai'));
    await tester.pump();

    expect(find.text('Selesai'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zoom controls adjust and reset zoom percentage', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.byType(MiDrawZoomControls), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('110%'), findsOneWidget);

    await tester.tap(find.text('110%'));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens sample scene, toggles library, and exports SVG/JSON', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    // Open Flowchart sample from built-in menu
    await tester.tap(find.byKey(const Key('mi_draw_menu_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open .excalidraw'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flowchart'));
    await tester.pumpAndSettle();

    // Open & close built-in Library panel
    await tester.tap(find.byKey(const Key('mi_draw_menu_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.byType(MiDrawLibraryPanel), findsOneWidget);
    await tester.tap(find.byKey(const Key('mi_draw_library_close')));
    await tester.pumpAndSettle();
    expect(find.byType(MiDrawLibraryPanel), findsNothing);

    // Export SVG
    await tester.tap(find.byKey(const Key('mi_draw_menu_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export SVG'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Export SVG'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    // Export JSON
    await tester.tap(find.byKey(const Key('mi_draw_menu_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export .excalidraw JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Export .excalidraw'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('renders without overflow on narrow mobile viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.byType(MiDrawCanvas), findsOneWidget);
    expect(find.byType(MiDrawMenuButton), findsOneWidget);
    expect(find.byType(MiDrawMobileToolbar), findsOneWidget);
    expect(find.byType(MiDrawZoomControls), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
