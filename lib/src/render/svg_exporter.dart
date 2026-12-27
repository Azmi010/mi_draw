import 'dart:math' as math;

import '../core/frame/frames.dart';
import '../core/freehand/excalidraw_freehand.dart';
import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/model/app_state.dart';
import '../core/model/element_enums.dart';
import '../core/model/element_flags.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/linear_elements.dart';
import '../core/model/scene.dart';
import '../core/model/shape_elements.dart';
import '../core/model/special_elements.dart';
import '../core/rough/excalidraw_rough_adapter.dart';
import '../core/rough/rough_types.dart';
import '../core/serialization/scene_embed.dart';
import 'z_order.dart';

/// Exports [scene] to an Excalidraw-compatible SVG document string.
///
/// Path coordinates are formatted to 2 decimal places (with trailing zeroes
/// stripped). Deleted elements and unrendered opaque elements (`embeddable`,
/// `iframe`, `magicframe`) are excluded from the output.
///
/// Advanced options (`T4.10`):
/// - [exportScale]: Multiplier applied to the SVG `width`/`height` attributes
///   while preserving `viewBox` in logical scene coordinates (must be finite
///   and `> 0`, defaults to `1`).
/// - [elementIds]: When provided, exports only elements whose `id` is in this
///   set.
/// - [exportFrame]: When provided, exports only the frame with that `id` and
///   its child elements (`element.frameId == exportFrame`).
/// - [includeFrameBorder]: Whether to render the frame border and label when
///   [exportFrame] is specified (defaults to `true`).
/// - [backgroundColor]: Overrides the background fill color when background
///   export is enabled.
/// - [embedScene]: When `true`, embeds the serialized [scene] inside the SVG
///   `<metadata>` element so it can be re-opened in Excalidraw or `mi_draw`
///   (`T5.01`).
String exportSceneToSvg(
  Scene scene, {
  bool? exportBackground,
  double exportPadding = 10,
  bool? exportWithDarkMode,
  double exportScale = 1,
  Set<String>? elementIds,
  String? exportFrame,
  bool includeFrameBorder = true,
  String? backgroundColor,
  bool embedScene = false,
}) {
  if (!exportScale.isFinite || exportScale <= 0) {
    throw ArgumentError.value(
      exportScale,
      'exportScale',
      'must be finite and > 0',
    );
  }

  final visibleElements = <ExcalidrawElement>[
    for (final element in elementsInZOrder(scene.elements))
      if (!element.isDeleted &&
          _isRenderableElement(element) &&
          _matchesExportFilter(
            element,
            elementIds: elementIds,
            exportFrame: exportFrame,
            includeFrameBorder: includeFrameBorder,
          ))
        element,
  ];

  final safePadding = exportPadding < 0 ? 0.0 : exportPadding;
  final bounds = visibleElements.isEmpty
      ? Bounds.zero
      : getCommonBounds(visibleElements);
  final width =
      (visibleElements.isEmpty ? 0.0 : bounds.width) + safePadding * 2;
  final height =
      (visibleElements.isEmpty ? 0.0 : bounds.height) + safePadding * 2;
  final offsetX = visibleElements.isEmpty
      ? safePadding
      : -bounds.minX + safePadding;
  final offsetY = visibleElements.isEmpty
      ? safePadding
      : -bounds.minY + safePadding;

  final appState = scene.appState;
  final includeBackground = exportBackground ?? appState.exportBackground;
  final isDark =
      exportWithDarkMode ??
      (appState.exportWithDarkMode || appState.theme == ExcalidrawTheme.dark);

  final defsBuffer = StringBuffer();
  final bodyBuffer = StringBuffer();
  final emittedSymbols = <String>{};
  final emittedClipPaths = <String>{};
  final framesById = getFramesById(visibleElements);

  for (final element in visibleElements) {
    final parentFrame = element.frameId != null
        ? framesById[element.frameId]
        : null;
    if (parentFrame != null) {
      final clipId = 'frame-clip-${_escapeAttr(parentFrame.id)}';
      if (emittedClipPaths.add(parentFrame.id)) {
        defsBuffer.write(
          '<clipPath id="$clipId">'
          '<rect x="${_fmt(parentFrame.x + offsetX)}" '
          'y="${_fmt(parentFrame.y + offsetY)}" '
          'width="${_fmt(parentFrame.width)}" '
          'height="${_fmt(parentFrame.height)}" '
          'rx="${_fmt(frameBorderRadius)}" ry="${_fmt(frameBorderRadius)}"'
          '/></clipPath>',
        );
      }
      bodyBuffer.write('<g clip-path="url(#$clipId)">');
    }

    final safeLink = isSafeLinkUrl(element.link) ? element.link!.trim() : null;
    if (safeLink != null) {
      bodyBuffer.write(
        '<a href="${_escapeAttr(safeLink)}" '
        'target="_blank" rel="noopener noreferrer">',
      );
    }

    switch (element) {
      case ExcalidrawFrameElement():
        final stroke = _escapeAttr(element.strokeColor);
        final label = _escapeAttr(getFrameDisplayName(element));
        bodyBuffer
          ..write(
            '<rect x="${_fmt(element.x + offsetX)}" '
            'y="${_fmt(element.y + offsetY)}" '
            'width="${_fmt(element.width)}" '
            'height="${_fmt(element.height)}" '
            'rx="${_fmt(frameBorderRadius)}" ry="${_fmt(frameBorderRadius)}" '
            'fill="none" stroke="$stroke" '
            'stroke-width="${_fmt(element.strokeWidth)}" '
            'data-id="${_escapeAttr(element.id)}"/>',
          )
          ..write(
            '<text x="${_fmt(element.x + offsetX)}" '
            'y="${_fmt(element.y + offsetY - frameLabelVerticalGap)}" '
            'font-size="${_fmt(frameLabelFontSize)}" fill="#8c8c8c">'
            '$label</text>',
          );
      case ExcalidrawRectangleElement() ||
          ExcalidrawEllipseElement() ||
          ExcalidrawDiamondElement():
        _writeShapeElement(bodyBuffer, element, offsetX, offsetY);
      case ExcalidrawLinearElement():
        _writeLinearElement(bodyBuffer, element, offsetX, offsetY);
      case ExcalidrawFreedrawElement():
        _writeFreedrawElement(bodyBuffer, element, offsetX, offsetY);
      case ExcalidrawTextElement():
        _writeTextElement(bodyBuffer, element, offsetX, offsetY);
      case ExcalidrawImageElement():
        _writeImageElement(
          defsBuffer,
          bodyBuffer,
          element,
          scene,
          offsetX,
          offsetY,
          emittedSymbols,
        );
      default:
        break;
    }

    if (safeLink != null) {
      bodyBuffer.write('</a>');
    }

    if (parentFrame != null) {
      bodyBuffer.write('</g>');
    }
  }

  final widthStr = _fmt(width);
  final heightStr = _fmt(height);
  final scaledWidthStr = _fmt(width * exportScale);
  final scaledHeightStr = _fmt(height * exportScale);
  final rawBgColor = backgroundColor ?? appState.viewBackgroundColor;
  final bgColor = isDark && rawBgColor.toLowerCase() == '#ffffff'
      ? '#121212'
      : rawBgColor;

  final out = StringBuffer()
    ..write(
      '<svg version="1.1" xmlns="http://www.w3.org/2000/svg" '
      'viewBox="0 0 $widthStr $heightStr" '
      'width="$scaledWidthStr" height="$scaledHeightStr"',
    );
  if (isDark) {
    out.write(' filter="invert(93%) hue-rotate(180deg)"');
  }
  final metadataXml = embedScene
      ? buildExcalidrawSvgMetadata(scene.toJsonString())
      : '<metadata/>';
  out
    ..write('><!-- svg-source:excalidraw -->$metadataXml<defs>')
    ..write(defsBuffer.toString())
    ..write('<style class="style-fonts"></style></defs>');
  if (includeBackground) {
    out.write(
      '<rect x="0" y="0" width="$widthStr" height="$heightStr" '
      'fill="${_escapeAttr(bgColor)}"/>',
    );
  }
  out
    ..write(bodyBuffer.toString())
    ..write('</svg>');

  return out.toString();
}

bool _isRenderableElement(ExcalidrawElement element) =>
    element is ExcalidrawRectangleElement ||
    element is ExcalidrawEllipseElement ||
    element is ExcalidrawDiamondElement ||
    element is ExcalidrawLinearElement ||
    element is ExcalidrawFreedrawElement ||
    element is ExcalidrawTextElement ||
    element is ExcalidrawFrameElement ||
    element is ExcalidrawImageElement;

bool _matchesExportFilter(
  ExcalidrawElement element, {
  required Set<String>? elementIds,
  required String? exportFrame,
  required bool includeFrameBorder,
}) {
  if (elementIds != null && !elementIds.contains(element.id)) {
    return false;
  }
  if (exportFrame != null) {
    if (element.id == exportFrame) {
      return includeFrameBorder;
    }
    return element.frameId == exportFrame;
  }
  return true;
}

void _writeShapeElement(
  StringBuffer out,
  ExcalidrawElement element,
  double offsetX,
  double offsetY,
) {
  final drawables = generateElementDrawables(element);
  final tx = _fmt(element.x + offsetX);
  final ty = _fmt(element.y + offsetY);
  final angleDeg = _fmt(_radToDeg(element.angle));
  final cx = _fmt(element.width / 2);
  final cy = _fmt(element.height / 2);

  out.write('<g');
  _writeOpacityAttrs(out, element.opacity);
  out.write(
    ' stroke-linecap="round" '
    'transform="translate($tx $ty) rotate($angleDeg $cx $cy)" '
    'data-id="${_escapeAttr(element.id)}">',
  );
  for (final drawable in drawables) {
    _writeDrawablePaths(out, drawable, element);
  }
  out.write('</g>');
}

void _writeLinearElement(
  StringBuffer out,
  ExcalidrawLinearElement element,
  double offsetX,
  double offsetY,
) {
  final coords = getElementAbsoluteCoords(element);
  final cx = _fmt(coords.cx - element.x);
  final cy = _fmt(coords.cy - element.y);
  final tx = _fmt(element.x + offsetX);
  final ty = _fmt(element.y + offsetY);
  final angleDeg = _fmt(_radToDeg(element.angle));
  final drawables = generateElementDrawables(element);

  out.write('<g');
  _writeOpacityAttrs(out, element.opacity);
  out.write(' stroke-linecap="round" data-id="${_escapeAttr(element.id)}">');
  for (final drawable in drawables) {
    out.write('<g transform="translate($tx $ty) rotate($angleDeg $cx $cy)">');
    _writeDrawablePaths(out, drawable, element);
    out.write('</g>');
  }
  out.write('</g>');
}

void _writeFreedrawElement(
  StringBuffer out,
  ExcalidrawFreedrawElement element,
  double offsetX,
  double offsetY,
) {
  final coords = getElementAbsoluteCoords(element);
  final cx = _fmt(coords.cx - element.x);
  final cy = _fmt(coords.cy - element.y);
  final tx = _fmt(element.x + offsetX);
  final ty = _fmt(element.y + offsetY);
  final angleDeg = _fmt(_radToDeg(element.angle));

  out.write(
    '<g transform="translate($tx $ty) rotate($angleDeg $cx $cy)" '
    'stroke="none"',
  );
  _writeOpacityAttrs(out, element.opacity);
  out.write(' data-id="${_escapeAttr(element.id)}">');

  if (element.backgroundColor.isNotEmpty &&
      element.backgroundColor != 'transparent') {
    for (final drawable in generateElementDrawables(element)) {
      _writeDrawablePaths(out, drawable, element);
    }
  }

  final outline = getFreeDrawOutline(element);
  final d = getFreeDrawSvgPath(outline);
  if (d.isNotEmpty) {
    out.write('<path fill="${_escapeAttr(element.strokeColor)}" d="$d"/>');
  }
  out.write('</g>');
}

void _writeTextElement(
  StringBuffer out,
  ExcalidrawTextElement element,
  double offsetX,
  double offsetY,
) {
  final tx = _fmt(element.x + offsetX);
  final ty = _fmt(element.y + offsetY);
  final angleDeg = _fmt(_radToDeg(element.angle));
  final cx = _fmt(element.width / 2);
  final cy = _fmt(element.height / 2);

  out.write('<g transform="translate($tx $ty) rotate($angleDeg $cx $cy)"');
  _writeOpacityAttrs(out, element.opacity);
  out.write(' data-id="${_escapeAttr(element.id)}">');

  final lines = element.text.split('\n');
  final lineHeightPx = element.fontSize * element.lineHeight;
  final totalTextHeight = lines.length * lineHeightPx;
  final verticalOffset = switch (element.verticalAlign) {
    VerticalAlign.top => 0.0,
    VerticalAlign.middle => math.max(0, (element.height - totalTextHeight) / 2),
    VerticalAlign.bottom => math.max(0, element.height - totalTextHeight),
  };

  final (textAnchor, xPos) = switch (element.textAlign) {
    TextAlign.left => ('start', 0.0),
    TextAlign.center => ('middle', element.width / 2),
    TextAlign.right => ('end', element.width),
  };

  final fontFamily = _svgFontFamily(element.fontFamily);
  final xStr = _fmt(xPos);
  final fontSizeStr = _fmt(element.fontSize);

  for (var i = 0; i < lines.length; i++) {
    final baselineY =
        verticalOffset + i * lineHeightPx + element.fontSize * 0.85;
    out.write(
      '<text x="$xStr" y="${_fmt(baselineY)}" '
      'font-family="${_escapeAttr(fontFamily)}" '
      'font-size="${fontSizeStr}px" '
      'fill="${_escapeAttr(element.strokeColor)}" '
      'text-anchor="$textAnchor" '
      'style="white-space: pre;" '
      'direction="ltr" '
      'dominant-baseline="alphabetic">'
      '${_escapeText(lines[i])}</text>',
    );
  }
  out.write('</g>');
}

void _writeImageElement(
  StringBuffer defs,
  StringBuffer body,
  ExcalidrawImageElement element,
  Scene scene,
  double offsetX,
  double offsetY,
  Set<String> emittedSymbols,
) {
  final fileId = element.fileId;
  if (fileId == null) return;
  final file = scene.files[fileId];
  if (file == null) return;

  final symbolId = 'image-${_sanitizeId(fileId)}';
  if (emittedSymbols.add(symbolId)) {
    defs.write(
      '<symbol id="$symbolId">'
      '<image href="${_escapeAttr(file.dataURL)}" '
      'preserveAspectRatio="none" width="100%" height="100%"/>'
      '</symbol>',
    );
  }

  final tx = _fmt(element.x + offsetX);
  final ty = _fmt(element.y + offsetY);
  final angleDeg = _fmt(_radToDeg(element.angle));
  final cx = _fmt(element.width / 2);
  final cy = _fmt(element.height / 2);
  final w = _fmt(element.width);
  final h = _fmt(element.height);
  final opacityStr = _fmt(element.opacity / 100);

  final flipX = element.scale.isNotEmpty && element.scale[0] < 0;
  final flipY = element.scale.length > 1 && element.scale[1] < 0;
  final flipTransform = (flipX || flipY)
      ? ' translate(${flipX ? w : '0'} ${flipY ? h : '0'}) '
            'scale(${flipX ? '-1' : '1'} ${flipY ? '-1' : '1'})'
      : '';

  final crop = element.crop;
  final hasValidCrop =
      crop != null &&
      crop.naturalWidth > 0 &&
      crop.naturalHeight > 0 &&
      crop.width > 0 &&
      crop.height > 0 &&
      crop.x.isFinite &&
      crop.y.isFinite &&
      crop.width.isFinite &&
      crop.height.isFinite &&
      crop.naturalWidth.isFinite &&
      crop.naturalHeight.isFinite;

  if (hasValidCrop) {
    final clipId = 'clip-image-crop-${_sanitizeId(element.id)}';
    defs.write(
      '<clipPath id="$clipId">'
      '<rect x="0" y="0" width="$w" height="$h"/>'
      '</clipPath>',
    );
    final sx = element.width / crop.width;
    final sy = element.height / crop.height;
    final fullW = _fmt(crop.naturalWidth * sx);
    final fullH = _fmt(crop.naturalHeight * sy);
    final imgX = _fmt(-crop.x * sx);
    final imgY = _fmt(-crop.y * sy);
    body.write(
      '<g transform="translate($tx $ty) rotate($angleDeg $cx $cy)$flipTransform" '
      'data-id="${_escapeAttr(element.id)}">'
      '<g clip-path="url(#$clipId)">'
      '<use href="#$symbolId" x="$imgX" y="$imgY" '
      'width="$fullW" height="$fullH" opacity="$opacityStr"/>'
      '</g></g>',
    );
    return;
  }

  body.write(
    '<g transform="translate($tx $ty) rotate($angleDeg $cx $cy)$flipTransform" '
    'data-id="${_escapeAttr(element.id)}">'
    '<use href="#$symbolId" width="$w" height="$h" opacity="$opacityStr"/>'
    '</g>',
  );
}

void _writeDrawablePaths(
  StringBuffer out,
  Drawable drawable,
  ExcalidrawElement element,
) {
  final dash = getStrokeLineDash(element.strokeStyle, element.strokeWidth);
  final dashAttr = dash.isEmpty
      ? ''
      : ' stroke-dasharray="${dash.map(_fmt).join(' ')}"';

  for (final set in drawable.sets) {
    final d = _opSetToSvgPath(set);
    if (d.isEmpty) continue;
    switch (set.type) {
      case OpSetType.path:
        out.write(
          '<path d="$d" stroke="${_escapeAttr(element.strokeColor)}" '
          'stroke-width="${_fmt(element.strokeWidth)}" '
          'fill="none"$dashAttr/>',
        );
      case OpSetType.fillPath:
        out.write(
          '<path d="$d" stroke="none" stroke-width="0" '
          'fill="${_escapeAttr(element.backgroundColor)}" '
          'fill-rule="evenodd"/>',
        );
      case OpSetType.fillSketch:
        final fillWeight = element.strokeWidth / 2;
        out.write(
          '<path d="$d" stroke="${_escapeAttr(element.backgroundColor)}" '
          'stroke-width="${_fmt(fillWeight)}" fill="none"/>',
        );
    }
  }
}

String _opSetToSvgPath(OpSet set) {
  final parts = <String>[];
  for (final op in set.ops) {
    final d = op.data;
    switch (op.op) {
      case OpType.move:
        if (d.length >= 2) {
          parts.add('M${_fmt(d[0])} ${_fmt(d[1])}');
        }
      case OpType.lineTo:
        if (d.length >= 2) {
          parts.add('L${_fmt(d[0])} ${_fmt(d[1])}');
        }
      case OpType.bcurveTo:
        if (d.length >= 6) {
          parts.add(
            'C${_fmt(d[0])} ${_fmt(d[1])}, '
            '${_fmt(d[2])} ${_fmt(d[3])}, '
            '${_fmt(d[4])} ${_fmt(d[5])}',
          );
        }
    }
  }
  return parts.join(' ');
}

void _writeOpacityAttrs(StringBuffer out, int opacity) {
  if (opacity >= 100) return;
  final op = _fmt(opacity.clamp(0, 100) / 100);
  out.write(' stroke-opacity="$op" fill-opacity="$op"');
}

String _svgFontFamily(int fontFamily) => switch (fontFamily) {
  1 => 'Virgil, Segoe UI Emoji',
  2 => 'Helvetica, Segoe UI Emoji',
  3 => 'Cascadia, Segoe UI Emoji',
  5 => 'Excalifont, Xiaolai, Segoe UI Emoji',
  6 => 'Nunito, Segoe UI Emoji',
  7 => 'Lilita One, Segoe UI Emoji',
  8 => 'Comic Shanns, Segoe UI Emoji',
  _ => 'Excalifont, Segoe UI Emoji',
};

double _radToDeg(double radians) => radians * 180 / math.pi;

String _fmt(double value) {
  if (!value.isFinite) return '0';
  final rounded = (value * 100).roundToDouble() / 100;
  if (rounded == 0) return '0';
  final fixed = rounded.toStringAsFixed(2);
  if (fixed.endsWith('.00')) {
    return fixed.substring(0, fixed.length - 3);
  }
  if (fixed.endsWith('0')) {
    return fixed.substring(0, fixed.length - 1);
  }
  return fixed;
}

String _escapeAttr(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String _escapeText(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String _sanitizeId(String value) =>
    value.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_');
