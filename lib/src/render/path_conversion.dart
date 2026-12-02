import 'dart:ui' as ui;

import '../core/rough/rough_types.dart';
import '../core/rough/svg_path_parser.dart';

/// Converts rough.js operations into a Flutter [ui.Path].
ui.Path opSetToPath(OpSet set) {
  final path = ui.Path();
  for (final op in set.ops) {
    final data = op.data;
    switch (op.op) {
      case OpType.move:
        path.moveTo(data[0], data[1]);
      case OpType.lineTo:
        path.lineTo(data[0], data[1]);
      case OpType.bcurveTo:
        path.cubicTo(data[0], data[1], data[2], data[3], data[4], data[5]);
    }
  }
  return path;
}

/// Converts every operation set in [drawable] to a separate [ui.Path].
List<ui.Path> drawableToPaths(Drawable drawable) =>
    drawable.sets.map(opSetToPath).toList(growable: false);

/// Parses supported SVG path data and converts it to a [ui.Path].
ui.Path svgPathToPath(String data) {
  final segments = normalizeSvgPath(absolutizeSvgPath(parseSvgPath(data)));
  final path = ui.Path();
  for (final segment in segments) {
    final values = segment.data;
    switch (segment.key) {
      case 'M':
        path.moveTo(values[0], values[1]);
      case 'L':
        path.lineTo(values[0], values[1]);
      case 'C':
        path.cubicTo(
          values[0],
          values[1],
          values[2],
          values[3],
          values[4],
          values[5],
        );
      case 'Z':
        path.close();
    }
  }
  return path;
}
