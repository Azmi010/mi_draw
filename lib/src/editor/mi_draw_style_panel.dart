import 'package:material_ui/material_ui.dart';

import '../core/history/capture_update_action.dart';
import '../core/model/element_enums.dart';
import '../core/model/excalidraw_element.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_color_panel.dart';
import 'mi_draw_text_panel.dart';

/// Standard Excalidraw stroke width presets.
const List<double> defaultExcalidrawStrokeWidths = <double>[1, 2, 4];

/// Standard Excalidraw roughness presets (`0` = crisp, `1` = artist,
/// `2` = cartoonist).
const List<double> defaultExcalidrawRoughnessValues = <double>[0, 1, 2];

/// Property panel for editing `fillStyle`, `strokeWidth`, `strokeStyle`,
/// `roughness`, `roundness`, and `opacity` (and optionally stroke/background
/// colors) on [MiDrawController].
///
/// Updates [MiDrawController.currentStyle] for newly drawn elements and
/// immediately updates all unlocked, active [MiDrawController.selectedElements].
class MiDrawStylePanel extends StatelessWidget {
  /// Creates a [MiDrawStylePanel] bound to [controller].
  const MiDrawStylePanel({
    required this.controller,
    this.showColors = true,
    this.showCustomHexInput = true,
    this.showText = false,
    super.key,
  });

  /// Controller whose style and selected elements are observed and mutated.
  final MiDrawController controller;

  /// Whether to include stroke and background color swatches at the top.
  final bool showColors;

  /// Whether to show custom hex color input when [showColors] is `true`.
  final bool showCustomHexInput;

  /// Whether to include [MiDrawTextPanel] at the bottom.
  final bool showText;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final selected = controller.selectedElements;
      final style = controller.currentStyle;
      final disabled = controller.viewModeEnabled;
      final colorScheme = Theme.of(context).colorScheme;

      final activeFill = _resolveSharedValue<FillStyle>(
        selected,
        fallback: style.fillStyle,
        selector: (e) => e.fillStyle,
      );
      final activeStrokeWidth = _resolveSharedValue<double>(
        selected,
        fallback: style.strokeWidth,
        selector: (e) => e.strokeWidth,
      );
      final activeStrokeStyle = _resolveSharedValue<StrokeStyle>(
        selected,
        fallback: style.strokeStyle,
        selector: (e) => e.strokeStyle,
      );
      final activeRoughness = _resolveSharedValue<double>(
        selected,
        fallback: style.roughness,
        selector: (e) => e.roughness,
      );
      final activeIsRounded = _resolveSharedValue<bool>(
        selected,
        fallback: style.roundness != null,
        selector: (e) => e.roundness != null,
      );
      final activeOpacity = _resolveSharedValue<int>(
        selected,
        fallback: style.opacity,
        selector: (e) => e.opacity,
      );

      return Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: colorScheme.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (showColors) ...<Widget>[
                MiDrawColorPanel(
                  controller: controller,
                  showCustomHexInput: showCustomHexInput,
                ),
                Divider(
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ],
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _OptionRowSection<FillStyle>(
                      title: 'Fill',
                      isMixed: selected.isNotEmpty && activeFill == null,
                      activeValue: activeFill,
                      options: const <_StyleOption<FillStyle>>[
                        _StyleOption<FillStyle>(
                          value: FillStyle.hachure,
                          label: 'Hachure',
                          semanticLabel: 'Fill hachure',
                        ),
                        _StyleOption<FillStyle>(
                          value: FillStyle.crossHatch,
                          label: 'Cross-hatch',
                          semanticLabel: 'Fill cross-hatch',
                        ),
                        _StyleOption<FillStyle>(
                          value: FillStyle.zigzag,
                          label: 'Zigzag',
                          semanticLabel: 'Fill zigzag',
                        ),
                        _StyleOption<FillStyle>(
                          value: FillStyle.solid,
                          label: 'Solid',
                          semanticLabel: 'Fill solid',
                        ),
                      ],
                      disabled: disabled,
                      onSelect: controller.setFillStyle,
                      iconBuilder: (value, color) => Icon(
                        switch (value) {
                          FillStyle.hachure => Icons.texture,
                          FillStyle.crossHatch => Icons.grid_4x4,
                          FillStyle.zigzag => Icons.waves,
                          FillStyle.solid => Icons.square,
                        },
                        size: 18,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _OptionRowSection<double>(
                      title: 'Stroke width',
                      isMixed: selected.isNotEmpty && activeStrokeWidth == null,
                      activeValue: activeStrokeWidth,
                      options: const <_StyleOption<double>>[
                        _StyleOption<double>(
                          value: 1,
                          label: 'Thin (1)',
                          semanticLabel: 'Stroke width thin',
                        ),
                        _StyleOption<double>(
                          value: 2,
                          label: 'Bold (2)',
                          semanticLabel: 'Stroke width bold',
                        ),
                        _StyleOption<double>(
                          value: 4,
                          label: 'Extra bold (4)',
                          semanticLabel: 'Stroke width extra bold',
                        ),
                      ],
                      disabled: disabled,
                      onSelect: controller.setStrokeWidth,
                      iconBuilder: (value, color) => CustomPaint(
                        size: const Size(20, 14),
                        painter: _StrokePreviewPainter(
                          color: color,
                          strokeWidth: value <= 1
                              ? 1.5
                              : (value <= 2 ? 2.8 : 4.5),
                          strokeStyle: StrokeStyle.solid,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _OptionRowSection<StrokeStyle>(
                      title: 'Stroke style',
                      isMixed: selected.isNotEmpty && activeStrokeStyle == null,
                      activeValue: activeStrokeStyle,
                      options: const <_StyleOption<StrokeStyle>>[
                        _StyleOption<StrokeStyle>(
                          value: StrokeStyle.solid,
                          label: 'Solid',
                          semanticLabel: 'Stroke style solid',
                        ),
                        _StyleOption<StrokeStyle>(
                          value: StrokeStyle.dashed,
                          label: 'Dashed',
                          semanticLabel: 'Stroke style dashed',
                        ),
                        _StyleOption<StrokeStyle>(
                          value: StrokeStyle.dotted,
                          label: 'Dotted',
                          semanticLabel: 'Stroke style dotted',
                        ),
                      ],
                      disabled: disabled,
                      onSelect: controller.setStrokeStyle,
                      iconBuilder: (value, color) => CustomPaint(
                        size: const Size(22, 14),
                        painter: _StrokePreviewPainter(
                          color: color,
                          strokeWidth: 2.2,
                          strokeStyle: value,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _OptionRowSection<double>(
                      title: 'Sloppiness',
                      isMixed: selected.isNotEmpty && activeRoughness == null,
                      activeValue: activeRoughness,
                      options: const <_StyleOption<double>>[
                        _StyleOption<double>(
                          value: 0,
                          label: 'Architect (0)',
                          semanticLabel: 'Roughness architect',
                        ),
                        _StyleOption<double>(
                          value: 1,
                          label: 'Artist (1)',
                          semanticLabel: 'Roughness artist',
                        ),
                        _StyleOption<double>(
                          value: 2,
                          label: 'Cartoonist (2)',
                          semanticLabel: 'Roughness cartoonist',
                        ),
                      ],
                      disabled: disabled,
                      onSelect: controller.setRoughness,
                      iconBuilder: (value, color) => Icon(
                        switch (value) {
                          0.0 => Icons.horizontal_rule,
                          1.0 => Icons.gesture,
                          _ => Icons.waves,
                        },
                        size: 18,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _OptionRowSection<bool>(
                      title: 'Edges',
                      isMixed: selected.isNotEmpty && activeIsRounded == null,
                      activeValue: activeIsRounded,
                      options: const <_StyleOption<bool>>[
                        _StyleOption<bool>(
                          value: false,
                          label: 'Sharp',
                          semanticLabel: 'Edges sharp',
                        ),
                        _StyleOption<bool>(
                          value: true,
                          label: 'Round',
                          semanticLabel: 'Edges round',
                        ),
                      ],
                      disabled: disabled,
                      onSelect: (isRound) => controller.setRoundness(
                        isRound ? RoundnessType.adaptiveRadius : null,
                      ),
                      iconBuilder: (isRound, color) => Icon(
                        isRound ? Icons.rounded_corner : Icons.crop_square,
                        size: 18,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _OpacitySection(
                      opacity: activeOpacity,
                      isMixed: selected.isNotEmpty && activeOpacity == null,
                      disabled: disabled,
                      onChanged: (value) => controller.setOpacity(
                        value,
                        captureUpdate: CaptureUpdateAction.eventually,
                      ),
                      onChangeEnd: (_) => controller.commitHistory(),
                    ),
                  ],
                ),
              ),
              if (showText) ...<Widget>[
                Divider(
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
                MiDrawTextPanel(controller: controller),
              ],
            ],
          ),
        ),
      );
    },
  );
}

T? _resolveSharedValue<T>(
  List<ExcalidrawElement> selected, {
  required T fallback,
  required T Function(ExcalidrawElement element) selector,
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

class _StyleOption<T> {
  const _StyleOption({
    required this.value,
    required this.label,
    required this.semanticLabel,
  });

  final T value;
  final String label;
  final String semanticLabel;
}

class _OptionRowSection<T> extends StatelessWidget {
  const _OptionRowSection({
    required this.title,
    required this.isMixed,
    required this.activeValue,
    required this.options,
    required this.disabled,
    required this.onSelect,
    required this.iconBuilder,
  });

  final String title;
  final bool isMixed;
  final T? activeValue;
  final List<_StyleOption<T>> options;
  final bool disabled;
  final ValueChanged<T> onSelect;
  final Widget Function(T value, Color iconColor) iconBuilder;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const Spacer(),
            if (isMixed)
              Text(
                'Mixed',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final option in options)
              _StyleOptionButton(
                selected: activeValue == option.value,
                disabled: disabled,
                tooltip: option.label,
                semanticLabel: option.semanticLabel,
                onTap: () => onSelect(option.value),
                child: iconBuilder(
                  option.value,
                  activeValue == option.value
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurface,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _StyleOptionButton extends StatelessWidget {
  const _StyleOptionButton({
    required this.selected,
    required this.disabled,
    required this.tooltip,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final bool disabled;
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
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.outlineVariant,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _OpacitySection extends StatelessWidget {
  const _OpacitySection({
    required this.opacity,
    required this.isMixed,
    required this.disabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final int? opacity;
  final bool isMixed;
  final bool disabled;
  final ValueChanged<int> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final sliderValue = (opacity ?? 100).clamp(0, 100).toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'Opacity',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const Spacer(),
            Text(
              isMixed ? 'Mixed' : '${sliderValue.round()}%',
              style: TextStyle(
                fontSize: 11,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Semantics(
          slider: true,
          label: 'Opacity',
          value: isMixed ? 'Mixed' : '${sliderValue.round()}%',
          child: Slider(
            value: sliderValue,
            min: 0,
            max: 100,
            divisions: 20,
            onChanged: disabled ? null : (value) => onChanged(value.round()),
            onChangeEnd: disabled ? null : onChangeEnd,
          ),
        ),
      ],
    );
  }
}

class _StrokePreviewPainter extends CustomPainter {
  const _StrokePreviewPainter({
    required this.color,
    required this.strokeWidth,
    required this.strokeStyle,
  });

  final Color color;
  final double strokeWidth;
  final StrokeStyle strokeStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final y = size.height / 2;
    switch (strokeStyle) {
      case StrokeStyle.solid:
        canvas.drawLine(Offset(1, y), Offset(size.width - 1, y), paint);
      case StrokeStyle.dashed:
        const dash = 5.0;
        const gap = 3.5;
        var x = 1.0;
        while (x < size.width - 1) {
          final end = (x + dash).clamp(0.0, size.width - 1);
          canvas.drawLine(Offset(x, y), Offset(end, y), paint);
          x += dash + gap;
        }
      case StrokeStyle.dotted:
        const step = 4.5;
        for (var x = 2.0; x <= size.width - 2; x += step) {
          canvas.drawCircle(
            Offset(x, y),
            strokeWidth * 0.55,
            Paint()..color = color,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePreviewPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.strokeStyle != strokeStyle;
}
