import 'package:material_ui/material_ui.dart';

import '../core/geometry/viewport.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_ui_tokens.dart';

/// Compact floating zoom (and optional undo/redo) pill control bar for a
/// [MiDrawController], styled with [MiDrawUiTokens].
///
/// Displays zoom-out (`-`), current zoom percentage (tappable to reset to
/// `100%`), zoom-in (`+`), an optional fit-to-content action, and optional
/// undo/redo buttons.
class MiDrawZoomControls extends StatelessWidget {
  /// Creates a [MiDrawZoomControls] bar bound to [controller].
  const MiDrawZoomControls({
    required this.controller,
    this.minZoom = SceneViewport.minZoom,
    this.maxZoom = SceneViewport.maxZoom,
    this.zoomStep = 0.1,
    this.showFitToContent = true,
    this.showUndoRedo = false,
    super.key,
  });

  /// Controller whose viewport zoom is observed and mutated.
  final MiDrawController controller;

  /// Minimum allowed zoom factor.
  final double minZoom;

  /// Maximum allowed zoom factor.
  final double maxZoom;

  /// Zoom increment/decrement step (default `0.1` = 10%).
  final double zoomStep;

  /// Whether to include a fit-to-content button.
  final bool showFitToContent;

  /// Whether to include Undo/Redo buttons beside the zoom pill.
  final bool showUndoRedo;

  @override
  Widget build(BuildContext context) {
    final zoomPill = ListenableBuilder(
      listenable: controller.viewportController,
      builder: (context, _) {
        final zoom = controller.viewport.zoom;
        final canZoomOut = zoom > minZoom + 1e-6;
        final canZoomIn = zoom < maxZoom - 1e-6;
        final zoomPercent = (zoom * 100).round();
        final tokens = MiDrawUiTokens.of(context);

        return MiDrawIsland(
          borderRadius: MiDrawUiTokens.radiusLg,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _ZoomIconButton(
                tooltip: 'Zoom out',
                semanticLabel: 'Zoom out',
                icon: Icons.remove,
                onPressed: canZoomOut
                    ? () => controller.zoomOut(
                        step: zoomStep,
                        minZoom: minZoom,
                        maxZoom: maxZoom,
                      )
                    : null,
              ),
              Semantics(
                button: true,
                excludeSemantics: true,
                label: 'Reset zoom ($zoomPercent%)',
                child: Tooltip(
                  message: 'Reset zoom (100%)',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      MiDrawUiTokens.radiusSm,
                    ),
                    hoverColor: tokens.surfaceHover,
                    onTap: controller.resetZoom,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 52,
                        minHeight: MiDrawUiTokens.minTouchTarget,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '$zoomPercent%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _ZoomIconButton(
                tooltip: 'Zoom in',
                semanticLabel: 'Zoom in',
                icon: Icons.add,
                onPressed: canZoomIn
                    ? () => controller.zoomIn(
                        step: zoomStep,
                        minZoom: minZoom,
                        maxZoom: maxZoom,
                      )
                    : null,
              ),
              if (showFitToContent) ...<Widget>[
                const MiDrawOverlayDivider.vertical(height: 22),
                _ZoomIconButton(
                  tooltip: 'Fit to content',
                  semanticLabel: 'Fit to content',
                  icon: Icons.fit_screen,
                  onPressed: () => controller.fitToContent(
                    minZoom: minZoom,
                    maxZoom: maxZoom,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );

    if (!showUndoRedo) {
      return zoomPill;
    }

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Wrap(
        spacing: MiDrawUiTokens.spacingSm,
        runSpacing: MiDrawUiTokens.spacingSm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          zoomPill,
          if (!controller.viewModeEnabled)
            MiDrawIsland(
              borderRadius: MiDrawUiTokens.radiusLg,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _ZoomIconButton(
                    tooltip: 'Undo',
                    semanticLabel: 'Undo',
                    icon: Icons.undo,
                    onPressed: controller.canUndo ? controller.undo : null,
                  ),
                  const MiDrawOverlayDivider.vertical(height: 20),
                  _ZoomIconButton(
                    tooltip: 'Redo',
                    semanticLabel: 'Redo',
                    icon: Icons.redo,
                    onPressed: controller.canRedo ? controller.redo : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ZoomIconButton extends StatelessWidget {
  const _ZoomIconButton({
    required this.tooltip,
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final String semanticLabel;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    final enabled = onPressed != null;

    return Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: semanticLabel,
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(
          icon,
          size: 19,
          color: enabled ? tokens.textPrimary : tokens.textDisabled,
        ),
        constraints: const BoxConstraints(
          minWidth: MiDrawUiTokens.minTouchTarget,
          minHeight: MiDrawUiTokens.minTouchTarget,
        ),
        onPressed: onPressed,
      ),
    );
  }
}
