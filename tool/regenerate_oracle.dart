import 'dart:convert';
import 'dart:io';

/// Pinned Excalidraw reference version and commit for `mi_draw`.
const String pinnedExcalidrawVersion = '0.18.1';
const String pinnedExcalidrawCommit =
    'a2ec2889babf7d2295469c6d90ebe77fae57df84';

/// Regenerates all oracle reference fixtures (`test/fixtures/oracle` and
/// `tool/oracle/smoke/out`) in a single command, recording and verifying the
/// pinned Excalidraw reference version.
Future<void> main(List<String> args) async {
  var skipSmoke = false;
  var rebuild = false;

  for (final arg in args) {
    switch (arg) {
      case '--skip-smoke':
        skipSmoke = true;
      case '--rebuild':
        rebuild = true;
      case '--help':
      case '-h':
        _printUsage();
        return;
      default:
        stderr.writeln('Unknown option: $arg');
        _printUsage();
        exitCode = 64;
        return;
    }
  }

  final oraclePkgFile = File('tool/oracle/package.json');
  if (!oraclePkgFile.existsSync()) {
    stderr.writeln(
      'Error: tool/oracle/package.json not found. Run from repository root.',
    );
    exitCode = 1;
    return;
  }

  final pkgJson =
      jsonDecode(oraclePkgFile.readAsStringSync()) as Map<String, dynamic>;
  final deps = pkgJson['dependencies'] as Map<String, dynamic>?;
  final configuredVersion = deps?['@excalidraw/excalidraw'] as String?;

  if (configuredVersion != pinnedExcalidrawVersion) {
    stderr.writeln(
      'Error: tool/oracle/package.json pins "@excalidraw/excalidraw" to '
      '"$configuredVersion", expected "$pinnedExcalidrawVersion".',
    );
    exitCode = 1;
    return;
  }

  stdout.writeln(
    'Regenerating oracle reference fixtures '
    '(Excalidraw v$pinnedExcalidrawVersion @ $pinnedExcalidrawCommit)...',
  );

  if (!Directory('tool/oracle/node_modules').existsSync()) {
    stdout.writeln('Installing tool/oracle npm dependencies...');
    final npmExit = await _runCommand('npm', [
      'install',
    ], workingDirectory: 'tool/oracle');
    if (npmExit != 0) {
      exitCode = npmExit;
      return;
    }
  }

  final corpusArgs = <String>[
    'tool/oracle/oracle.mjs',
    if (rebuild) '--rebuild',
  ];
  final corpusExit = await _runCommand('node', corpusArgs);
  if (corpusExit != 0) {
    exitCode = corpusExit;
    return;
  }

  if (!skipSmoke) {
    final smokeExit = await _runCommand('node', [
      'tool/oracle/oracle.mjs',
      '--input',
      'tool/oracle/smoke',
      '--out',
      'tool/oracle/smoke/out',
    ]);
    if (smokeExit != 0) {
      exitCode = smokeExit;
      return;
    }
  }

  final indexFile = File('test/fixtures/oracle/index.json');
  if (!indexFile.existsSync()) {
    stderr.writeln('Error: test/fixtures/oracle/index.json was not generated.');
    exitCode = 1;
    return;
  }

  final indexJson =
      jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
  final generatedVersion = indexJson['excalidrawVersion'] as String?;
  final files = indexJson['files'] as List<dynamic>? ?? const [];

  if (generatedVersion != pinnedExcalidrawVersion) {
    stderr.writeln(
      'Error: generated index.json has excalidrawVersion="$generatedVersion", '
      'expected "$pinnedExcalidrawVersion".',
    );
    exitCode = 1;
    return;
  }

  stdout.writeln(
    'Done: regenerated ${files.length} corpus fixture(s) '
    '(Excalidraw v$generatedVersion, commit $pinnedExcalidrawCommit).',
  );
}

Future<int> _runCommand(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    mode: ProcessStartMode.inheritStdio,
  );
  return process.exitCode;
}

void _printUsage() {
  stdout.writeln('''
Usage: dart run tool/regenerate_oracle.dart [options]

Regenerates all Excalidraw reference fixtures (test/fixtures/oracle and
tool/oracle/smoke/out) using pinned Excalidraw v$pinnedExcalidrawVersion
($pinnedExcalidrawCommit).

Options:
  --rebuild      Force rebuild of .generated/oracle-bundle.js
  --skip-smoke   Skip regenerating tool/oracle/smoke/out
  -h, --help     Show this help message
''');
}
