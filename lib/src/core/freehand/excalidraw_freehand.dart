import 'dart:math' as math;

import '../model/point_2d.dart';
import '../model/special_elements.dart';
import 'perfect_freehand.dart';

final RegExp _toFixedPrecision = RegExp(
  r'(\s?[A-Z]?,?-?[0-9]*\.[0-9]{0,2})(([0-9]|e|-)*)',
);

/// Computes the `perfect-freehand` outline polygon for an
/// [ExcalidrawFreedrawElement], matching Excalidraw `v0.18.1`
/// (`getFreeDrawSvgPath`).
List<Point2D> getFreeDrawOutline(ExcalidrawFreedrawElement element) {
  final points = element.points;
  final pressures = element.pressures;
  final simulatePressure = element.simulatePressure;

  final inputPoints = simulatePressure
      ? <FreehandInputPoint>[
          for (final p in points) FreehandInputPoint(p.x, p.y),
        ]
      : points.isNotEmpty
      ? <FreehandInputPoint>[
          for (var i = 0; i < points.length; i++)
            FreehandInputPoint(
              points[i].x,
              points[i].y,
              i < pressures.length ? pressures[i] : null,
            ),
        ]
      : const <FreehandInputPoint>[FreehandInputPoint(0, 0, 0.5)];

  return getStroke(
    inputPoints,
    FreehandOptions(
      simulatePressure: simulatePressure,
      size: element.strokeWidth * 4.25,
      thinning: 0.6,
      easing: (t) => math.sin((t * math.pi) / 2),
      last: element.lastCommittedPoint != null,
    ),
  );
}

String _fmtNum(double v) =>
    v.truncateToDouble() == v && v.abs() < 1e15
        ? v.toInt().toString()
        : v.toString();

/// Serializes a freehand [outline] polygon into Excalidraw's quadratic SVG
/// path string (2-decimal fixed precision).
String getFreeDrawSvgPath(List<Point2D> outline) {
  if (outline.isEmpty) {
    return '';
  }
  final maxIdx = outline.length - 1;
  final parts = <String>[
    'M',
    '${_fmtNum(outline[0].x)},${_fmtNum(outline[0].y)}',
    'Q',
  ];
  for (var i = 0; i < outline.length; i++) {
    final pt = outline[i];
    if (i == maxIdx) {
      final mx = (pt.x + outline[0].x) / 2;
      final my = (pt.y + outline[0].y) / 2;
      parts.addAll(<String>[
        '${_fmtNum(pt.x)},${_fmtNum(pt.y)}',
        '${_fmtNum(mx)},${_fmtNum(my)}',
        'L',
        '${_fmtNum(outline[0].x)},${_fmtNum(outline[0].y)}',
        'Z',
      ]);
    } else {
      final next = outline[i + 1];
      final mx = (pt.x + next.x) / 2;
      final my = (pt.y + next.y) / 2;
      parts.addAll(<String>[
        '${_fmtNum(pt.x)},${_fmtNum(pt.y)}',
        '${_fmtNum(mx)},${_fmtNum(my)}',
      ]);
    }
  }
  return parts
      .join(' ')
      .replaceAllMapped(_toFixedPrecision, (m) => m.group(1)!);
}
