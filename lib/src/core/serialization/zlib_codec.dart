import 'dart:typed_data';

/// Pure-Dart RFC 1950 (zlib) and CRC-32 utilities with zero `dart:io` or
/// Flutter dependencies so scene embedding works identically on mobile,
/// desktop, web, and pure Dart VM.

final Uint32List _crc32Table = _buildCrc32Table();

Uint32List _buildCrc32Table() {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      if ((c & 1) != 0) {
        c = 0xEDB88320 ^ (c >>> 1);
      } else {
        c = c >>> 1;
      }
    }
    table[n] = c;
  }
  return table;
}

/// Computes the IEEE 802.3 CRC-32 checksum over [bytes] (used by PNG chunks).
int crc32(List<int> bytes, [int start = 0, int? end]) {
  final limit = end ?? bytes.length;
  var c = 0xFFFFFFFF;
  for (var i = start; i < limit; i++) {
    c = _crc32Table[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// Computes the RFC 1950 Adler-32 checksum over [bytes].
int adler32(List<int> bytes, [int start = 0, int? end]) {
  const modAdler = 65521;
  final limit = end ?? bytes.length;
  var a = 1;
  var b = 0;
  for (var i = start; i < limit; i++) {
    a = (a + (bytes[i] & 0xFF)) % modAdler;
    b = (b + a) % modAdler;
  }
  return ((b << 16) | a) & 0xFFFFFFFF;
}

/// Encodes [input] as an RFC 1950 zlib stream.
///
/// When [compress] is `true` (default), compresses using RFC 1951 LZ77 with
/// fixed Huffman codes. When `false`, wraps [input] in uncompressed stored
/// DEFLATE blocks.
Uint8List zlibEncode(List<int> input, {bool compress = true}) {
  final data = input is Uint8List ? input : Uint8List.fromList(input);
  // RFC 1950 header: CM=8 (deflate), CINFO=7 (32K window), FLEVEL=2 (default).
  final writer = _BitWriter()
    ..writeByte(0x78)
    ..writeByte(0x9C);

  if (!compress || data.length < 16) {
    _writeStoredBlocks(writer, data);
  } else {
    _writeFixedHuffmanBlock(writer, data);
  }

  final checksum = adler32(data);
  writer
    ..writeByte((checksum >>> 24) & 0xFF)
    ..writeByte((checksum >>> 16) & 0xFF)
    ..writeByte((checksum >>> 8) & 0xFF)
    ..writeByte(checksum & 0xFF);

  return writer.toBytes();
}

/// Decodes an RFC 1950 zlib stream (supporting stored, fixed Huffman, and
/// dynamic Huffman DEFLATE blocks) and verifies the Adler-32 checksum.
///
/// Throws a [FormatException] if the stream is malformed or corrupted.
Uint8List zlibDecode(List<int> input) {
  final data = input is Uint8List ? input : Uint8List.fromList(input);
  if (data.length < 6) {
    throw const FormatException('Zlib stream is too short.');
  }

  final cmf = data[0];
  final flg = data[1];
  if ((cmf & 0x0F) != 8) {
    throw const FormatException('Unsupported zlib compression method.');
  }
  if ((cmf >>> 4) > 7) {
    throw const FormatException('Invalid zlib window size.');
  }
  if (((cmf << 8) + flg) % 31 != 0) {
    throw const FormatException('Invalid zlib header checksum.');
  }
  if ((flg & 0x20) != 0) {
    throw const FormatException('Preset zlib dictionaries are not supported.');
  }

  final reader = _BitReader(data, 2);
  final out = BytesBuilder(copy: false);
  final window = _SlidingWindow();

  var isFinal = false;
  while (!isFinal) {
    isFinal = reader.readBits(1) == 1;
    final btype = reader.readBits(2);
    switch (btype) {
      case 0:
        _inflateStoredBlock(reader, out, window);
      case 1:
        _inflateHuffmanBlock(
          reader,
          out,
          window,
          _fixedLitLenTable,
          _fixedDistTable,
        );
      case 2:
        final tables = _readDynamicHuffmanTables(reader);
        _inflateHuffmanBlock(reader, out, window, tables.$1, tables.$2);
      default:
        throw const FormatException('Invalid DEFLATE block type.');
    }
  }

  reader.alignToByte();
  final expectedChecksum =
      (reader.readByte() << 24) |
      (reader.readByte() << 16) |
      (reader.readByte() << 8) |
      reader.readByte();
  final result = out.takeBytes();
  final actualChecksum = adler32(result);
  if (actualChecksum != expectedChecksum) {
    throw const FormatException('Zlib Adler-32 checksum mismatch.');
  }
  return result;
}

// ---------------------------------------------------------------------------
// DEFLATE encoder (stored blocks & fixed Huffman + LZ77)
// ---------------------------------------------------------------------------

void _writeStoredBlocks(_BitWriter writer, Uint8List data) {
  var offset = 0;
  do {
    final remaining = data.length - offset;
    final blockLen = remaining > 65535 ? 65535 : remaining;
    final isFinal = offset + blockLen >= data.length;
    final nlen = (~blockLen) & 0xFFFF;
    writer
      ..writeBits(isFinal ? 1 : 0, 1)
      ..writeBits(0, 2) // BTYPE = 00 (stored)
      ..alignToByte()
      ..writeByte(blockLen & 0xFF)
      ..writeByte((blockLen >>> 8) & 0xFF)
      ..writeByte(nlen & 0xFF)
      ..writeByte((nlen >>> 8) & 0xFF);
    for (var i = 0; i < blockLen; i++) {
      writer.writeByte(data[offset + i]);
    }
    offset += blockLen;
  } while (offset < data.length);
}

void _writeFixedHuffmanBlock(_BitWriter writer, Uint8List data) {
  writer
    ..writeBits(1, 1) // BFINAL = 1
    ..writeBits(1, 2); // BTYPE = 01 (fixed Huffman)

  const windowSize = 32768;
  const maxMatch = 258;
  const minMatch = 3;
  const hashMask = 0x7FFF;
  final head = Int32List(hashMask + 1)..fillRange(0, hashMask + 1, -1);
  final prev = Int32List(data.length)..fillRange(0, data.length, -1);

  int hash3(int pos) =>
      ((data[pos] << 10) ^ (data[pos + 1] << 5) ^ data[pos + 2]) & hashMask;

  void insertHash(int pos) {
    if (pos + 2 >= data.length) return;
    final h = hash3(pos);
    prev[pos] = head[h];
    head[h] = pos;
  }

  var pos = 0;
  while (pos < data.length) {
    var bestLen = 0;
    var bestDist = 0;

    if (pos + minMatch <= data.length) {
      final h = hash3(pos);
      var candidate = head[h];
      var chainLeft = 32;
      while (candidate >= 0 && pos - candidate <= windowSize && chainLeft > 0) {
        final limit = data.length - pos < maxMatch
            ? data.length - pos
            : maxMatch;
        var len = 0;
        while (len < limit && data[candidate + len] == data[pos + len]) {
          len++;
        }
        if (len > bestLen) {
          bestLen = len;
          bestDist = pos - candidate;
          if (len == maxMatch) break;
        }
        candidate = prev[candidate];
        chainLeft--;
      }
      insertHash(pos);
    }

    if (bestLen >= minMatch) {
      _writeFixedLengthDistance(writer, bestLen, bestDist);
      for (var i = 1; i < bestLen; i++) {
        insertHash(pos + i);
      }
      pos += bestLen;
    } else {
      _writeFixedLitLen(writer, data[pos]);
      pos++;
    }
  }

  // End-of-block symbol (256).
  _writeFixedLitLen(writer, 256);
  writer.alignToByte();
}

void _writeFixedLitLen(_BitWriter writer, int sym) {
  int code;
  int bits;
  if (sym <= 143) {
    code = 0x30 + sym;
    bits = 8;
  } else if (sym <= 255) {
    code = 0x190 + (sym - 144);
    bits = 9;
  } else if (sym <= 279) {
    code = sym - 256;
    bits = 7;
  } else {
    code = 0xC0 + (sym - 280);
    bits = 8;
  }
  writer.writeBitsMsbFirst(code, bits);
}

void _writeFixedLengthDistance(_BitWriter writer, int length, int distance) {
  var lenIdx = _lengthBase.length - 1;
  while (lenIdx > 0 && _lengthBase[lenIdx] > length) {
    lenIdx--;
  }
  _writeFixedLitLen(writer, 257 + lenIdx);
  final lenExtra = _lengthExtra[lenIdx];
  if (lenExtra > 0) {
    writer.writeBits(length - _lengthBase[lenIdx], lenExtra);
  }

  var distIdx = _distBase.length - 1;
  while (distIdx > 0 && _distBase[distIdx] > distance) {
    distIdx--;
  }
  writer.writeBitsMsbFirst(distIdx, 5);
  final distExtra = _distExtra[distIdx];
  if (distExtra > 0) {
    writer.writeBits(distance - _distBase[distIdx], distExtra);
  }
}

// ---------------------------------------------------------------------------
// DEFLATE decoder (stored, fixed Huffman, dynamic Huffman)
// ---------------------------------------------------------------------------

void _inflateStoredBlock(
  _BitReader reader,
  BytesBuilder out,
  _SlidingWindow window,
) {
  reader.alignToByte();
  final len = reader.readByte() | (reader.readByte() << 8);
  final nlen = reader.readByte() | (reader.readByte() << 8);
  if ((len ^ nlen) != 0xFFFF) {
    throw const FormatException('Invalid stored DEFLATE block length.');
  }
  for (var i = 0; i < len; i++) {
    final byte = reader.readByte();
    out.addByte(byte);
    window.push(byte);
  }
}

void _inflateHuffmanBlock(
  _BitReader reader,
  BytesBuilder out,
  _SlidingWindow window,
  _HuffmanTable litLenTable,
  _HuffmanTable distTable,
) {
  while (true) {
    final sym = litLenTable.decode(reader);
    if (sym < 256) {
      out.addByte(sym);
      window.push(sym);
    } else if (sym == 256) {
      return;
    } else {
      final lenIdx = sym - 257;
      if (lenIdx < 0 || lenIdx >= _lengthBase.length) {
        throw FormatException('Invalid DEFLATE length symbol: $sym');
      }
      final length =
          _lengthBase[lenIdx] +
          (_lengthExtra[lenIdx] > 0
              ? reader.readBits(_lengthExtra[lenIdx])
              : 0);

      final distSym = distTable.decode(reader);
      if (distSym < 0 || distSym >= _distBase.length) {
        throw FormatException('Invalid DEFLATE distance symbol: $distSym');
      }
      final distance =
          _distBase[distSym] +
          (_distExtra[distSym] > 0 ? reader.readBits(_distExtra[distSym]) : 0);

      for (var i = 0; i < length; i++) {
        final byte = window.atDistance(distance);
        out.addByte(byte);
        window.push(byte);
      }
    }
  }
}

(_HuffmanTable, _HuffmanTable) _readDynamicHuffmanTables(_BitReader reader) {
  final hlit = reader.readBits(5) + 257;
  final hdist = reader.readBits(5) + 1;
  final hclen = reader.readBits(4) + 4;

  final codeLenLengths = List<int>.filled(19, 0);
  for (var i = 0; i < hclen; i++) {
    codeLenLengths[_codeLenOrder[i]] = reader.readBits(3);
  }
  final codeLenTable = _HuffmanTable.fromLengths(codeLenLengths);

  final total = hlit + hdist;
  final lengths = List<int>.filled(total, 0);
  var i = 0;
  while (i < total) {
    final sym = codeLenTable.decode(reader);
    if (sym <= 15) {
      lengths[i++] = sym;
    } else if (sym == 16) {
      if (i == 0) {
        throw const FormatException('Invalid repeat code at start of table.');
      }
      final repeat = reader.readBits(2) + 3;
      final prevLen = lengths[i - 1];
      for (var r = 0; r < repeat && i < total; r++) {
        lengths[i++] = prevLen;
      }
    } else if (sym == 17) {
      final repeat = reader.readBits(3) + 3;
      i += repeat;
    } else if (sym == 18) {
      final repeat = reader.readBits(7) + 11;
      i += repeat;
    } else {
      throw FormatException('Invalid code length symbol: $sym');
    }
  }
  if (i > total) {
    throw const FormatException('Huffman code length table overflow.');
  }

  return (
    _HuffmanTable.fromLengths(lengths.sublist(0, hlit)),
    _HuffmanTable.fromLengths(lengths.sublist(hlit, total)),
  );
}

// ---------------------------------------------------------------------------
// Tables & helpers
// ---------------------------------------------------------------------------

const List<int> _codeLenOrder = <int>[
  16,
  17,
  18,
  0,
  8,
  7,
  9,
  6,
  10,
  5,
  11,
  4,
  12,
  3,
  13,
  2,
  14,
  1,
  15,
];

const List<int> _lengthBase = <int>[
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  13,
  15,
  17,
  19,
  23,
  27,
  31,
  35,
  43,
  51,
  59,
  67,
  83,
  99,
  115,
  131,
  163,
  195,
  227,
  258,
];

const List<int> _lengthExtra = <int>[
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  1,
  1,
  1,
  1,
  2,
  2,
  2,
  2,
  3,
  3,
  3,
  3,
  4,
  4,
  4,
  4,
  5,
  5,
  5,
  5,
  0,
];

const List<int> _distBase = <int>[
  1,
  2,
  3,
  4,
  5,
  7,
  9,
  13,
  17,
  25,
  33,
  49,
  65,
  97,
  129,
  193,
  257,
  385,
  513,
  769,
  1025,
  1537,
  2049,
  3073,
  4097,
  6145,
  8193,
  12289,
  16385,
  24577,
];

const List<int> _distExtra = <int>[
  0,
  0,
  0,
  0,
  1,
  1,
  2,
  2,
  3,
  3,
  4,
  4,
  5,
  5,
  6,
  6,
  7,
  7,
  8,
  8,
  9,
  9,
  10,
  10,
  11,
  11,
  12,
  12,
  13,
  13,
];

final _HuffmanTable _fixedLitLenTable = _HuffmanTable.fromLengths(
  List<int>.generate(288, (i) {
    if (i <= 143) return 8;
    if (i <= 255) return 9;
    if (i <= 279) return 7;
    return 8;
  }),
);

final _HuffmanTable _fixedDistTable = _HuffmanTable.fromLengths(
  List<int>.filled(32, 5),
);

class _HuffmanTable {
  _HuffmanTable._(this._counts, this._symbols);

  factory _HuffmanTable.fromLengths(List<int> lengths) {
    const maxBits = 15;
    final counts = Int32List(maxBits + 1);
    for (final len in lengths) {
      if (len > 0) {
        if (len > maxBits) {
          throw FormatException('Huffman code length exceeds $maxBits: $len');
        }
        counts[len]++;
      }
    }

    final offsets = Int32List(maxBits + 1);
    var sum = 0;
    for (var bits = 1; bits <= maxBits; bits++) {
      offsets[bits] = sum;
      sum += counts[bits];
    }

    final symbols = Int32List(lengths.length);
    for (var sym = 0; sym < lengths.length; sym++) {
      final len = lengths[sym];
      if (len != 0) {
        symbols[offsets[len]++] = sym;
      }
    }
    return _HuffmanTable._(counts, symbols);
  }

  final Int32List _counts;
  final Int32List _symbols;

  int decode(_BitReader reader) {
    var code = 0;
    var first = 0;
    var index = 0;
    for (var len = 1; len <= 15; len++) {
      code |= reader.readBits(1);
      final count = _counts[len];
      if (code - count < first) {
        return _symbols[index + (code - first)];
      }
      index += count;
      first += count;
      first <<= 1;
      code <<= 1;
    }
    throw const FormatException('Invalid Huffman code in DEFLATE stream.');
  }
}

class _SlidingWindow {
  static const int _size = 32768;
  final Uint8List _buf = Uint8List(_size);
  int _pos = 0;
  int _filled = 0;

  void push(int byte) {
    _buf[_pos] = byte;
    _pos = (_pos + 1) & (_size - 1);
    if (_filled < _size) _filled++;
  }

  int atDistance(int distance) {
    if (distance <= 0 || distance > _filled) {
      throw FormatException(
        'Invalid DEFLATE back-reference distance: $distance',
      );
    }
    return _buf[(_pos - distance) & (_size - 1)];
  }
}

class _BitReader {
  _BitReader(this._data, this._bytePos);

  final Uint8List _data;
  int _bytePos;
  int _bitBuf = 0;
  int _bitCount = 0;

  int readBits(int count) {
    while (_bitCount < count) {
      if (_bytePos >= _data.length) {
        throw const FormatException('Unexpected end of DEFLATE stream.');
      }
      _bitBuf |= _data[_bytePos++] << _bitCount;
      _bitCount += 8;
    }
    final value = _bitBuf & ((1 << count) - 1);
    _bitBuf >>>= count;
    _bitCount -= count;
    return value;
  }

  void alignToByte() {
    _bitBuf = 0;
    _bitCount = 0;
  }

  int readByte() {
    alignToByte();
    if (_bytePos >= _data.length) {
      throw const FormatException('Unexpected end of zlib stream.');
    }
    return _data[_bytePos++];
  }
}

class _BitWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);
  int _bitBuf = 0;
  int _bitCount = 0;

  void writeBits(int value, int count) {
    _bitBuf |= (value & ((1 << count) - 1)) << _bitCount;
    _bitCount += count;
    while (_bitCount >= 8) {
      _out.addByte(_bitBuf & 0xFF);
      _bitBuf >>>= 8;
      _bitCount -= 8;
    }
  }

  void writeBitsMsbFirst(int value, int count) {
    var reversed = 0;
    for (var i = 0; i < count; i++) {
      reversed = (reversed << 1) | ((value >>> i) & 1);
    }
    writeBits(reversed, count);
  }

  void alignToByte() {
    if (_bitCount > 0) {
      _out.addByte(_bitBuf & 0xFF);
      _bitBuf = 0;
      _bitCount = 0;
    }
  }

  void writeByte(int value) {
    alignToByte();
    _out.addByte(value & 0xFF);
  }

  Uint8List toBytes() {
    alignToByte();
    return _out.takeBytes();
  }
}
