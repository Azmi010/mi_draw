import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/history/capture_update_action.dart';
import '../core/model/element_enums.dart';
import '../core/model/excalidraw_element.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_color_panel.dart';
import 'mi_draw_text_panel.dart';
import 'mi_draw_ui_tokens.dart';

/// Standard Excalidraw stroke width presets.
const List<double> defaultExcalidrawStrokeWidths = <double>[1, 2, 4];

/// Standard Excalidraw roughness presets (`0` = crisp, `1` = artist,
/// `2` = cartoonist).
const List<double> defaultExcalidrawRoughnessValues = <double>[0, 1, 2];

/// Property panel for editing `fillStyle`, `strokeWidth`, `strokeStyle`,
/// `roughness`, `roundness`, and `opacity` (and optionally stroke/background
/// colors and text properties) on [MiDrawController], styled as a slim
/// borderless Excalidraw inspector island.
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
    this.onClose,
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

  /// Optional callback invoked when the panel's close button is pressed.
  /// When provided, a compact header matching [MiDrawLibraryPanel] is shown.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final selected = controller.selectedElements;
      final style = controller.currentStyle;
      final disabled = controller.viewModeEnabled;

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

      final tokens = MiDrawUiTokens.of(context);

      return MiDrawIsland(
        borderRadius: MiDrawUiTokens.radiusLg,
        constraints: const BoxConstraints(maxWidth: 236),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (onClose != null) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Style',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close style panel',
                      icon: Icon(
                        Icons.close,
                        size: 17,
                        color: tokens.textSecondary,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              const MiDrawOverlayDivider.horizontal(),
            ],
            if (showColors) ...<Widget>[
              MiDrawColorPanel(
                controller: controller,
                showCustomHexInput: showCustomHexInput,
                embedded: true,
              ),
              const MiDrawOverlayDivider.horizontal(),
            ],
            Padding(
              padding: const EdgeInsets.all(MiDrawUiTokens.spacingMd),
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
                    iconBuilder: (value, color) => CustomPaint(
                      size: const Size(18, 18),
                      painter: _FillPreviewPainter(
                        fillStyle: value,
                        color: color,
                      ),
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
                            : (value <= 2 ? 2.6 : 4.2),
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
                        strokeWidth: 2,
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
                    iconBuilder: (value, color) => CustomPaint(
                      size: const Size(22, 14),
                      painter: _SloppinessPreviewPainter(
                        roughness: value,
                        color: color,
                      ),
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
                    iconBuilder: (isRound, color) => CustomPaint(
                      size: const Size(18, 18),
                      painter: _EdgesPreviewPainter(
                        isRound: isRound,
                        color: color,
                      ),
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
              const MiDrawOverlayDivider.horizontal(),
              MiDrawTextPanel(controller: controller, embedded: true),
            ],
          ],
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
    final tokens = MiDrawUiTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        MiDrawSectionHeader(title: title, trailing: isMixed ? 'Mixed' : null),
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
                      ? tokens.activeFg
                      : tokens.textPrimary,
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
            child: SizedBox(
              width: MiDrawUiTokens.minTouchTarget,
              height: MiDrawUiTokens.minTouchTarget,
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
    final tokens = MiDrawUiTokens.of(context);
    final sliderValue = (opacity ?? 100).clamp(0, 100).toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        MiDrawSectionHeader(
          title: 'Opacity',
          trailing: isMixed ? 'Mixed' : '${sliderValue.round()}%',
        ),
        Semantics(
          slider: true,
          label: 'Opacity',
          value: isMixed ? 'Mixed' : '${sliderValue.round()}%',
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: tokens.accent,
              inactiveTrackColor: tokens.surfaceMuted,
              thumbColor: tokens.accent,
              overlayColor: tokens.accent.withValues(alpha: 0.14),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              value: sliderValue,
              min: 0,
              max: 100,
              divisions: 20,
              onChanged: disabled ? null : (value) => onChanged(value.round()),
              onChangeEnd: disabled ? null : onChangeEnd,
            ),
          ),
        ),
      ],
    );
  }
}

class _FillPreviewPainter extends CustomPainter {
  const _FillPreviewPainter({required this.fillStyle, required this.color});

  final FillStyle fillStyle;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(1.5, 1.5, size.width - 3, size.height - 3),
      const Radius.circular(3.5),
    );

    if (fillStyle == FillStyle.solid) {
      canvas.drawRRect(rrect, Paint()..color = color);
      return;
    }

    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas
      ..save()
      ..clipRRect(rrect);

    switch (fillStyle) {
      case FillStyle.hachure:
        for (var i = -size.height; i < size.width + size.height; i += 4.5) {
          canvas.drawLine(
            Offset(i, size.height),
            Offset(i + size.height, 0),
            stroke,
          );
        }
      case FillStyle.crossHatch:
        for (var i = -size.height; i < size.width + size.height; i += 5.5) {
          canvas
            ..drawLine(
              Offset(i, size.height),
              Offset(i + size.height, 0),
              stroke,
            )
            ..drawLine(
              Offset(i, 0),
              Offset(i + size.height, size.height),
              stroke,
            );
        }
      case FillStyle.zigzag:
        final path = Path();
        var goRight = true;
        for (var y = 2.0; y <= size.height - 1; y += 3.5) {
          if (y == 2.0) {
            path.moveTo(goRight ? 1 : size.width - 1, y);
          } else {
            path.lineTo(goRight ? size.width - 1 : 1, y);
          }
          goRight = !goRight;
        }
        canvas.drawPath(path, stroke);
      case FillStyle.solid:
        break;
    }

    canvas
      ..restore()
      ..drawRRect(rrect, stroke);
  }

  @override
  bool shouldRepaint(covariant _FillPreviewPainter oldDelegate) =>
      oldDelegate.fillStyle != fillStyle || oldDelegate.color != color;
}

class _SloppinessPreviewPainter extends CustomPainter {
  const _SloppinessPreviewPainter({
    required this.roughness,
    required this.color,
  });

  final double roughness;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final midY = size.height / 2;
    final path = Path();

    if (roughness <= 0) {
      path
        ..moveTo(1.5, midY)
        ..lineTo(size.width - 1.5, midY);
    } else if (roughness <= 1) {
      path
        ..moveTo(1.5, midY)
        ..cubicTo(
          size.width * 0.35,
          midY - 4,
          size.width * 0.65,
          midY + 4,
          size.width - 1.5,
          midY,
        );
    } else {
      const steps = 18;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final x = 1.5 + t * (size.width - 3);
        final y = midY + math.sin(t * math.pi * 4) * 3.8;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SloppinessPreviewPainter oldDelegate) =>
      oldDelegate.roughness != roughness || oldDelegate.color != color;
}

class _EdgesPreviewPainter extends CustomPainter {
  const _EdgesPreviewPainter({required this.isRound, required this.color});

  final bool isRound;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    if (!isRound) {
      path
        ..moveTo(2.5, size.height - 2.5)
        ..lineTo(2.5, 2.5)
        ..lineTo(size.width - 2.5, 2.5);
    } else {
      path
        ..moveTo(2.5, size.height - 2.5)
        ..lineTo(2.5, 8)
        ..quadraticBezierTo(2.5, 2.5, 8, 2.5)
        ..lineTo(size.width - 2.5, 2.5);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _EdgesPreviewPainter oldDelegate) =>
      oldDelegate.isRound != isRound || oldDelegate.color != color;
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
