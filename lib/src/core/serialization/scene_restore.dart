import 'dart:convert';
import 'dart:math' as math;

import '../model/app_state.dart';
import '../model/binary_files.dart';
import '../model/excalidraw_element.dart';
import '../model/json_utils.dart';
import '../model/scene.dart';

/// Legacy schema normalization and repair (`restore`) matching Excalidraw
/// `v0.18.1` (`S0.13` / `ADR-0006`).
///
/// Intentional divergences from Excalidraw `v0.18.1`:
/// - Unknown future element types are preserved opaquely (`T1.05`).
/// - Fixes upstream bugs for missing `points`, `NaN` `lineHeight` on legacy
///   `"font"` strings, and overwritten `isSidebarDocked` migrations.
class SceneRestore {
  const SceneRestore._();

  static const Map<String, int> _fontFamilyByName = <String, int>{
    'Virgil': 1,
    'Helvetica': 2,
    'Cascadia': 3,
    'Excalifont': 5,
    'Nunito': 6,
    'Lilita One': 7,
    'Comic Shanns': 8,
    'Liberation Sans': 9,
  };

  static const Map<int, double> _defaultLineHeightByFont = <int, double>{
    1: 1.25,
    2: 1.15,
    3: 1.2,
    5: 1.25,
    6: 1.35,
    7: 1.15,
    8: 1.25,
    9: 1.15,
  };

  static const int _defaultFontFamily = 5;
  static const int _roundnessLegacy = 1;
  static const int _roundnessProportional = 2;

  static const Set<String> _adaptiveRadiusTypes = <String>{
    'rectangle',
    'embeddable',
    'iframe',
    'image',
  };

  static const Set<String> _knownElementTypes = <String>{
    'rectangle',
    'diamond',
    'ellipse',
    'line',
    'draw',
    'arrow',
    'freedraw',
    'text',
    'image',
    'frame',
    'magicframe',
    'iframe',
    'embeddable',
  };

  static const Set<String> _allowedTools = <String>{
    'selection',
    'text',
    'rectangle',
    'diamond',
    'ellipse',
    'line',
    'image',
    'arrow',
    'freedraw',
    'custom',
    'frame',
    'embeddable',
    'hand',
  };

  /// Restores and normalizes a [Scene] from a raw `.excalidraw` JSON string.
  static Scene restoreSceneFromJsonString(
    String jsonString, {
    bool repairBindings = true,
  }) {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map) {
      throw const FormatException(
        'Expected Excalidraw scene root to be a JSON object.',
      );
    }
    return restoreSceneFromJson(
      decoded.map((k, v) => MapEntry(k.toString(), v)),
      repairBindings: repairBindings,
    );
  }

  /// Restores and normalizes a [Scene] from a raw `.excalidraw` JSON map.
  static Scene restoreSceneFromJson(
    Map<String, Object?> json, {
    bool repairBindings = true,
  }) {
    final rawElements = json['elements'];
    final elements = restoreElements(
      rawElements is List ? rawElements.cast<Object?>() : null,
      repairBindings: repairBindings,
    );

    final rawAppState = json['appState'];
    final appState = restoreAppState(
      rawAppState is Map
          ? rawAppState.map((k, v) => MapEntry(k.toString(), v))
          : null,
    );

    final rawFiles = json['files'];
    final files = rawFiles is Map
        ? BinaryFiles.fromJson(
            rawFiles.map((k, v) => MapEntry(k.toString(), v)),
          )
        : const BinaryFiles.empty();

    final unknown = <String, Object?>{};
    for (final entry in json.entries) {
      if (!Scene.knownKeys.contains(entry.key)) {
        unknown[entry.key] = entry.value;
      }
    }

    return Scene(
      type: parseJsonString(json['type'], fallback: 'excalidraw'),
      version: parseJsonInt(json['version'], fallback: 2),
      source: parseJsonString(
        json['source'],
        fallback: 'https://excalidraw.com',
      ),
      elements: elements,
      appState: appState,
      files: files,
      unknownProperties: unknown,
    );
  }

  /// Restores and normalizes a raw JSON `elements` list into typed
  /// [ExcalidrawElement] instances.
  static List<ExcalidrawElement> restoreElements(
    List<Object?>? rawElements, {
    bool repairBindings = true,
  }) {
    final normalizedMaps = _restoreElementsMaps(
      rawElements,
      repairBindings: repairBindings,
    );
    return normalizedMaps.map(ExcalidrawElement.fromJson).toList();
  }

  /// Restores and normalizes an `appState` JSON map into an [AppState].
  static AppState restoreAppState(Map<String, Object?>? rawAppState) {
    final app = rawAppState ?? const <String, Object?>{};
    final out = Map<String, Object?>.from(app);

    // Zoom migration: support numeric or { value } object, clamped [0.1, 30].
    var rawZoom = 1.0;
    final z = app['zoom'];
    if (z is num && z.isFinite) {
      rawZoom = z.toDouble();
    } else if (z is Map) {
      final val = z['value'];
      if (val is num && val.isFinite) {
        rawZoom = val.toDouble();
      }
    }
    final normZoom = _clamp(_round6(rawZoom), 0.1, 30);
    out['zoom'] = <String, Object?>{'value': normZoom};

    // gridSize & gridStep clamped [1, 100].
    final gsRaw = app['gridSize'];
    final gridSize = _clamp(
      ((gsRaw is num && gsRaw.isFinite) ? gsRaw.toDouble() : 20.0)
          .roundToDouble(),
      1,
      100,
    ).toInt();
    out['gridSize'] = gridSize;

    final gstRaw = app['gridStep'];
    final gridStep = _clamp(
      ((gstRaw is num && gstRaw.isFinite) ? gstRaw.toDouble() : 5.0)
          .roundToDouble(),
      1,
      100,
    ).toInt();
    out['gridStep'] = gridStep;

    // Legacy openSidebar string -> { name: 'default' }.
    if (app.containsKey('openSidebar') && app['openSidebar'] is String) {
      out['openSidebar'] = <String, Object?>{'name': 'default'};
    }

    // Legacy isSidebarDocked -> defaultSidebarDockedPreference (after defaults).
    if (app.containsKey('isSidebarDocked') ||
        app.containsKey('defaultSidebarDockedPreference')) {
      final rawDocked = app['isSidebarDocked'];
      final rawPref = app['defaultSidebarDockedPreference'];
      final docked = rawDocked is bool
          ? rawDocked
          : (rawPref is bool && rawPref);
      out['defaultSidebarDockedPreference'] = docked;
    }

    // Validate activeTool if present; reset transient tools/cursorButton.
    final rawTool = app['activeTool'];
    if (rawTool is Map) {
      final toolType = rawTool['type'];
      final validType = toolType is String && _allowedTools.contains(toolType)
          ? toolType
          : 'selection';
      out['activeTool'] = <String, Object?>{
        'type': validType,
        'customType': null,
        'locked': rawTool['locked'] == true,
        'lastActiveTool': null,
      };
    }
    if (app.containsKey('cursorButton')) {
      out['cursorButton'] = 'up';
    }
    if (app.containsKey('editingFrame')) {
      out['editingFrame'] = null;
    }

    return AppState.fromJson(out);
  }

  /// Sanitizes an element `link` URL matching Excalidraw's `normalizeLink`.
  static String? normalizeLink(Object? rawLink) {
    if (rawLink is! String) {
      return null;
    }
    final trimmed = rawLink.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final escaped = trimmed.replaceAll('"', '&quot;');
    final lower = escaped.replaceAll(RegExp(r'[\x00-\x20]'), '').toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('data:') ||
        lower.startsWith('vbscript:')) {
      return 'about:blank';
    }
    return escaped;
  }

  static List<Map<String, Object?>> _restoreElementsMaps(
    List<Object?>? rawElements, {
    required bool repairBindings,
  }) {
    var genCounter = 0;
    int nextId() => genCounter++;

    final seenIds = <String>{};
    final restored = <Map<String, Object?>>[];

    for (final item in rawElements ?? const <Object?>[]) {
      if (item is! Map) {
        continue;
      }
      final raw = item.map((k, v) => MapEntry(k.toString(), v));
      if (raw['type'] == 'selection') {
        continue;
      }
      if (_isInvisiblySmallElement(raw)) {
        continue;
      }

      final migrated = _restoreSingleElement(raw, nextId);
      final rawMigratedId = migrated['id'];
      var id = rawMigratedId is String ? rawMigratedId : null;
      if (id != null && seenIds.contains(id)) {
        id = 'dup-${nextId()}';
        migrated['id'] = id;
      }
      if (id != null) {
        seenIds.add(id);
      }
      restored.add(migrated);
    }

    if (!repairBindings) {
      return restored;
    }

    final byId = <String, Map<String, Object?>>{
      for (final el in restored)
        if (el['id'] is String) el['id']! as String: el,
    };

    for (final el in restored) {
      if (!_knownElementTypes.contains(el['type'])) {
        continue;
      }

      // 1. Repair dangling frameId.
      final frameId = el['frameId'];
      if (frameId is String && !byId.containsKey(frameId)) {
        el['frameId'] = null;
      }

      // 2. Repair container / boundElements consistency.
      if (el['type'] == 'text' && el['containerId'] is String) {
        final cid = el['containerId']! as String;
        final container = byId[cid];
        if (container == null) {
          el['containerId'] = null;
        } else if (el['isDeleted'] != true) {
          final rawBe = container['boundElements'];
          final be = rawBe is List
              ? rawBe
                    .whereType<Map<Object?, Object?>>()
                    .map((b) => b.map((k, v) => MapEntry(k.toString(), v)))
                    .toList()
              : <Map<String, Object?>>[];
          if (!be.any((b) => b['id'] == el['id'])) {
            be.add(<String, Object?>{'type': 'text', 'id': el['id']});
            container['boundElements'] = be;
          }
        }
      } else if (el['boundElements'] is List) {
        final seenBound = <String>{};
        final nextBound = <Map<String, Object?>>[];
        for (final b in el['boundElements']! as List<Object?>) {
          if (b is! Map) {
            continue;
          }
          final rawBid = b['id'];
          final bid = rawBid is String ? rawBid : null;
          if (bid == null || seenBound.contains(bid)) {
            continue;
          }
          final target = byId[bid];
          if (target == null) {
            continue;
          }
          seenBound.add(bid);
          if (target['isDeleted'] == true) {
            continue;
          }
          nextBound.add(b.map((k, v) => MapEntry(k.toString(), v)));
          if (target['type'] == 'text' && target['containerId'] == null) {
            target['containerId'] = el['id'];
          }
        }
        el['boundElements'] = nextBound;
      }

      // 3. Repair dangling linear bindings.
      if (el['type'] == 'line' || el['type'] == 'arrow') {
        final sb = el['startBinding'];
        if (sb is Map &&
            (!byId.containsKey(sb['elementId']) || el['type'] != 'arrow')) {
          el['startBinding'] = null;
        }
        final eb = el['endBinding'];
        if (eb is Map &&
            (!byId.containsKey(eb['elementId']) || el['type'] != 'arrow')) {
          el['endBinding'] = null;
        }
      }

      // 4. Repair extreme self-bound elbow arrows (|coord| > 1e6).
      if (el['type'] == 'arrow' && el['elbowed'] == true) {
        final pts = el['points']! as List<Object?>;
        final rawSb = el['startBinding'];
        final rawEb = el['endBinding'];
        final sb = rawSb is Map<String, Object?> ? rawSb : null;
        final eb = rawEb is Map<String, Object?> ? rawEb : null;
        if (sb != null &&
            eb != null &&
            sb['elementId'] == eb['elementId'] &&
            pts.length > 1 &&
            pts.any((p) {
              if (p is! List || p.length < 2) {
                return false;
              }
              final px = p[0];
              final py = p[1];
              return (px is num && px.abs() > 1e6) ||
                  (py is num && py.abs() > 1e6);
            })) {
          final bound = byId[sb['elementId']];
          if (bound != null) {
            final bw = parseJsonDouble(bound['width']);
            final bh = parseJsonDouble(bound['height']);
            el['x'] = parseJsonDouble(bound['x']) + bw / 2;
            el['y'] = parseJsonDouble(bound['y']) - 5;
            el['width'] = bw;
            el['height'] = bh;
            el['points'] = <List<double>>[
              <double>[0, 0],
              <double>[0, -10],
              <double>[bw / 2 + 5, -10],
              <double>[bw / 2 + 5, bh / 2 + 5],
            ];
          }
        }
      }
    }

    return restored;
  }

  static Map<String, Object?> _restoreSingleElement(
    Map<String, Object?> input,
    int Function() nextSeedId,
  ) {
    final el = Map<String, Object?>.from(input);
    final rawType = el['type'];
    final type = rawType is String ? rawType : null;

    switch (type) {
      case 'text':
        el.remove('rawText');
        var fontSize = parseJsonDouble(el['fontSize'], fallback: 20);
        var fontFamily = parseJsonInt(
          el['fontFamily'],
          fallback: _defaultFontFamily,
        );
        final legacyFont = el['font'];
        if (legacyFont is String) {
          final parts = legacyFont.split(' ');
          fontSize = double.tryParse(parts[0].replaceAll('px', '')) ?? 20.0;
          final famName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
          fontFamily = _fontFamilyByName[famName] ?? _defaultFontFamily;
        }
        final text = parseJsonString(el['text']);
        final height = parseJsonDouble(el['height']);
        final rawLh = el['lineHeight'];
        final double lineHeight;
        if (rawLh is num && rawLh != 0) {
          lineHeight = rawLh.toDouble();
        } else if (height != 0 && fontSize != 0) {
          lineHeight = _detectLineHeight(text, height, fontSize);
        } else {
          lineHeight = _defaultLineHeightByFont[fontFamily] ?? 1.25;
        }

        final rawOriginalText = el['originalText'];
        final restored = _restoreBaseProperties(el, <String, Object?>{
          'fontSize': fontSize,
          'fontFamily': fontFamily,
          'text': text,
          'textAlign': el['textAlign'] ?? 'left',
          'verticalAlign': el['verticalAlign'] ?? 'top',
          'containerId': el['containerId'],
          'originalText':
              rawOriginalText is String && rawOriginalText.isNotEmpty
              ? rawOriginalText
              : text,
          'autoResize': el['autoResize'] ?? true,
          'lineHeight': lineHeight,
        }, nextSeedId);
        if (text.isEmpty && restored['isDeleted'] != true) {
          restored['originalText'] = '';
          restored['isDeleted'] = true;
          restored['version'] = (restored['version']! as int) + 1;
        }
        return restored;

      case 'freedraw':
        return _restoreBaseProperties(el, <String, Object?>{
          'points': el['points'] ?? const <Object?>[],
          'lastCommittedPoint': null,
          'simulatePressure': el['simulatePressure'] ?? true,
          'pressures': el['pressures'] ?? const <Object?>[],
        }, nextSeedId);

      case 'image':
        return _restoreBaseProperties(el, <String, Object?>{
          'status': el['status'] ?? 'pending',
          'fileId': el['fileId'],
          'scale': el['scale'] ?? const <int>[1, 1],
          'crop': el['crop'],
        }, nextSeedId);

      case 'line':
      case 'draw':
        final normalized = _normalizeLinearPoints(el);
        return _restoreBaseProperties(el, <String, Object?>{
          'type': type == 'draw' ? 'line' : type,
          'startBinding': _repairBinding(el, el['startBinding']),
          'endBinding': _repairBinding(el, el['endBinding']),
          'lastCommittedPoint': null,
          'startArrowhead': el['startArrowhead'],
          'endArrowhead': el['endArrowhead'],
          'points': normalized.points,
          'x': normalized.x,
          'y': normalized.y,
          'width': normalized.width,
          'height': normalized.height,
        }, nextSeedId);

      case 'arrow':
        final normalized = _normalizeLinearPoints(el);
        final extra = <String, Object?>{
          'type': 'arrow',
          'startBinding': _repairBinding(el, el['startBinding']),
          'endBinding': _repairBinding(el, el['endBinding']),
          'lastCommittedPoint': null,
          'startArrowhead': el['startArrowhead'],
          'endArrowhead': el.containsKey('endArrowhead')
              ? el['endArrowhead']
              : 'arrow',
          'points': normalized.points,
          'x': normalized.x,
          'y': normalized.y,
          'elbowed': el['elbowed'] ?? false,
          'width': normalized.width,
          'height': normalized.height,
        };
        if (el['elbowed'] == true) {
          extra['fixedSegments'] = el['fixedSegments'];
          extra['startIsSpecial'] = el['startIsSpecial'];
          extra['endIsSpecial'] = el['endIsSpecial'];
        }
        return _restoreBaseProperties(el, extra, nextSeedId);

      case 'frame':
      case 'magicframe':
        return _restoreBaseProperties(el, <String, Object?>{
          'name': el['name'],
        }, nextSeedId);

      case 'rectangle':
      case 'ellipse':
      case 'diamond':
      case 'iframe':
      case 'embeddable':
        return _restoreBaseProperties(
          el,
          const <String, Object?>{},
          nextSeedId,
        );

      default:
        // Preserve unknown future element types opaquely (T1.05 / ADR-0006).
        return Map<String, Object?>.from(el);
    }
  }

  static ({
    List<List<double>> points,
    double x,
    double y,
    double width,
    double height,
  })
  _normalizeLinearPoints(Map<String, Object?> el) {
    final w = parseJsonDouble(el['width']);
    final h = parseJsonDouble(el['height']);
    var x = parseJsonDouble(el['x']);
    var y = parseJsonDouble(el['y']);
    final rawPts = el['points'];

    List<List<double>> pts;
    if (rawPts is! List || rawPts.length < 2) {
      pts = <List<double>>[
        <double>[0, 0],
        <double>[w, h],
      ];
    } else {
      final parsedPts = <List<double>>[];
      for (final p in rawPts) {
        if (p is List && p.length >= 2) {
          final px = p[0];
          final py = p[1];
          if (px is num && py is num && px.isFinite && py.isFinite) {
            parsedPts.add(<double>[px.toDouble(), py.toDouble()]);
          }
        }
      }
      pts = parsedPts.length >= 2
          ? parsedPts
          : <List<double>>[
              <double>[0, 0],
              <double>[w, h],
            ];
    }

    if (pts[0][0] != 0.0 || pts[0][1] != 0.0) {
      final ox = pts[0][0];
      final oy = pts[0][1];
      x += ox;
      y += oy;
      pts = pts.map((p) => <double>[p[0] - ox, p[1] - oy]).toList();
    }

    final xs = pts.map((p) => p[0]);
    final ys = pts.map((p) => p[1]);
    return (
      points: pts,
      x: x,
      y: y,
      width: xs.reduce(math.max) - xs.reduce(math.min),
      height: ys.reduce(math.max) - ys.reduce(math.min),
    );
  }

  static Map<String, Object?> _restoreBaseProperties(
    Map<String, Object?> raw,
    Map<String, Object?> extra,
    int Function() nextSeedId,
  ) {
    final rawType = extra['type'] ?? raw['type'];
    final type = rawType is String && rawType.isNotEmpty ? rawType : 'unknown';
    var x = parseJsonDouble(extra['x'] ?? raw['x']);
    var y = parseJsonDouble(extra['y'] ?? raw['y']);
    var width = parseJsonDouble(extra['width'] ?? raw['width']);
    var height = parseJsonDouble(extra['height'] ?? raw['height']);

    if (width < 0) {
      width = width.abs();
      x -= width;
    }
    if (height < 0) {
      height = height.abs();
      y -= height;
    }

    final roundness =
        raw['roundness'] ??
        (raw['strokeSharpness'] == 'round'
            ? <String, Object?>{
                'type': _adaptiveRadiusTypes.contains(type)
                    ? _roundnessLegacy
                    : _roundnessProportional,
              }
            : null);

    final rawBoundIds = raw['boundElementIds'];
    final boundElements = rawBoundIds is List
        ? rawBoundIds
              .map((id) => <String, Object?>{'type': 'arrow', 'id': id})
              .toList()
        : (raw['boundElements'] ?? <Object?>[]);

    final out = Map<String, Object?>.from(raw);
    out['type'] = type;
    final version = parseJsonInt(raw['version'], fallback: 1);
    out['version'] = version == 0 ? 1 : version;
    out['versionNonce'] = parseJsonInt(raw['versionNonce']);
    out['index'] = raw['index'];
    out['isDeleted'] = parseJsonBool(raw['isDeleted'], fallback: false);
    final rawId = raw['id'];
    out['id'] = rawId is String && rawId.isNotEmpty
        ? rawId
        : 'gen-${nextSeedId()}';
    out['fillStyle'] = raw['fillStyle'] ?? 'solid';
    out['strokeWidth'] = parseJsonDouble(raw['strokeWidth'], fallback: 2);
    out['strokeStyle'] = raw['strokeStyle'] ?? 'solid';
    out['roughness'] = parseJsonDouble(raw['roughness'], fallback: 1);
    out['opacity'] = parseJsonInt(raw['opacity'], fallback: 100);
    out['angle'] = parseJsonDouble(raw['angle']);
    out['strokeColor'] = raw['strokeColor'] ?? '#1e1e1e';
    out['backgroundColor'] = raw['backgroundColor'] ?? 'transparent';
    out['seed'] = parseJsonInt(raw['seed'], fallback: 1);
    out['groupIds'] = raw['groupIds'] ?? const <Object?>[];
    out['frameId'] = raw['frameId'];
    out['roundness'] = roundness;
    out['boundElements'] = boundElements;
    out['updated'] = parseJsonInt(raw['updated']);
    out['link'] = raw['link'] != null ? normalizeLink(raw['link']) : null;
    out['locked'] = parseJsonBool(raw['locked'], fallback: false);

    out.addAll(extra);
    out['x'] = x;
    out['y'] = y;
    out['width'] = width;
    out['height'] = height;
    return out;
  }

  static Map<String, Object?>? _repairBinding(
    Map<String, Object?> el,
    Object? rawBinding,
  ) {
    if (rawBinding is! Map) {
      return null;
    }
    final map = rawBinding.map((k, v) => MapEntry(k.toString(), v));
    final focus = parseJsonDouble(map['focus']);
    if (el['elbowed'] == true) {
      final fp = map['fixedPoint'];
      if (fp is List && fp.length >= 2 && fp[0] is num && fp[1] is num) {
        var rx = (fp[0]! as num).toDouble();
        var ry = (fp[1]! as num).toDouble();
        if ((rx - 0.5).abs() < 0.0001) {
          rx = 0.5001;
        }
        if ((ry - 0.5).abs() < 0.0001) {
          ry = 0.5001;
        }
        return <String, Object?>{
          ...map,
          'focus': focus,
          'fixedPoint': <double>[rx, ry],
        };
      }
      return null;
    }
    return <String, Object?>{...map, 'focus': focus};
  }

  static bool _isInvisiblySmallElement(Map<String, Object?> el) {
    final type = el['type'];
    if (type is! String || !_knownElementTypes.contains(type)) {
      return false;
    }
    if (type == 'line' || type == 'arrow' || type == 'freedraw') {
      final pts = el['points'];
      if (pts is! List) {
        return false;
      }
      return pts.length < 2;
    }
    final w = parseJsonDouble(el['width']);
    final h = parseJsonDouble(el['height']);
    return w == 0.0 && h == 0.0;
  }

  static double _detectLineHeight(String text, double height, double fontSize) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n').length;
    return height / lines / fontSize;
  }

  static double _clamp(double v, double minV, double maxV) =>
      v < minV ? minV : (v > maxV ? maxV : v);

  static double _round6(double v) => (v * 1e6).roundToDouble() / 1e6;
}
