/// Frame budget for 60 fps in milliseconds.
const double kSixtyFpsBudgetMs = 1000 / 60;

/// Summary statistics for a series of frame or operation durations (in ms).
class FrameStats {
  const FrameStats({
    required this.sampleCount,
    required this.minMs,
    required this.meanMs,
    required this.p50Ms,
    required this.p95Ms,
    required this.p99Ms,
    required this.maxMs,
    required this.overBudgetCount,
    required this.budgetMs,
  });

  /// Computes [FrameStats] from duration samples in milliseconds.
  factory FrameStats.fromMillis(
    List<double> samplesMs, {
    double budgetMs = kSixtyFpsBudgetMs,
  }) {
    if (samplesMs.isEmpty) {
      return FrameStats(
        sampleCount: 0,
        minMs: 0,
        meanMs: 0,
        p50Ms: 0,
        p95Ms: 0,
        p99Ms: 0,
        maxMs: 0,
        overBudgetCount: 0,
        budgetMs: budgetMs,
      );
    }

    final sorted = List<double>.from(samplesMs)..sort();
    final sum = sorted.fold<double>(0, (acc, v) => acc + v);
    final over = sorted.where((v) => v > budgetMs).length;

    return FrameStats(
      sampleCount: sorted.length,
      minMs: sorted.first,
      meanMs: sum / sorted.length,
      p50Ms: _percentile(sorted, 0.50),
      p95Ms: _percentile(sorted, 0.95),
      p99Ms: _percentile(sorted, 0.99),
      maxMs: sorted.last,
      overBudgetCount: over,
      budgetMs: budgetMs,
    );
  }

  final int sampleCount;
  final double minMs;
  final double meanMs;
  final double p50Ms;
  final double p95Ms;
  final double p99Ms;
  final double maxMs;
  final int overBudgetCount;
  final double budgetMs;

  double get overBudgetPercent =>
      sampleCount == 0 ? 0 : (overBudgetCount * 100) / sampleCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sampleCount': sampleCount,
    'minMs': _round3(minMs),
    'meanMs': _round3(meanMs),
    'p50Ms': _round3(p50Ms),
    'p95Ms': _round3(p95Ms),
    'p99Ms': _round3(p99Ms),
    'maxMs': _round3(maxMs),
    'overBudgetCount': overBudgetCount,
    'overBudgetPercent': _round2(overBudgetPercent),
    'budgetMs': _round2(budgetMs),
  };

  static double _percentile(List<double> sorted, double q) {
    if (sorted.length == 1) return sorted.first;
    final index = ((sorted.length - 1) * q).round();
    return sorted[index.clamp(0, sorted.length - 1)];
  }

  static double _round2(double v) => (v * 100).roundToDouble() / 100;
  static double _round3(double v) => (v * 1000).roundToDouble() / 1000;
}
