import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() => runApp(const MyApp());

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

class _ViewerDemoPageState extends State<ViewerDemoPage> {
  late final Scene _scene;
  final MiDrawViewerController _controller = MiDrawViewerController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _scene = Scene(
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
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('mi_draw viewer'),
      actions: [
        IconButton(
          tooltip: 'Fit to content',
          icon: const Icon(Icons.fit_screen),
          onPressed: () => _controller.fitToContent(_scene),
        ),
        IconButton(
          tooltip: 'Reset viewport',
          icon: const Icon(Icons.center_focus_strong),
          onPressed: _controller.reset,
        ),
      ],
    ),
    body: Stack(
      children: [
        Positioned.fill(
          child: MiDrawViewer(
            scene: _scene,
            controller: _controller,
            onViewportChanged: (_) => setState(() {}),
          ),
        ),
        Positioned(
          left: 12,
          bottom: 12,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(
                'zoom: ${(_controller.viewport.zoom * 100).round()}%  '
                'scroll: (${_controller.viewport.scrollX.toStringAsFixed(0)}, '
                '${_controller.viewport.scrollY.toStringAsFixed(0)})',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
