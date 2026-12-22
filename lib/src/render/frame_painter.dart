import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/frame/frames.dart';
import '../core/model/special_elements.dart';

/// Paints an [ExcalidrawFrameElement] border and top-left name label.
class FramePainter {
  const FramePainter._();

  /// Paints [frame] onto [canvas] in scene coordinates.
  static void paintElement(
    Canvas canvas,
    ExcalidrawFrameElement frame, {
    double zoom = 1.0,
    bool isDark = false,
  }) {
    if (frame.isDeleted || frame.width == 0 || frame.height == 0) {
      return;
    }
    final rect = Rect.fromLTWH(frame.x, frame.y, frame.width, frame.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(frameBorderRadius),
    );
    final effectiveZoom = zoom > 0 ? zoom : 1.0;

    final strokeColor = _parseFrameColor(
      frame.strokeColor,
      fallback: isDark ? const Color(0xff777777) : const Color(0xffbbbbbb),
    );
    final fillColor = frame.backgroundColor == 'transparent'
        ? null
        : _parseFrameColor(frame.backgroundColor);

    canvas.save();
    if (frame.angle != 0) {
      final center = rect.center;
      canvas
        ..translate(center.dx, center.dy)
        ..rotate(frame.angle)
        ..translate(-center.dx, -center.dy);
    }

    if (fillColor != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = fillColor
          ..style = PaintingStyle.fill,
      );
    }

    final borderPaint = Paint()
      ..color = strokeColor.withValues(alpha: (frame.opacity / 100).clamp(0, 1))
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          (frame.strokeWidth > 0 ? frame.strokeWidth : 2.0) /
          math.max(effectiveZoom, 0.5);
    canvas.drawRRect(rrect, borderPaint);

    // Draw frame name label immediately above the top-left corner.
    final label = getFrameDisplayName(frame);
    final labelColor =
        (isDark ? const Color(0xffb8b8b8) : const Color(0xff8c8c8c)).withValues(
          alpha: (frame.opacity / 100).clamp(0, 1),
        );
    final scaledFontSize = (frameLabelFontSize / effectiveZoom).clamp(
      frameLabelFontSize * 0.6,
      frameLabelFontSize * 2.5,
    );
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: labelColor,
          fontSize: scaledFontSize,
          fontWeight: FontWeight.w500,
          height: 1.2,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(frame.width.abs(), 48));

    textPainter.paint(
      canvas,
      Offset(
        frame.x,
        frame.y - textPainter.height - frameLabelVerticalGap / effectiveZoom,
      ),
    );
    textPainter.dispose();

    canvas.restore();
  }

  /// Applies the clip region for [frame] onto [canvas].
  ///
  /// Callers must pair this with `canvas.save()` before and `canvas.restore()`
  /// after painting the child element.
  static void clipCanvasToFrame(Canvas canvas, ExcalidrawFrameElement frame) {
    final rect = Rect.fromLTWH(frame.x, frame.y, frame.width, frame.height);
    if (frame.angle != 0) {
      final center = rect.center;
      canvas
        ..translate(center.dx, center.dy)
        ..rotate(frame.angle)
        ..translate(-center.dx, -center.dy)
        ..clipRRect(
          RRect.fromRectAndRadius(
            rect,
            const Radius.circular(frameBorderRadius),
          ),
        )
        ..translate(center.dx, center.dy)
        ..rotate(-frame.angle)
        ..translate(-center.dx, -center.dy);
    } else {
      canvas.clipRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(frameBorderRadius)),
      );
    }
  }
}

Color _parseFrameColor(
  String value, {
  Color fallback = const Color(0xffbbbbbb),
}) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed == 'transparent') {
    return fallback;
  }
  var hex = trimmed.startsWith('#') ? trimmed.substring(1) : trimmed;
  if (hex.length == 3) {
    hex = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
  }
  if (hex.length != 6 && hex.length != 8) {
    return fallback;
  }
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) {
    return fallback;
  }
  return Color(hex.length == 6 ? 0xff000000 | parsed : parsed);
}
