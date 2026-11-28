import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../tool/benchmark/frame_timer.dart';
import '../tool/benchmark/scene_generator.dart';

void main() {
  group('Benchmark harness', () {
    test('generates deterministic 500 and 2,000 element scenes', () {
      const generator = BenchmarkSceneGenerator();

      final elements500 = generator.generateElements(500);
      final elements500Again = generator.generateElements(500);
      expect(elements500, hasLength(500));
      expect(elements500.first.seed, elements500Again.first.seed);
      expect(elements500.last.x, elements500Again.last.x);

      final sceneJson = generator.generateExcalidrawSceneJson(2000);
      final decoded = jsonDecode(sceneJson) as Map<String, dynamic>;
      expect(decoded['type'], 'excalidraw');
      expect(decoded['version'], 2);
      expect(decoded['elements'] as List<dynamic>, hasLength(2000));
    });

    test('computes FrameStats percentiles and over-budget percentage', () {
      final stats = FrameStats.fromMillis(const <double>[
        4,
        8,
        12,
        16,
        20,
      ], budgetMs: 16.67);

      expect(stats.sampleCount, 5);
      expect(stats.minMs, 4);
      expect(stats.maxMs, 20);
      expect(stats.meanMs, 12);
      expect(stats.p50Ms, 12);
      expect(stats.p95Ms, 20);
      expect(stats.overBudgetCount, 1);
      expect(stats.overBudgetPercent, 20);

      final empty = FrameStats.fromMillis(const <double>[]);
      expect(empty.sampleCount, 0);
      expect(empty.overBudgetPercent, 0);
    });
  });
}
