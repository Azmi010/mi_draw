import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

Map<String, Object?> _loadFixture(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

void main() {
  group('AppState', () {
    test('parses dark theme and grid settings from fixture', () {
      final doc = _loadFixture(
        'test/fixtures/23_dark_theme_and_grid.excalidraw',
      );
      final appState = AppState.fromJson(
        doc['appState']! as Map<String, Object?>,
      );

      expect(appState.viewBackgroundColor, '#121212');
      expect(appState.theme, ExcalidrawTheme.dark);
      expect(appState.gridSize, 20);
      expect(appState.gridStep, 5);
      expect(appState.gridModeEnabled, isTrue);
      expect(appState.exportWithDarkMode, isTrue);
      expect(AppState.fromJson(appState.toJson()), appState);
      expect(AppState.fromJson(appState.toJson()).hashCode, appState.hashCode);
    });

    test('preserves unknown appState fields across round-trip', () {
      final doc = _loadFixture(
        'test/fixtures/21_links_and_custom_data.excalidraw',
      );
      final appState = AppState.fromJson(
        doc['appState']! as Map<String, Object?>,
      );

      expect(appState.unknownProperties['customAppField'], <String, Object?>{
        'keep': true,
      });
      expect(
        () => appState.unknownProperties['extra'] = 1,
        throwsUnsupportedError,
      );

      final json = appState.toJson();
      expect(json['customAppField'], <String, Object?>{'keep': true});
      expect(AppState.fromJson(json), appState);
    });

    test('parses both object and legacy numeric zoom formats', () {
      final fromObj = AppState.fromJson(<String, Object?>{
        'zoom': <String, Object?>{'value': 1.75},
      });
      final fromNum = AppState.fromJson(<String, Object?>{'zoom': 2.5});

      expect(fromObj.zoom, 1.75);
      expect(fromNum.zoom, 2.5);
      expect(fromObj.copyWith(zoom: 1).zoom, 1.0);
    });
  });

  group('BinaryFiles', () {
    test('parses and round-trips files from 16_images_embedded_png_svg', () {
      final doc = _loadFixture(
        'test/fixtures/16_images_embedded_png_svg.excalidraw',
      );
      final rawFiles = doc['files']! as Map<String, Object?>;
      final files = BinaryFiles.fromJson(rawFiles);

      expect(files.length, 2);
      expect(files.containsKey('file-png-1'), isTrue);
      expect(files['file-png-1']!.mimeType, 'image/png');
      expect(files['file-svg-1']!.mimeType, 'image/svg+xml');
      expect(files.toJson(), rawFiles);
      expect(BinaryFiles.fromJson(files.toJson()), files);
    });

    test('supports immutable withFile and withoutFile operations', () {
      const empty = BinaryFiles.empty();
      expect(empty.isEmpty, isTrue);

      final file = BinaryFileData(
        id: 'f-1',
        mimeType: 'image/png',
        dataURL: 'data:image/png;base64,AAAA',
        unknownProperties: const <String, Object?>{'source': 'paste'},
      );
      final added = empty.withFile(file);
      expect(empty.isEmpty, isTrue);
      expect(added.length, 1);
      expect(added['f-1'], file);

      final removed = added.withoutFile('f-1');
      expect(removed.isEmpty, isTrue);
      expect(identical(removed.withoutFile('missing'), removed), isTrue);
    });
  });
}
