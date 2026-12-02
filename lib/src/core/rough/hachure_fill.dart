import 'dart:math' as math;

import '../model/point_2d.dart';

/// A 2D line segment `(start, end)` emitted by [hachureLines].
typedef HachureLine = (Point2D start, Point2D end);

double _jsMathRound(double x) => (x + 0.5).floorToDouble();

void _rotatePoints(
  List<List<double>> points,
  double cx,
  double cy,
  double degrees,
) {
  if (points.isEmpty) {
    return;
  }
  final angle = (math.pi / 180) * degrees;
  final cos = math.cos(angle);
  final sin = math.sin(angle);
  for (final p in points) {
    final x = p[0];
    final y = p[1];
    p[0] = ((x - cx) * cos) - ((y - cy) * sin) + cx;
    p[1] = ((x - cx) * sin) + ((y - cy) * cos) + cy;
  }
}

bool _areSamePoints(List<double> p1, List<double> p2) =>
    p1[0] == p2[0] && p1[1] == p2[1];

class _EdgeEntry {
  _EdgeEntry({
    required this.ymin,
    required this.ymax,
    required this.x,
    required this.islope,
  });

  final double ymin;
  final double ymax;
  double x;
  final double islope;
}

class _ActiveEdgeEntry {
  const _ActiveEdgeEntry({required this.edge});

  final _EdgeEntry edge;
}

/// Computes scanline hachure fill segments for [polygons], matching
/// `hachure-fill` (`roughjs@4.6.4`).
List<HachureLine> hachureLines(
  List<List<Point2D>> polygons,
  double hachureGap,
  double hachureAngle, [
  double hachureStepOffset = 1,
]) {
  final angle = hachureAngle;
  final gap = math.max(hachureGap, 0.1);
  final polygonList = <List<List<double>>>[
    for (final poly in polygons)
      [for (final pt in poly) [pt.x, pt.y]],
  ];

  if (angle != 0) {
    for (final polygon in polygonList) {
      _rotatePoints(polygon, 0, 0, angle);
    }
  }
  final rawLines = _straightHachureLines(
    polygonList,
    gap,
    hachureStepOffset,
  );
  if (angle != 0) {
    final linePoints = <List<double>>[
      for (final line in rawLines) ...line,
    ];
    _rotatePoints(linePoints, 0, 0, -angle);
  }
  return [
    for (final line in rawLines)
      (Point2D(line[0][0], line[0][1]), Point2D(line[1][0], line[1][1])),
  ];
}

List<List<List<double>>> _straightHachureLines(
  List<List<List<double>>> polygons,
  double gap,
  double hachureStepOffset,
) {
  final vertexArray = <List<List<double>>>[];
  for (final polygon in polygons) {
    final vertices = [
      for (final p in polygon) [p[0], p[1]],
    ];
    if (vertices.isNotEmpty && !_areSamePoints(vertices.first, vertices.last)) {
      vertices.add([vertices[0][0], vertices[0][1]]);
    }
    if (vertices.length > 2) {
      vertexArray.add(vertices);
    }
  }

  final lines = <List<List<double>>>[];
  final safeGap = math.max(gap, 0.1);

  final edges = <_EdgeEntry>[];
  for (final vertices in vertexArray) {
    for (var i = 0; i < vertices.length - 1; i++) {
      final p1 = vertices[i];
      final p2 = vertices[i + 1];
      if (p1[1] != p2[1]) {
        final ymin = math.min(p1[1], p2[1]);
        edges.add(
          _EdgeEntry(
            ymin: ymin,
            ymax: math.max(p1[1], p2[1]),
            x: ymin == p1[1] ? p1[0] : p2[0],
            islope: (p2[0] - p1[0]) / (p2[1] - p1[1]),
          ),
        );
      }
    }
  }

  edges.sort((e1, e2) {
    if (e1.ymin < e2.ymin) {
      return -1;
    }
    if (e1.ymin > e2.ymin) {
      return 1;
    }
    if (e1.x < e2.x) {
      return -1;
    }
    if (e1.x > e2.x) {
      return 1;
    }
    if (e1.ymax == e2.ymax) {
      return 0;
    }
    return e1.ymax < e2.ymax ? -1 : 1;
  });

  if (edges.isEmpty) {
    return lines;
  }

  var activeEdges = <_ActiveEdgeEntry>[];
  var y = edges[0].ymin;
  var iteration = 0;

  while (activeEdges.isNotEmpty || edges.isNotEmpty) {
    if (edges.isNotEmpty) {
      var ix = -1;
      for (var i = 0; i < edges.length; i++) {
        if (edges[i].ymin > y) {
          break;
        }
        ix = i;
      }
      if (ix >= 0) {
        final removed = edges.sublist(0, ix + 1);
        edges.removeRange(0, ix + 1);
        for (final edge in removed) {
          activeEdges.add(_ActiveEdgeEntry(edge: edge));
        }
      }
    }

    activeEdges = activeEdges.where((ae) => ae.edge.ymax > y).toList();
    activeEdges.sort((ae1, ae2) {
      if (ae1.edge.x == ae2.edge.x) {
        return 0;
      }
      return ae1.edge.x < ae2.edge.x ? -1 : 1;
    });

    if ((hachureStepOffset != 1) || (iteration % safeGap == 0)) {
      if (activeEdges.length > 1) {
        for (var i = 0; i < activeEdges.length; i += 2) {
          final nexti = i + 1;
          if (nexti >= activeEdges.length) {
            break;
          }
          final ce = activeEdges[i].edge;
          final ne = activeEdges[nexti].edge;
          lines.add([
            [_jsMathRound(ce.x), y],
            [_jsMathRound(ne.x), y],
          ]);
        }
      }
    }

    y += hachureStepOffset;
    for (final ae in activeEdges) {
      ae.edge.x = ae.edge.x + (hachureStepOffset * ae.edge.islope);
    }
    iteration++;
  }
  return lines;
}
