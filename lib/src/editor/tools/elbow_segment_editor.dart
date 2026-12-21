import 'package:material_ui/material_ui.dart';

import '../../core/arrow/elbow_segments.dart';
import '../../core/geometry/viewport.dart';
import '../../core/model/linear_elements.dart';

/// Paints midpoint handles and fixed-segment highlights for an orthogonal elbow
/// [arrow] in scene space (matching Excalidraw's `interactiveScene.ts`).
///
/// Free segments show an outlined white circle; manually pinned
/// `fixedSegments` show a thicker purple highlight along the segment and a
/// filled diamond/square midpoint handle.
void paintElbowSegmentHandles(
  Canvas canvas,
  ExcalidrawArrowElement arrow,
  SceneViewport viewport, {
  int? activeSegmentIndex,
  Color accentColor = const Color(0xff6965db),
}) {
  final handles = getElbowSegmentHandles(arrow);
  if (handles.isEmpty) {
    return;
  }

  final zoom = viewport.zoom > 0 ? viewport.zoom : 1.0;
  final fixedLinePaint = Paint()
    ..color = accentColor.withValues(alpha: 0.45)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5.0 / zoom
    ..strokeCap = StrokeCap.round;
  final handleFillFree = Paint()
    ..color = const Color(0xffffffff)
    ..style = PaintingStyle.fill;
  final handleFillFixed = Paint()
    ..color = accentColor
    ..style = PaintingStyle.fill;
  final handleStroke = Paint()
    ..color = accentColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5 / zoom;

  final baseRadius = 5.0 / zoom;
  final activeRadius = 6.5 / zoom;

  for (final handle in handles) {
    final isActive = handle.segmentIndex == activeSegmentIndex;
    final radius = isActive ? activeRadius : baseRadius;

    if (handle.isFixed) {
      canvas.drawLine(
        Offset(handle.start.x, handle.start.y),
        Offset(handle.end.x, handle.end.y),
        fixedLinePaint,
      );
      final rect = Rect.fromCenter(
        center: Offset(handle.midpoint.x, handle.midpoint.y),
        width: radius * 2,
        height: radius * 2,
      );
      canvas
        ..drawRect(rect, handleFillFixed)
        ..drawRect(rect, handleStroke);
    } else {
      final center = Offset(handle.midpoint.x, handle.midpoint.y);
      canvas
        ..drawCircle(center, radius, handleFillFree)
        ..drawCircle(center, radius, handleStroke);
    }
  }
}

/// Widget overlay displaying midpoint handles for a selected elbow [arrow].
class ElbowSegmentOverlay extends StatelessWidget {
  /// Creates an [ElbowSegmentOverlay].
  const ElbowSegmentOverlay({
    required this.arrow,
    required this.viewport,
    this.activeSegmentIndex,
    super.key,
  });

  /// The selected elbow arrow whose segments are displayed.
  final ExcalidrawArrowElement arrow;

  /// Current canvas viewport transform.
  final SceneViewport viewport;

  /// Optional 1-based segment index currently being hovered or dragged.
  final int? activeSegmentIndex;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: _ElbowSegmentPainter(
        arrow: arrow,
        viewport: viewport,
        activeSegmentIndex: activeSegmentIndex,
      ),
    ),
  );
}

class _ElbowSegmentPainter extends CustomPainter {
  _ElbowSegmentPainter({
    required this.arrow,
    required this.viewport,
    this.activeSegmentIndex,
  });

  final ExcalidrawArrowElement arrow;
  final SceneViewport viewport;
  final int? activeSegmentIndex;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(viewport.zoom)
      ..translate(viewport.scrollX, viewport.scrollY);
    paintElbowSegmentHandles(
      canvas,
      arrow,
      viewport,
      activeSegmentIndex: activeSegmentIndex,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ElbowSegmentPainter oldDelegate) =>
      arrow != oldDelegate.arrow ||
      viewport != oldDelegate.viewport ||
      activeSegmentIndex != oldDelegate.activeSegmentIndex;
}
