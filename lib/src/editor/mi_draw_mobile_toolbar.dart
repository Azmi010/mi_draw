import 'package:material_ui/material_ui.dart';

import '../core/model/editor_state.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_style_panel.dart';
import 'mi_draw_ui_tokens.dart';

/// Default ordered list of tools displayed in [MiDrawMobileToolbar].
const List<MiDrawTool> defaultMobileToolbarTools = <MiDrawTool>[
  MiDrawTool.hand,
  MiDrawTool.selection,
  MiDrawTool.rectangle,
  MiDrawTool.ellipse,
  MiDrawTool.diamond,
  MiDrawTool.frame,
  MiDrawTool.line,
  MiDrawTool.arrow,
  MiDrawTool.freedraw,
  MiDrawTool.text,
  MiDrawTool.image,
  MiDrawTool.eraser,
];

/// Compact, responsive toolbar for [MiDrawController] styled with
/// [MiDrawUiTokens].
///
/// Renders as a compact thumb-friendly bottom bar on narrow mobile viewports,
/// and as a floating Excalidraw-style island (with optional shortcut badges and
/// downward-opening inspector) when configured for tablet/desktop widths.
/// All interactive targets are at least `44×44 dp` (`NFR-05`).
class MiDrawMobileToolbar extends StatefulWidget {
  /// Creates a [MiDrawMobileToolbar] bound to [controller].
  const MiDrawMobileToolbar({
    required this.controller,
    this.tools = defaultMobileToolbarTools,
    this.showUndoRedo = true,
    this.showToolLock = true,
    this.lockToolOnLeft = false,
    this.showStyleButton = true,
    this.showSelectionActions = true,
    this.showTextInStylePanel = true,
    this.showShortcutBadges = false,
    this.openOverlaysDownward = false,
    this.safeArea = true,
    this.isStylePanelOpen,
    this.onToggleStylePanel,
    this.stylePanelTapGroupId,
    this.styleButtonKey,
    this.onPickImage,
    super.key,
  });

  /// Controller observed and mutated by this toolbar.
  final MiDrawController controller;

  /// Ordered tools shown in the horizontally scrollable tool strip.
  final List<MiDrawTool> tools;

  /// Whether to show Undo and Redo buttons.
  final bool showUndoRedo;

  /// Whether to show the tool-lock toggle button.
  final bool showToolLock;

  /// Whether to place the tool-lock button on the left side of the tool strip
  /// (matching Excalidraw's desktop toolbar layout).
  final bool lockToolOnLeft;

  /// Whether to show the style properties toggle button.
  final bool showStyleButton;

  /// Whether to show contextual selection actions (group, z-order, lock,
  /// duplicate, delete) when one or more elements are selected.
  final bool showSelectionActions;

  /// Whether the built-in expandable [MiDrawStylePanel] includes text options.
  final bool showTextInStylePanel;

  /// Whether to render subtle Excalidraw keyboard shortcut badges inside tool
  /// buttons (useful on tablet/desktop layouts).
  final bool showShortcutBadges;

  /// Whether contextual bars and the inline style panel expand downward
  /// (for top-center desktop placement) instead of upward.
  final bool openOverlaysDownward;

  /// Whether to wrap the toolbar in a [SafeArea].
  final bool safeArea;

  /// Optional external open state for the style panel. When `null` and
  /// [onToggleStylePanel] is `null`, the toolbar manages its own expandable
  /// [MiDrawStylePanel].
  final bool? isStylePanelOpen;

  /// Optional callback invoked when the style button is tapped.
  final VoidCallback? onToggleStylePanel;

  /// Optional [TapRegion.groupId] shared between the style button and an
  /// externally rendered style panel so tapping outside closes it cleanly.
  final Object? stylePanelTapGroupId;

  /// Optional [GlobalKey] attached to the style button so an externally
  /// rendered style panel can position itself directly beneath or above it
  /// without relying on `CompositedTransformFollower`.
  final GlobalKey? styleButtonKey;

  /// Optional callback invoked when [MiDrawTool.image] is tapped.
  final VoidCallback? onPickImage;

  @override
  State<MiDrawMobileToolbar> createState() => _MiDrawMobileToolbarState();
}

class _MiDrawMobileToolbarState extends State<MiDrawMobileToolbar> {
  final Object _internalStyleTapGroup = Object();
  bool _internalStyleOpen = false;

  Object get _styleTapGroup =>
      widget.stylePanelTapGroupId ?? _internalStyleTapGroup;

  bool get _isStyleOpen => widget.isStylePanelOpen ?? _internalStyleOpen;

  void _handleStyleToggle() {
    if (widget.onToggleStylePanel != null) {
      widget.onToggleStylePanel!();
      return;
    }
    setState(() {
      _internalStyleOpen = !_internalStyleOpen;
    });
  }

  void _handleToolTap(MiDrawTool tool) {
    if (tool == MiDrawTool.image && widget.onPickImage != null) {
      widget.onPickImage!();
      return;
    }
    widget.controller.setTool(tool);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final viewMode = controller.viewModeEnabled;
      final tokens = MiDrawUiTokens.of(context);
      final showContextBar =
          widget.showSelectionActions && !viewMode && controller.hasSelection;
      final showInlineStylePanel =
          widget.showStyleButton &&
          widget.onToggleStylePanel == null &&
          !viewMode &&
          _isStyleOpen;

      final visibleTools = viewMode
          ? const <MiDrawTool>[MiDrawTool.hand]
          : widget.tools;

      final mainBar = MiDrawIsland(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (widget.showUndoRedo && !viewMode) ...<Widget>[
              _ToolbarButton(
                tooltip: 'Undo',
                semanticLabel: 'Undo',
                icon: Icons.undo,
                onPressed: controller.canUndo ? controller.undo : null,
              ),
              _ToolbarButton(
                tooltip: 'Redo',
                semanticLabel: 'Redo',
                icon: Icons.redo,
                onPressed: controller.canRedo ? controller.redo : null,
              ),
              const MiDrawOverlayDivider.vertical(),
            ],
            if (!viewMode &&
                widget.showToolLock &&
                widget.lockToolOnLeft) ...<Widget>[
              _ToolbarButton(
                tooltip: controller.isToolLocked ? 'Unlock tool' : 'Lock tool',
                semanticLabel: controller.isToolLocked
                    ? 'Unlock tool'
                    : 'Lock tool',
                icon: controller.isToolLocked ? Icons.lock : Icons.lock_open,
                selected: controller.isToolLocked,
                onPressed: () =>
                    controller.setToolLocked(locked: !controller.isToolLocked),
              ),
              const MiDrawOverlayDivider.vertical(),
            ],
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: _buildToolChildren(
                    visibleTools,
                    controller.activeTool,
                  ),
                ),
              ),
            ),
            if (!viewMode &&
                ((widget.showToolLock && !widget.lockToolOnLeft) ||
                    widget.showStyleButton)) ...<Widget>[
              const MiDrawOverlayDivider.vertical(),
              if (widget.showToolLock && !widget.lockToolOnLeft)
                _ToolbarButton(
                  tooltip: controller.isToolLocked
                      ? 'Unlock tool'
                      : 'Lock tool',
                  semanticLabel: controller.isToolLocked
                      ? 'Unlock tool'
                      : 'Lock tool',
                  icon: controller.isToolLocked ? Icons.lock : Icons.lock_open,
                  selected: controller.isToolLocked,
                  onPressed: () => controller.setToolLocked(
                    locked: !controller.isToolLocked,
                  ),
                ),
              if (widget.showStyleButton)
                TapRegion(
                  groupId: _styleTapGroup,
                  child: _ToolbarButton(
                    key: widget.styleButtonKey,
                    tooltip: 'Style properties',
                    semanticLabel: 'Style properties',
                    icon: Icons.palette_outlined,
                    selected: _isStyleOpen,
                    onPressed: _handleStyleToggle,
                  ),
                ),
            ],
          ],
        ),
      );

      final contextBar = showContextBar
          ? Padding(
              padding: EdgeInsets.only(
                top: widget.openOverlaysDownward ? MiDrawUiTokens.spacingSm : 0,
                bottom: widget.openOverlaysDownward
                    ? 0
                    : MiDrawUiTokens.spacingSm,
              ),
              child: MiDrawIsland(
                borderRadius: MiDrawUiTokens.radiusLg,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (controller.canGroupSelection)
                        _ToolbarButton(
                          tooltip: 'Group',
                          semanticLabel: 'Group selected',
                          icon: Icons.workspaces_outlined,
                          onPressed: controller.groupSelectedElements,
                        ),
                      if (controller.canUngroupSelection)
                        _ToolbarButton(
                          tooltip: 'Ungroup',
                          semanticLabel: 'Ungroup selected',
                          icon: Icons.workspaces_filled,
                          onPressed: controller.ungroupSelectedElements,
                        ),
                      if (controller.editingGroupId != null)
                        _ToolbarButton(
                          tooltip: 'Exit group',
                          semanticLabel: 'Exit group',
                          icon: Icons.exit_to_app,
                          onPressed: controller.exitGroup,
                        ),
                      _ToolbarButton(
                        tooltip: 'Send to back',
                        semanticLabel: 'Send to back',
                        icon: Icons.flip_to_back,
                        onPressed: controller.sendSelectedToBack,
                      ),
                      _ToolbarButton(
                        tooltip: 'Send backward',
                        semanticLabel: 'Send backward',
                        icon: Icons.arrow_downward,
                        onPressed: controller.sendSelectedBackward,
                      ),
                      _ToolbarButton(
                        tooltip: 'Bring forward',
                        semanticLabel: 'Bring forward',
                        icon: Icons.arrow_upward,
                        onPressed: controller.bringSelectedForward,
                      ),
                      _ToolbarButton(
                        tooltip: 'Bring to front',
                        semanticLabel: 'Bring to front',
                        icon: Icons.flip_to_front,
                        onPressed: controller.bringSelectedToFront,
                      ),
                      const MiDrawOverlayDivider.vertical(height: 20),
                      _ToolbarButton(
                        tooltip: controller.areSelectedElementsLocked
                            ? 'Unlock'
                            : 'Lock',
                        semanticLabel: controller.areSelectedElementsLocked
                            ? 'Unlock selected'
                            : 'Lock selected',
                        icon: controller.areSelectedElementsLocked
                            ? Icons.lock_open
                            : Icons.lock_outline,
                        onPressed: controller.toggleLockSelectedElements,
                      ),
                      _ToolbarButton(
                        tooltip: 'Duplicate',
                        semanticLabel: 'Duplicate selected',
                        icon: Icons.copy_outlined,
                        onPressed: controller.duplicateSelectedElements,
                      ),
                      _ToolbarButton(
                        tooltip: 'Delete',
                        semanticLabel: 'Delete selected',
                        icon: Icons.delete_outline,
                        foregroundColor: tokens.danger,
                        onPressed: controller.deleteSelectedElements,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null;

      final stylePanel = showInlineStylePanel
          ? Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: EdgeInsets.only(
                  top: widget.openOverlaysDownward
                      ? MiDrawUiTokens.spacingSm
                      : 0,
                  bottom: widget.openOverlaysDownward
                      ? 0
                      : MiDrawUiTokens.spacingSm,
                ),
                child: TapRegion(
                  groupId: _styleTapGroup,
                  onTapOutside: (_) {
                    if (_internalStyleOpen) {
                      setState(() => _internalStyleOpen = false);
                    }
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: SingleChildScrollView(
                      child: MiDrawStylePanel(
                        controller: controller,
                        showText: widget.showTextInStylePanel,
                        onClose: () =>
                            setState(() => _internalStyleOpen = false),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null;

      final children = widget.openOverlaysDownward
          ? <Widget>[mainBar, ?contextBar, ?stylePanel]
          : <Widget>[?stylePanel, ?contextBar, mainBar];

      Widget content = Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      );

      if (widget.safeArea) {
        content = SafeArea(
          top: widget.openOverlaysDownward,
          bottom: !widget.openOverlaysDownward,
          child: content,
        );
      }

      return content;
    },
  );

  List<Widget> _buildToolChildren(
    List<MiDrawTool> visibleTools,
    MiDrawTool activeTool,
  ) {
    final children = <Widget>[];
    for (var i = 0; i < visibleTools.length; i++) {
      final tool = visibleTools[i];
      if (i > 0 && _startsNewGroup(visibleTools[i - 1], tool)) {
        children.add(const MiDrawOverlayDivider.vertical(height: 20));
      }
      children.add(
        _ToolbarButton(
          tooltip: _toolLabel(tool),
          semanticLabel: _toolLabel(tool),
          icon: _toolIcon(tool),
          customIconBuilder: _toolCustomIcon(tool),
          shortcut: widget.showShortcutBadges ? _toolShortcut(tool) : null,
          selected: activeTool == tool,
          onPressed: () => _handleToolTap(tool),
        ),
      );
    }
    return children;
  }

  static bool _startsNewGroup(MiDrawTool previous, MiDrawTool current) {
    int groupOf(MiDrawTool tool) => switch (tool) {
      MiDrawTool.hand || MiDrawTool.selection => 0,
      MiDrawTool.rectangle ||
      MiDrawTool.ellipse ||
      MiDrawTool.diamond ||
      MiDrawTool.frame ||
      MiDrawTool.line ||
      MiDrawTool.arrow => 1,
      MiDrawTool.freedraw || MiDrawTool.text || MiDrawTool.image => 2,
      MiDrawTool.eraser => 3,
    };

    return groupOf(previous) != groupOf(current);
  }

  static String? _toolShortcut(MiDrawTool tool) => switch (tool) {
    MiDrawTool.hand => 'H',
    MiDrawTool.selection => '1',
    MiDrawTool.rectangle => '2',
    MiDrawTool.diamond => '3',
    MiDrawTool.ellipse => '4',
    MiDrawTool.arrow => '5',
    MiDrawTool.line => '6',
    MiDrawTool.freedraw => '7',
    MiDrawTool.text => '8',
    MiDrawTool.image => '9',
    MiDrawTool.eraser => '0',
    MiDrawTool.frame => 'F',
  };

  static String _toolLabel(MiDrawTool tool) => switch (tool) {
    MiDrawTool.hand => 'Hand (Pan)',
    MiDrawTool.selection => 'Selection',
    MiDrawTool.rectangle => 'Rectangle',
    MiDrawTool.ellipse => 'Ellipse',
    MiDrawTool.diamond => 'Diamond',
    MiDrawTool.frame => 'Frame',
    MiDrawTool.line => 'Line',
    MiDrawTool.arrow => 'Arrow',
    MiDrawTool.freedraw => 'Freedraw',
    MiDrawTool.text => 'Text',
    MiDrawTool.image => 'Image',
    MiDrawTool.eraser => 'Eraser',
  };

  static Widget Function(Color color)? _toolCustomIcon(MiDrawTool tool) =>
      switch (tool) {
        MiDrawTool.diamond => (color) => CustomPaint(
          size: const Size(19, 19),
          painter: _DiamondToolIconPainter(color: color),
        ),
        MiDrawTool.eraser => (color) => CustomPaint(
          size: const Size(19, 19),
          painter: _EraserToolIconPainter(color: color),
        ),
        _ => null,
      };

  static IconData _toolIcon(MiDrawTool tool) => switch (tool) {
    MiDrawTool.hand => Icons.pan_tool_outlined,
    MiDrawTool.selection => Icons.near_me_outlined,
    MiDrawTool.rectangle => Icons.crop_square,
    MiDrawTool.ellipse => Icons.circle_outlined,
    MiDrawTool.diamond => Icons.diamond_outlined,
    MiDrawTool.frame => Icons.crop_free,
    MiDrawTool.line => Icons.horizontal_rule,
    MiDrawTool.arrow => Icons.arrow_right_alt,
    MiDrawTool.freedraw => Icons.draw_outlined,
    MiDrawTool.text => Icons.title,
    MiDrawTool.image => Icons.image_outlined,
    MiDrawTool.eraser => Icons.cleaning_services_outlined,
  };
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.tooltip,
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
    this.customIconBuilder,
    this.shortcut,
    this.selected = false,
    this.foregroundColor,
    super.key,
  });

  final String tooltip;
  final String semanticLabel;
  final IconData icon;
  final VoidCallback? onPressed;
  final Widget Function(Color color)? customIconBuilder;
  final String? shortcut;
  final bool selected;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    final enabled = onPressed != null;
    final baseColor =
        foregroundColor ?? (selected ? tokens.activeFg : tokens.textPrimary);
    final iconColor = enabled ? baseColor : tokens.textDisabled;
    final radius = BorderRadius.circular(MiDrawUiTokens.radiusMd);

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      excludeSemantics: true,
      label: semanticLabel,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? tokens.activeBg : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            hoverColor: selected ? tokens.activeBg : tokens.surfaceHover,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: MiDrawUiTokens.minTouchTarget,
                minHeight: MiDrawUiTokens.minTouchTarget,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  if (customIconBuilder != null)
                    customIconBuilder!(iconColor)
                  else
                    Icon(icon, size: 19, color: iconColor),
                  if (shortcut != null)
                    Positioned(
                      right: 4,
                      bottom: 3,
                      child: Text(
                        shortcut!,
                        style: tokens.shortcutBadgeStyle.copyWith(
                          color: selected
                              ? tokens.activeFg.withValues(alpha: 0.78)
                              : tokens.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiamondToolIconPainter extends CustomPainter {
  const _DiamondToolIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final half = size.width * 0.42;

    final path = Path()
      ..moveTo(cx, cy - half)
      ..lineTo(cx + half, cy)
      ..lineTo(cx, cy + half)
      ..lineTo(cx - half, cy)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DiamondToolIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _EraserToolIconPainter extends CustomPainter {
  const _EraserToolIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final cx = size.width / 2;
    final cy = size.height / 2;

    canvas
      ..save()
      ..translate(cx, cy - 0.5)
      ..rotate(-0.785398); // -45 degrees

    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-7.5, -4, 15, 8),
      const Radius.circular(2),
    );
    canvas
      ..drawRRect(body, paint)
      ..drawLine(const Offset(-1, -4), const Offset(-1, 4), paint)
      ..restore()
      ..drawLine(
        Offset(cx - 1, size.height - 2.2),
        Offset(size.width - 2, size.height - 2.2),
        paint,
      );
  }

  @override
  bool shouldRepaint(covariant _EraserToolIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
