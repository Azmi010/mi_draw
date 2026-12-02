import 'dart:math' as math;

/// A parsed SVG path command segment (`M`, `L`, `C`, `Z`, etc.).
class SvgPathSegment {
  /// Creates a [SvgPathSegment] with command [key] and numeric [data].
  const SvgPathSegment(this.key, this.data);

  /// Single-character SVG path command key.
  final String key;

  /// Numeric arguments for this command.
  final List<double> data;
}

const Map<String, int> _commandParams = <String, int>{
  'A': 7,
  'a': 7,
  'C': 6,
  'c': 6,
  'H': 1,
  'h': 1,
  'L': 2,
  'l': 2,
  'M': 2,
  'm': 2,
  'Q': 4,
  'q': 4,
  'S': 4,
  's': 4,
  'T': 2,
  't': 2,
  'V': 1,
  'v': 1,
  'Z': 0,
  'z': 0,
};

enum _TokenType { command, number, eod }

class _PathToken {
  const _PathToken(this.type, this.text);

  final _TokenType type;
  final String text;
}

final RegExp _wsRe = RegExp(r'^[ \t\r\n,]+');
final RegExp _cmdRe = RegExp('^([aAcChHlLmMqQsStTvVzZ])');
final RegExp _numRe = RegExp(
  r'^(([-+]?[0-9]+(\.[0-9]*)?|[-+]?\.[0-9]+)([eE][-+]?[0-9]+)?)',
);

List<_PathToken> _tokenize(String input) {
  final tokens = <_PathToken>[];
  var d = input;
  while (d.isNotEmpty) {
    final wsMatch = _wsRe.firstMatch(d);
    if (wsMatch != null) {
      d = d.substring(wsMatch.end);
      continue;
    }
    final cmdMatch = _cmdRe.firstMatch(d);
    if (cmdMatch != null) {
      tokens.add(_PathToken(_TokenType.command, cmdMatch.group(1)!));
      d = d.substring(cmdMatch.end);
      continue;
    }
    final numMatch = _numRe.firstMatch(d);
    if (numMatch != null) {
      final value = double.parse(numMatch.group(1)!);
      tokens.add(_PathToken(_TokenType.number, value.toString()));
      d = d.substring(numMatch.end);
      continue;
    }
    return const [];
  }
  tokens.add(const _PathToken(_TokenType.eod, ''));
  return tokens;
}

/// Parses an SVG path data string [d] into raw [SvgPathSegment]s.
List<SvgPathSegment> parseSvgPath(String d) {
  final tokens = _tokenize(d);
  if (tokens.isEmpty) {
    return const [];
  }
  final segments = <SvgPathSegment>[];
  var mode = 'BOD';
  var index = 0;
  var token = tokens[index];

  while (token.type != _TokenType.eod) {
    int paramsCount;
    if (mode == 'BOD') {
      if (token.text == 'M' || token.text == 'm') {
        index++;
        paramsCount = _commandParams[token.text]!;
        mode = token.text;
      } else {
        return parseSvgPath('M0,0$d');
      }
    } else if (token.type == _TokenType.number) {
      paramsCount = _commandParams[mode] ?? -1;
      if (paramsCount < 0) {
        throw FormatException('Bad segment: $mode');
      }
    } else {
      index++;
      paramsCount = _commandParams[token.text] ?? -1;
      if (paramsCount < 0) {
        throw FormatException('Bad segment: ${token.text}');
      }
      mode = token.text;
    }

    if (index + paramsCount < tokens.length) {
      final params = <double>[];
      for (var i = index; i < index + paramsCount; i++) {
        final numToken = tokens[i];
        if (numToken.type == _TokenType.number) {
          params.add(double.parse(numToken.text));
        } else {
          throw FormatException('Param not a number: $mode,${numToken.text}');
        }
      }
      segments.add(SvgPathSegment(mode, params));
      index += paramsCount;
      token = tokens[index];
      if (mode == 'M') {
        mode = 'L';
      } else if (mode == 'm') {
        mode = 'l';
      }
    } else {
      throw const FormatException('Path data ended short');
    }
  }
  return segments;
}

/// Converts relative SVG path commands to absolute coordinates.
List<SvgPathSegment> absolutizeSvgPath(List<SvgPathSegment> segments) {
  var cx = 0.0;
  var cy = 0.0;
  var subx = 0.0;
  var suby = 0.0;
  final out = <SvgPathSegment>[];

  for (final seg in segments) {
    final key = seg.key;
    final data = seg.data;
    switch (key) {
      case 'M':
        out.add(SvgPathSegment('M', List<double>.from(data)));
        cx = data[0];
        cy = data[1];
        subx = cx;
        suby = cy;
      case 'm':
        cx += data[0];
        cy += data[1];
        out.add(SvgPathSegment('M', [cx, cy]));
        subx = cx;
        suby = cy;
      case 'L':
        out.add(SvgPathSegment('L', List<double>.from(data)));
        cx = data[0];
        cy = data[1];
      case 'l':
        cx += data[0];
        cy += data[1];
        out.add(SvgPathSegment('L', [cx, cy]));
      case 'C':
        out.add(SvgPathSegment('C', List<double>.from(data)));
        cx = data[4];
        cy = data[5];
      case 'c':
        final newData = [
          data[0] + cx,
          data[1] + cy,
          data[2] + cx,
          data[3] + cy,
          data[4] + cx,
          data[5] + cy,
        ];
        out.add(SvgPathSegment('C', newData));
        cx = newData[4];
        cy = newData[5];
      case 'Q':
        out.add(SvgPathSegment('Q', List<double>.from(data)));
        cx = data[2];
        cy = data[3];
      case 'q':
        final newData = [
          data[0] + cx,
          data[1] + cy,
          data[2] + cx,
          data[3] + cy,
        ];
        out.add(SvgPathSegment('Q', newData));
        cx = newData[2];
        cy = newData[3];
      case 'A':
        out.add(SvgPathSegment('A', List<double>.from(data)));
        cx = data[5];
        cy = data[6];
      case 'a':
        cx += data[5];
        cy += data[6];
        out.add(
          SvgPathSegment('A', [
            data[0],
            data[1],
            data[2],
            data[3],
            data[4],
            cx,
            cy,
          ]),
        );
      case 'H':
        out.add(SvgPathSegment('H', List<double>.from(data)));
        cx = data[0];
      case 'h':
        cx += data[0];
        out.add(SvgPathSegment('H', [cx]));
      case 'V':
        out.add(SvgPathSegment('V', List<double>.from(data)));
        cy = data[0];
      case 'v':
        cy += data[0];
        out.add(SvgPathSegment('V', [cy]));
      case 'S':
        out.add(SvgPathSegment('S', List<double>.from(data)));
        cx = data[2];
        cy = data[3];
      case 's':
        final newData = [
          data[0] + cx,
          data[1] + cy,
          data[2] + cx,
          data[3] + cy,
        ];
        out.add(SvgPathSegment('S', newData));
        cx = newData[2];
        cy = newData[3];
      case 'T':
        out.add(SvgPathSegment('T', List<double>.from(data)));
        cx = data[0];
        cy = data[1];
      case 't':
        cx += data[0];
        cy += data[1];
        out.add(SvgPathSegment('T', [cx, cy]));
      case 'Z':
      case 'z':
        out.add(const SvgPathSegment('Z', []));
        cx = subx;
        cy = suby;
    }
  }
  return out;
}

/// Normalizes absolute SVG path segments to only `M`, `L`, `C`, and `Z`.
List<SvgPathSegment> normalizeSvgPath(List<SvgPathSegment> segments) {
  final out = <SvgPathSegment>[];
  var lastType = '';
  var cx = 0.0;
  var cy = 0.0;
  var subx = 0.0;
  var suby = 0.0;
  var lcx = 0.0;
  var lcy = 0.0;

  for (final seg in segments) {
    final key = seg.key;
    final data = seg.data;
    switch (key) {
      case 'M':
        out.add(SvgPathSegment('M', List<double>.from(data)));
        cx = data[0];
        cy = data[1];
        subx = cx;
        suby = cy;
      case 'C':
        out.add(SvgPathSegment('C', List<double>.from(data)));
        cx = data[4];
        cy = data[5];
        lcx = data[2];
        lcy = data[3];
      case 'L':
        out.add(SvgPathSegment('L', List<double>.from(data)));
        cx = data[0];
        cy = data[1];
      case 'H':
        cx = data[0];
        out.add(SvgPathSegment('L', [cx, cy]));
      case 'V':
        cy = data[0];
        out.add(SvgPathSegment('L', [cx, cy]));
      case 'S':
        final double cx1;
        final double cy1;
        if (lastType == 'C' || lastType == 'S') {
          cx1 = cx + (cx - lcx);
          cy1 = cy + (cy - lcy);
        } else {
          cx1 = cx;
          cy1 = cy;
        }
        out.add(SvgPathSegment('C', [cx1, cy1, ...data]));
        lcx = data[0];
        lcy = data[1];
        cx = data[2];
        cy = data[3];
      case 'T':
        final x = data[0];
        final y = data[1];
        final double x1;
        final double y1;
        if (lastType == 'Q' || lastType == 'T') {
          x1 = cx + (cx - lcx);
          y1 = cy + (cy - lcy);
        } else {
          x1 = cx;
          y1 = cy;
        }
        final cx1 = cx + 2 * (x1 - cx) / 3;
        final cy1 = cy + 2 * (y1 - cy) / 3;
        final cx2 = x + 2 * (x1 - x) / 3;
        final cy2 = y + 2 * (y1 - y) / 3;
        out.add(SvgPathSegment('C', [cx1, cy1, cx2, cy2, x, y]));
        lcx = x1;
        lcy = y1;
        cx = x;
        cy = y;
      case 'Q':
        final x1 = data[0];
        final y1 = data[1];
        final x = data[2];
        final y = data[3];
        final cx1 = cx + 2 * (x1 - cx) / 3;
        final cy1 = cy + 2 * (y1 - cy) / 3;
        final cx2 = x + 2 * (x1 - x) / 3;
        final cy2 = y + 2 * (y1 - y) / 3;
        out.add(SvgPathSegment('C', [cx1, cy1, cx2, cy2, x, y]));
        lcx = x1;
        lcy = y1;
        cx = x;
        cy = y;
      case 'A':
        final r1 = data[0].abs();
        final r2 = data[1].abs();
        final angle = data[2];
        final largeArcFlag = data[3];
        final sweepFlag = data[4];
        final x = data[5];
        final y = data[6];
        if (r1 == 0 || r2 == 0) {
          out.add(SvgPathSegment('C', [cx, cy, x, y, x, y]));
          cx = x;
          cy = y;
        } else if (cx != x || cy != y) {
          final curves = _arcToCubicCurves(
            cx,
            cy,
            x,
            y,
            r1,
            r2,
            angle,
            largeArcFlag,
            sweepFlag,
          );
          for (final curve in curves) {
            out.add(SvgPathSegment('C', curve));
          }
          cx = x;
          cy = y;
        }
      case 'Z':
        out.add(const SvgPathSegment('Z', []));
        cx = subx;
        cy = suby;
    }
    lastType = key;
  }
  return out;
}

double _degToRad(double degrees) => (math.pi * degrees) / 180.0;

(double, double) _rotate(double x, double y, double angleRad) => (
  x * math.cos(angleRad) - y * math.sin(angleRad),
  x * math.sin(angleRad) + y * math.cos(angleRad),
);

List<List<double>> _arcToCubicCurves(
  double x1,
  double y1,
  double x2,
  double y2,
  double r1,
  double r2,
  double angle,
  double largeArcFlag,
  double sweepFlag, [
  List<double>? recursive,
]) {
  final angleRad = _degToRad(angle);
  var params = <List<double>>[];

  double f1;
  double f2;
  double cx;
  double cy;
  var rx = r1;
  var ry = r2;
  var sx = x1;
  var sy = y1;
  var ex = x2;
  var ey = y2;

  if (recursive != null) {
    f1 = recursive[0];
    f2 = recursive[1];
    cx = recursive[2];
    cy = recursive[3];
  } else {
    (sx, sy) = _rotate(sx, sy, -angleRad);
    (ex, ey) = _rotate(ex, ey, -angleRad);

    final x = (sx - ex) / 2;
    final y = (sy - ey) / 2;
    var h = (x * x) / (rx * rx) + (y * y) / (ry * ry);
    if (h > 1) {
      h = math.sqrt(h);
      rx = h * rx;
      ry = h * ry;
    }

    final sign = largeArcFlag == sweepFlag ? -1 : 1;
    final r1Pow = rx * rx;
    final r2Pow = ry * ry;
    final left = r1Pow * r2Pow - r1Pow * y * y - r2Pow * x * x;
    final right = r1Pow * y * y + r2Pow * x * x;
    final k = sign * math.sqrt((left / right).abs());

    cx = k * rx * y / ry + (sx + ex) / 2;
    cy = k * -ry * x / rx + (sy + ey) / 2;

    f1 = math.asin(double.parse(((sy - cy) / ry).toStringAsFixed(9)));
    f2 = math.asin(double.parse(((ey - cy) / ry).toStringAsFixed(9)));

    if (sx < cx) {
      f1 = math.pi - f1;
    }
    if (ex < cx) {
      f2 = math.pi - f2;
    }
    if (f1 < 0) {
      f1 = math.pi * 2 + f1;
    }
    if (f2 < 0) {
      f2 = math.pi * 2 + f2;
    }
    if (sweepFlag != 0 && f1 > f2) {
      f1 = f1 - math.pi * 2;
    }
    if (sweepFlag == 0 && f2 > f1) {
      f2 = f2 - math.pi * 2;
    }
  }

  var df = f2 - f1;
  const maxArc = math.pi * 120 / 180;
  if (df.abs() > maxArc) {
    final f2Old = f2;
    final x2Old = ex;
    final y2Old = ey;

    if (sweepFlag != 0 && f2 > f1) {
      f2 = f1 + maxArc;
    } else {
      f2 = f1 - maxArc;
    }

    ex = cx + rx * math.cos(f2);
    ey = cy + ry * math.sin(f2);
    params = _arcToCubicCurves(
      ex,
      ey,
      x2Old,
      y2Old,
      rx,
      ry,
      angle,
      0,
      sweepFlag,
      [f2, f2Old, cx, cy],
    );
  }

  df = f2 - f1;
  final c1 = math.cos(f1);
  final s1 = math.sin(f1);
  final c2 = math.cos(f2);
  final s2 = math.sin(f2);
  final t = math.tan(df / 4);
  final hx = 4 / 3 * rx * t;
  final hy = 4 / 3 * ry * t;

  final m1 = [sx, sy];
  final m2 = [
    2 * m1[0] - (sx + hx * s1),
    2 * m1[1] - (sy - hy * c1),
  ];
  final m3 = [ex + hx * s2, ey - hy * c2];
  final m4 = [ex, ey];

  if (recursive != null) {
    return [m2, m3, m4, ...params];
  }

  final allParams = [m2, m3, m4, ...params];
  final curves = <List<double>>[];
  for (var i = 0; i < allParams.length; i += 3) {
    final r1p = _rotate(allParams[i][0], allParams[i][1], angleRad);
    final r2p = _rotate(allParams[i + 1][0], allParams[i + 1][1], angleRad);
    final r3p = _rotate(allParams[i + 2][0], allParams[i + 2][1], angleRad);
    curves.add([r1p.$1, r1p.$2, r2p.$1, r2p.$2, r3p.$1, r3p.$2]);
  }
  return curves;
}
