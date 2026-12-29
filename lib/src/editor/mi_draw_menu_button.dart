import 'package:material_ui/material_ui.dart';

import '../core/model/app_state.dart';
import '../render/mi_draw_controller.dart';
import 'mi_draw_ui_tokens.dart';

/// Export format selected from [MiDrawMenuButton].
enum MiDrawExportFormat {
  /// Raster PNG export.
  png,

  /// Vector SVG export.
  svg,

  /// Raw `.excalidraw` JSON export.
  json,
}

/// Floating hamburger menu button styled with [MiDrawUiTokens] and designed
/// to sit inside [MiDrawCanvas] when [MiDrawConfig.showMenu] is `true`.
class MiDrawMenuButton extends StatelessWidget {
  /// Creates a [MiDrawMenuButton] bound to [controller].
  const MiDrawMenuButton({
    required this.controller,
    this.isLibraryOpen = false,
    this.onOpenFile,
    this.onExport,
    this.onToggleLibrary,
    this.onPaste,
    this.extraMenuItems = const <PopupMenuEntry<String>>[],
    this.onExtraMenuItemSelected,
    super.key,
  });

  /// Controller observed and mutated by built-in menu actions.
  final MiDrawController controller;

  /// Whether the library panel is currently open (for toggle label/icon).
  final bool isLibraryOpen;

  /// Optional callback invoked when the user chooses Open `.excalidraw`.
  final VoidCallback? onOpenFile;

  /// Optional callback invoked when the user chooses an export format.
  final ValueChanged<MiDrawExportFormat>? onExport;

  /// Optional callback invoked when the user toggles the library panel.
  final VoidCallback? onToggleLibrary;

  /// Optional callback invoked when the user chooses Paste.
  final VoidCallback? onPaste;

  /// Optional extra menu items appended to the bottom of the popup menu.
  final List<PopupMenuEntry<String>> extraMenuItems;

  /// Callback invoked when one of [extraMenuItems] is selected.
  final ValueChanged<String>? onExtraMenuItemSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isDark = controller.appState.theme == ExcalidrawTheme.dark;

        return MiDrawIsland(
          borderRadius: MiDrawUiTokens.radiusLg,
          child: PopupMenuButton<String>(
            key: const Key('mi_draw_menu_button'),
            tooltip: 'Menu',
            color: tokens.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 8,
            shadowColor: const Color(0x28000000),
            offset: const Offset(0, 50),
            menuPadding: const EdgeInsets.symmetric(vertical: 6),
            constraints: const BoxConstraints(minWidth: 216, maxWidth: 260),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusLg),
              side: BorderSide(color: tokens.border),
            ),
            icon: Icon(Icons.menu, size: 20, color: tokens.textPrimary),
            onSelected: (value) {
              switch (value) {
                case 'open':
                  onOpenFile?.call();
                case 'export:png':
                  onExport?.call(MiDrawExportFormat.png);
                case 'export:svg':
                  onExport?.call(MiDrawExportFormat.svg);
                case 'export:json':
                  onExport?.call(MiDrawExportFormat.json);
                case 'library':
                  onToggleLibrary?.call();
                case 'grid':
                  controller.toggleGridMode();
                case 'theme':
                  controller.setTheme(
                    isDark ? ExcalidrawTheme.light : ExcalidrawTheme.dark,
                  );
                case 'fit':
                  controller.fitToContent();
                case 'reset':
                  controller.resetViewport();
                case 'paste':
                  onPaste?.call();
                default:
                  onExtraMenuItemSelected?.call(value);
              }
            },
            itemBuilder: (_) {
              final items = <PopupMenuEntry<String>>[];

              PopupMenuItem<String> entry(
                String value,
                IconData icon,
                String label, {
                bool enabled = true,
              }) => PopupMenuItem<String>(
                value: value,
                enabled: enabled,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _MenuItemRow(
                  icon: icon,
                  label: label,
                  enabled: enabled,
                  tokens: tokens,
                ),
              );

              void addDivider() {
                if (items.isNotEmpty) {
                  items.add(const _MenuDivider());
                }
              }

              if (onOpenFile != null) {
                items.add(
                  entry('open', Icons.folder_open_outlined, 'Open .excalidraw'),
                );
              }

              if (onExport != null) {
                addDivider();
                items
                  ..add(
                    entry(
                      'export:png',
                      Icons.image_outlined,
                      'Export PNG (2x)',
                    ),
                  )
                  ..add(entry('export:svg', Icons.code, 'Export SVG'))
                  ..add(
                    entry(
                      'export:json',
                      Icons.data_object,
                      'Export .excalidraw JSON',
                    ),
                  );
              }

              if (onToggleLibrary != null) {
                addDivider();
                items.add(
                  entry(
                    'library',
                    isLibraryOpen
                        ? Icons.collections_bookmark
                        : Icons.collections_bookmark_outlined,
                    isLibraryOpen ? 'Close library' : 'Library',
                  ),
                );
              }

              addDivider();
              items
                ..add(
                  entry(
                    'grid',
                    controller.appState.gridModeEnabled
                        ? Icons.grid_on
                        : Icons.grid_off,
                    controller.appState.gridModeEnabled
                        ? 'Hide grid & snap'
                        : 'Show grid & snap',
                  ),
                )
                ..add(
                  entry(
                    'theme',
                    isDark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    isDark ? 'Light theme' : 'Dark theme',
                  ),
                )
                ..add(entry('fit', Icons.fit_screen, 'Fit to content'))
                ..add(entry('reset', Icons.restart_alt, 'Reset viewport'));

              if (onPaste != null) {
                items.add(
                  entry(
                    'paste',
                    Icons.paste,
                    'Paste',
                    enabled: !controller.viewModeEnabled,
                  ),
                );
              }

              if (extraMenuItems.isNotEmpty) {
                addDivider();
                items.addAll(extraMenuItems);
              }

              return items;
            },
          ),
        );
      },
    );
  }
}

class _MenuItemRow extends StatelessWidget {
  const _MenuItemRow({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.tokens,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final MiDrawUiTokens tokens;

  @override
  Widget build(BuildContext context) {
    final fg = enabled ? tokens.textPrimary : tokens.textDisabled;
    final iconColor = enabled ? tokens.textSecondary : tokens.textDisabled;

    return Row(
      children: <Widget>[
        Icon(icon, size: 17, color: iconColor),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ],
    );
  }
}

class _MenuDivider extends PopupMenuEntry<String> {
  const _MenuDivider();

  @override
  double get height => 13;

  @override
  bool represents(String? value) => false;

  @override
  State<_MenuDivider> createState() => _MenuDividerState();
}

class _MenuDividerState extends State<_MenuDivider> {
  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Divider(height: 1, thickness: 1, color: tokens.divider),
    );
  }
}
