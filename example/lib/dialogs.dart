import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

class _ExcalidrawDialog extends StatelessWidget {
  const _ExcalidrawDialog({
    required this.title,
    required this.content,
    this.actions = const <Widget>[],
    this.maxWidth = 440,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: MiDrawIsland(
          borderRadius: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      icon: Icon(
                        Icons.close,
                        size: 18,
                        color: tokens.textSecondary,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const MiDrawOverlayDivider.horizontal(),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: content,
                ),
              ),
              if (actions.isNotEmpty) ...<Widget>[
                const MiDrawOverlayDivider.horizontal(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      for (var i = 0; i < actions.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 8),
                        actions[i],
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration _dialogInputDecoration(
  MiDrawUiTokens tokens, {
  required String hintText,
}) => InputDecoration(
  hintText: hintText,
  hintStyle: TextStyle(color: tokens.textSecondary, fontSize: 13),
  filled: true,
  fillColor: tokens.surfaceMuted,
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
    borderSide: BorderSide(color: tokens.border),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
    borderSide: BorderSide(color: tokens.border),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
    borderSide: BorderSide(color: tokens.accent, width: 1.5),
  ),
);

Widget _primaryButton({
  required String label,
  required VoidCallback onPressed,
}) => FilledButton(
  style: FilledButton.styleFrom(
    backgroundColor: const Color(0xFF5B56D6),
    foregroundColor: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusSm),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  ),
  onPressed: onPressed,
  child: Text(
    label,
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  ),
);

Widget _secondaryButton(
  MiDrawUiTokens tokens, {
  required String label,
  required VoidCallback onPressed,
  IconData? icon,
}) => Material(
  color: tokens.surfaceMuted,
  borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusSm),
  child: InkWell(
    borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusSm),
    hoverColor: tokens.surfaceHover,
    onTap: onPressed,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 15, color: tokens.textPrimary),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
    ),
  ),
);

/// Prompts the user to rename a frame element.
Future<String?> showRenameFrameDialog(
  BuildContext context, {
  required String initialName,
}) => showDialog<String>(
  context: context,
  builder: (_) => _RenameFrameDialog(initialName: initialName),
);

class _RenameFrameDialog extends StatefulWidget {
  const _RenameFrameDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameFrameDialog> createState() => _RenameFrameDialogState();
}

class _RenameFrameDialogState extends State<_RenameFrameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = MiDrawUiTokens.of(context);
    return _ExcalidrawDialog(
      title: 'Ganti nama frame',
      maxWidth: 360,
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: TextStyle(fontSize: 13, color: tokens.textPrimary),
        decoration: _dialogInputDecoration(tokens, hintText: 'Nama frame'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: <Widget>[
        _secondaryButton(
          tokens,
          label: 'Batal',
          onPressed: () => Navigator.of(context).pop(),
        ),
        _primaryButton(
          label: 'Simpan',
          onPressed: () => Navigator.of(context).pop(_controller.text),
        ),
      ],
    );
  }
}

/// Prompts the user to pick a sample image or paste an image data URL.
Future<MiDrawPickedImage?> showInsertImageDialog(BuildContext context) async {
  const sampleSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" width="160" height="120" viewBox="0 0 160 120">'
      '<rect x="6" y="6" width="148" height="108" rx="16" fill="#a5d8ff" stroke="#1971c2" stroke-width="4"/>'
      '<circle cx="52" cy="48" r="14" fill="#ffec99" stroke="#f08c00" stroke-width="3"/>'
      '<path d="M24 96 L64 60 L96 86 L120 68 L138 96 Z" fill="#b2f2bb" stroke="#2f9e44" stroke-width="3"/>'
      '</svg>';
  const samplePngBase64 =
      'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAwElEQVR4nO3QMRGAQBTE0LOBTHygCkU4ABG/eHNDiq2TzTrO+53sudZomr+0gOYXQAtofgG0gOYXQAtofgG0gOYXQAtofgG0gOYXQAto/tr9wJRfAC2g+QXQAppfAC2g+QXQAppfAC2g+QXQAppfAC2g+QXY/cCUXwAtoPkF0AKaXwAtoPkF0AKaXwAtoPkF0AKaXwAtoPkF2P3AlF8ALaD5BdACml8ALaD5BdACml8ALaD5BdACml8ALaD5vw/wAZVtMjvhajjQAAAAAElFTkSuQmCC';
  final urlController = TextEditingController();

  final choice = await showDialog<MiDrawPickedImage>(
    context: context,
    builder: (ctx) {
      final tokens = MiDrawUiTokens.of(ctx);
      return _ExcalidrawDialog(
        title: 'Sisipkan Gambar',
        maxWidth: 400,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Pilih gambar contoh atau tempel Data URL:',
              style: TextStyle(fontSize: 13, color: tokens.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _secondaryButton(
                  tokens,
                  label: 'Contoh SVG',
                  icon: Icons.image_outlined,
                  onPressed: () => Navigator.of(ctx).pop(
                    MiDrawPickedImage(
                      mimeType: 'image/svg+xml',
                      bytes: Uint8List.fromList(utf8.encode(sampleSvg)),
                    ),
                  ),
                ),
                _secondaryButton(
                  tokens,
                  label: 'Contoh PNG',
                  icon: Icons.photo_outlined,
                  onPressed: () => Navigator.of(ctx).pop(
                    const MiDrawPickedImage(
                      mimeType: 'image/png',
                      dataUrl: 'data:image/png;base64,$samplePngBase64',
                      width: 120,
                      height: 120,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: urlController,
              style: TextStyle(fontSize: 13, color: tokens.textPrimary),
              decoration: _dialogInputDecoration(
                tokens,
                hintText: 'data:image/png;base64,...',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          _secondaryButton(
            tokens,
            label: 'Batal',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          _primaryButton(
            label: 'Sisipkan',
            onPressed: () {
              final raw = urlController.text.trim();
              if (!raw.startsWith('data:image/')) {
                Navigator.of(ctx).pop();
                return;
              }
              final semi = raw.indexOf(';');
              final mime = semi > 5 ? raw.substring(5, semi) : 'image/png';
              Navigator.of(ctx)
                  .pop(MiDrawPickedImage(mimeType: mime, dataUrl: raw));
            },
          ),
        ],
      );
    },
  );
  urlController.dispose();
  return choice;
}

/// Prompts the user to load a sample scene or paste `.excalidraw` JSON.
Future<String?> showOpenSceneDialog(BuildContext context) async {
  final textController = TextEditingController();
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) {
      final tokens = MiDrawUiTokens.of(ctx);
      return _ExcalidrawDialog(
        title: 'Buka .excalidraw',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Pilih contoh scene atau tempel JSON .excalidraw:',
              style: TextStyle(fontSize: 13, color: tokens.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _secondaryButton(
                  tokens,
                  label: 'Showcase',
                  onPressed: () => Navigator.of(ctx).pop('sample:showcase'),
                ),
                _secondaryButton(
                  tokens,
                  label: 'Flowchart',
                  onPressed: () => Navigator.of(ctx).pop('sample:flowchart'),
                ),
                _secondaryButton(
                  tokens,
                  label: 'Dark + Grid',
                  onPressed: () => Navigator.of(ctx).pop('sample:dark'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: textController,
              maxLines: 6,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: tokens.textPrimary,
              ),
              decoration: _dialogInputDecoration(
                tokens,
                hintText: '{"type": "excalidraw", "version": 2, ...}',
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: _secondaryButton(
                tokens,
                label: 'Tempel dari Clipboard',
                icon: Icons.paste,
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) {
                    textController.text = data!.text!;
                  }
                },
              ),
            ),
          ],
        ),
        actions: <Widget>[
          _secondaryButton(
            tokens,
            label: 'Batal',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          _primaryButton(
            label: 'Muat JSON',
            onPressed: () =>
                Navigator.of(ctx).pop('json:${textController.text}'),
          ),
        ],
      );
    },
  );
  textController.dispose();
  return action;
}

/// Shows an exported PNG preview dialog.
Future<void> showPngExportDialog(BuildContext context, Uint8List bytes) =>
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final tokens = MiDrawUiTokens.of(ctx);
        return _ExcalidrawDialog(
          title: 'Export PNG (${bytes.length} bytes)',
          content: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.surfaceMuted,
              borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
              border: Border.all(color: tokens.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ),
          actions: <Widget>[
            _secondaryButton(
              tokens,
              label: 'Tutup',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        );
      },
    );

/// Shows an exported SVG or JSON text dialog with a copy button.
Future<void> showTextExportDialog(
  BuildContext context, {
  required String title,
  required String content,
}) => showDialog<void>(
  context: context,
  builder: (ctx) {
    final tokens = MiDrawUiTokens.of(ctx);
    return _ExcalidrawDialog(
      title: title,
      maxWidth: 480,
      content: Container(
        height: 260,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.surfaceMuted,
          borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
          border: Border.all(color: tokens.border),
        ),
        child: SingleChildScrollView(
          child: SelectableText(
            content,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: tokens.textPrimary,
            ),
          ),
        ),
      ),
      actions: <Widget>[
        _secondaryButton(
          tokens,
          label: 'Salin',
          icon: Icons.copy,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: content));
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('Disalin ke clipboard')),
              );
            }
          },
        ),
        _primaryButton(
          label: 'Tutup',
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ],
    );
  },
);

/// Prompts the user to paste `.excalidrawlib` JSON for importing.
Future<String?> showImportLibraryDialog(BuildContext context) async {
  final textController = TextEditingController();
  final raw = await showDialog<String>(
    context: context,
    builder: (ctx) {
      final tokens = MiDrawUiTokens.of(ctx);
      return _ExcalidrawDialog(
        title: 'Import .excalidrawlib',
        content: TextField(
          controller: textController,
          maxLines: 8,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: tokens.textPrimary,
          ),
          decoration: _dialogInputDecoration(
            tokens,
            hintText: 'Tempel JSON .excalidrawlib (v1 atau v2)',
          ),
        ),
        actions: <Widget>[
          _secondaryButton(
            tokens,
            label: 'Batal',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          _primaryButton(
            label: 'Import',
            onPressed: () => Navigator.of(ctx).pop(textController.text),
          ),
        ],
      );
    },
  );
  textController.dispose();
  return raw;
}

/// Shows exported `.excalidrawlib` JSON with a copy action.
Future<void> showExportLibraryDialog(BuildContext context, String jsonText) =>
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final tokens = MiDrawUiTokens.of(ctx);
        return _ExcalidrawDialog(
          title: 'Export .excalidrawlib',
          maxWidth: 480,
          content: Container(
            height: 240,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tokens.surfaceMuted,
              borderRadius: BorderRadius.circular(MiDrawUiTokens.radiusMd),
              border: Border.all(color: tokens.border),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                jsonText,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: tokens.textPrimary,
                ),
              ),
            ),
          ),
          actions: <Widget>[
            _secondaryButton(
              tokens,
              label: 'Salin JSON',
              icon: Icons.copy,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: jsonText));
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
              },
            ),
            _primaryButton(
              label: 'Tutup',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        );
      },
    );
