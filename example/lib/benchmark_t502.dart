import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() => runApp(const T502BenchmarkApp());

class T502BenchmarkApp extends StatelessWidget {
  const T502BenchmarkApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(body: SafeArea(child: T502EditorBenchmark())),
  );
}

class T502EditorBenchmark extends StatefulWidget {
  const T502EditorBenchmark({super.key});

  @override
  State<T502EditorBenchmark> createState() => _T502EditorBenchmarkState();
}

class _T502EditorBenchmarkState extends State<T502EditorBenchmark> {
  static const int _warmupFrames = 8;
  static const int _measureFrames = 90;
  static const int _elementCount = 2000;

  late final MiDrawController _controller = MiDrawController(
    initialScene: Scene(
      elements: List<ExcalidrawElement>.generate(_elementCount, _make),
    ),
  );

  final List<double> _buildMs = <double>[];
  final List<double> _rasterMs = <double>[];
  final List<double> _totalMs = <double>[];

  Timer? _frameTimer;
  int _seenFrames = 0;
  int _step = 0;
  bool _running = false;
  String _phase = 'cold_sweep';
  Map<String, dynamic>? _coldReport;
  Map<String, dynamic>? _warmReport;
  String _status = 'Initializing T5.02 2,000-element MiDrawCanvas benchmark...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startBenchmark());
  }

  @override
  void dispose() {
    _stopTimers();
    _controller.dispose();
    super.dispose();
  }

  void _stopTimers() {
    _frameTimer?.cancel();
    _frameTimer = null;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  void _startBenchmark() {
    _coldReport = null;
    _warmReport = null;
    _controller.shapeCache.clear();
    _runPhase('cold_sweep');
  }

  void _runPhase(String phase) {
    if (_running) return;
    _stopTimers();
    _phase = phase;
    _controller.resetViewport();
    _buildMs.clear();
    _rasterMs.clear();
    _totalMs.clear();
    _seenFrames = 0;
    _step = 0;
    _running = true;
    setState(() {
      _status =
          'Running $phase ($_elementCount elements, $_warmupFrames warmup + $_measureFrames frames)...';
    });

    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _frameTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || !_running) return;
      _step++;
      final t = _step * 0.08;
      final zoom = 0.85 + 0.30 * math.sin(t * 0.7);
      final scrollX = -(_step * 24.0) % 4200.0;
      final scrollY = -(_step * 15.0) % 2400.0;
      _controller.viewportController.setViewport(
        _controller.viewport.copyWith(
          scrollX: scrollX,
          scrollY: scrollY,
          zoom: zoom,
        ),
      );
      if (_totalMs.length >= _measureFrames) {
        _finishPhase();
      }
    });
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!_running) return;
    for (final timing in timings) {
      _seenFrames++;
      if (_seenFrames <= _warmupFrames) continue;
      if (_totalMs.length >= _measureFrames) break;
      _buildMs.add(timing.buildDuration.inMicroseconds / 1000.0);
      _rasterMs.add(timing.rasterDuration.inMicroseconds / 1000.0);
      _totalMs.add(timing.totalSpan.inMicroseconds / 1000.0);
    }
  }

  void _finishPhase() {
    if (!_running) return;
    _stopTimers();
    _running = false;
    final report = <String, dynamic>{
      'benchmark': 'T5.02_MiDrawCanvas_2000_elements_$_phase',
      'elements': _controller.scene.elements.length,
      'cacheEntries': _controller.shapeCache.length,
      'build': _summarize(_buildMs),
      'raster': _summarize(_rasterMs),
      'total': _summarize(_totalMs),
    };
    debugPrint('MI_DRAW_T502_BENCHMARK ${jsonEncode(report)}');
    if (_phase == 'cold_sweep') {
      _coldReport = report;
      _runPhase('warm_sweep');
      return;
    }
    _warmReport = report;
    if (mounted) {
      setState(() {
        _status = 'Complete ($_elementCount elements cold & warm pan/zoom)';
      });
    }
  }

  Map<String, dynamic> _summarize(List<double> values) {
    if (values.isEmpty) return <String, dynamic>{'samples': 0};
    final sorted = List<double>.of(values)..sort();
    final sum = sorted.reduce((a, b) => a + b);
    final over = sorted.where((v) => v > 16.67).length;
    return <String, dynamic>{
      'samples': sorted.length,
      'minMs': _round3(sorted.first),
      'meanMs': _round3(sum / sorted.length),
      'p50Ms': _round3(_percentile(sorted, 0.50)),
      'p95Ms': _round3(_percentile(sorted, 0.95)),
      'maxMs': _round3(sorted.last),
      'over16_67ms': over,
      'overBudgetPercent': _round3(over * 100.0 / sorted.length),
    };
  }

  double _percentile(List<double> sorted, double q) =>
      sorted[((sorted.length - 1) * q).round()];

  double _round3(double value) => (value * 1000).roundToDouble() / 1000;

  static ExcalidrawElement _make(int i) {
    final col = i % 50;
    final row = i ~/ 50;
    final x = col * 120.0;
    final y = row * 90.0;
    final seed = 1000 + i * 7919;
    final common = <String, Object?>{
      'id': 't502_$i',
      'x': x,
      'y': y,
      'width': 84.0,
      'height': 56.0,
      'seed': seed,
      'strokeColor': '#1e1e1e',
      'backgroundColor': i.isEven ? '#a5d8ff' : 'transparent',
      'fillStyle': i % 3 == 0 ? 'hachure' : 'solid',
      'roughness': 1.0,
      'index': 'a${i.toRadixString(36).padLeft(4, '0')}',
    };
    return switch (i % 5) {
      0 => ExcalidrawRectangleElement.fromJson(common),
      1 => ExcalidrawEllipseElement.fromJson(common),
      2 => ExcalidrawDiamondElement.fromJson(common),
      3 => ExcalidrawArrowElement.fromJson(<String, Object?>{
        ...common,
        'points': const <List<double>>[
          <double>[0, 0],
          <double>[84, 56],
        ],
        'endArrowhead': 'triangle',
      }),
      _ => ExcalidrawLineElement.fromJson(<String, Object?>{
        ...common,
        'points': const <List<double>>[
          <double>[0, 0],
          <double>[84, 28],
          <double>[42, 56],
        ],
      }),
    };
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: <Widget>[
      MiDrawCanvas(
        controller: _controller,
        config: const MiDrawConfig(showZoomControls: true),
      ),
      Positioned(
        top: 12,
        left: 12,
        right: 12,
        child: Card(
          color: Colors.white.withValues(alpha: 0.92),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _status,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (!_running)
                      TextButton(
                        onPressed: _startBenchmark,
                        child: const Text('Run Again'),
                      ),
                  ],
                ),
                if (_coldReport != null && _warmReport != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final jsonText = const JsonEncoder.withIndent('  ')
                          .convert(<String, Object?>{
                            'cold': _coldReport,
                            'warm': _warmReport,
                          });
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: jsonText),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('JSON benchmark disalin!'),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy, size: 16),
                              label: const Text('Copy JSON'),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  MediaQuery.sizeOf(context).height * 0.55,
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                jsonText,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
