import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/oracle_reader.dart';

void main() {
  test('OracleScene parses valid oracle JSON structure', () {
    final scene = OracleScene.fromJson({
      'oracleVersion': 1,
      'excalidrawVersion': '0.18.1',
      'sourceFile': 'inline.excalidraw',
      'svgFile': 'inline.svg',
      'pngFile': 'inline.png',
      'sceneBounds': [0, 0, 100, 50],
      'elementCount': 1,
      'nonDeletedCount': 1,
      'elements': [
        {
          'id': 'r1',
          'type': 'rectangle',
          'isDeleted': false,
          'seed': 42,
          'version': 1,
          'x': 0,
          'y': 0,
          'width': 100,
          'height': 50,
          'angle': 0,
          'absoluteCoords': [0, 0, 100, 50, 50, 25],
          'bounds': [0, 0, 100, 50],
          'drawables': [
            {
              'shape': 'path',
              'sets': [
                {
                  'type': 'path',
                  'ops': [
                    {
                      'op': 'move',
                      'data': [0.0, 0.0],
                    },
                    {
                      'op': 'bcurveTo',
                      'data': [10.0, 0.0, 90.0, 0.0, 100.0, 0.0],
                    },
                  ],
                  'svgPathExact': 'M0 0 C10 0, 90 0, 100 0',
                  'svgPathRounded': 'M0 0 C10 0, 90 0, 100 0',
                },
              ],
            },
          ],
        },
      ],
    });

    expect(scene.excalidrawVersion, '0.18.1');
    expect(scene.elements, hasLength(1));
    expect(scene.elements.first.drawables.first.sets.first.ops, hasLength(2));
  });

  test('Reads generated oracle smoke output (JSON, SVG, PNG)', () {
    final outDir = Directory('tool/oracle/smoke/out');
    final indexFile = File('${outDir.path}/index.json');
    if (!indexFile.existsSync()) {
      markTestSkipped(
        'Oracle smoke output not generated; run node tool/oracle/oracle.mjs --input tool/oracle/smoke --out tool/oracle/smoke/out',
      );
      return;
    }

    final index =
        jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
    expect(index['excalidrawVersion'], '0.18.1');

    final files = index['files'] as List<dynamic>;
    expect(files, isNotEmpty);

    final firstEntry = files.first as Map<String, dynamic>;
    final oracleFile = File('${outDir.path}/${firstEntry['oracleJson']}');
    final scene = OracleScene.fromFile(oracleFile);

    expect(scene.excalidrawVersion, '0.18.1');
    expect(scene.elementCount, 7);
    expect(scene.nonDeletedCount, 6);
    expect(scene.sceneBounds, hasLength(4));

    final rect = scene.elements.firstWhere((e) => e.id == 'rect-1');
    expect(rect.bounds, [100.0, 80.0, 260.0, 170.0]);
    expect(rect.absoluteCoords, [100.0, 80.0, 260.0, 170.0, 180.0, 125.0]);
    expect(rect.drawables, isNotEmpty);
    expect(rect.drawables.first.sets.length, greaterThanOrEqualTo(2));

    final arrow = scene.elements.firstWhere((e) => e.id == 'arrow-1');
    expect(arrow.drawables.length, greaterThanOrEqualTo(2));

    final freedraw = scene.elements.firstWhere((e) => e.id == 'freedraw-1');
    expect(freedraw.freehand, isNotNull);
    expect(freedraw.freehand!.outline, isNotEmpty);
    expect(freedraw.freehand!.svgPath, startsWith('M '));

    final text = scene.elements.firstWhere((e) => e.id == 'text-1');
    expect(text.textInfo?['text'], 'Hello mi_draw');

    final deleted = scene.elements.firstWhere((e) => e.id == 'deleted-1');
    expect(deleted.isDeleted, isTrue);
    expect(deleted.drawables, isEmpty);

    final svg = scene.readSvg(outDir);
    expect(svg, isNotNull);
    expect(svg, contains('<svg'));
    expect(svg, contains('data-id="rect-1"'));

    final png = scene.readPngBytes(outDir);
    expect(png, isNotNull);
    // PNG magic header: 89 50 4E 47 0D 0A 1A 0A
    expect(png!.sublist(0, 8), [
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);
  });

  test('Reads all corpus oracle outputs in test/fixtures/oracle', () {
    final outDir = Directory('test/fixtures/oracle');
    final indexFile = File('${outDir.path}/index.json');
    if (!indexFile.existsSync()) {
      markTestSkipped(
        'Corpus oracle output not generated; run node tool/oracle/oracle.mjs',
      );
      return;
    }

    final index =
        jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
    expect(index['excalidrawVersion'], '0.18.1');

    final files = index['files'] as List<dynamic>;
    expect(files.length, greaterThanOrEqualTo(30));

    for (final entry in files) {
      final item = entry as Map<String, dynamic>;
      final oracleFile = File('${outDir.path}/${item['oracleJson']}');
      final scene = OracleScene.fromFile(oracleFile);
      expect(scene.excalidrawVersion, '0.18.1');
      expect(scene.sceneBounds, hasLength(4));

      final svg = scene.readSvg(outDir);
      expect(svg, isNotNull);
      expect(svg, contains('<svg'));

      final png = scene.readPngBytes(outDir);
      expect(png, isNotNull);
      expect(png!.sublist(0, 8), [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]);
    }
  });
}
