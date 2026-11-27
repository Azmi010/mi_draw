import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_core_imports.dart';

void main() {
  group('check_core_imports', () {
    test('passes on actual lib/src/core directory', () {
      final violations = findCoreImportViolations(Directory('lib/src/core'));
      expect(violations, isEmpty);
    });

    test('detects package:flutter and dart:ui imports and exports', () {
      final tempDir = Directory.systemTemp.createTempSync('mi_draw_core_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      File('${tempDir.path}/clean.dart').writeAsStringSync('''
import 'dart:math';
// import 'package:flutter/material.dart';
/*
import 'dart:ui';
*/
void foo() {}
''');

      File('${tempDir.path}/sub/bad_flutter.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync("import 'package:flutter/widgets.dart';\n");

      File('${tempDir.path}/bad_ui.dart')
          .writeAsStringSync('import "dart:ui" as ui;\n');

      File('${tempDir.path}/bad_export.dart')
          .writeAsStringSync("export 'package:flutter/foundation.dart';\n");

      final violations = findCoreImportViolations(tempDir);
      expect(violations, hasLength(3));
      expect(
        violations,
        containsAll([
          contains('bad_flutter.dart:1:'),
          contains('bad_ui.dart:1:'),
          contains('bad_export.dart:1:'),
        ]),
      );
    });
  });
}
