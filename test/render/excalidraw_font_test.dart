import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/render/excalidraw_font.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('maps bundled IDs and falls back to Nunito for unbundled IDs', () {
    expect(excalidrawFontStyle(6).fontFamily, 'packages/mi_draw/MiDrawNunito');
    expect(excalidrawFontStyle(6).fontWeight, FontWeight.w500);
    expect(
      excalidrawFontStyle(7).fontFamily,
      'packages/mi_draw/MiDrawLilitaOne',
    );
    expect(
      excalidrawFontStyle(8).fontFamily,
      'packages/mi_draw/MiDrawComicShanns',
    );
    expect(excalidrawFontStyle(5).fontFamily, 'packages/mi_draw/MiDrawNunito');
    expect(
      excalidrawFontStyle(123).fontFamily,
      'packages/mi_draw/MiDrawNunito',
    );
  });

  test('bundled font files are available to consuming apps', () async {
    for (final asset in <String>[
      'packages/mi_draw/assets/fonts/Nunito[wght].ttf',
      'packages/mi_draw/assets/fonts/LilitaOne-Regular.ttf',
      'packages/mi_draw/assets/fonts/ComicShannsMono-Regular.ttf',
    ]) {
      expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(0));
    }
  });
}
