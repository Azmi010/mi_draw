import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart' as svg;
import 'package:material_ui/material_ui.dart';

import '../core/model/binary_files.dart';
import '../core/model/element_enums.dart';
import '../core/model/special_elements.dart';
import 'z_order.dart';

/// Decodes and caches embedded raster and SVG images for canvas painting.
class DecodedImageCache {
  /// Creates a cache with a maximum number of decoded images.
  DecodedImageCache({this.maxEntries = 128}) : assert(maxEntries > 0);

  /// Shared bounded cache for default painters.
  static final DecodedImageCache shared = DecodedImageCache();

  /// Maximum number of decoded images retained in this cache.
  final int maxEntries;
  final LinkedHashMap<String, _DecodedImage> _entries =
      LinkedHashMap<String, _DecodedImage>();

  /// Number of decoded images and pending decodes in this cache.
  int get length => _entries.length;

  /// Clears cached images and releases their native resources.
  void clear() {
    for (final entry in _entries.values) {
      entry.image?.dispose();
    }
    _entries.clear();
  }

  ui.Image? imageFor(BinaryFileData file, VoidCallback onLoaded) {
    final key = '${file.mimeType}\u0000${file.dataURL}';
    var entry = _entries.remove(key);
    if (entry == null) {
      entry = _DecodedImage();
      _entries[key] = entry;
      unawaited(
        _decode(file).then((image) {
          entry!.image = image;
          entry.complete = true;
          if (!identical(_entries[key], entry)) {
            image?.dispose();
            return;
          }
          _evictOverflow();
          for (final listener in entry.listeners.toList()) {
            listener();
          }
          entry.listeners.clear();
        }),
      );
    } else {
      _entries[key] = entry;
    }

    if (!entry.complete) entry.listeners.add(onLoaded);
    return entry.image;
  }

  /// Ensures [file] has finished decoding and is cached for synchronous paint.
  Future<void> predecode(BinaryFileData file) async {
    await decodeAndCache(file);
  }

  /// Ensures [file] has finished decoding, caches it, and returns the decoded
  /// [ui.Image] (or `null` if decoding fails).
  Future<ui.Image?> decodeAndCache(BinaryFileData file) async {
    final key = '${file.mimeType}\u0000${file.dataURL}';
    final existing = _entries[key];
    if (existing != null && existing.complete) {
      return existing.image;
    }
    final completer = Completer<ui.Image?>();
    imageFor(file, () {
      if (!completer.isCompleted) {
        completer.complete(_entries[key]?.image);
      }
    });
    final entry = _entries[key];
    if (entry != null && entry.complete && !completer.isCompleted) {
      completer.complete(entry.image);
    }
    return completer.future;
  }

  Future<ui.Image?> _decode(BinaryFileData file) async {
    try {
      final data = Uri.parse(file.dataURL).data;
      if (data == null) return null;
      final bytes = data.contentAsBytes();
      final mimeType = file.mimeType.isEmpty ? data.mimeType : file.mimeType;
      if (mimeType.toLowerCase() == 'image/svg+xml') {
        final picture = await svg.vg.loadPicture(
          svg.SvgStringLoader(utf8.decode(bytes)),
          null,
        );
        try {
          final width = picture.size.width.ceil();
          final height = picture.size.height.ceil();
          if (width < 1 || height < 1) return null;
          return await picture.picture.toImage(width, height);
        } finally {
          picture.picture.dispose();
        }
      }
      return await decodeImageFromList(bytes);
    } on Object {
      return null;
    }
  }

  void _evictOverflow() {
    while (_entries.length > maxEntries) {
      final key = _entries.keys.firstWhere(
        (key) => _entries[key]!.complete,
        orElse: () => '',
      );
      if (key.isEmpty) return;
      _entries.remove(key)?.image?.dispose();
    }
  }
}

/// Paints Excalidraw images from [elements] and embedded [files].
class ExcalidrawImagePainter extends CustomPainter {
  /// Creates an image painter.
  factory ExcalidrawImagePainter(
    List<ExcalidrawImageElement> elements,
    BinaryFiles files, {
    DecodedImageCache? cache,
  }) {
    final repaint = _ImageRepaintNotifier();
    return ExcalidrawImagePainter._(
      elements,
      files,
      cache ?? DecodedImageCache.shared,
      repaint,
    );
  }

  ExcalidrawImagePainter._(this.elements, this.files, this.cache, this._repaint)
    : super(repaint: _repaint);

  /// Image elements to paint in list order.
  final List<ExcalidrawImageElement> elements;

  /// Embedded image data keyed by file ID.
  final BinaryFiles files;

  /// Cache used for decoded image data.
  final DecodedImageCache cache;

  final _ImageRepaintNotifier _repaint;

  @override
  void paint(Canvas canvas, Size size) {
    for (final element in elementsInZOrder(elements)) {
      paintExcalidrawImageElement(
        canvas,
        element,
        files,
        cache,
        _notifyImageReady,
      );
    }
  }

  void _notifyImageReady() => _repaint.imageReady();

  @override
  bool shouldRepaint(ExcalidrawImagePainter oldDelegate) =>
      !identical(elements, oldDelegate.elements) ||
      !identical(files, oldDelegate.files) ||
      !identical(cache, oldDelegate.cache);
}

class _ImageRepaintNotifier extends ChangeNotifier {
  void imageReady() => notifyListeners();
}

class _DecodedImage {
  ui.Image? image;
  bool complete = false;
  final Set<VoidCallback> listeners = <VoidCallback>{};
}

void paintExcalidrawImageElement(
  Canvas canvas,
  ExcalidrawImageElement element,
  BinaryFiles files,
  DecodedImageCache cache,
  VoidCallback onLoaded,
) {
  if (element.isDeleted ||
      element.status == ImageStatus.error ||
      !element.x.isFinite ||
      !element.y.isFinite ||
      !element.width.isFinite ||
      !element.height.isFinite ||
      !element.angle.isFinite ||
      element.width <= 0 ||
      element.height <= 0) {
    return;
  }
  final fileId = element.fileId;
  final file = fileId == null ? null : files[fileId];
  if (file == null) return;
  final image = cache.imageFor(file, onLoaded);
  if (image == null) return;

  final source = _imageSourceRect(image, element.crop);
  if (source == null) return;
  final flipX = element.scale.length > 1 && element.scale[0] < 0;
  final flipY = element.scale.length > 1 && element.scale[1] < 0;
  final opacity = element.opacity.clamp(0, 100) / 100;
  final paint = Paint()
    ..color = Color.fromRGBO(255, 255, 255, opacity)
    ..filterQuality = FilterQuality.medium;

  canvas
    ..save()
    ..translate(element.x + element.width / 2, element.y + element.height / 2)
    ..rotate(element.angle)
    ..scale(flipX ? -1.0 : 1.0, flipY ? -1.0 : 1.0)
    ..translate(-element.width / 2, -element.height / 2)
    ..drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, element.width, element.height),
      paint,
    )
    ..restore();
}

Rect? _imageSourceRect(ui.Image image, ImageCrop? crop) {
  if (crop == null) {
    return Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
  }
  if (crop.naturalWidth <= 0 ||
      crop.naturalHeight <= 0 ||
      crop.width <= 0 ||
      crop.height <= 0 ||
      !crop.x.isFinite ||
      !crop.y.isFinite ||
      !crop.width.isFinite ||
      !crop.height.isFinite ||
      !crop.naturalWidth.isFinite ||
      !crop.naturalHeight.isFinite) {
    return null;
  }
  final sx = image.width / crop.naturalWidth;
  final sy = image.height / crop.naturalHeight;
  final bounds = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  final source = Rect.fromLTWH(
    crop.x * sx,
    crop.y * sy,
    crop.width * sx,
    crop.height * sy,
  ).intersect(bounds);
  return source.isEmpty ? null : source;
}
