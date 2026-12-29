import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

import 'dialogs.dart';
import 'sample_scenes.dart';

void main() => runApp(const MyApp());

/// Demo application showcasing `mi_draw`'s built-in Excalidraw-style editor
/// configured purely through [MiDrawCanvas] and [MiDrawConfig].
class MyApp extends StatefulWidget {
  /// Creates [MyApp].
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final MiDrawController _controller;
  Brightness _lastBrightness = Brightness.light;

  @override
  void initState() {
    super.initState();
    _controller = MiDrawController(initialScene: buildShowcaseScene())
      ..loadLibrary(buildSampleLibrary())
      ..setTool(MiDrawTool.hand)
      ..addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onThemeChanged)
      ..dispose();
    super.dispose();
  }

  void _onThemeChanged() {
    final next = _controller.appState.theme == ExcalidrawTheme.dark
        ? Brightness.dark
        : Brightness.light;
    if (next != _lastBrightness && mounted) {
      setState(() => _lastBrightness = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = _controller.appState.theme == ExcalidrawTheme.dark
        ? Brightness.dark
        : Brightness.light;

    return MaterialApp(
      title: 'mi_draw',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B56D6),
          brightness: brightness,
        ),
      ),
      home: ViewerDemoPage(controller: _controller),
    );
  }
}

/// Interactive demo workspace using only [MiDrawCanvas] and [MiDrawConfig]
/// — no manual `Stack` or `Positioned` boilerplate required.
class ViewerDemoPage extends StatefulWidget {
  /// Creates a [ViewerDemoPage] bound to [controller].
  const ViewerDemoPage({required this.controller, super.key});

  /// Shared controller owned by [MyApp].
  final MiDrawController controller;

  @override
  State<ViewerDemoPage> createState() => _ViewerDemoPageState();
}

class _ViewerDemoPageState extends State<ViewerDemoPage> {
  MiDrawController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerScene());
  }

  void _centerScene() {
    if (!mounted) return;
    final elements = _controller.scene.activeElements;
    if (elements.isEmpty) return;
    final bounds = getCommonBounds(elements);
    final vp = _controller.viewport;
    final scrollX = vp.width / (2 * vp.zoom) - bounds.center.x;
    final scrollY = vp.height / (2 * vp.zoom) - bounds.center.y;
    _controller.viewportController.setViewport(
      vp.copyWith(scrollX: scrollX, scrollY: scrollY),
    );
  }

  Future<void> _handleOpenScene() async {
    final action = await showOpenSceneDialog(context);
    if (!mounted || action == null) return;

    if (action == 'sample:showcase') {
      _controller.loadScene(buildShowcaseScene());
      _centerScene();
    } else if (action == 'sample:flowchart') {
      _controller
        ..loadScene(buildFlowchartSample())
        ..fitToContent();
    } else if (action == 'sample:dark') {
      _controller
        ..loadScene(buildDarkThemeSample())
        ..fitToContent();
    } else if (action.startsWith('json:')) {
      final raw = action.substring(5).trim();
      if (raw.isEmpty) return;
      try {
        _controller
          ..loadFromJson(raw)
          ..fitToContent();
      } on Object catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('JSON tidak valid: $e')));
      }
    }
  }

  Future<void> _handleExport(MiDrawExportFormat format) async {
    switch (format) {
      case MiDrawExportFormat.png:
        final bytes = await _controller.exportPng(scale: 2, background: true);
        if (!mounted) return;
        await showPngExportDialog(context, bytes);
      case MiDrawExportFormat.svg:
        final svg = _controller.exportSvg();
        if (!mounted) return;
        await showTextExportDialog(
          context,
          title: 'Export SVG (${svg.length} chars)',
          content: svg,
        );
      case MiDrawExportFormat.json:
        final jsonStr = _controller.toJson();
        if (!mounted) return;
        await showTextExportDialog(
          context,
          title: 'Export .excalidraw (${jsonStr.length} chars)',
          content: jsonStr,
        );
    }
  }

  Future<void> _handleImportLibrary() async {
    final messenger = ScaffoldMessenger.of(context);
    final raw = await showImportLibraryDialog(context);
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

  Future<void> _handleExportLibrary() async {
    final jsonText = _controller.exportLibraryJson(pretty: true);
    if (!mounted) return;
    await showExportLibraryDialog(context, jsonText);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _controller.appState.theme == ExcalidrawTheme.dark;

    return Scaffold(
      body: MiDrawCanvas(
        controller: _controller,
        autofocus: true,
        config: MiDrawConfig(
          showMenu: true,
          showToolbar: true,
          showZoomControls: true,
          theme: isDark ? MiDrawTheme.dark : MiDrawTheme.light,
        ),
        onOpenFile: _handleOpenScene,
        onExport: _handleExport,
        onPickImage: () => showInsertImageDialog(context),
        onImportLibrary: _handleImportLibrary,
        onExportLibrary: _handleExportLibrary,
      ),
    );
  }
}
