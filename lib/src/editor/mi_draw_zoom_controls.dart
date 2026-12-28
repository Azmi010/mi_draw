import 'package:material_ui/material_ui.dart';

import '../core/geometry/viewport.dart';
import '../render/mi_draw_controller.dart';

/// Compact floating zoom control bar for a [MiDrawController].
///
/// Displays zoom-out (`-`), current zoom percentage (tappable to reset to
/// `100%`), zoom-in (`+`), and an optional fit-to-content action.
class MiDrawZoomControls extends StatelessWidget {
  /// Creates a [MiDrawZoomControls] bar bound to [controller].
  const MiDrawZoomControls({
    required this.controller,
    this.minZoom = SceneViewport.minZoom,
    this.maxZoom = SceneViewport.maxZoom,
    this.zoomStep = 0.1,
    this.showFitToContent = true,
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller.viewportController,
    builder: (context, _) {
      final zoom = controller.viewport.zoom;
      final canZoomOut = zoom > minZoom + 1e-6;
      final canZoomIn = zoom < maxZoom - 1e-6;
      final zoomPercent = (zoom * 100).round();
      final colorScheme = Theme.of(context).colorScheme;

      return Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: colorScheme.surface,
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
                  borderRadius: BorderRadius.circular(8),
                  onTap: controller.resetZoom,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 52,
                      minHeight: 44,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '$zoomPercent%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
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
              Container(
                width: 1,
                height: 24,
                color: colorScheme.outlineVariant,
              ),
              _ZoomIconButton(
                tooltip: 'Fit to content',
                semanticLabel: 'Fit to content',
                icon: Icons.fit_screen,
                onPressed: () =>
                    controller.fitToContent(minZoom: minZoom, maxZoom: maxZoom),
              ),
            ],
          ],
        ),
      );
    },
  );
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
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    excludeSemantics: true,
    label: semanticLabel,
    child: IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      onPressed: onPressed,
    ),
  );
}
