import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() => runApp(const LocalSyncDemoApp());

/// Standalone app demonstrating two local [MiDrawCanvas] instances syncing in
/// real time without a server (`T4.11`).
class LocalSyncDemoApp extends StatelessWidget {
  /// Creates a [LocalSyncDemoApp].
  const LocalSyncDemoApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'mi_draw — Local Two-Canvas Sync Demo',
    home: LocalSyncDemoPage(),
  );
}

/// Side-by-side two-canvas local sync demo page (`T4.11`).
///
/// Wires Client A and Client B in-memory through `onChange` -> JSON round-trip
/// -> `applyRemoteChange`, including:
/// - Offline queue toggle to simulate a network partition and catch-up sync.
/// - View-only toggle on Client B to demonstrate a live read-only viewer.
/// - Live remote cursor overlays (`MiDrawCollaborator`) between peers.
class LocalSyncDemoPage extends StatefulWidget {
  /// Creates a [LocalSyncDemoPage].
  const LocalSyncDemoPage({super.key});

  @override
  State<LocalSyncDemoPage> createState() => _LocalSyncDemoPageState();
}

class _LocalSyncDemoPageState extends State<LocalSyncDemoPage> {
  late final MiDrawController _clientA;
  late final MiDrawController _clientB;

  final List<MiDrawChange> _pendingForA = <MiDrawChange>[];
  final List<MiDrawChange> _pendingForB = <MiDrawChange>[];

  bool _syncOnline = true;
  bool _clientBViewOnly = false;
  bool _seeding = false;
  int _sentByA = 0;
  int _sentByB = 0;

  MiDrawCollaborator _cursorA = MiDrawCollaborator(
    id: 'client-a',
    name: 'Client A',
    color: '#1971c2',
  );
  MiDrawCollaborator _cursorB = MiDrawCollaborator(
    id: 'client-b',
    name: 'Client B',
    color: '#e03131',
  );

  @override
  void initState() {
    super.initState();
    _clientA = MiDrawController(onChange: _onChangeFromA);
    _clientB = MiDrawController(onChange: _onChangeFromB);
    _seedInitialScene();
  }

  @override
  void dispose() {
    _clientA.dispose();
    _clientB.dispose();
    super.dispose();
  }

  void _seedInitialScene() {
    final rect = ExcalidrawRectangleElement(
      id: 'welcome-rect',
      x: 40,
      y: 40,
      width: 180,
      height: 100,
      strokeColor: '#1971c2',
      backgroundColor: '#d0ebff',
      fillStyle: FillStyle.hachure,
      seed: 42,
      index: 'a0',
    );
    _seeding = true;
    try {
      _clientA.addElement(rect);
    } finally {
      _seeding = false;
    }
  }

  void _onChangeFromA(MiDrawChange change) {
    final wire = MiDrawChange.fromJson(change.toJson());
    if (_seeding) {
      _sentByA += 1;
    } else if (mounted) {
      setState(() => _sentByA += 1);
    }
    if (_syncOnline) {
      scheduleMicrotask(() {
        if (mounted) {
          _clientB.applyRemoteChange(wire);
        }
      });
    } else {
      _pendingForB.add(wire);
    }
  }

  void _onChangeFromB(MiDrawChange change) {
    final wire = MiDrawChange.fromJson(change.toJson());
    if (mounted) {
      setState(() => _sentByB += 1);
    }
    if (_syncOnline) {
      scheduleMicrotask(() {
        if (mounted) {
          _clientA.applyRemoteChange(wire);
        }
      });
    } else {
      _pendingForA.add(wire);
    }
  }

  void _toggleOnline(bool online) {
    setState(() {
      _syncOnline = online;
      if (_syncOnline) {
        for (final delta in _pendingForB) {
          _clientB.applyRemoteChange(delta);
        }
        for (final delta in _pendingForA) {
          _clientA.applyRemoteChange(delta);
        }
        _pendingForA.clear();
        _pendingForB.clear();
        // Final anti-entropy catch-up to guarantee convergence after partition.
        _clientB.applyRemoteElements(_clientA.scene.elements);
        _clientA.applyRemoteElements(_clientB.scene.elements);
      }
    });
  }

  void _updateCursor({required bool isClientA, required Offset localPosition}) {
    final controller = isClientA ? _clientA : _clientB;
    final scenePoint = controller.viewport.viewportToScene(
      Point2D(localPosition.dx, localPosition.dy),
    );
    setState(() {
      if (isClientA) {
        _cursorA = _cursorA.copyWith(pointer: scenePoint);
      } else {
        _cursorB = _cursorB.copyWith(pointer: scenePoint);
      }
    });
  }

  void _clearCursor({required bool isClientA}) {
    setState(() {
      if (isClientA) {
        _cursorA = _cursorA.copyWith(clearPointer: true);
      } else {
        _cursorB = _cursorB.copyWith(clearPointer: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _pendingForA.length + _pendingForB.length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Local Sync Demo (2 Instances, No Server)'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                'A→B: $_sentByA | B→A: $_sentByB'
                '${pendingCount > 0 ? ' (queued: $pendingCount)' : ''}',
              ),
            ),
          ),
          FilterChip(
            label: Text(_syncOnline ? 'Sync ON' : 'Sync PAUSED'),
            selected: _syncOnline,
            onSelected: _toggleOnline,
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('B View-Only'),
            selected: _clientBViewOnly,
            onSelected: (value) => setState(() => _clientBViewOnly = value),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          final panelA = _buildPeerPanel(
            title: 'Client A',
            color: const Color(0xFF1971C2),
            controller: _clientA,
            isClientA: true,
            remoteCursor: _cursorB,
            config: const MiDrawConfig(showZoomControls: true),
          );
          final panelB = _buildPeerPanel(
            title: 'Client B',
            color: const Color(0xFFE03131),
            controller: _clientB,
            isClientA: false,
            remoteCursor: _cursorA,
            config: MiDrawConfig(
              viewMode: _clientBViewOnly,
              showZoomControls: true,
            ),
          );
          return isWide
              ? Row(
                  children: <Widget>[
                    Expanded(child: panelA),
                    const VerticalDivider(width: 2),
                    Expanded(child: panelB),
                  ],
                )
              : Column(
                  children: <Widget>[
                    Expanded(child: panelA),
                    const Divider(height: 2),
                    Expanded(child: panelB),
                  ],
                );
        },
      ),
    );
  }

  Widget _buildPeerPanel({
    required String title,
    required Color color,
    required MiDrawController controller,
    required bool isClientA,
    required MiDrawCollaborator remoteCursor,
    required MiDrawConfig config,
  }) => Column(
    children: <Widget>[
      Container(
        width: double.infinity,
        color: color.withValues(alpha: 0.12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ),
      Expanded(
        child: MouseRegion(
          onHover: (event) => _updateCursor(
            isClientA: isClientA,
            localPosition: event.localPosition,
          ),
          onExit: (_) => _clearCursor(isClientA: isClientA),
          child: MiDrawCanvas(
            controller: controller,
            config: config,
            collaborators: <MiDrawCollaborator>[remoteCursor],
          ),
        ),
      ),
    ],
  );
}
