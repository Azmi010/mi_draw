import 'dart:convert';
import 'dart:io';

import 'frame_timer.dart';
import 'scene_generator.dart';

/// Runs the pure-Dart VM baseline benchmark for 500- and 2,000-element scenes
/// (generation, JSON round-trip, and viewport culling scan) and prints JSON.
void main(List<String> args) {
  const generator = BenchmarkSceneGenerator();
  final results = <String, dynamic>{
    'timestamp': DateTime.now().toUtc().toIso8601String(),
    'dartVersion': Platform.version.split(' ').first,
    'operatingSystem': Platform.operatingSystem,
    'scenarios': <Map<String, dynamic>>[
      _benchmarkScene(generator, 500),
      _benchmarkScene(generator, 2000),
    ],
  };

  stdout.writeln(const JsonEncoder.withIndent('  ').convert(results));
}

Map<String, dynamic> _benchmarkScene(
  BenchmarkSceneGenerator generator,
  int elementCount,
) {
  // Warmup
  generator.generateElements(elementCount);

  final genWatch = Stopwatch()..start();
  final sceneMap = generator.generateExcalidrawScene(elementCount);
  final jsonStr = jsonEncode(sceneMap);
  genWatch.stop();

  final decodeWatch = Stopwatch()..start();
  final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
  decodeWatch.stop();

  final elements = generator.generateElements(elementCount);
  final cullSamplesMs = <double>[];
  var lastVisibleCount = 0;

  for (var frame = 0; frame < 90; frame++) {
    final viewLeft = (frame * 25.0) % 3000;
    final viewTop = (frame * 15.0) % 3000;
    final viewRight = viewLeft + 1024;
    final viewBottom = viewTop + 768;

    final frameWatch = Stopwatch()..start();
    var visible = 0;
    for (var i = 0; i < elements.length; i++) {
      final el = elements[i];
      if (el.x + el.width >= viewLeft &&
          el.x <= viewRight &&
          el.y + el.height >= viewTop &&
          el.y <= viewBottom) {
        visible++;
      }
    }
    frameWatch.stop();
    lastVisibleCount = visible;
    cullSamplesMs.add(frameWatch.elapsedMicroseconds / 1000.0);
  }

  final cullStats = FrameStats.fromMillis(cullSamplesMs);

  return <String, dynamic>{
    'elementCount': elementCount,
    'jsonBytes': jsonStr.length,
    'decodedElements': (decoded['elements'] as List<dynamic>).length,
    'generateAndEncodeMs': genWatch.elapsedMicroseconds / 1000.0,
    'jsonDecodeMs': decodeWatch.elapsedMicroseconds / 1000.0,
    'sampleVisibleCount': lastVisibleCount,
    'cullingScanStats': cullStats.toJson(),
  };
}
