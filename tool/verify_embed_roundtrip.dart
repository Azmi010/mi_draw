import 'dart:convert';
import 'dart:io';

import 'package:mi_draw/src/core/serialization/scene_embed.dart';

/// Manual verification helper for T5.01 (real Excalidraw PNG/SVG round-trip).
///
/// Usage:
///   dart run tool/verify_embed_roundtrip.dart export `<out_dir>`
///   dart run tool/verify_embed_roundtrip.dart inspect `<file.excalidraw.png|svg>`
void main(List<String> args) {
  if (args.isEmpty) {
    _printUsage();
    exitCode = 64;
    return;
  }

  switch (args.first) {
    case 'export':
      final outDir = Directory(args.length > 1 ? args[1] : 'build/t501_check');
      _exportSamples(outDir);
    case 'inspect':
      if (args.length < 2) {
        stderr.writeln('Error: missing input file path.');
        _printUsage();
        exitCode = 64;
        return;
      }
      _inspectFile(File(args[1]));
    default:
      _printUsage();
      exitCode = 64;
  }
}

void _printUsage() {
  stdout.writeln(
    'Usage:\n'
    '  dart run tool/verify_embed_roundtrip.dart export [out_dir]\n'
    '  dart run tool/verify_embed_roundtrip.dart inspect <file.png|file.svg>',
  );
}

void _exportSamples(Directory outDir) {
  outDir.createSync(recursive: true);

  final sampleScene = <String, Object?>{
    'type': 'excalidraw',
    'version': 2,
    'source': 'mi_draw',
    'elements': <Map<String, Object?>>[
      <String, Object?>{
        'id': 't501-rect',
        'type': 'rectangle',
        'x': 20,
        'y': 20,
        'width': 260,
        'height': 100,
        'angle': 0,
        'strokeColor': '#1971c2',
        'backgroundColor': '#a5d8ff',
        'fillStyle': 'hachure',
        'strokeWidth': 2,
        'strokeStyle': 'solid',
        'roughness': 1,
        'opacity': 100,
        'groupIds': <String>[],
        'frameId': null,
        'roundness': <String, Object?>{'type': 3},
        'seed': 101,
        'version': 1,
        'versionNonce': 202,
        'isDeleted': false,
        'boundElements': null,
        'updated': 1700000000000,
        'link': null,
        'locked': false,
      },
      <String, Object?>{
        'id': 't501-text',
        'type': 'text',
        'x': 30,
        'y': 55,
        'width': 240,
        'height': 30,
        'angle': 0,
        'strokeColor': '#1e1e1e',
        'backgroundColor': 'transparent',
        'fillStyle': 'solid',
        'strokeWidth': 2,
        'strokeStyle': 'solid',
        'roughness': 1,
        'opacity': 100,
        'groupIds': <String>[],
        'frameId': null,
        'roundness': null,
        'seed': 303,
        'version': 1,
        'versionNonce': 404,
        'isDeleted': false,
        'boundElements': null,
        'updated': 1700000000000,
        'link': null,
        'locked': false,
        'text': 'mi_draw T5.01 🚀',
        'fontSize': 20,
        'fontFamily': 1,
        'textAlign': 'center',
        'verticalAlign': 'middle',
        'containerId': null,
        'originalText': 'mi_draw T5.01 🚀',
        'autoResize': true,
        'lineHeight': 1.25,
      },
    ],
    'appState': <String, Object?>{'viewBackgroundColor': '#ffffff'},
    'files': <String, Object?>{},
  };

  final sceneJson = jsonEncode(sampleScene);

  // Sample SVG with embedded metadata (v2 compressed)
  final metadata = buildExcalidrawSvgMetadata(sceneJson);
  final svg =
      '<svg version="1.1" xmlns="http://www.w3.org/2000/svg" '
      'viewBox="0 0 300 140" width="300" height="140">'
      '<!-- svg-source:excalidraw -->\n'
      '$metadata\n'
      '<rect x="0" y="0" width="300" height="140" fill="#ffffff"/>'
      '<rect x="20" y="20" width="260" height="100" rx="8" '
      'fill="#a5d8ff" stroke="#1971c2" stroke-width="2"/>'
      '<text x="150" y="75" text-anchor="middle" font-size="20" '
      'fill="#1e1e1e">mi_draw T5.01 🚀</text>'
      '</svg>';
  final svgFile = File('${outDir.path}/sample_midraw.excalidraw.svg')
    ..writeAsStringSync(svg);

  // Sample PNG (1x1 minimal carrier + real Excalidraw tEXt chunk)
  final minimalPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );
  final embeddedPng = embedSceneInPngBytes(minimalPng, sceneJson);
  final pngFile = File('${outDir.path}/sample_midraw.excalidraw.png')
    ..writeAsBytesSync(embeddedPng);

  stdout
    ..writeln('Generated samples:')
    ..writeln('  SVG: ${svgFile.path}')
    ..writeln('  PNG: ${pngFile.path}')
    ..writeln('Drag & drop both files into https://excalidraw.com to verify.');
}

void _inspectFile(File file) {
  if (!file.existsSync()) {
    stderr.writeln('File not found: ${file.path}');
    exitCode = 1;
    return;
  }

  final lower = file.path.toLowerCase();
  final String? extracted;
  if (lower.endsWith('.svg')) {
    extracted = extractSceneJsonFromSvg(file.readAsStringSync());
  } else if (lower.endsWith('.png')) {
    extracted = extractSceneJsonFromPngBytes(file.readAsBytesSync());
  } else {
    stderr.writeln(
      'Unsupported extension (expected .svg or .png): ${file.path}',
    );
    exitCode = 64;
    return;
  }

  if (extracted == null) {
    stderr.writeln('FAIL: no embedded Excalidraw scene found in ${file.path}');
    exitCode = 2;
    return;
  }

  final decoded = jsonDecode(extracted) as Map<String, Object?>;
  final elements = decoded['elements'] as List<Object?>? ?? const <Object?>[];
  final files =
      decoded['files'] as Map<String, Object?>? ?? const <String, Object?>{};
  final types = <String, int>{};
  for (final item in elements) {
    if (item is Map<String, Object?>) {
      final type = item['type']?.toString() ?? 'unknown';
      types[type] = (types[type] ?? 0) + 1;
    }
  }

  stdout
    ..writeln('OK: embedded scene decoded from ${file.path}')
    ..writeln('  version : ${decoded['version']}')
    ..writeln('  source  : ${decoded['source']}')
    ..writeln('  elements: ${elements.length} $types')
    ..writeln('  files   : ${files.length}');
}
