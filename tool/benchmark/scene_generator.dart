import 'dart:convert';
import 'dart:math' as math;

/// Element types generated for `mi_draw` benchmark scenes.
enum BenchmarkElementType { rectangle, ellipse, diamond, line }

/// Fill styles generated for `mi_draw` benchmark scenes.
enum BenchmarkFillStyle { hachure, crossHatch, zigzag, solid }

/// Lightweight element descriptor produced by [BenchmarkSceneGenerator].
class BenchmarkElement {
  const BenchmarkElement({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.seed,
    required this.strokeColor,
    required this.backgroundColor,
    required this.fillStyle,
    required this.strokeWidth,
    required this.roughness,
  });

  final String id;
  final BenchmarkElementType type;
  final double x;
  final double y;
  final double width;
  final double height;
  final int seed;
  final String strokeColor;
  final String backgroundColor;
  final BenchmarkFillStyle fillStyle;
  final double strokeWidth;
  final double roughness;

  Map<String, dynamic> toExcalidrawJson() {
    final typeName = type.name;
    final fillName = switch (fillStyle) {
      BenchmarkFillStyle.hachure => 'hachure',
      BenchmarkFillStyle.crossHatch => 'cross-hatch',
      BenchmarkFillStyle.zigzag => 'zigzag',
      BenchmarkFillStyle.solid => 'solid',
    };

    return <String, dynamic>{
      'id': id,
      'type': typeName,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'angle': 0,
      'strokeColor': strokeColor,
      'backgroundColor': backgroundColor,
      'fillStyle': fillName,
      'strokeWidth': strokeWidth,
      'strokeStyle': 'solid',
      'roughness': roughness,
      'opacity': 100,
      'groupIds': const <String>[],
      'frameId': null,
      'roundness': type == BenchmarkElementType.rectangle
          ? const <String, dynamic>{'type': 3}
          : null,
      'seed': seed,
      'version': 1,
      'versionNonce': seed ^ 0x5f3759df,
      'isDeleted': false,
      'boundElements': null,
      'updated': 1700000000000,
      'link': null,
      'locked': false,
      if (type == BenchmarkElementType.line)
        'points': <List<double>>[
          const <double>[0, 0],
          <double>[width, height],
        ],
    };
  }
}

/// Deterministic scene generator for 500- and 2,000-element benchmarks.
class BenchmarkSceneGenerator {
  const BenchmarkSceneGenerator({
    this.worldExtent = 4200,
    this.seedOffset = 1000,
  });

  final double worldExtent;
  final int seedOffset;

  static const List<String> _strokePalette = <String>[
    '#1e1e1e',
    '#e03131',
    '#2f9e44',
    '#1971c2',
    '#f08c00',
  ];

  static const List<String> _bgPalette = <String>[
    'transparent',
    '#ffc9c9',
    '#b2f2bb',
    '#a5d8ff',
    '#ffec99',
  ];

  /// Generates [elementCount] deterministic elements distributed on a grid.
  List<BenchmarkElement> generateElements(int elementCount) {
    final cols = math.sqrt(elementCount).ceil();
    final cellSize = worldExtent / cols;
    final elements = <BenchmarkElement>[];

    for (var i = 0; i < elementCount; i++) {
      final row = i ~/ cols;
      final col = i % cols;
      final type =
          BenchmarkElementType.values[i % BenchmarkElementType.values.length];
      final fillStyle =
          BenchmarkFillStyle.values[i % BenchmarkFillStyle.values.length];
      final jitterX = ((i * 37) % 23).toDouble();
      final jitterY = ((i * 53) % 19).toDouble();

      elements.add(
        BenchmarkElement(
          id: 'bench_$i',
          type: type,
          x: col * cellSize + jitterX,
          y: row * cellSize + jitterY,
          width: 72 + ((i * 13) % 48).toDouble(),
          height: 54 + ((i * 17) % 36).toDouble(),
          seed: seedOffset + i * 7919,
          strokeColor: _strokePalette[i % _strokePalette.length],
          backgroundColor: _bgPalette[i % _bgPalette.length],
          fillStyle: fillStyle,
          strokeWidth: (i % 3 == 0) ? 2 : 1,
          roughness: (i % 4 == 0) ? 2 : 1,
        ),
      );
    }

    return elements;
  }

  /// Generates an Excalidraw v2 JSON document map with [elementCount] elements.
  Map<String, dynamic> generateExcalidrawScene(int elementCount) {
    final elements = generateElements(elementCount);
    return <String, dynamic>{
      'type': 'excalidraw',
      'version': 2,
      'source': 'mi_draw_benchmark',
      'elements': elements.map((e) => e.toExcalidrawJson()).toList(),
      'appState': const <String, dynamic>{
        'gridSize': null,
        'viewBackgroundColor': '#ffffff',
      },
      'files': const <String, dynamic>{},
    };
  }

  /// Serializes an Excalidraw v2 scene with [elementCount] elements to JSON.
  String generateExcalidrawSceneJson(int elementCount) =>
      jsonEncode(generateExcalidrawScene(elementCount));
}
