import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/special_elements.dart';

/// Fixed offset distance (in scene pixels) from a bindable element's outline
/// for elbow arrow fixed-point bindings.
const double fixedBindingDistance = 5;

/// Thickness of the binding highlight outline in screen pixels.
const double bindingHighlightThickness = 10;

/// Gap offset between a bindable element and its highlight outline.
const double bindingHighlightOffset = 4;

/// Cardinal directions used for elbow arrow heading and fixed-point snapping.
enum BindingHeading {
  up(0, -1),
  right(1, 0),
  down(0, 1),
  left(-1, 0);

  const BindingHeading(this.dx, this.dy);

  /// X unit component (`-1`, `0`, or `1`).
  final int dx;

  /// Y unit component (`-1`, `0`, or `1`).
  final int dy;

  /// Whether this heading is horizontal (`left` or `right`).
  bool get isHorizontal =>
      this == BindingHeading.left || this == BindingHeading.right;

  /// Whether this heading is vertical (`up` or `down`).
  bool get isVertical => !isHorizontal;

  /// Opposite cardinal heading.
  BindingHeading get flipped => switch (this) {
    BindingHeading.up => BindingHeading.down,
    BindingHeading.down => BindingHeading.up,
    BindingHeading.left => BindingHeading.right,
    BindingHeading.right => BindingHeading.left,
  };
}

/// Maps a 2D direction [vector] to its dominant cardinal [BindingHeading].
BindingHeading vectorToBindingHeading(Vector2D vector) {
  final ax = vector.x.abs();
  final ay = vector.y.abs();
  if (vector.x > ay) {
    return BindingHeading.right;
  }
  if (vector.x <= -ay) {
    return BindingHeading.left;
  }
  if (vector.y > ax) {
    return BindingHeading.down;
  }
  return BindingHeading.up;
}

/// Returns `true` if [element] can act as an arrow binding target.
bool isBindableElement(
  ExcalidrawElement element, {
  bool includeDeleted = false,
  bool includeLocked = false,
}) {
  if (!includeDeleted && element.isDeleted) {
    return false;
  }
  if (!includeLocked && element.locked) {
    return false;
  }
  return switch (element.type) {
    ExcalidrawElementType.rectangle ||
    ExcalidrawElementType.diamond ||
    ExcalidrawElementType.ellipse ||
    ExcalidrawElementType.image ||
    ExcalidrawElementType.iframe ||
    ExcalidrawElementType.embeddable ||
    ExcalidrawElementType.frame ||
    ExcalidrawElementType.magicframe => true,
    ExcalidrawElementType.text =>
      element is ExcalidrawTextElement && element.containerId == null,
    _ => false,
  };
}

/// Returns `true` if [element] is an arrow that supports endpoint bindings.
bool isBindingElement(ExcalidrawElement element) =>
    element is ExcalidrawArrowElement;
