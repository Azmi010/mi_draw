// MiDrawConfig is immutable (all fields are final).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'package:material_ui/material_ui.dart';

import '../core/model/app_state.dart';

/// UI and canvas color theme mode for [MiDrawConfig].
enum MiDrawTheme {
  /// Always use the light theme.
  light,

  /// Always use the dark theme.
  dark,

  /// Follow the host platform / [MediaQuery] brightness.
  system;

  /// Resolves this [MiDrawTheme] to an [ExcalidrawTheme] given
  /// [platformBrightness].
  ExcalidrawTheme resolveExcalidrawTheme(Brightness platformBrightness) =>
      switch (this) {
        MiDrawTheme.light => ExcalidrawTheme.light,
        MiDrawTheme.dark => ExcalidrawTheme.dark,
        MiDrawTheme.system =>
          platformBrightness == Brightness.dark
              ? ExcalidrawTheme.dark
              : ExcalidrawTheme.light,
      };

  /// Resolves this [MiDrawTheme] to a Flutter [Brightness] given
  /// [platformBrightness].
  Brightness resolveBrightness(Brightness platformBrightness) => switch (this) {
    MiDrawTheme.light => Brightness.light,
    MiDrawTheme.dark => Brightness.dark,
    MiDrawTheme.system => platformBrightness,
  };
}

/// Basic UI configuration for [MiDrawCanvas].
///
/// Controls read-only [viewMode], built-in toolbar visibility ([showToolbar]),
/// optional zoom controls ([showZoomControls]), and [theme].
class MiDrawConfig {
  /// Creates a [MiDrawConfig].
  const MiDrawConfig({
    this.viewMode = false,
    this.showToolbar = true,
    this.showZoomControls = false,
    this.showMenu = false,
    this.responsiveLayout = true,
    this.theme = MiDrawTheme.light,
    this.toolbarAlignment = Alignment.bottomCenter,
    this.zoomControlsAlignment = Alignment.bottomLeft,
    this.menuAlignment = Alignment.topLeft,
    this.overlayPadding = const EdgeInsets.all(12),
  });

  /// Whether the editor is in read-only view mode (`FR-12`).
  final bool viewMode;

  /// Whether to display the built-in [MiDrawMobileToolbar] overlay (`FR-12`).
  final bool showToolbar;

  /// Whether to display the built-in [MiDrawZoomControls] overlay.
  final bool showZoomControls;

  /// Whether to display the built-in floating menu button (`MiDrawMenuButton`)
  /// with Grid, Theme, Fit/Reset, Paste, Library, Open, and Export actions.
  final bool showMenu;

  /// Whether to automatically adapt toolbar placement, shortcut badges, and
  /// zoom control visibility between mobile and tablet/desktop layouts.
  final bool responsiveLayout;

  /// Color theme applied to the canvas and built-in overlays (`FR-12`).
  final MiDrawTheme theme;

  /// Alignment of the built-in toolbar when [showToolbar] is `true`.
  final AlignmentGeometry toolbarAlignment;

  /// Alignment of the built-in zoom controls when [showZoomControls] is `true`.
  final AlignmentGeometry zoomControlsAlignment;

  /// Alignment of the built-in menu button when [showMenu] is `true`.
  final AlignmentGeometry menuAlignment;

  /// Outer padding around built-in toolbar, menu, and zoom overlays.
  final EdgeInsetsGeometry overlayPadding;

  /// Returns a copy of this [MiDrawConfig] with the given fields replaced.
  MiDrawConfig copyWith({
    bool? viewMode,
    bool? showToolbar,
    bool? showZoomControls,
    bool? showMenu,
    bool? responsiveLayout,
    MiDrawTheme? theme,
    AlignmentGeometry? toolbarAlignment,
    AlignmentGeometry? zoomControlsAlignment,
    AlignmentGeometry? menuAlignment,
    EdgeInsetsGeometry? overlayPadding,
  }) => MiDrawConfig(
    viewMode: viewMode ?? this.viewMode,
    showToolbar: showToolbar ?? this.showToolbar,
    showZoomControls: showZoomControls ?? this.showZoomControls,
    showMenu: showMenu ?? this.showMenu,
    responsiveLayout: responsiveLayout ?? this.responsiveLayout,
    theme: theme ?? this.theme,
    toolbarAlignment: toolbarAlignment ?? this.toolbarAlignment,
    zoomControlsAlignment: zoomControlsAlignment ?? this.zoomControlsAlignment,
    menuAlignment: menuAlignment ?? this.menuAlignment,
    overlayPadding: overlayPadding ?? this.overlayPadding,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MiDrawConfig &&
          viewMode == other.viewMode &&
          showToolbar == other.showToolbar &&
          showZoomControls == other.showZoomControls &&
          showMenu == other.showMenu &&
          responsiveLayout == other.responsiveLayout &&
          theme == other.theme &&
          toolbarAlignment == other.toolbarAlignment &&
          zoomControlsAlignment == other.zoomControlsAlignment &&
          menuAlignment == other.menuAlignment &&
          overlayPadding == other.overlayPadding);

  @override
  int get hashCode => Object.hash(
    viewMode,
    showToolbar,
    showZoomControls,
    showMenu,
    responsiveLayout,
    theme,
    toolbarAlignment,
    zoomControlsAlignment,
    menuAlignment,
    overlayPadding,
  );
}
