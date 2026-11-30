import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Corpus round-trip (T1.09)', () {
    final fixturesDir = Directory('test/fixtures');
    final corpusFiles =
        fixturesDir
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.excalidraw'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    test('contains at least 30 .excalidraw corpus files', () {
      expect(corpusFiles.length, greaterThanOrEqualTo(30));
    });

    for (final file in corpusFiles) {
      final name = file.uri.pathSegments.last;

      test('restores and round-trips $name without data loss', () {
        final raw = file.readAsStringSync();

        // 1. Direct Scene parse -> serialize -> parse round-trip.
        final direct = Scene.fromJsonString(raw);
        final directRoundTrip = Scene.fromJsonString(direct.toJsonString());
        expect(directRoundTrip, direct);

        // 2. Normalized SceneRestore -> serialize -> restore/parse round-trip.
        final restored = SceneRestore.restoreSceneFromJsonString(raw);
        final serialized = restored.toJsonString();
        final reParsed = Scene.fromJsonString(serialized);
        final reRestored = SceneRestore.restoreSceneFromJsonString(serialized);

        expect(reParsed, restored);
        expect(reRestored, restored);
      });
    }
  });
}
