import 'package:material_ui/material_ui.dart';

import '../core/model/element_enums.dart' as model;
import '../core/model/special_elements.dart';
import '../render/excalidraw_font.dart';
import '../render/mi_draw_controller.dart';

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
/// bundled fonts, `fontSize`, and `textAlign`) on [MiDrawController].
///
/// Updates [MiDrawController.currentStyle] for newly created text elements and
/// immediately updates all unlocked, active [ExcalidrawTextElement]s in
/// [MiDrawController.selectedElements].
class MiDrawTextPanel extends StatelessWidget {
  /// Creates a [MiDrawTextPanel] bound to [controller].
  const MiDrawTextPanel({
    required this.controller,
    this.fonts = verifiedExcalidrawFonts,
    super.key,
  });

  /// Controller whose text style and selected text elements are observed and
  /// mutated.
  final MiDrawController controller;

  /// Verified fonts offered in the font selector.
  final List<VerifiedExcalidrawFont> fonts;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final selectedTexts = controller.selectedElements
          .whereType<ExcalidrawTextElement>()
          .toList();
      final style = controller.currentStyle;
      final disabled = controller.viewModeEnabled;
      final colorScheme = Theme.of(context).colorScheme;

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

      return Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: colorScheme.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _SectionHeader(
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
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _SectionHeader(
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
                        minWidth: 44,
                        tooltip: preset.label,
                        semanticLabel: 'Font size ${preset.shortLabel}',
                        onTap: () => controller.setFontSize(preset.size),
                        child: Text(
                          preset.shortLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: activeFontSize == preset.size
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _SectionHeader(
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
                        minWidth: 44,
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
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurface,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        if (trailing != null) ...<Widget>[
          const SizedBox(width: 8),
          Text(
            trailing!,
            style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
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
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !disabled,
      excludeSemantics: true,
      label: semanticLabel,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: disabled ? null : onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: minWidth, minHeight: 44),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.outlineVariant,
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
