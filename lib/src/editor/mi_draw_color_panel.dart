import 'package:material_ui/material_ui.dart';

import '../core/model/excalidraw_element.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_ui_tokens.dart';

/// Default Excalidraw stroke color palette.
const List<String> defaultExcalidrawStrokeColors = <String>[
  '#1e1e1e',
  '#e03131',
  '#2f9e44',
  '#1971c2',
  '#f08c00',
  '#6741d9',
  '#0c8599',
  '#868e96',
  '#ffffff',
];

/// Default Excalidraw background (fill) color palette.
const List<String> defaultExcalidrawBackgroundColors = <String>[
  'transparent',
  '#ffc9c9',
  '#b2f2bb',
  '#a5d8ff',
  '#ffec99',
  '#d0bfff',
  '#99e9f2',
  '#ced4da',
  '#1e1e1e',
  '#ffffff',
];

/// Parses an Excalidraw color string (`'transparent'`, `#RGB`, `#RRGGBB`, or
/// `#AARRGGBB`) into a [Color], or returns `null` if invalid.
Color? parseExcalidrawColor(String value) {
  final trimmed = value.trim().toLowerCase();
  if (trimmed == 'transparent') {
    return Colors.transparent;
  }
  if (!trimmed.startsWith('#')) {
    return null;
  }
  final hex = trimmed.substring(1);
  if (hex.length == 3) {
    final r = hex[0] * 2;
    final g = hex[1] * 2;
    final b = hex[2] * 2;
    final parsed = int.tryParse('ff$r$g$b', radix: 16);
    return parsed == null ? null : Color(parsed);
  }
  if (hex.length == 6 || hex.length == 8) {
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) {
      return null;
    }
    return Color(hex.length == 6 ? (0xff000000 | parsed) : parsed);
  }
  return null;
}

/// Normalizes a color input (`'transparent'`, `e03131`, `#E03131`, `#abc`)
/// into canonical lowercase Excalidraw format, or returns `null` if invalid.
String? normalizeExcalidrawColorInput(String raw) {
  final trimmed = raw.trim().toLowerCase();
  if (trimmed == 'transparent') {
    return 'transparent';
  }
  final withHash = trimmed.startsWith('#') ? trimmed : '#$trimmed';
  final hex = withHash.substring(1);
  if (hex.length == 3 && int.tryParse(hex, radix: 16) != null) {
    return '#${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
  }
  if ((hex.length == 6 || hex.length == 8) &&
      int.tryParse(hex, radix: 16) != null) {
    return '#$hex';
  }
  return null;
}

/// Property panel for editing stroke and background (fill) colors on
/// [MiDrawController], styled as a sleek Excalidraw-style inspector island.
///
/// Updates [MiDrawController.currentStyle] for newly drawn elements and
/// immediately updates all unlocked, active [MiDrawController.selectedElements].
class MiDrawColorPanel extends StatefulWidget {
  /// Creates a [MiDrawColorPanel] bound to [controller].
  const MiDrawColorPanel({
    required this.controller,
    this.strokePalette = defaultExcalidrawStrokeColors,
    this.backgroundPalette = defaultExcalidrawBackgroundColors,
    this.showCustomHexInput = true,
    this.strokeLabel = 'Stroke',
    this.backgroundLabel = 'Background',
    this.embedded = false,
    super.key,
  });

  /// Controller whose style and selected elements are observed and mutated.
  final MiDrawController controller;

  /// Swatches displayed for stroke color.
  final List<String> strokePalette;

  /// Swatches displayed for background (fill) color.
  final List<String> backgroundPalette;

  /// Whether to show a compact hex color input for custom colors.
  final bool showCustomHexInput;

  /// Section title for stroke colors.
  final String strokeLabel;

  /// Section title for background colors.
  final String backgroundLabel;

  /// When `true`, omits the outer [MiDrawIsland] surface so this panel can sit
  /// seamlessly inside [MiDrawStylePanel].
  final bool embedded;

  @override
  State<MiDrawColorPanel> createState() => _MiDrawColorPanelState();
}

class _MiDrawColorPanelState extends State<MiDrawColorPanel> {
  final TextEditingController _hexController = TextEditingController();
  bool _editingBackgroundHex = false;
  bool _hexError = false;

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _applyHex() {
    final normalized = normalizeExcalidrawColorInput(_hexController.text);
    if (normalized == null) {
      setState(() => _hexError = true);
      return;
    }
    setState(() => _hexError = false);
    if (_editingBackgroundHex) {
      widget.controller.setBackgroundColor(normalized);
    } else {
      widget.controller.setStrokeColor(normalized);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final selected = widget.controller.selectedElements;
      final disabled = widget.controller.viewModeEnabled;
      final activeStroke = _resolveSharedColor(
        selected,
        fallback: widget.controller.currentStyle.strokeColor,
        selector: (e) => e.strokeColor,
      );
      final activeBackground = _resolveSharedColor(
        selected,
        fallback: widget.controller.currentStyle.backgroundColor,
        selector: (e) => e.backgroundColor,
      );

      final body = Padding(
        padding: const EdgeInsets.all(MiDrawUiTokens.spacingMd),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _ColorSection(
              title: widget.strokeLabel,
              palette: widget.strokePalette,
              activeColor: activeStroke,
              isMixed: selected.isNotEmpty && activeStroke == null,
              disabled: disabled,
              semanticPrefix: 'Stroke color',
              onSelect: widget.controller.setStrokeColor,
            ),
            const SizedBox(height: 10),
            _ColorSection(
              title: widget.backgroundLabel,
              palette: widget.backgroundPalette,
              activeColor: activeBackground,
              isMixed: selected.isNotEmpty && activeBackground == null,
              disabled: disabled,
              semanticPrefix: 'Background color',
              onSelect: widget.controller.setBackgroundColor,
            ),
            if (widget.showCustomHexInput) ...<Widget>[
              const SizedBox(height: 10),
              _CustomHexBar(
                controller: _hexController,
                editingBackground: _editingBackgroundHex,
                hasError: _hexError,
                disabled: disabled,
                onTargetChanged: (isBackground) {
                  setState(() {
                    _editingBackgroundHex = isBackground;
                    _hexError = false;
                  });
                },
                onChanged: () {
                  if (_hexError) {
                    setState(() => _hexError = false);
                  }
                },
                onApply: _applyHex,
              ),
            ],
          ],
        ),
      );

      if (widget.embedded) {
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

String? _resolveSharedColor(
  List<ExcalidrawElement> selected, {
  required String fallback,
  required String Function(ExcalidrawElement element) selector,
}) {
  if (selected.isEmpty) {
    return fallback.trim().toLowerCase();
  }
  final unique = <String>{
    for (final element in selected) selector(element).trim().toLowerCase(),
  };
  return unique.length == 1 ? unique.first : null;
}

class _ColorSection extends StatelessWidget {
  const _ColorSection({
    required this.title,
    required this.palette,
    required this.activeColor,
    required this.isMixed,
    required this.disabled,
    required this.semanticPrefix,
    required this.onSelect,
  });

  final String title;
  final List<String> palette;
  final String? activeColor;
  final bool isMixed;
  final bool disabled;
  final String semanticPrefix;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final normalizedPalette = <String>[
      for (final color in palette) color.trim().toLowerCase(),
    ];
    final hasCustomActive =
        activeColor != null && !normalizedPalette.contains(activeColor);
    final displayPalette = hasCustomActive
        ? <String>[...normalizedPalette, activeColor!]
        : normalizedPalette;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        MiDrawSectionHeader(
          title: title,
          trailing: isMixed ? 'Mixed' : activeColor,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 0,
          runSpacing: 0,
          children: <Widget>[
            for (final hex in displayPalette)
              _ColorSwatchButton(
                colorValue: hex,
                selected: activeColor == hex,
                disabled: disabled,
                semanticLabel: '$semanticPrefix $hex',
                onTap: () => onSelect(hex),
              ),
          ],
        ),
      ],
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.colorValue,
    required this.selected,
    required this.disabled,
    required this.semanticLabel,
    required this.onTap,
  });

  final String colorValue;
  final bool selected;
  final bool disabled;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    final parsed = parseExcalidrawColor(colorValue);
    final isTransparent = colorValue == 'transparent';

    return Semantics(
      button: true,
      selected: selected,
      enabled: !disabled,
      excludeSemantics: true,
      label: semanticLabel,
      child: Tooltip(
        message: colorValue,
        child: InkWell(
          borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
          hoverColor: tokens.surfaceHover,
          onTap: disabled ? null : onTap,
          child: SizedBox(
            width: MiDrawUiTokens.minTouchTarget,
            height: MiDrawUiTokens.minTouchTarget,
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                padding: EdgeInsets.all(selected ? 2 : 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: selected
                      ? Border.all(color: tokens.accent, width: 2)
                      : Border.all(color: tokens.border),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(selected ? 4 : 5),
                  child: isTransparent
                      ? const CustomPaint(painter: _TransparentSwatchPainter())
                      : ColoredBox(color: parsed ?? Colors.transparent),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomHexBar extends StatelessWidget {
  const _CustomHexBar({
    required this.controller,
    required this.editingBackground,
    required this.hasError,
    required this.disabled,
    required this.onTargetChanged,
    required this.onChanged,
    required this.onApply,
  });

  final TextEditingController controller;
  final bool editingBackground;
  final bool hasError;
  final bool disabled;
  final ValueChanged<bool> onTargetChanged;
  final VoidCallback onChanged;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: tokens.surfaceMuted,
                borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusSm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _HexTargetChip(
                    label: 'S',
                    tooltip: 'Stroke hex',
                    selected: !editingBackground,
                    disabled: disabled,
                    tokens: tokens,
                    onTap: () => onTargetChanged(false),
                  ),
                  _HexTargetChip(
                    label: 'B',
                    tooltip: 'Background hex',
                    selected: editingBackground,
                    disabled: disabled,
                    tokens: tokens,
                    onTap: () => onTargetChanged(true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Semantics(
                label: editingBackground
                    ? 'Background hex color'
                    : 'Stroke hex color',
                child: TextField(
                  controller: controller,
                  enabled: !disabled,
                  onChanged: (_) => onChanged(),
                  onSubmitted: (_) => onApply(),
                  style: TextStyle(fontSize: 12, color: tokens.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: tokens.surfaceMuted,
                    hintText: '#1e1e1e',
                    hintStyle: TextStyle(color: tokens.textSecondary),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        MiDrawUiTokens.radiusSm,
                      ),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        MiDrawUiTokens.radiusSm,
                      ),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        MiDrawUiTokens.radiusSm,
                      ),
                      borderSide: BorderSide(color: tokens.accent, width: 1.5),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Apply hex color',
              onPressed: disabled ? null : onApply,
              constraints: const BoxConstraints(
                minWidth: MiDrawUiTokens.minTouchTarget,
                minHeight: MiDrawUiTokens.minTouchTarget,
              ),
              icon: Icon(Icons.check, size: 18, color: tokens.accent),
            ),
          ],
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Hex invalid',
              style: TextStyle(fontSize: 11, color: tokens.danger),
            ),
          ),
      ],
    );
  }
}

class _HexTargetChip extends StatelessWidget {
  const _HexTargetChip({
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.disabled,
    required this.tokens,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final bool selected;
  final bool disabled;
  final MiDrawUiTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(6);
    return Semantics(
      button: true,
      selected: selected,
      enabled: !disabled,
      excludeSemantics: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? tokens.activeBg : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: disabled ? null : onTap,
            child: SizedBox(
              width: 30,
              height: 30,
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? tokens.activeFg : tokens.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransparentSwatchPainter extends CustomPainter {
  const _TransparentSwatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 6.0;
    final lightPaint = Paint()..color = const Color(0xffffffff);
    final darkPaint = Paint()..color = const Color(0xffd0d7de);
    canvas.drawRect(Offset.zero & size, lightPaint);
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final isEven = (((x / cell).floor() + (y / cell).floor()) % 2) == 0;
        if (!isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), darkPaint);
        }
      }
    }
    final slashPaint = Paint()
      ..color = const Color(0xffe03131)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(0, size.height), Offset(size.width, 0), slashPaint);
  }

  @override
  bool shouldRepaint(covariant _TransparentSwatchPainter oldDelegate) => false;
}
