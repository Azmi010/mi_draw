import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class OracleOp {
  const OracleOp({required this.op, required this.data});

  final String op;
  final List<double> data;

  factory OracleOp.fromJson(Map<String, dynamic> json) {
    return OracleOp(
      op: json['op'] as String,
      data: (json['data'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
    );
  }
}

class OracleOpSet {
  const OracleOpSet({
    required this.type,
    required this.ops,
    required this.svgPathExact,
    required this.svgPathRounded,
  });

  final String type;
  final List<OracleOp> ops;
  final String svgPathExact;
  final String svgPathRounded;

  factory OracleOpSet.fromJson(Map<String, dynamic> json) {
    return OracleOpSet(
      type: json['type'] as String,
      ops: (json['ops'] as List<dynamic>)
          .map((e) => OracleOp.fromJson(e as Map<String, dynamic>))
          .toList(),
      svgPathExact: json['svgPathExact'] as String,
      svgPathRounded: json['svgPathRounded'] as String,
    );
  }
}

class OracleDrawable {
  const OracleDrawable({required this.shape, required this.sets});

  final String shape;
  final List<OracleOpSet> sets;

  factory OracleDrawable.fromJson(Map<String, dynamic> json) {
    return OracleDrawable(
      shape: json['shape'] as String,
      sets: (json['sets'] as List<dynamic>)
          .map((e) => OracleOpSet.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class OracleFreehand {
  const OracleFreehand({required this.outline, required this.svgPath});

  final List<List<double>> outline;
  final String svgPath;

  factory OracleFreehand.fromJson(Map<String, dynamic> json) {
    return OracleFreehand(
      outline: (json['outline'] as List<dynamic>)
          .map(
            (pt) => (pt as List<dynamic>)
                .map((v) => (v as num).toDouble())
                .toList(),
          )
          .toList(),
      svgPath: json['svgPath'] as String,
    );
  }
}

class OracleElement {
  const OracleElement({
    required this.id,
    required this.type,
    required this.isDeleted,
    required this.seed,
    required this.version,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.angle,
    required this.absoluteCoords,
    required this.bounds,
    required this.drawables,
    this.freehand,
    this.textInfo,
  });

  final String id;
  final String type;
  final bool isDeleted;
  final int seed;
  final int version;
  final double x;
  final double y;
  final double width;
  final double height;
  final double angle;
  final List<double> absoluteCoords;
  final List<double> bounds;
  final List<OracleDrawable> drawables;
  final OracleFreehand? freehand;
  final Map<String, dynamic>? textInfo;

  factory OracleElement.fromJson(Map<String, dynamic> json) {
    return OracleElement(
      id: json['id'] as String,
      type: json['type'] as String,
      isDeleted: json['isDeleted'] as bool,
      seed: (json['seed'] as num).toInt(),
      version: (json['version'] as num).toInt(),
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
      angle: (json['angle'] as num).toDouble(),
      absoluteCoords: (json['absoluteCoords'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      bounds: (json['bounds'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      drawables: (json['drawables'] as List<dynamic>)
          .map((e) => OracleDrawable.fromJson(e as Map<String, dynamic>))
          .toList(),
      freehand: json['freehand'] == null
          ? null
          : OracleFreehand.fromJson(json['freehand'] as Map<String, dynamic>),
      textInfo: json['textInfo'] as Map<String, dynamic>?,
    );
  }
}

class OracleScene {
  const OracleScene({
    required this.oracleVersion,
    required this.excalidrawVersion,
    required this.sourceFile,
    required this.sceneBounds,
    required this.elementCount,
    required this.nonDeletedCount,
    required this.elements,
    this.svgFile,
    this.pngFile,
  });

  final int oracleVersion;
  final String excalidrawVersion;
  final String sourceFile;
  final String? svgFile;
  final String? pngFile;
  final List<double> sceneBounds;
  final int elementCount;
  final int nonDeletedCount;
  final List<OracleElement> elements;

  static OracleScene fromFile(File file) {
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return OracleScene.fromJson(decoded);
  }

  factory OracleScene.fromJson(Map<String, dynamic> json) {
    return OracleScene(
      oracleVersion: (json['oracleVersion'] as num).toInt(),
      excalidrawVersion: json['excalidrawVersion'] as String,
      sourceFile: json['sourceFile'] as String,
      svgFile: json['svgFile'] as String?,
      pngFile: json['pngFile'] as String?,
      sceneBounds: (json['sceneBounds'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      elementCount: (json['elementCount'] as num).toInt(),
      nonDeletedCount: (json['nonDeletedCount'] as num).toInt(),
      elements: (json['elements'] as List<dynamic>)
          .map((e) => OracleElement.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  String? readSvg(Directory oracleDir) {
    if (svgFile == null) return null;
    return File('${oracleDir.path}/$svgFile').readAsStringSync();
  }

  Uint8List? readPngBytes(Directory oracleDir) {
    if (pngFile == null) return null;
    return File('${oracleDir.path}/$pngFile').readAsBytesSync();
  }
}
