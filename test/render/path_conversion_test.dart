import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/rough/rough_types.dart';
import 'package:mi_draw/src/render/path_conversion.dart';

void main() {
  test('converts rough operations to path bounds', () {
    final path = opSetToPath(
      const OpSet(
        type: OpSetType.path,
        ops: <Op>[
          Op(OpType.move, <double>[1, 2]),
          Op(OpType.lineTo, <double>[5, 2]),
          Op(OpType.bcurveTo, <double>[5, 4, 3, 6, 1, 6]),
        ],
      ),
    );

    expect(path.getBounds().left, 1);
    expect(path.getBounds().top, 2);
    expect(path.getBounds().right, 5);
    expect(path.getBounds().bottom, 6);
  });

  test('converts SVG quadratic, relative, and closed commands', () {
    final path = svgPathToPath('M1 2 q2 4 4 0 l2 0 z');

    expect(path.getBounds().left, 1);
    expect(path.getBounds().top, 2);
    expect(path.getBounds().right, 7);
    expect(path.getBounds().bottom, closeTo(4.6666667, 1e-6));
  });
}
