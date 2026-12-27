import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

Scene _buildTestScene() => Scene(
  appState: AppState(viewBackgroundColor: '#fff9db'),
  elements: <ExcalidrawElement>[
    ExcalidrawRectangleElement(
      id: 'rect-1',
      x: 10,
      y: 20,
      width: 120,
      height: 60,
      seed: 123,
      backgroundColor: '#a5d8ff',
      strokeColor: '#1971c2',
    ),
    ExcalidrawTextElement(
      id: 'text-1',
      x: 20,
      y: 35,
      width: 100,
      height: 25,
      text: 'Halo 🚀 日本語',
      fontFamily: 6,
      seed: 456,
    ),
  ],
  files: BinaryFiles(<String, BinaryFileData>{
    'file-1': BinaryFileData(
      id: 'file-1',
      mimeType: 'image/png',
      dataURL: 'data:image/png;base64,iVBORw0KGgo=',
    ),
  }),
);

Uint8List _minimalPng() => base64Decode(
  // 1x1 transparent PNG
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Uint8List _buildPngWithChunk(String type, Uint8List chunkData) {
  final base = _minimalPng();
  // Insert right before the trailing 12-byte IEND chunk.
  final iendStart = base.length - 12;
  final out = BytesBuilder()..add(base.sublist(0, iendStart));
  final chunk = BytesBuilder();
  final len = chunkData.length;
  chunk.add(<int>[
    (len >>> 24) & 0xFF,
    (len >>> 16) & 0xFF,
    (len >>> 8) & 0xFF,
    len & 0xFF,
  ]);
  final typeAndData = BytesBuilder()
    ..add(ascii.encode(type))
    ..add(chunkData);
  final tdBytes = typeAndData.takeBytes();
  final sum = crc32(tdBytes);
  chunk
    ..add(tdBytes)
    ..add(<int>[
      (sum >>> 24) & 0xFF,
      (sum >>> 16) & 0xFF,
      (sum >>> 8) & 0xFF,
      sum & 0xFF,
    ]);
  out
    ..add(chunk.takeBytes())
    ..add(base.sublist(iendStart));
  return out.takeBytes();
}

void main() {
  group('Excalidraw payload encoding', () {
    test('round-trips compressed and uncompressed envelopes', () {
      final scene = _buildTestScene();
      final rawJson = scene.toJsonString();

      final compressedEnvelope = encodeExcalidrawPayload(rawJson);
      final parsed = jsonDecode(compressedEnvelope) as Map<String, Object?>;
      expect(parsed['version'], '1');
      expect(parsed['encoding'], 'bstring');
      expect(parsed['compressed'], isTrue);
      expect(parsed['encoded'], isA<String>());
      expect(decodeExcalidrawPayload(compressedEnvelope), equals(rawJson));

      final uncompressedEnvelope = encodeExcalidrawPayload(
        rawJson,
        compress: false,
      );
      expect(decodeExcalidrawPayload(uncompressedEnvelope), equals(rawJson));
    });

    test('decodes payload compressed by dart:io zlib (pako-equivalent)', () {
      final rawJson = _buildTestScene().toJsonString();
      final deflated = Uint8List.fromList(io.zlib.encode(utf8.encode(rawJson)));
      final envelope = jsonEncode(<String, Object>{
        'version': '1',
        'encoding': 'bstring',
        'compressed': true,
        'encoded': latin1.decode(deflated),
      });

      expect(decodeExcalidrawPayload(envelope), equals(rawJson));
    });
  });

  group('SVG scene embedding (T5.01)', () {
    test('exports and re-imports embedded SVG scene round-trip', () {
      final original = _buildTestScene();
      final svg = exportSceneToSvg(original, embedScene: true);

      expect(hasEmbeddedSceneInSvg(svg), isTrue);
      expect(svg, contains('<!-- payload-type:$excalidrawMimeType -->'));
      expect(svg, contains('<!-- payload-version:2 -->'));
      expect(svg, contains(excalidrawSvgPayloadStart));
      expect(svg, contains(excalidrawSvgPayloadEnd));

      final restored = sceneFromEmbeddedSvg(svg);
      expect(restored.elements.length, original.elements.length);
      expect(restored.appState.viewBackgroundColor, '#fff9db');
      expect(restored.files.containsKey('file-1'), isTrue);
      expect(
        (restored.elements[1] as ExcalidrawTextElement).text,
        'Halo 🚀 日本語',
      );
    });

    test('does not embed metadata by default', () {
      final svg = exportSceneToSvg(_buildTestScene());
      expect(hasEmbeddedSceneInSvg(svg), isFalse);
      expect(extractSceneJsonFromSvg(svg), isNull);
      expect(() => sceneFromEmbeddedSvg(svg), throwsFormatException);
    });

    test('supports legacy payload-version:1 base64 SVG metadata', () {
      final rawJson = _buildTestScene().toJsonString();
      final legacySvg =
          '<svg xmlns="http://www.w3.org/2000/svg"><metadata>'
          '<!-- payload-type:$excalidrawMimeType -->'
          '<!-- payload-version:1 -->'
          '$excalidrawSvgPayloadStart'
          '${base64Encode(utf8.encode(rawJson))}'
          '$excalidrawSvgPayloadEnd'
          '</metadata></svg>';

      final restored = sceneFromEmbeddedSvg(legacySvg);
      expect(restored.elements.length, 2);
      expect(
        (restored.elements[1] as ExcalidrawTextElement).text,
        'Halo 🚀 日本語',
      );
    });
  });

  group('PNG scene embedding (T5.01)', () {
    test(
      'embeds and extracts scene in PNG tEXt chunk and replaces duplicates',
      () {
        final original = _buildTestScene();
        final basePng = _minimalPng();
        expect(hasEmbeddedSceneInPng(basePng), isFalse);
        expect(() => sceneFromEmbeddedPng(basePng), throwsFormatException);

        final embedded = embedSceneInPngBytes(basePng, original.toJsonString());
        expect(hasEmbeddedSceneInPng(embedded), isTrue);

        final restored = sceneFromEmbeddedPng(embedded);
        expect(restored.elements.length, original.elements.length);
        expect(restored.appState.viewBackgroundColor, '#fff9db');
        expect(restored.files.containsKey('file-1'), isTrue);
        expect(
          (restored.elements[1] as ExcalidrawTextElement).text,
          'Halo 🚀 日本語',
        );

        // Re-embedding replaces previous chunk instead of duplicating it.
        final updated = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawEllipseElement(
              id: 'only-one',
              x: 0,
              y: 0,
              width: 50,
              height: 50,
            ),
          ],
        );
        final reEmbedded = embedSceneInPngBytes(
          embedded,
          updated.toJsonString(),
        );
        final restoredUpdated = sceneFromEmbeddedPng(reEmbedded);
        expect(restoredUpdated.elements.map((e) => e.id).toList(), <String>[
          'only-one',
        ]);
        expect(reEmbedded.length, lessThan(embedded.length + 50));
      },
    );

    test('decodes zTXt, iTXt, and legacy application/json PNG chunks', () {
      final rawJson = _buildTestScene().toJsonString();
      final envelope = encodeExcalidrawPayload(rawJson);

      // zTXt
      final ztxtData = BytesBuilder()
        ..add(latin1.encode(excalidrawMimeType))
        ..addByte(0)
        ..addByte(0) // zlib method
        ..add(io.zlib.encode(latin1.encode(envelope)));
      final ztxtPng = _buildPngWithChunk('zTXt', ztxtData.takeBytes());
      expect(sceneFromEmbeddedPng(ztxtPng).elements.length, 2);

      // iTXt (compressed)
      final itxtData = BytesBuilder()
        ..add(latin1.encode(excalidrawMimeType))
        ..addByte(0)
        ..addByte(1) // compressed
        ..addByte(0) // zlib method
        ..addByte(0) // empty language tag
        ..addByte(0) // empty translated keyword
        ..add(io.zlib.encode(utf8.encode(envelope)));
      final itxtPng = _buildPngWithChunk('iTXt', itxtData.takeBytes());
      expect(sceneFromEmbeddedPng(itxtPng).elements.length, 2);

      // legacy application/json tEXt
      final legacyData = BytesBuilder()
        ..add(latin1.encode(legacyExcalidrawPngKeyword))
        ..addByte(0)
        ..add(latin1.encode(envelope));
      final legacyPng = _buildPngWithChunk('tEXt', legacyData.takeBytes());
      expect(sceneFromEmbeddedPng(legacyPng).elements.length, 2);
    });

    testWidgets(
      'controller exportSvg/exportPng embedScene round-trips cleanly',
      (tester) async {
        final source = MiDrawController(initialScene: _buildTestScene());
        final target = MiDrawController();
        addTearDown(source.dispose);
        addTearDown(target.dispose);

        // SVG round-trip
        final svg = source.exportSvg(embedScene: true);
        target.loadFromSvg(svg);
        expect(target.scene.elements.length, 2);
        expect(target.scene.appState.viewBackgroundColor, '#fff9db');

        // PNG round-trip + verify PNG remains decodable by Flutter image codec.
        final png = await tester.runAsync(
          () => source.exportPng(embedScene: true),
        );
        expect(png, isNotNull);
        final image = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(png!);
          final frame = await codec.getNextFrame();
          codec.dispose();
          return frame.image;
        });
        expect(image!.width, greaterThan(0));
        expect(image.height, greaterThan(0));
        image.dispose();

        target.loadFromPng(png!);
        expect(target.scene.elements.length, 2);
        expect(
          (target.scene.elements[1] as ExcalidrawTextElement).text,
          'Halo 🚀 日本語',
        );
      },
    );
  });
}
