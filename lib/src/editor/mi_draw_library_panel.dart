import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/geometry/element_bounds.dart';
import '../core/geometry/viewport.dart';
import '../core/model/app_state.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/scene.dart';
import '../core/serialization/library_codec.dart';
import '../render/mi_draw_controller.dart';
import '../render/scene_painter.dart';
import 'mi_draw_ui_tokens.dart';

/// Callback invoked after a user inserts an [ExcalidrawLibraryItem] into the
/// canvas from [MiDrawLibraryPanel].
typedef MiDrawLibraryItemInsertedCallback = void Function(
  ExcalidrawLibraryItem item,
  List<ExcalidrawElement> insertedElements,
);

/// Panel displaying loaded `.excalidrawlib` items with live hand-drawn
/// thumbnails and tap-to-insert onto [controller]'s canvas (`T3.17`), styled
/// with [MiDrawUiTokens].
class MiDrawLibraryPanel extends StatelessWidget {
  /// Creates a [MiDrawLibraryPanel] bound to [controller].
  const MiDrawLibraryPanel({
    required this.controller,
    this.crossAxisCount = 3,
    this.width = 280,
    this.maxHeight = 420,
    this.onItemInserted,
    this.onImportPressed,
    this.onExportPressed,
    this.onClose,
    super.key,
  });

  /// Controller storing [MiDrawController.libraryItems] and receiving inserted
  /// elements.
  final MiDrawController controller;

  /// Number of thumbnail columns displayed in the grid.
  final int crossAxisCount;

  /// Preferred panel width in logical pixels.
  final double width;

  /// Maximum panel height in logical pixels before scrolling.
  final double maxHeight;

  /// Optional callback invoked after an item is inserted into the scene.
  final MiDrawLibraryItemInsertedCallback? onItemInserted;

  /// Optional callback invoked when the user presses the Import button.
  final VoidCallback? onImportPressed;

  /// Optional callback invoked when the user presses the Export button.
  final VoidCallback? onExportPressed;

  /// Optional callback invoked when the user presses the Close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final items = controller.libraryItems;
      final disabled = controller.viewModeEnabled;
      final hasSelection = controller.selectedElements.isNotEmpty;
      final tokens = MiDrawUiTokens.of(context);
      final excalidrawTheme = tokens.brightness == Brightness.dark
          ? ExcalidrawTheme.dark
          : ExcalidrawTheme.light;

      return MiDrawIsland(
        constraints: BoxConstraints(maxWidth: width, maxHeight: maxHeight),
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildHeader(context, items.length, tokens),
              const MiDrawOverlayDivider.horizontal(),
              if (!disabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                  child: OutlinedButton.icon(
                    key: const Key('mi_draw_library_add_selection'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: hasSelection
                          ? tokens.activeFg
                          : tokens.textDisabled,
                      backgroundColor: hasSelection
                          ? tokens.activeBg
                          : tokens.surfaceMuted,
                      side: BorderSide(
                        color: hasSelection
                            ? tokens.activeBorder
                            : tokens.border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          MiDrawUiTokens.radiusSm,
                        ),
                      ),
                      minimumSize: const Size(0, MiDrawUiTokens.minTouchTarget),
                    ),
                    onPressed: hasSelection
                        ? controller.addSelectionToLibrary
                        : null,
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text(
                      'Add selection',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: tokens.surfaceMuted,
                          borderRadius: BorderRadius.circular(
                            MiDrawUiTokens.radiusLg,
                          ),
                          border: Border.all(color: tokens.border),
                        ),
                        child: Icon(
                          Icons.collections_bookmark_outlined,
                          size: 20,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No library items yet.\nImport an .excalidrawlib file or '
                        'save your selection.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(10),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _LibraryItemTile(
                        item: item,
                        theme: excalidrawTheme,
                        disabled: disabled,
                        onTap: () {
                          final inserted = controller.insertLibraryItem(item);
                          if (inserted.isNotEmpty) {
                            onItemInserted?.call(item, inserted);
                          }
                        },
                        onRemove: disabled
                            ? null
                            : () => controller.removeLibraryItem(item.id),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildHeader(BuildContext context, int count, MiDrawUiTokens tokens) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.collections_bookmark_outlined,
              size: 18,
              color: tokens.textPrimary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Library ($count)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onImportPressed != null)
              IconButton(
                key: const Key('mi_draw_library_import'),
                tooltip: 'Import .excalidrawlib',
                icon: Icon(
                  Icons.file_upload_outlined,
                  size: 18,
                  color: tokens.textPrimary,
                ),
                constraints: const BoxConstraints(
                  minWidth: MiDrawUiTokens.minTouchTarget,
                  minHeight: MiDrawUiTokens.minTouchTarget,
                ),
                onPressed: onImportPressed,
              ),
            if (onExportPressed != null)
              IconButton(
                key: const Key('mi_draw_library_export'),
                tooltip: 'Export .excalidrawlib',
                icon: Icon(
                  Icons.file_download_outlined,
                  size: 18,
                  color: count > 0 ? tokens.textPrimary : tokens.textDisabled,
                ),
                constraints: const BoxConstraints(
                  minWidth: MiDrawUiTokens.minTouchTarget,
                  minHeight: MiDrawUiTokens.minTouchTarget,
                ),
                onPressed: count > 0 ? onExportPressed : null,
              ),
            if (onClose != null)
              IconButton(
                key: const Key('mi_draw_library_close'),
                tooltip: 'Close library',
                icon: Icon(Icons.close, size: 18, color: tokens.textPrimary),
                constraints: const BoxConstraints(
                  minWidth: MiDrawUiTokens.minTouchTarget,
                  minHeight: MiDrawUiTokens.minTouchTarget,
                ),
                onPressed: onClose,
              ),
          ],
        ),
      );
}

class _LibraryItemTile extends StatelessWidget {
  const _LibraryItemTile({
    required this.item,
    required this.theme,
    required this.disabled,
    required this.onTap,
    this.onRemove,
  });

  final ExcalidrawLibraryItem item;
  final ExcalidrawTheme theme;
  final bool disabled;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    final label = item.name?.trim().isNotEmpty == true
        ? item.name!.trim()
        : 'Library item';

    return Material(
      key: Key('mi_draw_library_item_${item.id}'),
      color: tokens.surfaceMuted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
        side: BorderSide(color: tokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Semantics(
            button: true,
            enabled: !disabled,
            label: 'Insert $label',
            excludeSemantics: true,
            child: Tooltip(
              message: label,
              child: InkWell(
                hoverColor: tokens.surfaceHover,
                onTap: disabled ? null : onTap,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: _LibraryItemThumbnail(item: item, theme: theme),
                    ),
                    if (item.name != null && item.name!.trim().isNotEmpty)
                      Positioned(
                        left: 4,
                        right: 4,
                        bottom: 3,
                        child: Text(
                          item.name!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 0,
              right: 0,
              child: Semantics(
                button: true,
                excludeSemantics: true,
                label: 'Remove $label',
                child: IconButton(
                  key: Key('mi_draw_library_remove_${item.id}'),
                  tooltip: 'Remove $label',
                  icon: Icon(
                    Icons.close,
                    size: 14,
                    color: tokens.textSecondary,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: onRemove,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LibraryItemThumbnail extends StatelessWidget {
  const _LibraryItemThumbnail({required this.item, required this.theme});

  final ExcalidrawLibraryItem item;
  final ExcalidrawTheme theme;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      if (size.isEmpty || item.elements.isEmpty) {
        return const SizedBox.shrink();
      }
      final bounds = getCommonBounds(item.elements);
      final padX = size.width * 0.1;
      final padY = size.height * 0.1;
      final availW = math.max(1, size.width - padX * 2);
      final availH = math.max(1, size.height - padY * 2);
      final contentW = math.max(1, bounds.width);
      final contentH = math.max(1, bounds.height);
      final zoom = math.min(availW / contentW, availH / contentH);
      final center = bounds.center;
      final scrollX = size.width / (2 * zoom) - center.x;
      final scrollY = size.height / (2 * zoom) - center.y;

      final previewScene = Scene(
        elements: item.elements,
        appState: AppState(theme: theme),
      );
      final viewport = SceneViewport(
        scrollX: scrollX,
        scrollY: scrollY,
        zoom: zoom,
        width: size.width,
        height: size.height,
      );

      return RepaintBoundary(
        child: CustomPaint(
          size: size,
          painter: ScenePainter(
            previewScene,
            viewport: viewport,
            paintBackground: false,
            paintGrid: false,
          ),
        ),
      );
    },
  );
}
