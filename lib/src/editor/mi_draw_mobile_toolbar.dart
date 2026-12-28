import 'package:material_ui/material_ui.dart';

import '../core/model/editor_state.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_style_panel.dart';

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

/// Compact, bottom-friendly, one-handed toolbar for [MiDrawController].
///
/// Designed for thumb reachability on mobile screens with `>= 44 dp` touch
/// targets, semantic labels, undo/redo controls, tool selection, tool lock,
/// contextual selection actions (`Duplicate`, `Delete`), and an expandable
/// upward-opening [MiDrawStylePanel].
class MiDrawMobileToolbar extends StatefulWidget {
  /// Creates a [MiDrawMobileToolbar] bound to [controller].
  const MiDrawMobileToolbar({
    required this.controller,
    this.tools = defaultMobileToolbarTools,
    this.showUndoRedo = true,
    this.showToolLock = true,
    this.showStyleButton = true,
    this.showSelectionActions = true,
    this.showTextInStylePanel = true,
    this.safeArea = true,
    this.isStylePanelOpen,
    this.onToggleStylePanel,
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

  /// Whether to show the style properties toggle button.
  final bool showStyleButton;

  /// Whether to show contextual `Duplicate` and `Delete` actions above the
  /// toolbar when one or more elements are selected.
  final bool showSelectionActions;

  /// Whether the built-in expandable [MiDrawStylePanel] includes text options.
  final bool showTextInStylePanel;

  /// Whether to wrap the toolbar in a bottom [SafeArea].
  final bool safeArea;

  /// Optional external open state for the style panel. When `null` and
  /// [onToggleStylePanel] is `null`, the toolbar manages its own upward-opening
  /// [MiDrawStylePanel].
  final bool? isStylePanelOpen;

  /// Optional callback invoked when the style button is tapped.
  final VoidCallback? onToggleStylePanel;

  /// Optional callback invoked when [MiDrawTool.image] is tapped.
  final VoidCallback? onPickImage;

  @override
  State<MiDrawMobileToolbar> createState() => _MiDrawMobileToolbarState();
}

class _MiDrawMobileToolbarState extends State<MiDrawMobileToolbar> {
  bool _internalStyleOpen = false;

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
      final colorScheme = Theme.of(context).colorScheme;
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

      Widget content = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showInlineStylePanel)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(
                  child: MiDrawStylePanel(
                    controller: controller,
                    showText: widget.showTextInStylePanel,
                  ),
                ),
              ),
            ),
          if (showContextBar)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(14),
                color: colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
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
                        foregroundColor: colorScheme.error,
                        onPressed: controller.deleteSelectedElements,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(16),
            color: colorScheme.surface,
            child: Padding(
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
                    const _ToolbarDivider(),
                  ],
                  Flexible(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final tool in visibleTools)
                            _ToolbarButton(
                              tooltip: _toolLabel(tool),
                              semanticLabel: _toolLabel(tool),
                              icon: _toolIcon(tool),
                              selected: controller.activeTool == tool,
                              onPressed: () => _handleToolTap(tool),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!viewMode &&
                      (widget.showToolLock ||
                          widget.showStyleButton)) ...<Widget>[
                    const _ToolbarDivider(),
                    if (widget.showToolLock)
                      _ToolbarButton(
                        tooltip: controller.isToolLocked
                            ? 'Unlock tool'
                            : 'Lock tool',
                        semanticLabel: controller.isToolLocked
                            ? 'Unlock tool'
                            : 'Lock tool',
                        icon: controller.isToolLocked
                            ? Icons.lock
                            : Icons.lock_open,
                        selected: controller.isToolLocked,
                        onPressed: () => controller.setToolLocked(
                          locked: !controller.isToolLocked,
                        ),
                      ),
                    if (widget.showStyleButton)
                      _ToolbarButton(
                        tooltip: 'Style properties',
                        semanticLabel: 'Style properties',
                        icon: Icons.palette_outlined,
                        selected: _isStyleOpen,
                        onPressed: _handleStyleToggle,
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );

      if (widget.safeArea) {
        content = SafeArea(top: false, child: content);
      }

      return content;
    },
  );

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

class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: SizedBox(
      height: 24,
      child: VerticalDivider(
        width: 1,
        thickness: 1,
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
    ),
  );
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.tooltip,
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
    this.selected = false,
    this.foregroundColor,
  });

  final String tooltip;
  final String semanticLabel;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final baseColor =
        foregroundColor ??
        (selected ? colorScheme.onPrimaryContainer : colorScheme.onSurface);
    final iconColor = enabled
        ? baseColor
        : colorScheme.onSurface.withValues(alpha: 0.38);

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      excludeSemantics: true,
      label: semanticLabel,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? colorScheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Center(child: Icon(icon, size: 20, color: iconColor)),
            ),
          ),
        ),
      ),
    );
  }
}
