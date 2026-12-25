import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../core/geometry/viewport.dart';
import '../core/model/point_2d.dart';
import '../core/sync/collaborator.dart';

/// Parses a CSS hex color string (`#RGB`, `#RRGGBB`, or `#AARRGGBB`) into a
/// [Color]. Falls back to [fallback] when parsing fails.
Color parseCollaboratorColor(
  String raw, {
  Color fallback = const Color(0xFF1971C2),
}) {
  final trimmed = raw.trim();
  if (!trimmed.startsWith('#')) {
    return fallback;
  }
  final hex = trimmed.substring(1);
  if (hex.length == 3) {
    final expanded = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
    final value = int.tryParse(expanded, radix: 16);
    return value == null ? fallback : Color(0xFF000000 | value);
  }
  if (hex.length == 6) {
    final value = int.tryParse(hex, radix: 16);
    return value == null ? fallback : Color(0xFF000000 | value);
  }
  if (hex.length == 8) {
    final value = int.tryParse(hex, radix: 16);
    return value == null ? fallback : Color(value);
  }
  return fallback;
}

/// Returns a high-contrast foreground color (white or dark slate) for text
/// rendered on top of [background].
Color collaboratorLabelForeground(Color background) =>
    background.computeLuminance() > 0.55
    ? const Color(0xFF1E1E1E)
    : const Color(0xFFFFFFFF);

/// Paints the overlay layer containing remote participant cursors, name badges,
/// and laser pointer trails (`T4.09`).
class CollaboratorOverlayPainter extends CustomPainter {
  /// Creates a [CollaboratorOverlayPainter].
  const CollaboratorOverlayPainter({
    required this.collaborators,
    required this.viewport,
  });

  /// External list of remote collaborator presence states.
  final List<MiDrawCollaborator> collaborators;

  /// Active viewport used to map scene coordinates to screen coordinates.
  final SceneViewport viewport;

  @override
  void paint(Canvas canvas, Size size) {
    for (final collaborator in collaborators) {
      if (!collaborator.hasVisibleOverlay) {
        continue;
      }
      final color = parseCollaboratorColor(collaborator.color);
      if (collaborator.isLaserActive && collaborator.laserTrail.isNotEmpty) {
        _paintLaserTrail(canvas, collaborator.laserTrail, color);
      }
      final pointer = collaborator.pointer;
      if (pointer != null) {
        final screenPos = _toOffset(viewport.sceneToViewport(pointer));
        if (collaborator.isLaserActive) {
          _paintLaserDot(canvas, screenPos, color);
        } else {
          _paintCursor(canvas, screenPos, color, collaborator.isButtonDown);
        }
        _paintNameBadge(canvas, screenPos, collaborator.name, color);
      }
    }
  }

  void _paintLaserTrail(Canvas canvas, List<Point2D> trail, Color color) {
    final points = trail
        .map((p) => _toOffset(viewport.sceneToViewport(p)))
        .toList(growable: false);

    if (points.length == 1) {
      _paintLaserDot(canvas, points.single, color);
      return;
    }

    final segmentCount = points.length - 1;
    for (var i = 0; i < segmentCount; i++) {
      final t = (i + 1) / segmentCount;
      final start = points[i];
      final end = points[i + 1];

      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.25 * t)
        ..strokeWidth = 6.0 + 4.0 * t
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(start, end, glowPaint);

      final corePaint = Paint()
        ..color = color.withValues(alpha: 0.35 + 0.65 * t)
        ..strokeWidth = 2.0 + 2.5 * t
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(start, end, corePaint);
    }
  }

  void _paintLaserDot(Canvas canvas, Offset center, Color color) {
    canvas
      ..drawCircle(center, 10, Paint()..color = color.withValues(alpha: 0.28))
      ..drawCircle(center, 5, Paint()..color = color)
      ..drawCircle(center, 2, Paint()..color = const Color(0xFFFFFFFF));
  }

  void _paintCursor(Canvas canvas, Offset tip, Color color, bool isButtonDown) {
    if (isButtonDown) {
      canvas.drawCircle(
        tip,
        10,
        Paint()
          ..color = color.withValues(alpha: 0.32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    final cursorPath = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + 4, tip.dy + 17)
      ..lineTo(tip.dx + 8.5, tip.dy + 12)
      ..lineTo(tip.dx + 14.5, tip.dy + 10.5)
      ..close();

    canvas
      ..drawPath(
        cursorPath,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(
        cursorPath,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill,
      );
  }

  void _paintNameBadge(Canvas canvas, Offset tip, String rawName, Color color) {
    final label = rawName.trim();
    if (label.isEmpty) {
      return;
    }

    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: collaboratorLabelForeground(color),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    const horizontalPadding = 6.0;
    const verticalPadding = 3.0;
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        tip.dx + 14,
        tip.dy + 14,
        textPainter.width + horizontalPadding * 2,
        textPainter.height + verticalPadding * 2,
      ),
      const Radius.circular(6),
    );

    canvas
      ..drawRRect(
        badgeRect,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill,
      )
      ..drawRRect(
        badgeRect,
        Paint()
          ..color = const Color(0x33FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75,
      );

    textPainter.paint(
      canvas,
      Offset(
        badgeRect.left + horizontalPadding,
        badgeRect.top + verticalPadding,
      ),
    );
  }

  Offset _toOffset(Point2D p) => Offset(p.x, p.y);

  @override
  bool shouldRepaint(covariant CollaboratorOverlayPainter oldDelegate) {
    if (viewport != oldDelegate.viewport) {
      return true;
    }
    if (collaborators.length != oldDelegate.collaborators.length) {
      return true;
    }
    for (var i = 0; i < collaborators.length; i++) {
      if (collaborators[i] != oldDelegate.collaborators[i]) {
        return true;
      }
    }
    return false;
  }
}
