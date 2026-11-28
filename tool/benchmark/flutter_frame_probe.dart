import 'package:flutter/scheduler.dart';

import 'frame_timer.dart';

/// Captures Flutter [FrameTiming] samples (`build`, `raster`, `total`) for
/// `--profile` device benchmarks (`T1.40`, `T2.33`, `T5.02`).
class FlutterFrameProbe {
  FlutterFrameProbe({this.warmupFrames = 8});

  final int warmupFrames;
  final List<double> _buildMs = <double>[];
  final List<double> _rasterMs = <double>[];
  final List<double> _totalMs = <double>[];
  int _seenFrames = 0;
  bool _attached = false;

  void start() {
    if (_attached) return;
    _seenFrames = 0;
    _buildMs.clear();
    _rasterMs.clear();
    _totalMs.clear();
    _attached = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void stop() {
    if (!_attached) return;
    _attached = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  ({FrameStats build, FrameStats raster, FrameStats total}) summary() => (
    build: FrameStats.fromMillis(_buildMs),
    raster: FrameStats.fromMillis(_rasterMs),
    total: FrameStats.fromMillis(_totalMs),
  );

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      _seenFrames++;
      if (_seenFrames <= warmupFrames) continue;
      _buildMs.add(timing.buildDuration.inMicroseconds / 1000.0);
      _rasterMs.add(timing.rasterDuration.inMicroseconds / 1000.0);
      _totalMs.add(timing.totalSpan.inMicroseconds / 1000.0);
    }
  }
}
