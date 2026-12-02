import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/model/shape_elements.dart';
import 'package:mi_draw/src/render/shape_cache.dart';

void main() {
  test('reuses paths by element id, version, and seed', () {
    final cache = ShapeCache(maxEntries: 2);
    final element = ExcalidrawRectangleElement(id: 'a', seed: 7);
    var builds = 0;

    final first = cache.pathFor(element, () {
      builds++;
      return ui.Path()..lineTo(10, 10);
    });
    final reused = cache.pathFor(element, () {
      builds++;
      return ui.Path();
    });
    final updated = cache.pathFor(element.copyWith(version: 2), () {
      builds++;
      return ui.Path();
    });

    expect(identical(first, reused), isTrue);
    expect(identical(first, updated), isFalse);
    expect(builds, 2);
  });

  test('evicts least recently used element at capacity', () {
    final cache = ShapeCache(maxEntries: 2);
    final a = ExcalidrawRectangleElement(id: 'a');
    final b = ExcalidrawRectangleElement(id: 'b');
    final c = ExcalidrawRectangleElement(id: 'c');
    cache
      ..pathFor(a, ui.Path.new)
      ..pathFor(b, ui.Path.new)
      ..pathFor(a, ui.Path.new)
      ..pathFor(c, ui.Path.new);
    var builds = 0;
    cache.pathFor(b, () {
      builds++;
      return ui.Path();
    });
    expect(builds, 1);
    expect(cache.length, 2);
  });
}
