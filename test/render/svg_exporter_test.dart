import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('exportSceneToSvg', () {
    test('exports empty scene with padding and background', () {
      final svg = exportSceneToSvg(Scene());
      expect(svg, contains('viewBox="0 0 20 20"'));
      expect(svg, contains('width="20" height="20"'));
      expect(svg, contains('<!-- svg-source:excalidraw -->'));
      expect(
        svg,
        contains('<rect x="0" y="0" width="20" height="20" fill="#ffffff"/>'),
      );
    });

    test('omits background when exportBackground is false', () {
      final svg = exportSceneToSvg(Scene(), exportBackground: false);
      expect(svg, isNot(contains('<rect x="0" y="0"')));
    });

    test(
      'formats stroke-dasharray, opacity, rotation, and 2-decimal precision',
      () {
        final scene = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r-dashed',
              x: 10,
              y: 20,
              width: 100,
              height: 50,
              angle: 0.5,
              opacity: 40,
              strokeWidth: 2,
              strokeStyle: StrokeStyle.dashed,
              backgroundColor: '#a5d8ff',
              seed: 42,
            ),
          ],
        );

        final svg = exportSceneToSvg(scene);
        expect(svg, contains('data-id="r-dashed"'));
        expect(svg, contains('stroke-opacity="0.4" fill-opacity="0.4"'));
        expect(svg, contains('stroke-dasharray="8 10"'));
        expect(svg, contains('rotate(28.65 50 25)'));

        // Verify no number in path d attributes has more than 2 decimal places.
        final pathMatch = RegExp('d="([^"]+)"').allMatches(svg);
        expect(pathMatch, isNotEmpty);
        final overPrecision = RegExp(r'\.\d{3,}');
        for (final match in pathMatch) {
          expect(overPrecision.hasMatch(match.group(1)!), isFalse);
        }
      },
    );

    test('escapes XML text and maps font families', () {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawTextElement(
            id: 'txt-1',
            x: 10,
            y: 10,
            width: 120,
            height: 40,
            text: 'A < B & "C"\nLine 2',
            fontFamily: 6,
            textAlign: TextAlign.center,
          ),
        ],
      );

      final svg = exportSceneToSvg(scene);
      expect(svg, contains('data-id="txt-1"'));
      expect(svg, contains('font-family="Nunito, Segoe UI Emoji"'));
      expect(svg, contains('text-anchor="middle"'));
      expect(svg, contains('A &lt; B &amp; "C"'));
      expect(svg, contains('Line 2'));
    });

    test('exports image symbol, use, and crop mask', () {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawImageElement(
            id: 'img-1',
            fileId: 'file-1',
            x: 10,
            y: 10,
            width: 80,
            height: 60,
            crop: ImageCrop(
              x: 0,
              y: 0,
              width: 40,
              height: 30,
              naturalWidth: 100,
              naturalHeight: 100,
            ),
          ),
        ],
        files: BinaryFiles(<String, BinaryFileData>{
          'file-1': BinaryFileData(
            id: 'file-1',
            mimeType: 'image/png',
            dataURL: 'data:image/png;base64,AAAA',
          ),
        }),
      );

      final svg = exportSceneToSvg(scene);
      expect(svg, contains('<symbol id="image-file-1">'));
      expect(svg, contains('<clipPath id="clip-image-crop-img-1">'));
      expect(svg, contains('clip-path="url(#clip-image-crop-img-1)"'));
      expect(svg, contains('<use href="#image-file-1"'));
    });

    test('skips deleted and opaque embeddable elements', () {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'keep',
            x: 0,
            y: 0,
            width: 40,
            height: 40,
          ),
          ExcalidrawRectangleElement(
            id: 'deleted',
            x: 50,
            y: 0,
            width: 40,
            height: 40,
            isDeleted: true,
          ),
          RawExcalidrawElement.fromJson(<String, Object?>{
            'id': 'embed-1',
            'type': 'embeddable',
            'x': 100,
            'y': 0,
            'width': 100,
            'height': 100,
          }),
        ],
      );

      final svg = exportSceneToSvg(scene);
      expect(svg, contains('data-id="keep"'));
      expect(svg, isNot(contains('data-id="deleted"')));
      expect(svg, isNot(contains('data-id="embed-1"')));
    });

    test('applies dark mode filter and background', () {
      final scene = Scene(
        appState: AppState(theme: ExcalidrawTheme.dark),
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'r1',
            x: 0,
            y: 0,
            width: 40,
            height: 40,
          ),
        ],
      );

      final svg = exportSceneToSvg(scene);
      expect(svg, contains('filter="invert(93%) hue-rotate(180deg)"'));
      expect(svg, contains('fill="#121212"'));
    });

    test('matches oracle SVG structure and paths across fixtures', () {
      const fixtureNames = <String>[
        '01_empty_scene',
        '02_rectangles_basic',
        '03_ellipses_basic',
        '04_diamonds_basic',
        '05_fills_all_styles',
        '06_strokes_and_roughness',
        '07_lines_multi_point',
        '08_arrows_arrowheads',
        '11_freedraw_simulated_pressure',
        '13_text_fonts_and_align',
        '16_images_embedded_png_svg',
        '20_deleted_and_locked_elements',
        '22_unrendered_embeddable_iframe_magicframe',
        '23_dark_theme_and_grid',
      ];

      final oracleDir = Directory('test/fixtures/oracle');
      if (!oracleDir.existsSync()) {
        markTestSkipped('Oracle fixtures not present in CI.');
        return;
      }

      for (final name in fixtureNames) {
        final fixtureFile = File('test/fixtures/$name.excalidraw');
        final oracleSvgFile = File('test/fixtures/oracle/$name.svg');
        if (!fixtureFile.existsSync() || !oracleSvgFile.existsSync()) {
          markTestSkipped('Missing fixture or oracle SVG for $name.');
          return;
        }

        final scene = Scene.fromJson(
          jsonDecode(fixtureFile.readAsStringSync()) as Map<String, Object?>,
        );
        final actualSvg = exportSceneToSvg(scene);
        final oracleSvg = oracleSvgFile.readAsStringSync();

        expect(actualSvg, startsWith('<svg version="1.1"'));
        expect(actualSvg, contains('<!-- svg-source:excalidraw -->'));

        // Every data-id present in the oracle SVG must also be in our output,
        // except unrendered embeddable/iframe/magicframe elements (per PRD).
        final actualIds = RegExp('data-id="([^"]+)"')
            .allMatches(actualSvg)
            .map((m) => m.group(1)!)
            .toSet();
        if (name == '22_unrendered_embeddable_iframe_magicframe') {
          expect(actualIds, equals(<String>{'base-rect'}));
        } else {
          final oracleIds = RegExp('data-id="([^"]+)"')
              .allMatches(oracleSvg)
              .map((m) => m.group(1)!)
              .toSet();
          expect(
            actualIds,
            equals(oracleIds),
            reason: 'data-id mismatch in $name',
          );
        }

        // For basic rough shapes, verify exact stroke path d strings match oracle.
        if (name == '02_rectangles_basic' ||
            name == '03_ellipses_basic' ||
            name == '04_diamonds_basic') {
          final oraclePaths = RegExp('d="([^"]+)"')
              .allMatches(oracleSvg)
              .map((m) => m.group(1)!)
              .toList();
          final actualPaths = RegExp('d="([^"]+)"')
              .allMatches(actualSvg)
              .map((m) => m.group(1)!)
              .toList();
          expect(
            actualPaths,
            equals(oraclePaths),
            reason: 'SVG path mismatch in $name',
          );
        }
      }
    });
  });
}
