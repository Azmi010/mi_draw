import 'dart:async';
import 'dart:collection';

import '../model/binary_files.dart';
import '../model/excalidraw_element.dart';
import 'sync_delta.dart';

/// Callback invoked when a [MiDrawChange] batch is emitted.
typedef MiDrawChangeCallback = void Function(MiDrawChange change);

/// Coalesces and throttles [MiDrawElementDelta] emissions so high-frequency
/// interactive gestures (e.g. 60 Hz drags) do not flood sync listeners.
///
/// Rules (matching `docs/sync-delta-spec.md` §6):
/// - Multiple mutations for the same element `id` within a throttle window are
///   coalesced into a single delta carrying the latest version/versionNonce.
/// - `added` followed by `removed` within the same unflushed window cancels
///   out cleanly.
/// - Committed mutations (`isCommitted: true`) flush immediately so peers
///   always observe final state without waiting for the throttle timer.
/// - Remote mutations (`MiDrawChangeSource.remote`) are never echoed outbound.
class MiDrawChangeThrottler {
  /// Creates a [MiDrawChangeThrottler].
  MiDrawChangeThrottler({
    required this.onEmit,
    this.throttle = Duration.zero,
    this.includeSnapshot = false,
    int Function()? clock,
  }) : _clock = clock ?? _defaultClock;

  /// Callback receiving each coalesced [MiDrawChange].
  final MiDrawChangeCallback onEmit;

  /// Minimum interval between uncommitted emissions.
  ///
  /// When [Duration.zero], every uncommitted change emits synchronously.
  Duration throttle;

  /// Whether emitted [MiDrawChange] envelopes include `snapshotElements`.
  bool includeSnapshot;

  final int Function() _clock;
  final LinkedHashMap<String, MiDrawElementDelta> _pendingDeltas =
      LinkedHashMap<String, MiDrawElementDelta>();
  final LinkedHashMap<String, BinaryFileData> _pendingFiles =
      LinkedHashMap<String, BinaryFileData>();
  List<ExcalidrawElement>? _pendingSnapshot;
  MiDrawChangeSource _pendingSource = MiDrawChangeSource.local;
  bool _pendingCommitted = false;
  Timer? _timer;
  int? _lastEmitMs;
  bool _disposed = false;

  /// Whether there are buffered deltas waiting to be flushed.
  bool get hasPending => _pendingDeltas.isNotEmpty || _pendingFiles.isNotEmpty;

  /// Adds element and/or file deltas to the throttler buffer.
  ///
  /// Ignores empty batches and [MiDrawChangeSource.remote] batches (to prevent
  /// echo loops).
  void add({
    required List<MiDrawElementDelta> deltas,
    required MiDrawChangeSource source,
    required bool isCommitted,
    Map<String, BinaryFileData> files = const <String, BinaryFileData>{},
    List<ExcalidrawElement>? snapshotElements,
  }) {
    if (_disposed || source == MiDrawChangeSource.remote) {
      return;
    }
    if (deltas.isEmpty && files.isEmpty) {
      if (isCommitted && hasPending) {
        _pendingCommitted = true;
        if (includeSnapshot && snapshotElements != null) {
          _pendingSnapshot = snapshotElements;
        }
        flush();
      }
      return;
    }

    for (final delta in deltas) {
      _coalesceDelta(delta);
    }
    if (files.isNotEmpty) {
      _pendingFiles.addAll(files);
    }
    _pendingSource = source;
    _pendingCommitted = _pendingCommitted || isCommitted;
    if (includeSnapshot && snapshotElements != null) {
      _pendingSnapshot = snapshotElements;
    }

    if (isCommitted || throttle <= Duration.zero) {
      flush();
      return;
    }

    final nowMs = _clock();
    final throttleMs = throttle.inMilliseconds;
    final lastMs = _lastEmitMs;
    if (lastMs == null || (nowMs - lastMs) >= throttleMs) {
      flush();
      return;
    }

    if (_timer == null) {
      final remainingMs = throttleMs - (nowMs - lastMs);
      final delay = Duration(milliseconds: remainingMs > 0 ? remainingMs : 1);
      _timer = Timer(delay, () {
        _timer = null;
        flush();
      });
    }
  }

  /// Immediately emits all currently buffered deltas, if any.
  void flush() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || !hasPending) {
      _pendingSnapshot = null;
      _pendingCommitted = false;
      return;
    }

    final nowMs = _clock();
    final change = MiDrawChange(
      source: _pendingSource,
      timestamp: nowMs,
      isCommitted: _pendingCommitted,
      deltas: _pendingDeltas.values.toList(growable: false),
      snapshotElements: includeSnapshot ? _pendingSnapshot : null,
      files: _pendingFiles.isEmpty
          ? null
          : Map<String, BinaryFileData>.from(_pendingFiles),
    );

    _pendingDeltas.clear();
    _pendingFiles.clear();
    _pendingSnapshot = null;
    _pendingCommitted = false;
    _lastEmitMs = nowMs;

    onEmit(change);
  }

  /// Clears buffered deltas and cancels any scheduled flush timer without
  /// emitting.
  void reset() {
    _timer?.cancel();
    _timer = null;
    _pendingDeltas.clear();
    _pendingFiles.clear();
    _pendingSnapshot = null;
    _pendingCommitted = false;
    _lastEmitMs = null;
  }

  /// Cancels any scheduled timer and prevents further emissions.
  void dispose() {
    _disposed = true;
    reset();
  }

  void _coalesceDelta(MiDrawElementDelta next) {
    final existing = _pendingDeltas[next.id];
    if (existing == null) {
      _pendingDeltas[next.id] = next;
      return;
    }

    // Coalesce according to sync-delta-spec.md §6:
    switch ((existing.op, next.op)) {
      case (MiDrawElementDeltaOp.added, MiDrawElementDeltaOp.updated):
        _pendingDeltas[next.id] = MiDrawElementDelta.fromElement(
          MiDrawElementDeltaOp.added,
          next.element,
        );
      case (MiDrawElementDeltaOp.added, MiDrawElementDeltaOp.removed):
        _pendingDeltas.remove(next.id);
      case (MiDrawElementDeltaOp.updated, MiDrawElementDeltaOp.removed):
        _pendingDeltas[next.id] = MiDrawElementDelta.fromElement(
          MiDrawElementDeltaOp.removed,
          next.element,
        );
      case (MiDrawElementDeltaOp.removed, MiDrawElementDeltaOp.added):
        _pendingDeltas[next.id] = MiDrawElementDelta.fromElement(
          MiDrawElementDeltaOp.updated,
          next.element,
        );
      case _:
        _pendingDeltas[next.id] = next;
    }
  }

  static int _defaultClock() => DateTime.now().millisecondsSinceEpoch;
}
