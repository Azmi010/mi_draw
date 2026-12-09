import 'package:material_ui/material_ui.dart';

/// Returns Excalidraw's default unitless `lineHeight` for [fontFamily].
double defaultLineHeightForFontFamily(int fontFamily) => switch (fontFamily) {
  6 => 1.35, // Nunito
  7 => 1.15, // Lilita One
  _ => 1.25, // Excalifont, Virgil, Comic Shanns, Helvetica, etc.
};

/// Returns a package-aware text style for an Excalidraw `fontFamily` ID.
///
/// IDs without a bundled font use Nunito. Unknown IDs remain unchanged in the
/// scene model; this function only selects the rendering fallback.
TextStyle excalidrawFontStyle(int fontFamily) {
  final family = switch (fontFamily) {
    7 => 'MiDrawLilitaOne',
    8 => 'MiDrawComicShanns',
    _ => 'MiDrawNunito',
  };
  return TextStyle(
    fontFamily: family,
    package: 'mi_draw',
    fontWeight: fontFamily == 7 || fontFamily == 8
        ? FontWeight.w400
        : FontWeight.w500,
  );
}
