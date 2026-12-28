import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

Object? _randomJsonValue(math.Random rng, {int depth = 0}) {
  if (depth >= 3) {
    return switch (rng.nextInt(6)) {
      0 => null,
      1 => rng.nextBool(),
      2 => rng.nextInt(1000000) - 500000,
      3 => (rng.nextDouble() - 0.5) * 1e6,
      4 => 'fuzz_${rng.nextInt(999)}',
      _ => '',
    };
  }
  return switch (rng.nextInt(8)) {
    0 => null,
    1 => rng.nextBool(),
    2 => rng.nextInt(100000) - 50000,
    3 => (rng.nextDouble() - 0.5) * 1e4,
    4 => 'str_\u0000_🚀_${rng.nextInt(50)}',
    5 => List<Object?>.generate(
      rng.nextInt(5),
      (_) => _randomJsonValue(rng, depth: depth + 1),
    ),
    _ => <String, Object?>{
      for (var i = 0; i < rng.nextInt(5); i++)
        'k$i': _randomJsonValue(rng, depth: depth + 1),
    },
  };
}

String _mutateJsonField(math.Random rng, Map<String, Object?> base) {
  const keys = <String>[
    'id',
    'type',
    'x',
    'y',
    'width',
    'height',
    'angle',
    'strokeColor',
    'backgroundColor',
    'fillStyle',
    'strokeWidth',
    'strokeStyle',
    'roughness',
    'opacity',
    'roundness',
    'seed',
    'version',
    'versionNonce',
    'index',
    'isDeleted',
    'groupIds',
    'frameId',
    'boundElements',
    'updated',
    'link',
    'locked',
    'points',
    'pressures',
    'text',
    'fontSize',
    'fontFamily',
    'textAlign',
    'verticalAlign',
    'lineHeight',
    'fileId',
    'crop',
    'startBinding',
    'endBinding',
    'startArrowhead',
    'endArrowhead',
    'elbowed',
    'fixedSegments',
  ];

  final doc = <String, Object?>{
    'type': rng.nextBool() ? 'excalidraw' : _randomJsonValue(rng, depth: 3),
    'version': rng.nextBool() ? 2 : _randomJsonValue(rng, depth: 3),
    'elements': <Object?>[
      for (var i = 0; i < 1 + rng.nextInt(3); i++)
        if (rng.nextInt(6) == 0)
          _randomJsonValue(rng, depth: 2)
        else
          <String, Object?>{
            ...base,
            for (var m = 0; m < 1 + rng.nextInt(6); m++)
              keys[rng.nextInt(keys.length)]: _randomJsonValue(rng, depth: 1),
          },
    ],
    'appState': rng.nextInt(4) == 0
        ? _randomJsonValue(rng, depth: 2)
        : <String, Object?>{
            'viewBackgroundColor': _randomJsonValue(rng, depth: 2),
            'theme': _randomJsonValue(rng, depth: 3),
            'gridSize': _randomJsonValue(rng, depth: 3),
            'gridStep': _randomJsonValue(rng, depth: 3),
            'scrollX': _randomJsonValue(rng, depth: 3),
            'scrollY': _randomJsonValue(rng, depth: 3),
            'zoom': _randomJsonValue(rng, depth: 2),
          },
    'files': rng.nextInt(4) == 0
        ? _randomJsonValue(rng, depth: 2)
        : <String, Object?>{'f1': _randomJsonValue(rng, depth: 1)},
  };
  return jsonEncode(doc);
}

void main() {
  group('Parser fuzzing & corruption hardening (T5.05)', () {
    const baseElement = <String, Object?>{
      'id': 'el-1',
      'type': 'rectangle',
      'x': 10,
      'y': 20,
      'width': 100,
      'height': 80,
      'angle': 0,
      'strokeColor': '#1e1e1e',
      'backgroundColor': '#a5d8ff',
      'fillStyle': 'hachure',
      'strokeWidth': 2,
      'strokeStyle': 'solid',
      'roughness': 1,
      'opacity': 100,
      'seed': 42,
      'version': 1,
      'versionNonce': 99,
      'isDeleted': false,
      'groupIds': <String>[],
      'updated': 1700000000000,
      'locked': false,
    };

    test('Scene.fromJsonString and SceneRestore survive 250 fuzzed inputs', () {
      final rng = math.Random(20261228);
      const types = <String>[
        'rectangle',
        'ellipse',
        'diamond',
        'line',
        'arrow',
        'freedraw',
        'text',
        'image',
        'frame',
        'embeddable',
        'iframe',
        'magicframe',
        'draw',
        'unknown_future_type',
      ];

      for (var i = 0; i < 250; i++) {
        final mutated = Map<String, Object?>.of(baseElement)
          ..['type'] = types[rng.nextInt(types.length)];
        final raw = _mutateJsonField(rng, mutated);

        try {
          final restored = SceneRestore.restoreSceneFromJsonString(raw);
          // Re-serializing must not crash either.
          expect(restored.toJsonString(), isA<String>());
          // Generating drawables for active elements must not crash.
          for (final element in restored.activeElements) {
            generateElementDrawables(element);
          }
        } on FormatException {
          // FormatException is the accepted rejection contract.
        }

        try {
          final parsed = Scene.fromJsonString(raw);
          expect(parsed.toJsonString(), isA<String>());
        } on FormatException {
          // Accepted rejection contract.
        }
      }
    });

    test('malformed JSON strings only throw FormatException', () {
      const badInputs = <String>[
        '',
        '   ',
        'null',
        '[]',
        '123',
        '"hello"',
        'true',
        '{',
        '{"elements":',
        '{"elements": "not-a-list"}',
        '{"elements": [1, 2, null, "x"]}',
        '{"type":"excalidraw","elements":[{"id":null,"type":null}]}',
      ];

      for (final raw in badInputs) {
        try {
          SceneRestore.restoreSceneFromJsonString(raw);
        } on FormatException {
          // Expected for invalid/non-object JSON.
        }
        try {
          ExcalidrawLibrary.fromJsonString(raw);
        } on FormatException {
          // Expected for invalid library JSON.
        }
        // Clipboard parser must never throw.
        expect(() => ExcalidrawClipboardData.tryParse(raw), returnsNormally);
      }
    });

    test('ExcalidrawLibraryCodec.parse survives 120 fuzzed inputs', () {
      final rng = math.Random(987654321);
      for (var i = 0; i < 120; i++) {
        final payload = jsonEncode(<String, Object?>{
          'type': rng.nextBool() ? 'excalidrawlib' : 'wrong',
          'version': rng.nextBool() ? 2 : 1,
          'libraryItems': rng.nextBool()
              ? _randomJsonValue(rng, depth: 1)
              : <Object?>[
                  _randomJsonValue(rng, depth: 1),
                  <String, Object?>{
                    'id': _randomJsonValue(rng, depth: 3),
                    'status': _randomJsonValue(rng, depth: 3),
                    'created': _randomJsonValue(rng, depth: 3),
                    'elements': _randomJsonValue(rng, depth: 1),
                  },
                ],
        });
        try {
          final lib = ExcalidrawLibrary.fromJsonString(payload);
          expect(lib.toJsonString(), isA<String>());
        } on FormatException {
          // Accepted rejection contract.
        }
      }
    });

    test('corrupt PNG, SVG, and zlib streams fail cleanly', () {
      final rng = math.Random(424242);

      // Corrupt zlib bytes
      for (var i = 0; i < 100; i++) {
        final len = rng.nextInt(64);
        final bytes = Uint8List.fromList(
          List<int>.generate(len, (_) => rng.nextInt(256)),
        );
        try {
          zlibDecode(bytes);
        } on FormatException {
          // Expected.
        }
      }

      // Corrupt PNGs (bad signature, truncated, overflowing chunk length)
      final badPngs = <Uint8List>[
        Uint8List(0),
        Uint8List.fromList(const <int>[1, 2, 3, 4]),
        Uint8List.fromList(const <int>[
          137, 80, 78, 71, 13, 10, 26, 10, // valid signature
          0xFF, 0xFF, 0xFF, 0xFF, // huge chunk length
          0x74, 0x45, 0x58, 0x74, // tEXt
        ]),
        Uint8List.fromList(const <int>[
          137, 80, 78, 71, 13, 10, 26, 10,
          0, 0, 0, 4, // length 4
          0x74, 0x45, 0x58, 0x74, // tEXt
          0x61, 0x62, // truncated
        ]),
      ];
      for (final png in badPngs) {
        expect(hasEmbeddedSceneInPng(png), isFalse);
        expect(extractSceneJsonFromPngBytes(png), isNull);
        expect(() => sceneFromEmbeddedPng(png), throwsFormatException);
      }

      // Corrupt SVGs
      const badSvgs = <String>[
        '',
        '<svg></svg>',
        '<svg><!-- payload-start -->not-base64<!-- payload-end --></svg>',
        '<svg><!-- payload-version:2 --><!-- payload-start -->{"bad":}<!-- payload-end --></svg>',
        '<svg><!-- payload-start -->abc',
      ];
      for (final svg in badSvgs) {
        try {
          sceneFromEmbeddedSvg(svg);
        } on FormatException {
          // Expected.
        }
      }
    });

    test('ShapeCache enforces maxEntries LRU bound under churn', () {
      const cap = 200;
      final cache = ShapeCache(maxEntries: cap);

      for (var i = 0; i < 1500; i++) {
        final el = ExcalidrawRectangleElement(
          id: 'rect-$i',
          x: i * 10.0,
          y: 0,
          width: 40,
          height: 30,
          seed: i,
        );
        cache.drawablesFor(el, () => generateElementDrawables(el));
        expect(cache.length, lessThanOrEqualTo(cap));
      }

      expect(cache.length, cap);
      cache.clear();
      expect(cache.length, 0);
    });
  });
}
