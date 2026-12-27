import 'dart:convert';
import 'dart:typed_data';

import '../model/scene.dart';
import 'scene_restore.dart';
import 'zlib_codec.dart';

/// MIME type used by Excalidraw for embedded scene payloads in PNG and SVG.
const String excalidrawMimeType = 'application/vnd.excalidraw+json';

/// Legacy PNG `tEXt` keyword accepted when decoding older embedded scenes.
const String legacyExcalidrawPngKeyword = 'application/json';

/// Payload schema version emitted inside Excalidraw SVG `<metadata>`.
const int excalidrawSvgPayloadVersion = 2;

/// Encoding version field inside Excalidraw's `EncodedData` envelope.
const String excalidrawEncodingVersion = '1';

/// SVG marker preceding the base64-encoded scene payload.
const String excalidrawSvgPayloadStart = '<!-- payload-start -->';

/// SVG marker following the base64-encoded scene payload.
const String excalidrawSvgPayloadEnd = '<!-- payload-end -->';

/// PNG file signature (8 bytes).
const List<int> _pngSignature = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
];

/// Encodes [text] into Excalidraw's `EncodedData` JSON envelope matching
/// `packages/excalidraw/data/encode.ts`:
///
/// ```json
/// {"version":"1","encoding":"bstring","compressed":true,"encoded":"..."}
/// ```
///
/// The `encoded` field is a Latin-1 byte string (`bstring`) containing either
/// zlib-deflated UTF-8 bytes (when [compress] is `true`) or raw UTF-8 bytes.
String encodeExcalidrawPayload(String text, {bool compress = true}) {
  final utf8Bytes = utf8.encode(text);
  final payloadBytes = compress
      ? zlibEncode(utf8Bytes)
      : Uint8List.fromList(utf8Bytes);
  final bstring = latin1.decode(payloadBytes);
  return jsonEncode(<String, Object>{
    'version': excalidrawEncodingVersion,
    'encoding': 'bstring',
    'compressed': compress,
    'encoded': bstring,
  });
}

/// Decodes an Excalidraw `EncodedData` JSON envelope back into the raw scene
/// JSON string.
///
/// Also accepts already-unwrapped scene JSON strings for backwards
/// compatibility with legacy exports.
///
/// Throws a [FormatException] if the payload cannot be decoded.
String decodeExcalidrawPayload(String payloadJson) {
  final decoded = jsonDecode(payloadJson);
  if (decoded is! Map<String, Object?>) {
    throw const FormatException(
      'Excalidraw metadata payload must be a JSON object.',
    );
  }

  final encodedValue = decoded['encoded'];
  if (encodedValue == null && decoded.containsKey('elements')) {
    return payloadJson;
  }
  if (encodedValue is! String) {
    throw const FormatException(
      'Missing string "encoded" field in Excalidraw payload.',
    );
  }

  final encoding = decoded['encoding'];
  final compressed = decoded['compressed'] == true;

  Uint8List bytes;
  if (encoding == 'bstring' || encoding == null) {
    bytes = Uint8List.fromList(latin1.encode(encodedValue));
  } else if (encoding == 'base64') {
    bytes = base64Decode(encodedValue.replaceAll(RegExp(r'\s+'), ''));
  } else {
    throw FormatException('Unsupported Excalidraw payload encoding: $encoding');
  }

  final rawBytes = compressed ? zlibDecode(bytes) : bytes;
  return utf8.decode(rawBytes);
}

// ---------------------------------------------------------------------------
// SVG metadata embedding & extraction
// ---------------------------------------------------------------------------

/// Builds an Excalidraw v0.18.1-compatible `<metadata>` block containing
/// [sceneJson].
String buildExcalidrawSvgMetadata(String sceneJson, {bool compress = true}) {
  final envelopeJson = encodeExcalidrawPayload(sceneJson, compress: compress);
  final b64 = base64Encode(latin1.encode(envelopeJson));
  return '<metadata>\n'
      '<!-- payload-type:$excalidrawMimeType -->\n'
      '<!-- payload-version:$excalidrawSvgPayloadVersion -->\n'
      '$excalidrawSvgPayloadStart\n'
      '$b64\n'
      '$excalidrawSvgPayloadEnd\n'
      '</metadata>';
}

/// Returns `true` if [svg] contains an Excalidraw embedded scene payload.
bool hasEmbeddedSceneInSvg(String svg) =>
    svg.contains('payload-type:$excalidrawMimeType') &&
    svg.contains(excalidrawSvgPayloadStart) &&
    svg.contains(excalidrawSvgPayloadEnd);

/// Extracts and decodes the embedded scene JSON string from [svg], or returns
/// `null` if [svg] does not contain an embedded Excalidraw scene.
///
/// Supports both `payload-version:2` (compressed `EncodedData` envelope) and
/// legacy `payload-version:1` (base64-encoded UTF-8 JSON).
String? extractSceneJsonFromSvg(String svg) {
  if (!svg.contains('payload-type:$excalidrawMimeType')) {
    return null;
  }

  final startIdx = svg.indexOf(excalidrawSvgPayloadStart);
  final endIdx = svg.indexOf(excalidrawSvgPayloadEnd);
  if (startIdx == -1 || endIdx == -1 || endIdx <= startIdx) {
    return null;
  }

  final rawPayload = svg
      .substring(startIdx + excalidrawSvgPayloadStart.length, endIdx)
      .replaceAll(RegExp(r'\s+'), '');
  if (rawPayload.isEmpty) {
    return null;
  }

  final versionMatch = RegExp(r'payload-version:(\d+)').firstMatch(svg);
  final version = int.tryParse(versionMatch?.group(1) ?? '') ?? 1;

  final decodedBytes = base64Decode(rawPayload);
  if (version >= 2) {
    final envelopeJson = latin1.decode(decodedBytes);
    return decodeExcalidrawPayload(envelopeJson);
  }
  return utf8.decode(decodedBytes);
}

/// Decodes and restores an embedded [Scene] from an `.excalidraw.svg` string.
///
/// Throws a [FormatException] if [svg] does not contain a valid embedded scene.
Scene sceneFromEmbeddedSvg(String svg, {bool restoreLegacy = true}) {
  final sceneJson = extractSceneJsonFromSvg(svg);
  if (sceneJson == null) {
    throw const FormatException(
      'SVG does not contain an embedded Excalidraw scene.',
    );
  }
  return restoreLegacy
      ? SceneRestore.restoreSceneFromJsonString(sceneJson)
      : Scene.fromJson(jsonDecode(sceneJson) as Map<String, Object?>);
}

// ---------------------------------------------------------------------------
// PNG chunk embedding & extraction
// ---------------------------------------------------------------------------

/// Embeds [sceneJson] into [pngBytes] as a `tEXt` chunk with keyword
/// `application/vnd.excalidraw+json` matching Excalidraw's
/// `encodePngMetadata`.
///
/// Any existing Excalidraw scene `tEXt` chunk is replaced so repeated exports
/// do not accumulate duplicate payloads.
Uint8List embedSceneInPngBytes(
  Uint8List pngBytes,
  String sceneJson, {
  bool compress = true,
}) {
  _validatePngSignature(pngBytes);

  final envelopeJson = encodeExcalidrawPayload(sceneJson, compress: compress);
  final keywordBytes = latin1.encode(excalidrawMimeType);
  final valueBytes = latin1.encode(envelopeJson);
  final chunkData = Uint8List(keywordBytes.length + 1 + valueBytes.length)
    ..setRange(0, keywordBytes.length, keywordBytes)
    ..[keywordBytes.length] = 0
    ..setRange(
      keywordBytes.length + 1,
      keywordBytes.length + 1 + valueBytes.length,
      valueBytes,
    );

  final newChunk = _buildPngChunk(const <int>[
    0x74,
    0x45,
    0x58,
    0x74,
  ], chunkData);

  final out = BytesBuilder(copy: false)..add(_pngSignature);
  var offset = _pngSignature.length;
  var inserted = false;

  while (offset + 12 <= pngBytes.length) {
    final length = _readUint32BE(pngBytes, offset);
    final chunkEnd = offset + 12 + length;
    if (chunkEnd > pngBytes.length) {
      throw const FormatException('Truncated PNG chunk.');
    }

    final type = _readChunkType(pngBytes, offset + 4);
    if (_isExcalidrawTextChunk(pngBytes, offset + 8, length, type)) {
      offset = chunkEnd;
      continue;
    }

    if (type == 'IEND' && !inserted) {
      out.add(newChunk);
      inserted = true;
    }

    out.add(Uint8List.sublistView(pngBytes, offset, chunkEnd));
    offset = chunkEnd;
    if (type == 'IEND') {
      break;
    }
  }

  if (!inserted) {
    throw const FormatException('PNG is missing an IEND chunk.');
  }
  return out.takeBytes();
}

/// Returns `true` if [pngBytes] contains an embedded Excalidraw scene chunk.
bool hasEmbeddedSceneInPng(Uint8List pngBytes) =>
    extractSceneJsonFromPngBytes(pngBytes) != null;

/// Extracts and decodes the embedded scene JSON string from [pngBytes], or
/// returns `null` if no embedded Excalidraw scene chunk is found.
///
/// Supports `tEXt` (standard Excalidraw output), `zTXt`, and `iTXt` chunks with
/// keyword `application/vnd.excalidraw+json` (or legacy `application/json`).
String? extractSceneJsonFromPngBytes(Uint8List pngBytes) {
  if (pngBytes.length < _pngSignature.length) {
    return null;
  }
  for (var i = 0; i < _pngSignature.length; i++) {
    if (pngBytes[i] != _pngSignature[i]) {
      return null;
    }
  }

  var offset = _pngSignature.length;
  while (offset + 12 <= pngBytes.length) {
    final length = _readUint32BE(pngBytes, offset);
    final dataStart = offset + 8;
    final chunkEnd = dataStart + length + 4;
    if (chunkEnd > pngBytes.length) {
      throw const FormatException('Truncated PNG chunk.');
    }

    final type = _readChunkType(pngBytes, offset + 4);
    if (type == 'tEXt' || type == 'zTXt' || type == 'iTXt') {
      final chunkView = Uint8List.sublistView(
        pngBytes,
        dataStart,
        dataStart + length,
      );
      final extracted = _extractTextChunkPayload(type, chunkView);
      if (extracted != null) {
        return extracted;
      }
    }

    offset = chunkEnd;
    if (type == 'IEND') {
      break;
    }
  }
  return null;
}

/// Decodes and restores an embedded [Scene] from `.excalidraw.png` bytes.
///
/// Throws a [FormatException] if [pngBytes] does not contain a valid embedded
/// scene.
Scene sceneFromEmbeddedPng(Uint8List pngBytes, {bool restoreLegacy = true}) {
  final sceneJson = extractSceneJsonFromPngBytes(pngBytes);
  if (sceneJson == null) {
    throw const FormatException(
      'PNG does not contain an embedded Excalidraw scene.',
    );
  }
  return restoreLegacy
      ? SceneRestore.restoreSceneFromJsonString(sceneJson)
      : Scene.fromJson(jsonDecode(sceneJson) as Map<String, Object?>);
}

void _validatePngSignature(Uint8List bytes) {
  if (bytes.length < _pngSignature.length) {
    throw const FormatException('Data is too short to be a valid PNG.');
  }
  for (var i = 0; i < _pngSignature.length; i++) {
    if (bytes[i] != _pngSignature[i]) {
      throw const FormatException('Invalid PNG signature.');
    }
  }
}

bool _isExcalidrawTextChunk(
  Uint8List pngBytes,
  int dataStart,
  int length,
  String type,
) {
  if (type != 'tEXt' && type != 'zTXt' && type != 'iTXt') {
    return false;
  }
  final chunkView = Uint8List.sublistView(
    pngBytes,
    dataStart,
    dataStart + length,
  );
  final nullIdx = chunkView.indexOf(0);
  if (nullIdx <= 0) return false;
  final keyword = latin1.decode(chunkView.sublist(0, nullIdx));
  return keyword == excalidrawMimeType || keyword == legacyExcalidrawPngKeyword;
}

String? _extractTextChunkPayload(String type, Uint8List chunkData) {
  final nullIdx = chunkData.indexOf(0);
  if (nullIdx <= 0) return null;
  final keyword = latin1.decode(chunkData.sublist(0, nullIdx));
  if (keyword != excalidrawMimeType && keyword != legacyExcalidrawPngKeyword) {
    return null;
  }

  if (type == 'tEXt') {
    final text = latin1.decode(chunkData.sublist(nullIdx + 1));
    return decodeExcalidrawPayload(text);
  }

  if (type == 'zTXt') {
    if (nullIdx + 2 > chunkData.length) return null;
    final compressionMethod = chunkData[nullIdx + 1];
    if (compressionMethod != 0) {
      throw FormatException(
        'Unsupported PNG zTXt compression method: $compressionMethod',
      );
    }
    final inflated = zlibDecode(chunkData.sublist(nullIdx + 2));
    final text = latin1.decode(inflated);
    return decodeExcalidrawPayload(text);
  }

  // iTXt: keyword \0 compressionFlag compressionMethod langTag \0 transKey \0 text
  if (nullIdx + 3 > chunkData.length) return null;
  final compressionFlag = chunkData[nullIdx + 1];
  final compressionMethod = chunkData[nullIdx + 2];
  var pos = chunkData.indexOf(0, nullIdx + 3); // end of language tag
  if (pos == -1) return null;
  pos = chunkData.indexOf(0, pos + 1); // end of translated keyword
  if (pos == -1) return null;
  final payloadBytes = chunkData.sublist(pos + 1);
  if (compressionFlag == 1) {
    if (compressionMethod != 0) {
      throw FormatException(
        'Unsupported PNG iTXt compression method: $compressionMethod',
      );
    }
    final inflated = zlibDecode(payloadBytes);
    return decodeExcalidrawPayload(utf8.decode(inflated));
  }
  return decodeExcalidrawPayload(utf8.decode(payloadBytes));
}

Uint8List _buildPngChunk(List<int> typeBytes, Uint8List data) {
  final length = data.length;
  final chunk = Uint8List(12 + length);
  _writeUint32BE(chunk, 0, length);
  chunk
    ..setRange(4, 8, typeBytes)
    ..setRange(8, 8 + length, data);
  final checksum = crc32(chunk, 4, 8 + length);
  _writeUint32BE(chunk, 8 + length, checksum);
  return chunk;
}

int _readUint32BE(Uint8List bytes, int offset) =>
    ((bytes[offset] << 24) |
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3]) >>>
    0;

void _writeUint32BE(Uint8List bytes, int offset, int value) {
  bytes[offset] = (value >>> 24) & 0xFF;
  bytes[offset + 1] = (value >>> 16) & 0xFF;
  bytes[offset + 2] = (value >>> 8) & 0xFF;
  bytes[offset + 3] = value & 0xFF;
}

String _readChunkType(Uint8List bytes, int offset) =>
    String.fromCharCodes(Uint8List.sublistView(bytes, offset, offset + 4));
