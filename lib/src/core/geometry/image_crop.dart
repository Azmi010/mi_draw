import 'dart:math' as math;

import '../model/special_elements.dart';

const double _cropEpsilon = 1e-4;

/// Clamps [crop] strictly within `[0, naturalWidth] x [0, naturalHeight]`.
///
/// If [crop] has non-positive or non-finite natural dimensions, returns [crop]
/// unchanged.
ImageCrop normalizeImageCrop(ImageCrop crop) {
  if (!crop.naturalWidth.isFinite ||
      !crop.naturalHeight.isFinite ||
      crop.naturalWidth <= 0 ||
      crop.naturalHeight <= 0) {
    return crop;
  }

  final maxW = crop.naturalWidth;
  final maxH = crop.naturalHeight;
  final rawX = crop.x.isFinite ? crop.x : 0.0;
  final rawY = crop.y.isFinite ? crop.y : 0.0;
  final rawW = crop.width.isFinite ? crop.width : maxW;
  final rawH = crop.height.isFinite ? crop.height : maxH;

  final x = rawX.clamp(0.0, maxW);
  final y = rawY.clamp(0.0, maxH);
  final maxCropW = math.max(0, maxW - x).toDouble();
  final maxCropH = math.max(0, maxH - y).toDouble();
  final minSize = math.min(1, math.min(maxW, maxH)).toDouble();
  final width = rawW.clamp(math.min(minSize, maxCropW), maxCropW).toDouble();
  final height = rawH.clamp(math.min(minSize, maxCropH), maxCropH).toDouble();

  return ImageCrop(
    x: x,
    y: y,
    width: width,
    height: height,
    naturalWidth: maxW,
    naturalHeight: maxH,
    unknownProperties: crop.unknownProperties,
  );
}

/// Returns `true` when [crop] covers the full uncropped natural image.
bool isFullImageCrop(ImageCrop crop) =>
    crop.x.abs() <= _cropEpsilon &&
    crop.y.abs() <= _cropEpsilon &&
    (crop.width - crop.naturalWidth).abs() <= _cropEpsilon &&
    (crop.height - crop.naturalHeight).abs() <= _cropEpsilon;

/// Applies [crop] to [element], updating scene `x`, `y`, `width`, and `height`
/// so the remaining cropped pixels stay anchored in place.
///
/// If the normalized crop covers the full natural image, `crop` is cleared to
/// `null`.
ExcalidrawImageElement applyImageCrop(
  ExcalidrawImageElement element, {
  required ImageCrop crop,
}) {
  final normalized = normalizeImageCrop(crop);
  if (normalized.naturalWidth <= 0 ||
      normalized.naturalHeight <= 0 ||
      normalized.width <= 0 ||
      normalized.height <= 0) {
    return element;
  }

  final prev =
      element.crop ??
      ImageCrop(
        x: 0,
        y: 0,
        width: normalized.naturalWidth,
        height: normalized.naturalHeight,
        naturalWidth: normalized.naturalWidth,
        naturalHeight: normalized.naturalHeight,
      );

  if (prev.width <= 0 || prev.height <= 0) {
    return element;
  }

  final scaleX = element.width / prev.width;
  final scaleY = element.height / prev.height;

  final nextWidth = normalized.width * scaleX;
  final nextHeight = normalized.height * scaleY;

  final flipX = element.scale.isNotEmpty && element.scale[0] < 0;
  final flipY = element.scale.length > 1 && element.scale[1] < 0;

  final deltaLeft = flipX
      ? (prev.x + prev.width) - (normalized.x + normalized.width)
      : normalized.x - prev.x;
  final deltaTop = flipY
      ? (prev.y + prev.height) - (normalized.y + normalized.height)
      : normalized.y - prev.y;

  final nextX = element.x + deltaLeft * scaleX;
  final nextY = element.y + deltaTop * scaleY;

  return element.copyWith(
    x: nextX,
    y: nextY,
    width: nextWidth,
    height: nextHeight,
    crop: isFullImageCrop(normalized) ? null : normalized,
  );
}

/// Restores [element] to its full uncropped image dimensions and clears
/// `crop` to `null`.
ExcalidrawImageElement resetImageCrop(ExcalidrawImageElement element) {
  final crop = element.crop;
  if (crop == null ||
      crop.naturalWidth <= 0 ||
      crop.naturalHeight <= 0 ||
      crop.width <= 0 ||
      crop.height <= 0) {
    return element;
  }
  return applyImageCrop(
    element,
    crop: ImageCrop(
      x: 0,
      y: 0,
      width: crop.naturalWidth,
      height: crop.naturalHeight,
      naturalWidth: crop.naturalWidth,
      naturalHeight: crop.naturalHeight,
    ),
  );
}
