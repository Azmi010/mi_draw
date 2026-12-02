import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';
import 'package:flutter/scheduler.dart';

void main() => runApp(const BenchmarkApp());

class BenchmarkApp extends StatelessWidget {
  const BenchmarkApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(body: Center(child: RenderBenchmark())),
  );
}

class RenderBenchmark extends StatefulWidget {
  const RenderBenchmark({super.key});

  @override
  State<RenderBenchmark> createState() => _RenderBenchmarkState();
}

class _RenderBenchmarkState extends State<RenderBenchmark> {
  static const _phaseDuration = Duration(seconds: 4);
  final _buildMs = <double>[];
  final _rasterMs = <double>[];
  final _totalMs = <double>[];
  int _warmupFrames = 0;
  late final _scene = Scene(elements: List.generate(500, _element));
  final _cache = ShapeCache();
  final Map<String, Map<String, dynamic>> _results = {};
  Timer? _phaseTimer;
  Timer? _repaintTimer;
  String _phase = 'Starting';
  int _phaseIndex = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startPhase(0));
  }

  void _startPhase(int index) {
    if (index == 2) {
      debugPrint('MI_DRAW_BENCHMARK ${jsonEncode(_results)}');
      setState(() => _phase = 'Complete. See device log for results.');
      return;
    }
    _phaseIndex = index;
    _phase = index == 0 ? 'Cold paths' : 'Warm path cache';
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (index == 1) _cache.clear();
      _buildMs.clear();
      _rasterMs.clear();
      _totalMs.clear();
      _warmupFrames = 8;
      SchedulerBinding.instance.addTimingsCallback(_onTimings);
      _repaintTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
        if (mounted) setState(() {});
      });
      _phaseTimer = Timer(_phaseDuration, () {
        SchedulerBinding.instance.removeTimingsCallback(_onTimings);
        _repaintTimer?.cancel();
        _results[_phase] = <String, dynamic>{
          'build': _summary(_buildMs),
          'raster': _summary(_rasterMs),
          'total': _summary(_totalMs),
        };
        _startPhase(index + 1);
      });
    });
  }

  ExcalidrawElement _element(int i) {
    final x = (i % 25) * 120.0;
    final y = (i ~/ 25) * 80.0;
    final common = <String, Object>{
      'id': 'bench_$i',
      'x': x,
      'y': y,
      'width': 72,
      'height': 54,
      'seed': 1000 + i * 7919,
      'strokeColor': '#1e1e1e',
      'backgroundColor': i.isEven ? '#a5d8ff' : 'transparent',
      'roughness': 1,
    };
    return switch (i % 4) {
      0 => ExcalidrawRectangleElement.fromJson(common),
      1 => ExcalidrawEllipseElement.fromJson(common),
      2 => ExcalidrawDiamondElement.fromJson(common),
      _ => ExcalidrawLineElement.fromJson(<String, Object>{
        ...common,
        'points': const <List<double>>[
          <double>[0, 0],
          <double>[72, 54],
        ],
      }),
    };
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      if (_warmupFrames > 0) {
        _warmupFrames--;
        continue;
      }
      _buildMs.add(timing.buildDuration.inMicroseconds / 1000);
      _rasterMs.add(timing.rasterDuration.inMicroseconds / 1000);
      _totalMs.add(timing.totalSpan.inMicroseconds / 1000);
    }
  }

  Map<String, Object> _summary(List<double> values) {
    final sorted = List<double>.of(values)..sort();
    if (sorted.isEmpty) return <String, Object>{'samples': 0};
    return <String, Object>{
      'samples': sorted.length,
      'meanMs': sorted.reduce((a, b) => a + b) / sorted.length,
      'p95Ms': sorted[((sorted.length - 1) * .95).round()],
      'maxMs': sorted.last,
      'over16_67ms': sorted.where((value) => value > 16.67).length,
    };
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(800, 600),
      painter: ScenePainter(
        _scene,
        shapeCache: _phaseIndex == 0 ? ShapeCache(maxEntries: 1) : _cache,
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: ColoredBox(
          color: Colors.white,
          child: Padding(padding: const EdgeInsets.all(8), child: Text(_phase)),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    _repaintTimer?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }
}
