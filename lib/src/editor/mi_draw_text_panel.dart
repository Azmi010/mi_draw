import 'package:material_ui/material_ui.dart';

import '../core/model/element_enums.dart' as model;
import '../core/model/special_elements.dart';
import '../render/excalidraw_font.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_ui_tokens.dart';

/// Descriptor for a verified bundled Excalidraw font (`S0.8` / `ADR-0003`).
class VerifiedExcalidrawFont {
  /// Creates a [VerifiedExcalidrawFont].
  const VerifiedExcalidrawFont({
    required this.id,
    required this.name,
    required this.shortLabel,
  });

  /// Excalidraw `FONT_FAMILY` numeric ID.
  final int id;

  /// Human-readable font name.
  final String name;

  /// Short label displayed inside compact font buttons.
  final String shortLabel;
}

/// Verified bundled fonts shipped with `mi_draw` (`S0.8` / `ADR-0003`).
const List<VerifiedExcalidrawFont> verifiedExcalidrawFonts =
    <VerifiedExcalidrawFont>[
      VerifiedExcalidrawFont(id: 6, name: 'Nunito', shortLabel: 'Nunito'),
      VerifiedExcalidrawFont(id: 7, name: 'Lilita One', shortLabel: 'Lilita'),
      VerifiedExcalidrawFont(id: 8, name: 'Comic Shanns', shortLabel: 'Mono'),
    ];

/// Standard Excalidraw font size presets (`S`, `M`, `L`, `XL`).
const List<({double size, String shortLabel, String label})>
defaultExcalidrawFontSizes = <({double size, String shortLabel, String label})>[
  (size: 16, shortLabel: 'S', label: 'Small (16)'),
  (size: 20, shortLabel: 'M', label: 'Medium (20)'),
  (size: 28, shortLabel: 'L', label: 'Large (28)'),
  (size: 36, shortLabel: 'XL', label: 'Extra large (36)'),
];

/// Property panel for editing text properties (`fontFamily` for verified
/// bundled fonts, `fontSize`, and `textAlign`) on [MiDrawController], styled
/// as a sleek Excalidraw-style inspector island.
///
/// Updates [MiDrawController.currentStyle] for newly created text elements and
/// immediately updates all unlocked, active [ExcalidrawTextElement]s in
/// [MiDrawController.selectedElements].
class MiDrawTextPanel extends StatelessWidget {
  /// Creates a [MiDrawTextPanel] bound to [controller].
  const MiDrawTextPanel({
    required this.controller,
    this.fonts = verifiedExcalidrawFonts,
    this.embedded = false,
    super.key,
  });

  /// Controller whose text style and selected text elements are observed and
  /// mutated.
  final MiDrawController controller;

  /// Verified fonts offered in the font selector.
  final List<VerifiedExcalidrawFont> fonts;

  /// When `true`, omits the outer [MiDrawIsland] surface so this panel can sit
  /// seamlessly inside [MiDrawStylePanel].
  final bool embedded;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final selectedTexts = controller.selectedElements
          .whereType<ExcalidrawTextElement>()
          .toList();
      final style = controller.currentStyle;
      final disabled = controller.viewModeEnabled;
      final tokens = MiDrawUiTokens.of(context);

      final activeFontFamily = _resolveSharedTextValue<int>(
        selectedTexts,
        fallback: style.fontFamily,
        selector: (e) => e.fontFamily,
      );
      final activeFontSize = _resolveSharedTextValue<double>(
        selectedTexts,
        fallback: style.fontSize,
        selector: (e) => e.fontSize,
      );
      final activeTextAlign = _resolveSharedTextValue<model.TextAlign>(
        selectedTexts,
        fallback: style.textAlign,
        selector: (e) => e.textAlign,
      );

      final isKnownVerifiedFont =
          activeFontFamily != null &&
          fonts.any((font) => font.id == activeFontFamily);

      final body = Padding(
        padding: const EdgeInsets.all(MiDrawUiTokens.spacingMd),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MiDrawSectionHeader(
              title: 'Font family',
              trailing: selectedTexts.isNotEmpty && activeFontFamily == null
                  ? 'Mixed'
                  : (activeFontFamily != null && !isKnownVerifiedFont
                        ? 'Fallback (#$activeFontFamily)'
                        : null),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final font in fonts)
                  _TextOptionButton(
                    selected: activeFontFamily == font.id,
                    disabled: disabled,
                    minWidth: 74,
                    tooltip: font.name,
                    semanticLabel: 'Font ${font.name}',
                    onTap: () => controller.setFontFamily(font.id),
                    child: Text(
                      font.shortLabel,
                      style: excalidrawFontStyle(font.id).copyWith(
                        fontSize: 12,
                        color: activeFontFamily == font.id
                            ? tokens.activeFg
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            MiDrawSectionHeader(
              title: 'Font size',
              trailing: selectedTexts.isNotEmpty && activeFontSize == null
                  ? 'Mixed'
                  : '${(activeFontSize ?? style.fontSize).round()} px',
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final preset in defaultExcalidrawFontSizes)
                  _TextOptionButton(
                    selected: activeFontSize == preset.size,
                    disabled: disabled,
                    minWidth: MiDrawUiTokens.minTouchTarget,
                    tooltip: preset.label,
                    semanticLabel: 'Font size ${preset.shortLabel}',
                    onTap: () => controller.setFontSize(preset.size),
                    child: Text(
                      preset.shortLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: activeFontSize == preset.size
                            ? tokens.activeFg
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            MiDrawSectionHeader(
              title: 'Text align',
              trailing: selectedTexts.isNotEmpty && activeTextAlign == null
                  ? 'Mixed'
                  : null,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final align in model.TextAlign.values)
                  _TextOptionButton(
                    selected: activeTextAlign == align,
                    disabled: disabled,
                    minWidth: MiDrawUiTokens.minTouchTarget,
                    tooltip: switch (align) {
                      model.TextAlign.left => 'Align left',
                      model.TextAlign.center => 'Align center',
                      model.TextAlign.right => 'Align right',
                    },
                    semanticLabel: 'Text align ${align.name}',
                    onTap: () => controller.setTextAlign(align),
                    child: Icon(
                      switch (align) {
                        model.TextAlign.left => Icons.format_align_left,
                        model.TextAlign.center => Icons.format_align_center,
                        model.TextAlign.right => Icons.format_align_right,
                      },
                      size: 18,
                      color: activeTextAlign == align
                          ? tokens.activeFg
                          : tokens.textPrimary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );

      if (embedded) {
        return body;
      }

      return MiDrawIsland(
        borderRadius: MiDrawUiTokens.radiusLg,
        constraints: const BoxConstraints(maxWidth: 236),
        child: body,
      );
    },
  );
}

T? _resolveSharedTextValue<T>(
  List<ExcalidrawTextElement> selected, {
  required T fallback,
  required T Function(ExcalidrawTextElement element) selector,
}) {
  if (selected.isEmpty) {
    return fallback;
  }
  final first = selector(selected.first);
  for (var i = 1; i < selected.length; i++) {
    if (selector(selected[i]) != first) {
      return null;
    }
  }
  return first;
}

class _TextOptionButton extends StatelessWidget {
  const _TextOptionButton({
    required this.selected,
    required this.disabled,
    required this.minWidth,
    required this.tooltip,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final bool disabled;
  final double minWidth;
  final String tooltip;
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    final radius = BorderRadius.circular(MiDrawUiTokens.radiusSm);

    return Semantics(
      button: true,
      selected: selected,
      enabled: !disabled,
      excludeSemantics: true,
      label: semanticLabel,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? tokens.activeBg : tokens.surfaceMuted,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            hoverColor: selected ? tokens.activeBg : tokens.surfaceHover,
            onTap: disabled ? null : onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: minWidth,
                minHeight: MiDrawUiTokens.minTouchTarget,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(borderRadius: radius),
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
