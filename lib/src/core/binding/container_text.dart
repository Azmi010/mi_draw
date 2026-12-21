import 'dart:math' as math;

import '../model/element_enums.dart';
import '../model/element_value_objects.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../model/special_elements.dart';
import 'arrow_binding_helper.dart';

/// Inner padding (in scene pixels) between a container shape's border and its
/// bound label text, matching Excalidraw's `BOUND_TEXT_PADDING`.
const double boundTextPadding = 5;

/// Returns `true` if [element] can host a bound label text element
/// (`rectangle`, `ellipse`, `diamond`, or `arrow`).
bool isTextContainerEligible(ExcalidrawElement element) {
  if (element.isDeleted || element.locked) {
    return false;
  }
  return switch (element.type) {
    ExcalidrawElementType.rectangle ||
    ExcalidrawElementType.ellipse ||
    ExcalidrawElementType.diamond ||
    ExcalidrawElementType.arrow => true,
    _ => false,
  };
}

/// Returns the bound [ExcalidrawTextElement] attached to [container], or
/// `null` if none exists or it is soft-deleted.
ExcalidrawTextElement? getBoundTextElement(
  ExcalidrawElement container,
  Map<String, ExcalidrawElement> elementsById,
) {
  final bound = container.boundElements;
  if (bound == null || bound.isEmpty) {
    return null;
  }
  for (final ref in bound) {
    if (ref.boundType != BoundElementType.text) {
      continue;
    }
    final candidate = elementsById[ref.id];
    if (candidate is ExcalidrawTextElement && !candidate.isDeleted) {
      return candidate;
    }
  }
  return null;
}

/// Returns the maximum wrapping width for text bound inside [container],
/// matching Excalidraw's `getBoundTextMaxWidth`.
double getBoundTextMaxWidth(ExcalidrawElement container) {
  final w = container.width.abs();
  final rawMax = switch (container.type) {
    ExcalidrawElementType.ellipse => (w / math.sqrt2) - 2 * boundTextPadding,
    ExcalidrawElementType.diamond => (w / 2) - 2 * boundTextPadding,
    ExcalidrawElementType.arrow => w - 2 * boundTextPadding,
    _ => w - 2 * boundTextPadding,
  };
  return math.max(12, rawMax);
}

/// Returns the midpoint of an [ExcalidrawLinearElement] in global scene
/// coordinates for centering bound arrow labels.
Point2D getLinearElementMidpoint(ExcalidrawLinearElement linear) {
  if (linear.points.isEmpty) {
    return Point2D(linear.x, linear.y);
  }
  if (linear.points.length == 1) {
    return Point2D(
      linear.x + linear.points.first.x,
      linear.y + linear.points.first.y,
    );
  }
  final n = linear.points.length;
  if (n.isOdd) {
    final mid = linear.points[n ~/ 2];
    return Point2D(linear.x + mid.x, linear.y + mid.y);
  }
  final a = linear.points[n ~/ 2 - 1];
  final b = linear.points[n ~/ 2];
  return Point2D(linear.x + (a.x + b.x) / 2, linear.y + (a.y + b.y) / 2);
}

/// Repositions and rotates [text] so it stays anchored inside [container].
///
/// For shapes (`rectangle`, `ellipse`, `diamond`), respects `verticalAlign`
/// and `textAlign` and matches `container.angle`. For `arrow` containers,
/// centers the label on the arrow's midpoint with `angle = 0`.
ExcalidrawTextElement positionBoundText(
  ExcalidrawElement container,
  ExcalidrawTextElement text,
) {
  if (container is ExcalidrawLinearElement) {
    final mid = getLinearElementMidpoint(container);
    return text.copyWith(
      x: mid.x - text.width / 2,
      y: mid.y - text.height / 2,
      angle: 0,
    );
  }

  final maxW = getBoundTextMaxWidth(container);
  final effectiveWidth = text.width > 0 ? math.min(text.width, maxW) : maxW;
  final effectiveHeight = text.height;

  final x = switch (text.textAlign) {
    TextAlign.left => container.x + boundTextPadding,
    TextAlign.right =>
      container.x + container.width - effectiveWidth - boundTextPadding,
    TextAlign.center => container.x + (container.width - effectiveWidth) / 2,
  };
  final y = switch (text.verticalAlign) {
    VerticalAlign.top => container.y + boundTextPadding,
    VerticalAlign.bottom =>
      container.y + container.height - effectiveHeight - boundTextPadding,
    VerticalAlign.middle =>
      container.y + (container.height - effectiveHeight) / 2,
  };

  return text.copyWith(x: x, y: y, angle: container.angle);
}

/// Returns [container] with a [BoundElement] reference for [textId] appended if
/// not already present.
ExcalidrawElement addBoundTextReference(
  ExcalidrawElement container,
  String textId,
) {
  final existing = container.boundElements ?? const <BoundElement>[];
  if (existing.any((b) => b.id == textId)) {
    return container;
  }
  return copyWithBoundElements(container, <BoundElement>[
    ...existing,
    BoundElement(id: textId, type: BoundElementType.text.jsonValue),
  ]);
}

/// Creates a new bound [ExcalidrawTextElement] centered inside [container].
ExcalidrawTextElement createBoundTextElement({
  required ExcalidrawElement container,
  required String id,
  required int seed,
  required int updated,
  required int versionNonce,
  String text = '',
  String strokeColor = '#1e1e1e',
  double fontSize = 20,
  int fontFamily = 5,
  double lineHeight = 1.25,
  int opacity = 100,
  String? index,
}) {
  final isArrow = container is ExcalidrawLinearElement;
  final initialWidth = isArrow
      ? math.max(24, text.length * fontSize * 0.6).toDouble()
      : getBoundTextMaxWidth(container);
  final initialHeight = fontSize * lineHeight;

  final base = ExcalidrawTextElement(
    id: id,
    x: container.x,
    y: container.y,
    width: initialWidth,
    height: initialHeight,
    strokeColor: strokeColor,
    opacity: opacity,
    fontSize: fontSize,
    fontFamily: fontFamily,
    textAlign: TextAlign.center,
    verticalAlign: VerticalAlign.middle,
    lineHeight: lineHeight,
    autoResize: isArrow,
    containerId: container.id,
    text: text,
    originalText: text,
    seed: seed,
    versionNonce: versionNonce,
    updated: updated,
    index: index,
  );
  return positionBoundText(container, base);
}

/// Syncs bound label text elements for every container ID in [changedIds].
///
/// Returns the updated element list and the set of modified text element IDs.
({List<ExcalidrawElement> elements, Set<String> updatedTextIds})
applyBoundTextUpdates(
  List<ExcalidrawElement> elements,
  Iterable<String> changedIds,
) {
  final changedSet = changedIds.toSet();
  if (changedSet.isEmpty) {
    return (elements: elements, updatedTextIds: const <String>{});
  }

  final byId = <String, ExcalidrawElement>{
    for (final element in elements) element.id: element,
  };
  final updatedTexts = <String, ExcalidrawTextElement>{};

  for (final id in changedSet) {
    final container = byId[id];
    if (container == null) {
      continue;
    }
    final text = getBoundTextElement(container, byId);
    if (text == null || changedSet.contains(text.id)) {
      continue;
    }
    final nextText = positionBoundText(container, text);
    if (nextText != text) {
      updatedTexts[text.id] = nextText;
    }
  }

  if (updatedTexts.isEmpty) {
    return (elements: elements, updatedTextIds: const <String>{});
  }

  return (
    elements: <ExcalidrawElement>[
      for (final el in elements) updatedTexts[el.id] ?? el,
    ],
    updatedTextIds: updatedTexts.keys.toSet(),
  );
}
