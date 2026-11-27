import 'dart:io';

/// Checks that no Dart file in `lib/src/core/` imports or exports
/// `package:flutter` or `dart:ui`.
void main(List<String> args) {
  final targetPath = args.isNotEmpty ? args.first : 'lib/src/core';
  final violations = findCoreImportViolations(Directory(targetPath));

  if (violations.isEmpty) {
    stdout.writeln('OK: no Flutter or dart:ui imports found in $targetPath.');
    return;
  }

  for (final violation in violations) {
    stderr.writeln(violation);
  }
  exitCode = 1;
}

final RegExp _directivePattern = RegExp(
  r'''^\s*(?:import|export)\s+['"](?:package:flutter(?:[/:]|['"])|dart:ui['"])''',
);

/// Returns a list of human-readable violation messages for any `.dart` file
/// under [coreDir] that imports or exports `package:flutter` or `dart:ui`.
List<String> findCoreImportViolations(Directory coreDir) {
  if (!coreDir.existsSync()) {
    return const [];
  }

  final violations = <String>[];
  final dartFiles =
      coreDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in dartFiles) {
    final lines = file.readAsLinesSync();
    var inBlockComment = false;

    for (var i = 0; i < lines.length; i++) {
      final line = _stripComments(lines[i], inBlockComment);
      inBlockComment = line.inBlockComment;

      if (_directivePattern.hasMatch(line.text)) {
        violations.add(
          '${file.path}:${i + 1}: forbidden Flutter/dart:ui directive: '
          '${lines[i].trim()}',
        );
      }
    }
  }

  return violations;
}

({String text, bool inBlockComment}) _stripComments(
  String line,
  bool inBlockComment,
) {
  final buffer = StringBuffer();
  var i = 0;
  var block = inBlockComment;

  while (i < line.length) {
    if (block) {
      if (i + 1 < line.length && line[i] == '*' && line[i + 1] == '/') {
        block = false;
        i += 2;
      } else {
        i++;
      }
      continue;
    }

    if (i + 1 < line.length && line[i] == '/' && line[i + 1] == '/') {
      break;
    }

    if (i + 1 < line.length && line[i] == '/' && line[i + 1] == '*') {
      block = true;
      i += 2;
      continue;
    }

    buffer.write(line[i]);
    i++;
  }

  return (text: buffer.toString(), inBlockComment: block);
}
