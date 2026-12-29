import 'package:material_ui/material_ui.dart';

/// Design tokens for `mi_draw`'s built-in Excalidraw-style floating UI
/// overlays (`T5.05a`).
///
/// Provides consistent surface colors, hairline borders, soft shadows, active
/// accents, radii, spacing, and typography for both light and dark themes.
class MiDrawUiTokens {
  /// Creates a [MiDrawUiTokens] palette.
  const MiDrawUiTokens({
    required this.brightness,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceHover,
    required this.border,
    required this.divider,
    required this.accent,
    required this.activeBg,
    required this.activeFg,
    required this.activeBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.danger,
    required this.shadows,
  });

  /// Resolves [MiDrawUiTokens] from the current [Theme] brightness.
  factory MiDrawUiTokens.of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark ? dark : light;
  }

  /// Light theme tokens matching modern Excalidraw's airy floating UI.
  static const MiDrawUiTokens light = MiDrawUiTokens(
    brightness: Brightness.light,
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF3F3F7),
    surfaceHover: Color(0xFFF1F0FF),
    border: Color(0x12000000),
    divider: Color(0xFFECECF2),
    accent: Color(0xFF5B56D6),
    activeBg: Color(0xFFE0DFFF),
    activeFg: Color(0xFF28228A),
    activeBorder: Color(0x00000000),
    textPrimary: Color(0xFF1B1B1F),
    textSecondary: Color(0xFF585866),
    danger: Color(0xFFC92A2A),
    shadows: <BoxShadow>[
      BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x0E000000), blurRadius: 20, offset: Offset(0, 6)),
    ],
  );

  /// Dark theme tokens matching modern Excalidraw's floating UI.
  static const MiDrawUiTokens dark = MiDrawUiTokens(
    brightness: Brightness.dark,
    surface: Color(0xFF232329),
    surfaceMuted: Color(0xFF2D2D36),
    surfaceHover: Color(0xFF363550),
    border: Color(0xFF32323D),
    divider: Color(0xFF32323E),
    accent: Color(0xFFA8A5FF),
    activeBg: Color(0xFF403E6A),
    activeFg: Color(0xFFF1F0FF),
    activeBorder: Color(0x00000000),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFFB8B8C8),
    danger: Color(0xFFFF8787),
    shadows: <BoxShadow>[
      BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2)),
      BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 8)),
    ],
  );

  /// Active theme brightness.
  final Brightness brightness;

  /// Primary floating island background color.
  final Color surface;

  /// Muted fill used for unselected controls and subtle wells.
  final Color surfaceMuted;

  /// Subtle hover/pressed tint for controls.
  final Color surfaceHover;

  /// Hairline outer border color for islands and buttons.
  final Color border;

  /// Subtle divider color inside islands.
  final Color divider;

  /// Primary accent color (slider track, focus ring, highlights).
  final Color accent;

  /// Background tint for active/selected tools and options.
  final Color activeBg;

  /// Foreground icon/text color on [activeBg].
  final Color activeFg;

  /// Border color for active/selected controls.
  final Color activeBorder;

  /// Primary high-contrast foreground text/icon color.
  final Color textPrimary;

  /// Secondary muted text/icon color (WCAG AA compliant on [surface]).
  final Color textSecondary;

  /// Semantic danger/delete color.
  final Color danger;

  /// Soft elevation shadows applied to floating islands.
  final List<BoxShadow> shadows;

  /// Disabled foreground color derived from [textPrimary].
  Color get textDisabled => textPrimary.withValues(alpha: 0.38);

  /// Standard small corner radius (chips, option buttons).
  static const double radiusSm = 8;

  /// Standard medium corner radius (tool buttons, swatch frames).
  static const double radiusMd = 10;

  /// Standard large corner radius (inspector panels, library panel).
  static const double radiusLg = 12;

  /// Pill corner radius for floating toolbars and control bars.
  static const double radiusPill = 14;

  /// Extra-small spacing token.
  static const double spacingXs = 4;

  /// Small spacing token.
  static const double spacingSm = 8;

  /// Medium spacing token.
  static const double spacingMd = 12;

  /// Large spacing token.
  static const double spacingLg = 16;

  /// Minimum interactive touch target size (`NFR-05`).
  static const double minTouchTarget = 44;

  /// Responsive breakpoint width separating compact mobile layout from
  /// tablet/desktop floating island layout.
  static const double desktopBreakpoint = 700;

  /// Section title typography for inspector panels.
  TextStyle get sectionLabelStyle => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    color: textSecondary,
  );

  /// Trailing value/status typography for inspector panels.
  TextStyle get valueLabelStyle => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: textSecondary,
  );

  /// Subtle numeric/key shortcut badge typography for desktop toolbar buttons.
  TextStyle get shortcutBadgeStyle => TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.w600,
    height: 1,
    color: textSecondary,
  );
}

/// Reusable floating island container styled with [MiDrawUiTokens].
class MiDrawIsland extends StatelessWidget {
  /// Creates a floating [MiDrawIsland].
  const MiDrawIsland({
    required this.child,
    this.padding,
    this.borderRadius = MiDrawUiTokens.radiusPill,
    this.constraints,
    this.clipBehavior = Clip.antiAlias,
    super.key,
  });

  /// Content displayed inside the island.
  final Widget child;

  /// Optional inner padding.
  final EdgeInsetsGeometry? padding;

  /// Corner radius in logical pixels.
  final double borderRadius;

  /// Optional size constraints.
  final BoxConstraints? constraints;

  /// Clip behavior for the inner [Material].
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    final radius = BorderRadius.circular(borderRadius);
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: radius,
        border: Border.all(color: tokens.border),
        boxShadow: tokens.shadows,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: clipBehavior,
        child: constraints == null
            ? content
            : ConstrainedBox(constraints: constraints!, child: content),
      ),
    );
  }
}

/// Minimalist section header used inside `mi_draw` inspector panels.
class MiDrawSectionHeader extends StatelessWidget {
  /// Creates a [MiDrawSectionHeader].
  const MiDrawSectionHeader({required this.title, this.trailing, super.key});

  /// Section title label.
  final String title;

  /// Optional right-aligned value or status label (e.g. `Mixed`, `20 px`).
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: tokens.sectionLabelStyle,
          ),
        ),
        if (trailing != null) ...<Widget>[
          const SizedBox(width: MiDrawUiTokens.spacingSm),
          Text(trailing!, style: tokens.valueLabelStyle),
        ],
      ],
    );
  }
}

/// Hairline horizontal or vertical divider styled with [MiDrawUiTokens].
class MiDrawOverlayDivider extends StatelessWidget {
  /// Creates a horizontal [MiDrawOverlayDivider].
  const MiDrawOverlayDivider.horizontal({super.key})
    : axis = Axis.horizontal,
      height = 1;

  /// Creates a vertical [MiDrawOverlayDivider].
  const MiDrawOverlayDivider.vertical({this.height = 24, super.key})
    : axis = Axis.vertical;

  /// Orientation of the divider.
  final Axis axis;

  /// Height of a vertical divider.
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    if (axis == Axis.horizontal) {
      return Divider(height: 1, thickness: 1, color: tokens.divider);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MiDrawUiTokens.spacingXs),
      child: SizedBox(
        height: height,
        child: VerticalDivider(width: 1, thickness: 1, color: tokens.divider),
      ),
    );
  }
}
