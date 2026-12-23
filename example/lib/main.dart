import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() => runApp(const MyApp());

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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ganti nama frame'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        hintText: 'Nama frame',
      ),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Simpan'),
      ),
    ],
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const MaterialApp(home: ViewerDemoPage());
}

class ViewerDemoPage extends StatefulWidget {
  const ViewerDemoPage({super.key});

  @override
  State<ViewerDemoPage> createState() => _ViewerDemoPageState();
}

enum _ExportFormat { png, svg, json }

class _ViewerDemoPageState extends State<ViewerDemoPage> {
  late final MiDrawController _controller;
  final GlobalKey<MiDrawCanvasState> _canvasKey =
      GlobalKey<MiDrawCanvasState>();
  CanvasInteractionPhase _phase = CanvasInteractionPhase.idle;
  int? _multiPointCount;
  bool _showColorPanel = false;
  bool _showLibraryPanel = false;

  @override
  void initState() {
    super.initState();
    _controller = MiDrawController(initialScene: _buildShowcaseScene());
    _controller.loadLibrary(_buildSampleLibrary());
    _controller.setTool(MiDrawTool.hand);
    _controller.addListener(_onControllerChanged);
    _controller.viewportController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.viewportController.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<MiDrawPickedImage?> _pickImage() async {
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
      builder: (ctx) => AlertDialog(
        title: const Text('Sisipkan Gambar'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Pilih gambar contoh atau tempel Data URL:',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => Navigator.of(ctx).pop(
                        MiDrawPickedImage(
                          mimeType: 'image/svg+xml',
                          bytes: Uint8List.fromList(utf8.encode(sampleSvg)),
                        ),
                      ),
                      child: const Text('Contoh SVG'),
                    ),
                    FilledButton.tonal(
                      onPressed: () => Navigator.of(ctx).pop(
                        const MiDrawPickedImage(
                          mimeType: 'image/png',
                          dataUrl: 'data:image/png;base64,$samplePngBase64',
                          width: 120,
                          height: 120,
                        ),
                      ),
                      child: const Text('Contoh PNG'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'data:image/png;base64,...',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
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
            child: const Text('Sisipkan'),
          ),
        ],
      ),
    );
    urlController.dispose();
    return choice;
  }

  Future<void> _showOpenDialog() async {
    final textController = TextEditingController();
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buka .excalidraw'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Pilih contoh scene atau tempel JSON .excalidraw:',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop('sample:showcase'),
                      child: const Text('Showcase'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          Navigator.of(ctx).pop('sample:flowchart'),
                      child: const Text('Flowchart'),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop('sample:dark'),
                      child: const Text('Dark + Grid'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: textController,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '{"type": "excalidraw", "version": 2, ...}',
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () async {
                      final data = await Clipboard.getData(
                        Clipboard.kTextPlain,
                      );
                      if (data?.text != null) {
                        textController.text = data!.text!;
                      }
                    },
                    icon: const Icon(Icons.paste, size: 16),
                    label: const Text('Tempel dari Clipboard'),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop('json:${textController.text}'),
            child: const Text('Muat JSON'),
          ),
        ],
      ),
    );
    textController.dispose();

    if (!mounted || action == null) return;
    if (action == 'sample:showcase') {
      _controller.loadScene(_buildShowcaseScene());
    } else if (action == 'sample:flowchart') {
      _controller.loadScene(_buildFlowchartSample());
      _controller.fitToContent();
    } else if (action == 'sample:dark') {
      _controller.loadScene(_buildDarkThemeSample());
      _controller.fitToContent();
    } else if (action.startsWith('json:')) {
      final raw = action.substring(5).trim();
      if (raw.isEmpty) return;
      try {
        _controller.loadFromJson(raw);
        _controller.fitToContent();
      } on Object catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('JSON tidak valid: $e')));
      }
    }
  }

  Future<void> _handleExport(_ExportFormat format) async {
    switch (format) {
      case _ExportFormat.png:
        final bytes = await _controller.exportPng(scale: 2, background: true);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Export PNG (${bytes.length} bytes)'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 360),
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Tutup'),
              ),
            ],
          ),
        );
      case _ExportFormat.svg:
        final svg = _controller.exportSvg();
        if (!mounted) return;
        await _showTextExportDialog(
          title: 'Export SVG (${svg.length} chars)',
          content: svg,
        );
      case _ExportFormat.json:
        final jsonStr = _controller.toJson();
        if (!mounted) return;
        await _showTextExportDialog(
          title: 'Export .excalidraw (${jsonStr.length} chars)',
          content: jsonStr,
        );
    }
  }

  Future<void> _showTextExportDialog({
    required String title,
    required String content,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 440,
          height: 280,
          child: SingleChildScrollView(
            child: SelectableText(
              content,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: content));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Disalin ke clipboard')),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Salin'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportLibraryDialog() async {
    final textController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import .excalidrawlib'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: textController,
            maxLines: 8,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Tempel JSON .excalidrawlib (v1 atau v2)',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textController.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (raw == null || raw.trim().isEmpty || !mounted) return;
    try {
      final count = _controller.loadLibraryFromJsonString(raw, merge: true);
      messenger.showSnackBar(
        SnackBar(content: Text('Berhasil import $count item library.')),
      );
    } on FormatException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Format library tidak valid: ${e.message}')),
      );
    }
  }

  Future<void> _showExportLibraryDialog() async {
    final jsonText = _controller.exportLibraryJson(pretty: true);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export .excalidrawlib'),
        content: SizedBox(
          width: 420,
          child: SelectableText(
            jsonText,
            maxLines: 14,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonText));
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
            },
            child: const Text('Salin JSON'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _controller.scene.elements
        .where((e) => !e.isDeleted)
        .length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('mi_draw editor'),
        actions: [
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(Icons.undo),
            onPressed: _controller.canUndo ? _controller.undo : null,
          ),
          IconButton(
            tooltip: 'Redo',
            icon: const Icon(Icons.redo),
            onPressed: _controller.canRedo ? _controller.redo : null,
          ),
          IconButton(
            tooltip: _showLibraryPanel ? 'Tutup Library' : 'Buka Library',
            icon: Icon(
              _showLibraryPanel
                  ? Icons.collections_bookmark
                  : Icons.collections_bookmark_outlined,
            ),
            onPressed: () {
              setState(() => _showLibraryPanel = !_showLibraryPanel);
            },
          ),
          IconButton(
            tooltip: _controller.appState.gridModeEnabled
                ? 'Matikan Grid & Snap'
                : 'Aktifkan Grid & Snap',
            icon: Icon(
              _controller.appState.gridModeEnabled
                  ? Icons.grid_on
                  : Icons.grid_off,
            ),
            onPressed: _controller.toggleGridMode,
          ),
          PopupMenuButton<_ExportFormat>(
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share),
            onSelected: _handleExport,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _ExportFormat.png,
                child: Text('Export PNG (2x)'),
              ),
              PopupMenuItem(
                value: _ExportFormat.svg,
                child: Text('Export SVG'),
              ),
              PopupMenuItem(
                value: _ExportFormat.json,
                child: Text('Export .excalidraw JSON'),
              ),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: 'Menu lainnya',
            onSelected: (value) async {
              switch (value) {
                case 'theme':
                  final next =
                      _controller.appState.theme == ExcalidrawTheme.dark
                      ? ExcalidrawTheme.light
                      : ExcalidrawTheme.dark;
                  _controller.setTheme(next);
                case 'open':
                  await _showOpenDialog();
                case 'fit':
                  _controller.fitToContent();
                case 'reset':
                  _controller.resetViewport();
                case 'paste':
                  final messenger = ScaffoldMessenger.of(context);
                  final pasted =
                      await _canvasKey.currentState?.pasteFromClipboard() ??
                      const <ExcalidrawElement>[];
                  if (mounted && pasted.isEmpty) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Clipboard tidak berisi elemen Excalidraw.',
                        ),
                      ),
                    );
                  }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'theme',
                child: Text(
                  _controller.appState.theme == ExcalidrawTheme.dark
                      ? 'Tema Terang'
                      : 'Tema Gelap',
                ),
              ),
              const PopupMenuItem(
                value: 'open',
                child: Text('Buka .excalidraw'),
              ),
              const PopupMenuItem(value: 'fit', child: Text('Fit to content')),
              const PopupMenuItem(
                value: 'reset',
                child: Text('Reset viewport'),
              ),
              PopupMenuItem(
                value: 'paste',
                enabled: !_controller.viewModeEnabled,
                child: const Text('Tempel (Paste)'),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: MiDrawCanvas(
              key: _canvasKey,
              controller: _controller,
              autofocus: true,
              onPhaseChanged: (phase) {
                if (mounted && _phase != phase) {
                  setState(() => _phase = phase);
                }
              },
              onMultiPointChanged: (count) {
                if (mounted && _multiPointCount != count) {
                  setState(() => _multiPointCount = count);
                }
              },
              onPickImage: _pickImage,
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Center(
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ToolButton(
                          tooltip: 'Hand (Pan)',
                          icon: Icons.pan_tool_outlined,
                          selected: _controller.activeTool == MiDrawTool.hand,
                          onPressed: () => _controller.setTool(MiDrawTool.hand),
                        ),
                        _ToolButton(
                          tooltip: 'Selection',
                          icon: Icons.near_me_outlined,
                          selected:
                              _controller.activeTool == MiDrawTool.selection,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.selection),
                        ),
                        _ToolButton(
                          tooltip: 'Rectangle',
                          icon: Icons.crop_square,
                          selected:
                              _controller.activeTool == MiDrawTool.rectangle,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.rectangle),
                        ),
                        _ToolButton(
                          tooltip: 'Ellipse',
                          icon: Icons.circle_outlined,
                          selected:
                              _controller.activeTool == MiDrawTool.ellipse,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.ellipse),
                        ),
                        _ToolButton(
                          tooltip: 'Diamond',
                          icon: Icons.diamond_outlined,
                          selected:
                              _controller.activeTool == MiDrawTool.diamond,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.diamond),
                        ),
                        IconButton(
                          tooltip: 'Frame (F)',
                          icon: const Icon(Icons.crop_free, size: 20),
                          isSelected:
                              _controller.activeTool == MiDrawTool.frame,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.frame),
                        ),
                        _ToolButton(
                          tooltip: 'Line',
                          icon: Icons.horizontal_rule,
                          selected: _controller.activeTool == MiDrawTool.line,
                          onPressed: () => _controller.setTool(MiDrawTool.line),
                        ),
                        _ToolButton(
                          tooltip: 'Arrow',
                          icon: Icons.arrow_right_alt,
                          selected: _controller.activeTool == MiDrawTool.arrow,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.arrow),
                        ),
                        _ToolButton(
                          tooltip: 'Freedraw',
                          icon: Icons.draw_outlined,
                          selected:
                              _controller.activeTool == MiDrawTool.freedraw,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.freedraw),
                        ),
                        _ToolButton(
                          tooltip: 'Text',
                          icon: Icons.title,
                          selected: _controller.activeTool == MiDrawTool.text,
                          onPressed: () => _controller.setTool(MiDrawTool.text),
                        ),
                        _ToolButton(
                          tooltip: 'Image',
                          icon: Icons.image_outlined,
                          selected: _controller.activeTool == MiDrawTool.image,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.image),
                        ),
                        _ToolButton(
                          tooltip: 'Eraser',
                          icon: Icons.cleaning_services_outlined,
                          selected: _controller.activeTool == MiDrawTool.eraser,
                          onPressed: () =>
                              _controller.setTool(MiDrawTool.eraser),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: _controller.isToolLocked
                              ? 'Unlock tool'
                              : 'Lock tool',
                          icon: Icon(
                            _controller.isToolLocked
                                ? Icons.lock
                                : Icons.lock_open,
                            size: 20,
                          ),
                          isSelected: _controller.isToolLocked,
                          onPressed: () => _controller.setToolLocked(
                            locked: !_controller.isToolLocked,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Properti Warna & Gaya',
                          icon: const Icon(Icons.palette_outlined, size: 20),
                          isSelected: _showColorPanel,
                          onPressed: () => setState(
                            () => _showColorPanel = !_showColorPanel,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_showColorPanel)
            Positioned(
              top: 68,
              left: 12,
              bottom: 76,
              child: Align(
                alignment: Alignment.topLeft,
                child: SingleChildScrollView(
                  child: MiDrawStylePanel(
                    controller: _controller,
                    showText: true,
                  ),
                ),
              ),
            ),
          if (_multiPointCount != null)
            Positioned(
              top: 68,
              left: 12,
              right: 12,
              child: Center(
                child: Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(20),
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Multi-titik: $_multiPointCount titik',
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () =>
                              _canvasKey.currentState?.finishDrawing(),
                          icon: const Icon(Icons.check, size: 16),
                          label: const Text('Selesai'),
                        ),
                        IconButton(
                          tooltip: 'Batal',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () =>
                              _canvasKey.currentState?.cancelDrawing(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if ((_controller.hasSelection ||
                  _controller.editingGroupId != null) &&
              !_controller.viewModeEnabled)
            Positioned(
              right: 12,
              bottom: 72,
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.surface,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_controller.selectedElements.length == 1 &&
                        _controller.selectedElements.single
                            is ExcalidrawFrameElement)
                      IconButton(
                        tooltip: 'Ganti nama frame',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () async {
                          final frame =
                              _controller.selectedElements.single
                                  as ExcalidrawFrameElement;
                          final name = await showDialog<String>(
                            context: context,
                            builder: (ctx) => _RenameFrameDialog(
                              initialName: frame.name ?? '',
                            ),
                          );
                          if (name != null && mounted) {
                            _controller.renameFrame(frame.id, name);
                          }
                        },
                      ),
                    if (_controller.canAlignSelection)
                      PopupMenuButton<String>(
                        tooltip: 'Align & Distribute',
                        icon: const Icon(Icons.align_horizontal_left, size: 20),
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onSelected: (value) {
                          switch (value) {
                            case 'left':
                              _controller.alignSelectedElements(
                                ElementAlignment.left,
                              );
                            case 'centerH':
                              _controller.alignSelectedElements(
                                ElementAlignment.centerHorizontal,
                              );
                            case 'right':
                              _controller.alignSelectedElements(
                                ElementAlignment.right,
                              );
                            case 'top':
                              _controller.alignSelectedElements(
                                ElementAlignment.top,
                              );
                            case 'centerV':
                              _controller.alignSelectedElements(
                                ElementAlignment.centerVertical,
                              );
                            case 'bottom':
                              _controller.alignSelectedElements(
                                ElementAlignment.bottom,
                              );
                            case 'distH':
                              _controller.distributeSelectedElements(
                                ElementDistribution.horizontal,
                              );
                            case 'distV':
                              _controller.distributeSelectedElements(
                                ElementDistribution.vertical,
                              );
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'left',
                            child: Text('Rata kiri (Left)'),
                          ),
                          const PopupMenuItem(
                            value: 'centerH',
                            child: Text('Rata tengah H (Center H)'),
                          ),
                          const PopupMenuItem(
                            value: 'right',
                            child: Text('Rata kanan (Right)'),
                          ),
                          const PopupMenuItem(
                            value: 'top',
                            child: Text('Rata atas (Top)'),
                          ),
                          const PopupMenuItem(
                            value: 'centerV',
                            child: Text('Rata tengah V (Center V)'),
                          ),
                          const PopupMenuItem(
                            value: 'bottom',
                            child: Text('Rata bawah (Bottom)'),
                          ),
                          if (_controller.canDistributeSelection) ...const [
                            PopupMenuDivider(),
                            PopupMenuItem(
                              value: 'distH',
                              child: Text('Distribusi horizontal'),
                            ),
                            PopupMenuItem(
                              value: 'distV',
                              child: Text('Distribusi vertikal'),
                            ),
                          ],
                        ],
                      ),
                    if (_controller.canGroupSelection)
                      IconButton(
                        tooltip: 'Group terpilih (Ctrl+G)',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.workspaces_outlined, size: 20),
                        onPressed: _controller.groupSelectedElements,
                      ),
                    if (_controller.canUngroupSelection)
                      IconButton(
                        tooltip: 'Ungroup terpilih (Ctrl+Shift+G)',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.workspaces_filled, size: 20),
                        onPressed: _controller.ungroupSelectedElements,
                      ),
                    if (_controller.editingGroupId != null)
                      IconButton(
                        tooltip: 'Keluar grup',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.exit_to_app, size: 20),
                        onPressed: _controller.exitGroup,
                      ),
                    if (_controller.hasSelection) ...[
                      IconButton(
                        tooltip: _controller.areSelectedElementsLocked
                            ? 'Buka kunci (Unlock)'
                            : 'Kunci elemen (Lock)',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: Icon(
                          _controller.areSelectedElementsLocked
                              ? Icons.lock_open
                              : Icons.lock_outline,
                          size: 20,
                        ),
                        onPressed: _controller.toggleLockSelectedElements,
                      ),
                      if (_controller.selectedElements.length == 1 &&
                          !_controller.selectedElements.single.locked)
                        IconButton(
                          tooltip: 'Atur tautan (Ctrl+K)',
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: const Icon(Icons.link, size: 20),
                          onPressed: () {
                            final el = _controller.selectedElements.single;
                            _canvasKey.currentState?.promptEditLink(el);
                          },
                        ),
                      PopupMenuButton<String>(
                        tooltip: 'Urutan layer (Z-order)',
                        icon: const Icon(Icons.layers_outlined, size: 20),
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onSelected: (value) {
                          switch (value) {
                            case 'front':
                              _controller.bringSelectedToFront();
                            case 'forward':
                              _controller.bringSelectedForward();
                            case 'backward':
                              _controller.sendSelectedBackward();
                            case 'back':
                              _controller.sendSelectedToBack();
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'front',
                            child: Text('Bring to front (Ctrl+])'),
                          ),
                          PopupMenuItem(
                            value: 'forward',
                            child: Text('Bring forward (])'),
                          ),
                          PopupMenuItem(
                            value: 'backward',
                            child: Text('Send backward ([)'),
                          ),
                          PopupMenuItem(
                            value: 'back',
                            child: Text('Send to back (Ctrl+[)'),
                          ),
                        ],
                      ),
                      IconButton(
                        tooltip: 'Salin terpilih (Copy)',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.content_copy, size: 19),
                        onPressed: () {
                          _canvasKey.currentState?.copySelectionToClipboard();
                        },
                      ),
                      IconButton(
                        tooltip: 'Potong terpilih (Cut)',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.content_cut, size: 19),
                        onPressed: () {
                          _canvasKey.currentState?.cutSelectionToClipboard();
                        },
                      ),
                      IconButton(
                        tooltip: 'Duplikat terpilih',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.copy_all_outlined, size: 20),
                        onPressed: _controller.duplicateSelectedElements,
                      ),
                      IconButton(
                        tooltip: 'Hapus terpilih',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: _controller.deleteSelectedElements,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_showLibraryPanel)
            Positioned(
              top: 68,
              right: 12,
              child: MiDrawLibraryPanel(
                controller: _controller,
                onClose: () => setState(() => _showLibraryPanel = false),
                onImportPressed: _showImportLibraryDialog,
                onExportPressed: _showExportLibraryDialog,
              ),
            ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          'tool: ${_controller.activeTool.name}  '
                          'phase: ${_phase.name}  '
                          'zoom: ${(_controller.viewport.zoom * 100).round()}%  '
                          'scroll: (${_controller.viewport.scrollX.toStringAsFixed(0)}, '
                          '${_controller.viewport.scrollY.toStringAsFixed(0)})  '
                          'elements: $activeCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                MiDrawZoomControls(
                  controller: _controller,
                  showFitToContent: false,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    icon: Icon(icon, size: 20),
    isSelected: selected,
    style: selected
        ? IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
          )
        : null,
    onPressed: onPressed,
  );
}

ExcalidrawLibrary _buildSampleLibrary() => ExcalidrawLibrary(
  libraryItems: <ExcalidrawLibraryItem>[
    ExcalidrawLibraryItem(
      id: 'sample-badge',
      name: 'Badge Icon',
      status: LibraryItemStatus.published,
      created: 1700000000000,
      elements: SceneRestore.restoreElements(<Object?>[
        <String, Object?>{
          'id': 'sb-rect',
          'type': 'rectangle',
          'x': 0,
          'y': 0,
          'width': 60,
          'height': 36,
          'strokeColor': '#c92a2a',
          'backgroundColor': '#e64980',
          'fillStyle': 'hachure',
          'strokeWidth': 2,
          'groupIds': <String>['sb-g1'],
          'seed': 141649,
        },
        <String, Object?>{
          'id': 'sb-dot',
          'type': 'ellipse',
          'x': 18,
          'y': 6,
          'width': 24,
          'height': 24,
          'strokeColor': '#ffffff',
          'backgroundColor': '#ffffff',
          'fillStyle': 'solid',
          'strokeWidth': 2,
          'groupIds': <String>['sb-g1'],
          'seed': 141786,
        },
      ]),
    ),
    ExcalidrawLibraryItem(
      id: 'sample-decision',
      name: 'Decision Box',
      status: LibraryItemStatus.published,
      created: 1700000000001,
      elements: SceneRestore.restoreElements(<Object?>[
        <String, Object?>{
          'id': 'sd-dia',
          'type': 'diamond',
          'x': 0,
          'y': 0,
          'width': 96,
          'height': 64,
          'strokeColor': '#1971c2',
          'backgroundColor': '#a5d8ff',
          'fillStyle': 'solid',
          'strokeWidth': 2,
          'seed': 202601,
        },
      ]),
    ),
  ],
);

Scene _buildShowcaseScene() => Scene(
  appState: AppState(gridModeEnabled: true),
  elements: <ExcalidrawElement>[
    ExcalidrawRectangleElement(
      id: 'rectangle',
      x: 20,
      y: 30,
      width: 90,
      height: 70,
      seed: 10,
      backgroundColor: '#f8d775',
      index: 'a0',
    ),
    ExcalidrawEllipseElement(
      id: 'ellipse',
      x: 135,
      y: 30,
      width: 90,
      height: 70,
      seed: 20,
      backgroundColor: '#b5e3d8',
      index: 'a1',
    ),
    ExcalidrawDiamondElement(
      id: 'diamond',
      x: 250,
      y: 30,
      width: 90,
      height: 70,
      seed: 30,
      backgroundColor: '#f2b9c4',
      index: 'a2',
    ),
    ExcalidrawLineElement(
      id: 'line',
      x: 35,
      y: 145,
      points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
      seed: 40,
      index: 'a3',
    ),
    ExcalidrawArrowElement(
      id: 'arrow',
      x: 190,
      y: 145,
      points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
      endArrowhead: Arrowhead.triangle,
      seed: 50,
      strokeColor: '#6b55c5',
      index: 'a4',
    ),
    ExcalidrawTextElement(
      id: 'text-demo',
      text: 'Teks mi_draw\nbaris kedua',
      x: 25,
      y: 175,
      width: 260,
      height: 58,
      fontSize: 20,
      fontFamily: 6,
      textAlign: TextAlign.center,
      verticalAlign: VerticalAlign.middle,
      lineHeight: 1.35,
      angle: 0.08,
      strokeColor: '#1e1e1e',
      index: 'a5',
    ),
    ExcalidrawFreedrawElement(
      id: 'freedraw',
      x: 100,
      y: 250,
      points: const <Point2D>[
        Point2D(0, 10),
        Point2D(20, 0),
        Point2D(40, 13),
        Point2D(60, 5),
      ],
      strokeColor: '#ec6a73',
      strokeWidth: 2,
      seed: 60,
      index: 'a6',
    ),
    ExcalidrawImageElement(
      id: 'image-demo',
      fileId: 'image-demo',
      status: ImageStatus.saved,
      x: 296,
      y: 185,
      width: 48,
      height: 48,
      crop: ImageCrop(
        x: 2,
        y: 2,
        width: 28,
        height: 28,
        naturalWidth: 32,
        naturalHeight: 32,
      ),
      index: 'a7',
    ),
    ExcalidrawRectangleElement(
      id: 'z-bottom',
      x: 25,
      y: 315,
      width: 115,
      height: 70,
      roughness: 0,
      backgroundColor: '#4dabf7',
      strokeColor: '#4dabf7',
      roundness: Roundness(type: 2, value: 0.25),
      index: 'a8',
    ),
    ExcalidrawEllipseElement(
      id: 'z-top',
      x: 70,
      y: 320,
      width: 80,
      height: 55,
      angle: 0.4,
      opacity: 60,
      roughness: 0,
      backgroundColor: '#ff6b6b',
      strokeColor: '#ff6b6b',
      index: 'a9',
    ),
  ],
  files: BinaryFiles(<String, BinaryFileData>{
    'image-demo': BinaryFileData(
      id: 'image-demo',
      mimeType: 'image/svg+xml',
      dataURL: 'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIzMiIgaGVpZ2h0PSIzMiI+PGNpcmNsZSBjeD0iMTYiIGN5PSIxNiIgcj0iMTQiIGZpbGw9IiM0ZGFiZjciLz48L3N2Zz4=',
    ),
  }),
);

Scene _buildFlowchartSample() => Scene(
  elements: <ExcalidrawElement>[
    ExcalidrawRectangleElement(
      id: 'fc-start',
      x: 40,
      y: 40,
      width: 140,
      height: 60,
      backgroundColor: '#b2f2bb',
      fillStyle: FillStyle.hachure,
      roundness: Roundness(type: 3),
      seed: 101,
      index: 'a0',
    ),
    ExcalidrawTextElement(
      id: 'fc-start-lbl',
      text: 'Mulai',
      x: 75,
      y: 57,
      width: 70,
      height: 26,
      fontSize: 20,
      fontFamily: 6,
      textAlign: TextAlign.center,
      index: 'a1',
    ),
    ExcalidrawArrowElement(
      id: 'fc-arr-1',
      x: 180,
      y: 70,
      points: const <Point2D>[Point2D(0, 0), Point2D(70, 0)],
      endArrowhead: Arrowhead.arrow,
      seed: 102,
      index: 'a2',
    ),
    ExcalidrawDiamondElement(
      id: 'fc-cond',
      x: 250,
      y: 25,
      width: 120,
      height: 90,
      backgroundColor: '#ffec99',
      fillStyle: FillStyle.crossHatch,
      seed: 103,
      index: 'a3',
    ),
    ExcalidrawTextElement(
      id: 'fc-cond-lbl',
      text: 'Valid?',
      x: 280,
      y: 57,
      width: 60,
      height: 26,
      fontSize: 18,
      fontFamily: 6,
      textAlign: TextAlign.center,
      index: 'a4',
    ),
  ],
);

Scene _buildDarkThemeSample() => Scene(
  appState: AppState(
    theme: ExcalidrawTheme.dark,
    viewBackgroundColor: '#121212',
    gridModeEnabled: true,
    gridSize: 24,
  ),
  elements: <ExcalidrawElement>[
    ExcalidrawRectangleElement(
      id: 'dk-box',
      x: 40,
      y: 40,
      width: 180,
      height: 100,
      strokeColor: '#e9ecef',
      backgroundColor: '#364fc7',
      fillStyle: FillStyle.zigzag,
      seed: 201,
      index: 'a0',
    ),
    ExcalidrawTextElement(
      id: 'dk-txt',
      text: 'Dark Mode + Grid',
      x: 55,
      y: 77,
      width: 150,
      height: 26,
      fontSize: 18,
      fontFamily: 7,
      strokeColor: '#ffffff',
      textAlign: TextAlign.center,
      index: 'a1',
    ),
  ],
);
