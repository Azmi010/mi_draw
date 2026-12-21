import 'dart:math' as math;

import '../binding/binding_model.dart';
import '../binding/fixed_point.dart';
import '../binding/target_detection.dart';
import '../geometry/bindable_element_geometry.dart';
import '../geometry/bounds.dart';
import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'heading.dart';
import 'min_heap.dart';

/// Base padding around bound shapes when constructing dynamic elbow AABBs,
/// matching Excalidraw's `BASE_PADDING`.
const double elbowBasePadding = 40;

/// Minimum segment length below which interior elbow segments are collapsed,
/// matching Excalidraw's `DEDUP_TRESHOLD`.
const double elbowDedupThreshold = 1;

const double _maxElbowCoord = 1000000;

class _GridNode {
  _GridNode(this.col, this.row, this.pos);

  final int col;
  final int row;
  final Point2D pos;
  double f = 0;
  double g = 0;
  double h = 0;
  bool closed = false;
  bool visited = false;
  _GridNode? parent;
}

/// Removes interior elbow points that are within [threshold] of their
/// predecessor when the polyline has at least 4 points.
List<Point2D> removeElbowArrowShortSegments(
  List<Point2D> points, {
  double threshold = elbowDedupThreshold,
}) {
  if (points.length < 4) {
    return points;
  }
  return <Point2D>[
    points.first,
    for (var i = 1; i < points.length - 1; i++)
      if (pointDistance(points[i - 1], points[i]) > threshold) points[i],
    points.last,
  ];
}

/// Removes collinear intermediate points from an orthogonal polyline [points],
/// keeping only the start, end, and 90-degree corners.
List<Point2D> getElbowArrowCornerPoints(List<Point2D> points) {
  if (points.length <= 1) {
    return points;
  }
  var prevH =
      (points[0].y - points[1].y).abs() < (points[0].x - points[1].x).abs();
  final corners = <Point2D>[];
  for (var i = 0; i < points.length; i++) {
    if (i == 0 || i == points.length - 1) {
      corners.add(points[i]);
      continue;
    }
    final next = points[i + 1];
    final nextH = (points[i].y - next.y).abs() < (points[i].x - next.x).abs();
    if (prevH == nextH) {
      prevH = nextH;
      continue;
    }
    prevH = nextH;
    corners.add(points[i]);
  }
  return corners;
}

/// Computes an orthogonal global path for an elbow [arrow] routed between
/// optional [startElement] and [endElement] using Excalidraw `v0.18.1`'s
/// dynamic AABB + non-uniform grid + modified A* router.
List<Point2D> routeElbowArrow(
  ExcalidrawArrowElement arrow, {
  ExcalidrawElement? startElement,
  ExcalidrawElement? endElement,
  double zoom = 1.0,
}) {
  if (arrow.points.length < 2) {
    return const <Point2D>[];
  }

  final origStart = Point2D(
    arrow.x + arrow.points.first.x,
    arrow.y + arrow.points.first.y,
  );
  final origEnd = Point2D(
    arrow.x + arrow.points.last.x,
    arrow.y + arrow.points.last.y,
  );

  Point2D getGlobalPt(
    ExcalidrawElement? boundEl,
    Point2D? fpRatio,
    Point2D initPt,
    bool isStart,
  ) {
    if (boundEl == null) {
      return initPt;
    }
    final fixedGlobal = getGlobalFixedPointForBindableElement(
      fpRatio ?? const Point2D(0, 0),
      boundEl,
    );
    if ((distanceToBindableElement(boundEl, fixedGlobal) - fixedBindingDistance)
            .abs() >
        0.01) {
      return bindPointToSnapToElementOutline(arrow, boundEl, isStart: isStart);
    }
    return fixedGlobal;
  }

  final startGlobal = getGlobalPt(
    startElement,
    arrow.startBinding?.fixedPoint,
    origStart,
    true,
  );
  final endGlobal = getGlobalPt(
    endElement,
    arrow.endBinding?.fixedPoint,
    origEnd,
    false,
  );

  BindingHeading getBindHeading(
    Point2D p,
    Point2D other,
    ExcalidrawElement? el,
    Point2D origPt,
  ) {
    if (el == null) {
      return vectorToBindingHeading(Vector2D.fromPoints(p, other));
    }
    final d = distanceToBindableElement(el, origPt);
    final maxD = maxBindingGap(el, el.width, el.height, zoom: zoom);
    if (d > maxD) {
      final center = Point2D(el.x + el.width / 2, el.y + el.height / 2);
      return vectorToBindingHeading(Vector2D.fromPoints(center, p));
    }
    final pad = distanceToBindableElement(el, p);
    return headingForPointFromElement(
      el,
      elementAabbForElbow(el, <double>[pad, pad, pad, pad]),
      p,
    );
  }

  final startHeading = getBindHeading(
    startGlobal,
    endGlobal,
    startElement,
    origStart,
  );
  final endHeading = getBindHeading(
    endGlobal,
    startGlobal,
    endElement,
    origEnd,
  );

  final startPtBounds = Bounds(
    startGlobal.x - 2,
    startGlobal.y - 2,
    startGlobal.x + 2,
    startGlobal.y + 2,
  );
  final endPtBounds = Bounds(
    endGlobal.x - 2,
    endGlobal.y - 2,
    endGlobal.x + 2,
    endGlobal.y + 2,
  );

  final startClearance = arrow.startArrowhead != null
      ? fixedBindingDistance * 6
      : fixedBindingDistance * 2;
  final endClearance = arrow.endArrowhead != null
      ? fixedBindingDistance * 6
      : fixedBindingDistance * 2;

  final startElBounds = startElement != null
      ? elementAabbForElbow(
          startElement,
          _offsetFromHeading(startHeading, startClearance, 1),
        )
      : startPtBounds;
  final endElBounds = endElement != null
      ? elementAabbForElbow(
          endElement,
          _offsetFromHeading(endHeading, endClearance, 1),
        )
      : endPtBounds;

  final boundsOverlap =
      _pointInsideBounds(
        startGlobal,
        endElement != null
            ? elementAabbForElbow(
                endElement,
                _offsetFromHeading(
                  endHeading,
                  elbowBasePadding,
                  elbowBasePadding,
                ),
              )
            : endPtBounds,
      ) ||
      _pointInsideBounds(
        endGlobal,
        startElement != null
            ? elementAabbForElbow(
                startElement,
                _offsetFromHeading(
                  startHeading,
                  elbowBasePadding,
                  elbowBasePadding,
                ),
              )
            : startPtBounds,
      );

  final common = _commonAabb(
    boundsOverlap
        ? <Bounds>[startPtBounds, endPtBounds]
        : <Bounds>[startElBounds, endElBounds],
  );

  final noBindings = startElement == null && endElement == null;
  final dynAabbs = _generateDynamicAabbs(
    boundsOverlap ? startPtBounds : startElBounds,
    boundsOverlap ? endPtBounds : endElBounds,
    common,
    boundsOverlap
        ? _offsetFromHeading(startHeading, noBindings ? 0 : elbowBasePadding, 0)
        : _offsetFromHeading(
            startHeading,
            noBindings ? 0 : elbowBasePadding - startClearance,
            elbowBasePadding,
          ),
    boundsOverlap
        ? _offsetFromHeading(endHeading, noBindings ? 0 : elbowBasePadding, 0)
        : _offsetFromHeading(
            endHeading,
            noBindings ? 0 : elbowBasePadding - endClearance,
            elbowBasePadding,
          ),
    boundsOverlap,
    startElement != null ? elementAabbForElbow(startElement) : null,
    endElement != null ? elementAabbForElbow(endElement) : null,
  );

  final startDonglePos = _getDonglePosition(
    dynAabbs[0],
    startHeading,
    startGlobal,
  );
  final endDonglePos = _getDonglePosition(dynAabbs[1], endHeading, endGlobal);

  final horiz = <double>{};
  final vert = <double>{};
  if (startHeading.isHorizontal) {
    vert.add(startDonglePos.y);
  } else {
    horiz.add(startDonglePos.x);
  }
  if (endHeading.isHorizontal) {
    vert.add(endDonglePos.y);
  } else {
    horiz.add(endDonglePos.x);
  }
  for (final aabb in dynAabbs) {
    horiz
      ..add(aabb.minX)
      ..add(aabb.maxX);
    vert
      ..add(aabb.minY)
      ..add(aabb.maxY);
  }
  horiz
    ..add(common.minX)
    ..add(common.maxX);
  vert
    ..add(common.minY)
    ..add(common.maxY);

  final xs = horiz.toList()..sort();
  final ys = vert.toList()..sort();
  final cols = xs.length;
  final rows = ys.length;
  final grid = <_GridNode>[
    for (var r = 0; r < rows; r++)
      for (var c = 0; c < cols; c++) _GridNode(c, r, Point2D(xs[c], ys[r])),
  ];

  _GridNode? nodeAt(int c, int r) =>
      (c < 0 || c >= cols || r < 0 || r >= rows) ? null : grid[r * cols + c];

  _GridNode? findNode(Point2D p) {
    for (final n in grid) {
      if (n.pos.x == p.x && n.pos.y == p.y) {
        return n;
      }
    }
    return null;
  }

  final startDongle = findNode(startDonglePos);
  final endDongle = findNode(endDonglePos);
  if (startDongle == null || endDongle == null) {
    return const <Point2D>[];
  }

  final endNode = findNode(endGlobal);
  if (endNode != null && endElement != null) {
    endNode.closed = true;
  }
  final startNode = findNode(startGlobal);
  if (startNode != null && arrow.startBinding != null) {
    startNode.closed = true;
  }

  final dongleOverlap =
      _pointInsideBounds(startDongle.pos, dynAabbs[1]) ||
      _pointInsideBounds(endDongle.pos, dynAabbs[0]);
  final aabbsForCheck = dongleOverlap ? const <Bounds>[] : dynAabbs;

  final bendMultiplier = _manhattan(startDongle.pos, endDongle.pos);
  final bendCost = math.pow(bendMultiplier, 3).toDouble();
  final heuristicBendCost = math.pow(bendMultiplier, 2).toDouble();
  final open = BinaryHeap<_GridNode>((node) => node.f)..push(startDongle);
  List<_GridNode>? traced;

  const dirHeadings = <BindingHeading>[
    BindingHeading.up,
    BindingHeading.right,
    BindingHeading.down,
    BindingHeading.left,
  ];

  while (open.length > 0) {
    final current = open.pop()!;
    if (current.closed) {
      continue;
    }
    if (identical(current, endDongle)) {
      traced = <_GridNode>[];
      _GridNode? curr = current;
      while (curr != null) {
        traced.insert(0, curr);
        curr = curr.parent;
      }
      break;
    }
    current.closed = true;

    final neighbors = <_GridNode?>[
      nodeAt(current.col, current.row - 1),
      nodeAt(current.col + 1, current.row),
      nodeAt(current.col, current.row + 1),
      nodeAt(current.col - 1, current.row),
    ];

    for (var i = 0; i < 4; i++) {
      final neighbor = neighbors[i];
      if (neighbor == null || neighbor.closed) {
        continue;
      }
      final halfPt = pointScaleFromOrigin(neighbor.pos, current.pos, 0.5);
      if (aabbsForCheck.any((b) => _pointInsideBounds(halfPt, b))) {
        continue;
      }

      final neighborH = dirHeadings[i];
      final prevDir = current.parent != null
          ? vectorToBindingHeading(
              Vector2D.fromPoints(current.parent!.pos, current.pos),
            )
          : startHeading;

      final isReverse =
          prevDir.flipped == neighborH ||
          (neighbor.col == startDongle.col &&
              neighbor.row == startDongle.row &&
              neighborH == startHeading) ||
          (neighbor.col == endDongle.col &&
              neighbor.row == endDongle.row &&
              neighborH == endHeading);
      if (isReverse) {
        continue;
      }

      final dirChange = prevDir != neighborH;
      final gScore =
          current.g +
          _manhattan(neighbor.pos, current.pos) +
          (dirChange ? bendCost : 0);

      if (!neighbor.visited || gScore < neighbor.g) {
        final wasVisited = neighbor.visited;
        final estBend = _estimateSegmentCount(
          neighbor,
          endDongle,
          neighborH,
          endHeading,
        );
        neighbor
          ..visited = true
          ..parent = current
          ..h =
              _manhattan(endDongle.pos, neighbor.pos) +
              estBend * heuristicBendCost
          ..g = gScore
          ..f = neighbor.g + neighbor.h;
        if (!wasVisited) {
          open.push(neighbor);
        } else {
          open.rescoreElement(neighbor);
        }
      }
    }
  }

  if (traced == null) {
    return const <Point2D>[];
  }

  final rawGlobal = <Point2D>[
    startGlobal,
    for (final node in traced) node.pos,
    endGlobal,
  ];
  final filtered = removeElbowArrowShortSegments(rawGlobal);
  return getElbowArrowCornerPoints(filtered);
}

/// Normalizes a global elbow polyline into an updated [ExcalidrawArrowElement]
/// with `angle = 0`, `points[0] = (0, 0)`, coordinates clamped to `[-1e6, 1e6]`,
/// and recomputed `width`/`height`.
ExcalidrawArrowElement normalizeElbowArrowElement(
  ExcalidrawArrowElement arrow,
  List<Point2D> globalPoints,
) {
  if (globalPoints.isEmpty) {
    return arrow;
  }
  final origin = globalPoints.first;
  final localPoints = <Point2D>[
    for (final p in globalPoints)
      Point2D(
        clampDouble(p.x - origin.x, -_maxElbowCoord, _maxElbowCoord),
        clampDouble(p.y - origin.y, -_maxElbowCoord, _maxElbowCoord),
      ),
  ];
  final bounds = Bounds.fromPoints(localPoints);
  return arrow.copyWith(
    x: origin.x,
    y: origin.y,
    angle: 0,
    width: bounds.width,
    height: bounds.height,
    points: localPoints,
  );
}

/// Routes an elbow [arrow] against its bound targets in [elementsById] and
/// returns the normalized updated arrow element.
ExcalidrawArrowElement routeElbowArrowElement(
  ExcalidrawArrowElement arrow,
  Map<String, ExcalidrawElement> elementsById, {
  double zoom = 1.0,
}) {
  final startEl = arrow.startBinding == null
      ? null
      : elementsById[arrow.startBinding!.elementId];
  final endEl = arrow.endBinding == null
      ? null
      : elementsById[arrow.endBinding!.elementId];
  final globalPoints = routeElbowArrow(
    arrow,
    startElement: startEl,
    endElement: endEl,
    zoom: zoom,
  );
  if (globalPoints.isEmpty) {
    return arrow;
  }
  return normalizeElbowArrowElement(arrow, globalPoints);
}

List<double> _offsetFromHeading(
  BindingHeading heading,
  double head,
  double side,
) => switch (heading) {
  BindingHeading.up => <double>[head, side, side, side],
  BindingHeading.right => <double>[side, head, side, side],
  BindingHeading.down => <double>[side, side, head, side],
  BindingHeading.left => <double>[side, side, side, head],
};

bool _pointInsideBounds(Point2D p, Bounds b) =>
    p.x > b.minX && p.x < b.maxX && p.y > b.minY && p.y < b.maxY;

Bounds _commonAabb(List<Bounds> list) => Bounds(
  list.map((b) => b.minX).reduce(math.min),
  list.map((b) => b.minY).reduce(math.min),
  list.map((b) => b.maxX).reduce(math.max),
  list.map((b) => b.maxY).reduce(math.max),
);

double _manhattan(Point2D a, Point2D b) =>
    (a.x - b.x).abs() + (a.y - b.y).abs();

Point2D _getDonglePosition(Bounds b, BindingHeading h, Point2D p) =>
    switch (h) {
      BindingHeading.up => Point2D(p.x, b.minY),
      BindingHeading.right => Point2D(b.maxX, p.y),
      BindingHeading.down => Point2D(p.x, b.maxY),
      BindingHeading.left => Point2D(b.minX, p.y),
    };

List<Bounds> _generateDynamicAabbs(
  Bounds a,
  Bounds b,
  Bounds common,
  List<double> startDiff,
  List<double> endDiff,
  bool disableSideHack,
  Bounds? startElBounds,
  Bounds? endElBounds,
) {
  final startEl = startElBounds ?? a;
  final endEl = endElBounds ?? b;
  final sU = startDiff[0];
  final sR = startDiff[1];
  final sD = startDiff[2];
  final sL = startDiff[3];
  final eU = endDiff[0];
  final eR = endDiff[1];
  final eD = endDiff[2];
  final eL = endDiff[3];

  final first = Bounds(
    a.minX > b.maxX
        ? (a.minY > b.maxY || a.maxY < b.minY
              ? math.min((startEl.minX + endEl.maxX) / 2, a.minX - sL)
              : (startEl.minX + endEl.maxX) / 2)
        : (a.minX > b.minX ? a.minX - sL : common.minX - sL),
    a.minY > b.maxY
        ? (a.minX > b.maxX || a.maxX < b.minX
              ? math.min((startEl.minY + endEl.maxY) / 2, a.minY - sU)
              : (startEl.minY + endEl.maxY) / 2)
        : (a.minY > b.minY ? a.minY - sU : common.minY - sU),
    a.maxX < b.minX
        ? (a.minY > b.maxY || a.maxY < b.minY
              ? math.max((startEl.maxX + endEl.minX) / 2, a.maxX + sR)
              : (startEl.maxX + endEl.minX) / 2)
        : (a.maxX < b.maxX ? a.maxX + sR : common.maxX + sR),
    a.maxY < b.minY
        ? (a.minX > b.maxX || a.maxX < b.minX
              ? math.max((startEl.maxY + endEl.minY) / 2, a.maxY + sD)
              : (startEl.maxY + endEl.minY) / 2)
        : (a.maxY < b.maxY ? a.maxY + sD : common.maxY + sD),
  );

  final second = Bounds(
    b.minX > a.maxX
        ? (b.minY > a.maxY || b.maxY < a.minY
              ? math.min((endEl.minX + startEl.maxX) / 2, b.minX - eL)
              : (endEl.minX + startEl.maxX) / 2)
        : (b.minX > a.minX ? b.minX - eL : common.minX - eL),
    b.minY > a.maxY
        ? (b.minX > a.maxX || b.maxX < a.minX
              ? math.min((endEl.minY + startEl.maxY) / 2, b.minY - eU)
              : (endEl.minY + startEl.maxY) / 2)
        : (b.minY > a.minY ? b.minY - eU : common.minY - eU),
    b.maxX < a.minX
        ? (b.minY > a.maxY || b.maxY < a.minY
              ? math.max((endEl.maxX + startEl.minX) / 2, b.maxX + eR)
              : (endEl.maxX + startEl.minX) / 2)
        : (b.maxX < a.maxX ? b.maxX + eR : common.maxX + eR),
    b.maxY < a.minY
        ? (b.minX > a.maxX || b.maxX < a.minX
              ? math.max((endEl.maxY + startEl.minY) / 2, b.maxY + eD)
              : (endEl.maxY + startEl.minY) / 2)
        : (b.maxY < a.maxY ? b.maxY + eD : common.maxY + eD),
  );

  final c = _commonAabb(<Bounds>[first, second]);
  if (!disableSideHack &&
      (first.maxX - first.minX) + (second.maxX - second.minX) >
          (c.maxX - c.minX) + 1e-11 &&
      (first.maxY - first.minY) + (second.maxY - second.minY) >
          (c.maxY - c.minY) + 1e-11) {
    final endCX = (second.minX + second.maxX) / 2;
    final endCY = (second.minY + second.maxY) / 2;
    if (b.minX > a.maxX && a.minY > b.maxY) {
      final cX = first.maxX + (second.minX - first.maxX) / 2;
      final cY = second.maxY + (first.minY - second.maxY) / 2;
      if (Vector2D(
            a.maxX - endCX,
            a.minY - endCY,
          ).cross(Vector2D(a.minX - endCX, a.maxY - endCY)) >
          0) {
        return <Bounds>[
          Bounds(first.minX, first.minY, cX, first.maxY),
          Bounds(cX, second.minY, second.maxX, second.maxY),
        ];
      }
      return <Bounds>[
        Bounds(first.minX, cY, first.maxX, first.maxY),
        Bounds(second.minX, second.minY, second.maxX, cY),
      ];
    } else if (a.maxX < b.minX && a.maxY < b.minY) {
      final cX = first.maxX + (second.minX - first.maxX) / 2;
      final cY = first.maxY + (second.minY - first.maxY) / 2;
      if (Vector2D(
            a.minX - endCX,
            a.minY - endCY,
          ).cross(Vector2D(a.maxX - endCX, a.maxY - endCY)) >
          0) {
        return <Bounds>[
          Bounds(first.minX, first.minY, first.maxX, cY),
          Bounds(second.minX, cY, second.maxX, second.maxY),
        ];
      }
      return <Bounds>[
        Bounds(first.minX, first.minY, cX, first.maxY),
        Bounds(cX, second.minY, second.maxX, second.maxY),
      ];
    } else if (a.minX > b.maxX && a.maxY < b.minY) {
      final cX = second.maxX + (first.minX - second.maxX) / 2;
      final cY = first.maxY + (second.minY - first.maxY) / 2;
      if (Vector2D(
            a.maxX - endCX,
            a.minY - endCY,
          ).cross(Vector2D(a.minX - endCX, a.maxY - endCY)) >
          0) {
        return <Bounds>[
          Bounds(cX, first.minY, first.maxX, first.maxY),
          Bounds(second.minX, second.minY, cX, second.maxY),
        ];
      }
      return <Bounds>[
        Bounds(first.minX, first.minY, first.maxX, cY),
        Bounds(second.minX, cY, second.maxX, second.maxY),
      ];
    } else if (a.minX > b.maxX && a.minY > b.maxY) {
      final cX = second.maxX + (first.minX - second.maxX) / 2;
      final cY = second.maxY + (first.minY - second.maxY) / 2;
      if (Vector2D(
            a.minX - endCX,
            a.minY - endCY,
          ).cross(Vector2D(a.maxX - endCX, a.maxY - endCY)) >
          0) {
        return <Bounds>[
          Bounds(cX, first.minY, first.maxX, first.maxY),
          Bounds(second.minX, second.minY, cX, second.maxY),
        ];
      }
      return <Bounds>[
        Bounds(first.minX, cY, first.maxX, first.maxY),
        Bounds(second.minX, second.minY, second.maxX, cY),
      ];
    }
  }
  return <Bounds>[first, second];
}

int _estimateSegmentCount(
  _GridNode start,
  _GridNode end,
  BindingHeading startH,
  BindingHeading endH,
) => switch (endH) {
  BindingHeading.right => switch (startH) {
    BindingHeading.right =>
      start.pos.x >= end.pos.x ? 4 : (start.pos.y == end.pos.y ? 0 : 2),
    BindingHeading.up =>
      (start.pos.y > end.pos.y && start.pos.x < end.pos.x) ? 1 : 3,
    BindingHeading.down =>
      (start.pos.y < end.pos.y && start.pos.x < end.pos.x) ? 1 : 3,
    BindingHeading.left => start.pos.y == end.pos.y ? 4 : 2,
  },
  BindingHeading.left => switch (startH) {
    BindingHeading.right => start.pos.y == end.pos.y ? 4 : 2,
    BindingHeading.up =>
      (start.pos.y > end.pos.y && start.pos.x > end.pos.x) ? 1 : 3,
    BindingHeading.down =>
      (start.pos.y < end.pos.y && start.pos.x > end.pos.x) ? 1 : 3,
    BindingHeading.left =>
      start.pos.x <= end.pos.x ? 4 : (start.pos.y == end.pos.y ? 0 : 2),
  },
  BindingHeading.up => switch (startH) {
    BindingHeading.right =>
      (start.pos.y > end.pos.y && start.pos.x < end.pos.x) ? 1 : 3,
    BindingHeading.up =>
      start.pos.y >= end.pos.y ? 4 : (start.pos.x == end.pos.x ? 0 : 2),
    BindingHeading.down => start.pos.x == end.pos.x ? 4 : 2,
    BindingHeading.left =>
      (start.pos.y > end.pos.y && start.pos.x > end.pos.x) ? 1 : 3,
  },
  BindingHeading.down => switch (startH) {
    BindingHeading.right =>
      (start.pos.y < end.pos.y && start.pos.x < end.pos.x) ? 1 : 3,
    BindingHeading.up => start.pos.x == end.pos.x ? 4 : 2,
    BindingHeading.down =>
      start.pos.y <= end.pos.y ? 4 : (start.pos.x == end.pos.x ? 0 : 2),
    BindingHeading.left =>
      (start.pos.y < end.pos.y && start.pos.x > end.pos.x) ? 1 : 3,
  },
};
