import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('mi_draw shape rendering')),
      body: Center(
        child: Stack(
          children: [
            CustomPaint(
              size: Size(360, 300),
              painter: ShapePainter(<ExcalidrawElement>[
                ExcalidrawRectangleElement(
                  id: 'rectangle',
                  x: 20,
                  y: 30,
                  width: 90,
                  height: 70,
                  seed: 10,
                  backgroundColor: '#f8d775',
                ),
                ExcalidrawEllipseElement(
                  id: 'ellipse',
                  x: 135,
                  y: 30,
                  width: 90,
                  height: 70,
                  seed: 20,
                  backgroundColor: '#b5e3d8',
                ),
                ExcalidrawDiamondElement(
                  id: 'diamond',
                  x: 250,
                  y: 30,
                  width: 90,
                  height: 70,
                  seed: 30,
                  backgroundColor: '#f2b9c4',
                ),
              ]),
            ),
            CustomPaint(
              size: Size(360, 300),
              painter: LinearPainter(<ExcalidrawLinearElement>[
                ExcalidrawLineElement(
                  id: 'line',
                  x: 35,
                  y: 155,
                  points: const [Point2D(0, 0), Point2D(90, 0)],
                  seed: 40,
                ),
                ExcalidrawArrowElement(
                  id: 'arrow',
                  x: 190,
                  y: 155,
                  points: const [Point2D(0, 0), Point2D(90, 0)],
                  endArrowhead: Arrowhead.triangle,
                  seed: 50,
                  strokeColor: '#6b55c5',
                ),
              ]),
            ),
            CustomPaint(
              size: Size(360, 300),
              painter: FreeDrawPainter(<ExcalidrawFreedrawElement>[
                ExcalidrawFreedrawElement(
                  id: 'freedraw',
                  x: 100,
                  y: 225,
                  points: const [
                    Point2D(0, 10),
                    Point2D(20, 0),
                    Point2D(40, 13),
                    Point2D(60, 5),
                  ],
                  strokeColor: '#ec6a73',
                  strokeWidth: 2,
                  seed: 60,
                ),
              ]),
            ),
            CustomPaint(
              size: const Size(360, 300),
              painter: ExcalidrawTextPainter(<ExcalidrawTextElement>[
                ExcalidrawTextElement(
                  id: 'text-demo',
                  text: 'Teks mi_draw\nbaris kedua',
                  x: 25,
                  y: 180,
                  width: 260,
                  height: 58,
                  fontSize: 20,
                  fontFamily: 6,
                  textAlign: TextAlign.center,
                  verticalAlign: VerticalAlign.middle,
                  lineHeight: 1.35,
                  angle: 0.08,
                  strokeColor: '#1e1e1e',
                ),
              ]),
            ),
            CustomPaint(
              size: const Size(360, 300),
              painter: ExcalidrawImagePainter(
                <ExcalidrawImageElement>[
                  ExcalidrawImageElement(
                    id: 'image-demo',
                    fileId: 'image-demo',
                    status: ImageStatus.saved,
                    x: 296,
                    y: 188,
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
                  ),
                ],
                BinaryFiles(<String, BinaryFileData>{
                  'image-demo': BinaryFileData(
                    id: 'image-demo',
                    mimeType: 'image/svg+xml',
                    dataURL: 'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIzMiIgaGVpZ2h0PSIzMiI+PGNpcmNsZSBjeD0iMTYiIGN5PSIxNiIgcj0iMTQiIGZpbGw9IiM0ZGFiZjciLz48L3N2Zz4=',
                  ),
                }),
              ),
            ),
            CustomPaint(
              size: const Size(360, 400),
              painter: ScenePainter(
                Scene(
                  elements: <ExcalidrawElement>[
                    ExcalidrawEllipseElement(
                      id: 'z-top',
                      x: 70,
                      y: 330,
                      width: 80,
                      height: 55,
                      angle: 0.4,
                      opacity: 60,
                      roughness: 0,
                      backgroundColor: '#ff6b6b',
                      strokeColor: '#ff6b6b',
                      index: 'a1',
                    ),
                    ExcalidrawRectangleElement(
                      id: 'z-bottom',
                      x: 25,
                      y: 325,
                      width: 115,
                      height: 70,
                      roughness: 0,
                      backgroundColor: '#4dabf7',
                      strokeColor: '#4dabf7',
                      roundness: Roundness(type: 2, value: 0.25),
                      index: 'a0',
                    ),
                  ],
                ),
              ),
            ),
            const Positioned(
              top: 305,
              left: 8,
              child: Text('Opacity, rotasi, roundness, dan z-order'),
            ),
            Positioned(
              top: 275,
              left: 8,
              child: Row(
                children: [
                  Text('Nunito', style: excalidrawFontStyle(6)),
                  const SizedBox(width: 12),
                  Text('Lilita One', style: excalidrawFontStyle(7)),
                  const SizedBox(width: 12),
                  Text('Comic Shanns', style: excalidrawFontStyle(8)),
                  const SizedBox(width: 12),
                  Text('Fallback', style: excalidrawFontStyle(5)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
