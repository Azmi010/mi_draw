import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/serialization/zlib_codec.dart';

void main() {
  group('crc32 & adler32', () {
    test('matches standard test vectors', () {
      final vector = ascii.encode('123456789');
      expect(crc32(vector), 0xCBF43926);
      expect(adler32(vector), 0x091E01DE);
      expect(crc32(const <int>[]), 0x00000000);
      expect(adler32(const <int>[]), 0x00000001);
    });
  });

  group('zlibEncode / zlibDecode', () {
    test('round-trips empty, short, repetitive, and UTF-8 payloads', () {
      final cases = <List<int>>[
        const <int>[],
        utf8.encode('hi'),
        utf8.encode('Excalidraw round-trip test! 🚀 日本語 Halo dunia'),
        utf8.encode(
          List<String>.filled(200, '{"type":"rectangle","x":10},').join(),
        ),
        Uint8List.fromList(List<int>.generate(256, (i) => i)),
      ];

      for (final payload in cases) {
        final compressed = zlibEncode(payload);
        final stored = zlibEncode(payload, compress: false);

        expect(zlibDecode(compressed), equals(payload));
        expect(zlibDecode(stored), equals(payload));

        // Verify dart:io zlib accepts our encoded bytes.
        expect(io.zlib.decode(compressed), equals(payload));
        expect(io.zlib.decode(stored), equals(payload));
      }
    });

    test('decodes dart:io zlib dynamic Huffman streams', () {
      final rng = math.Random(42);
      final largeJson = jsonEncode(<String, Object?>{
        'type': 'excalidraw',
        'version': 2,
        'elements': List<Map<String, Object?>>.generate(
          80,
          (i) => <String, Object?>{
            'id': 'el-$i',
            'type': i.isEven ? 'rectangle' : 'ellipse',
            'x': rng.nextInt(1000),
            'y': rng.nextInt(1000),
            'width': 10 + rng.nextInt(200),
            'height': 10 + rng.nextInt(200),
            'seed': rng.nextInt(100000),
            'text': 'Hello 🌏 #$i',
          },
        ),
      });

      final input = utf8.encode(largeJson);
      final ioEncoded = io.zlib.encode(input);
      expect(zlibDecode(ioEncoded), equals(input));

      // Also verify pseudo-random incompressible bytes (dynamic/stored mix).
      final randomBytes = List<int>.generate(5000, (_) => rng.nextInt(256));
      final ioRandomEncoded = io.zlib.encode(randomBytes);
      expect(zlibDecode(ioRandomEncoded), equals(randomBytes));
    });

    test('throws FormatException on invalid streams', () {
      expect(() => zlibDecode(const <int>[1, 2, 3]), throwsFormatException);
      expect(
        () => zlibDecode(const <int>[0x78, 0x00, 0x00, 0x00, 0x00, 0x00]),
        throwsFormatException,
      );

      final valid = Uint8List.fromList(
        zlibEncode(utf8.encode('checksum test')),
      );
      valid[valid.length - 1] ^= 0xFF;
      expect(() => zlibDecode(valid), throwsFormatException);
    });
  });
}
