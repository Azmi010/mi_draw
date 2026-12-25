// MiDrawCollaborator is immutable (all fields are final and laserTrail is
// wrapped with List.unmodifiable).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import '../model/point_2d.dart';

/// Immutable representation of a remote participant's cursor and laser state
/// supplied by an external collaboration transport (`T4.09`).
///
/// Coordinates for [pointer] and [laserTrail] are in **scene space**; the
/// overlay painter converts them to screen space using the active
/// `SceneViewport`.
class MiDrawCollaborator {
  /// Creates a [MiDrawCollaborator].
  MiDrawCollaborator({
    required this.id,
    required this.name,
    required this.color,
    this.pointer,
    List<Point2D> laserTrail = const <Point2D>[],
    this.isLaserActive = false,
    this.isButtonDown = false,
  }) : laserTrail = List<Point2D>.unmodifiable(laserTrail);

  /// Stable participant identifier.
  final String id;

  /// Human-readable display name shown on the cursor badge.
  final String name;

  /// Hex color string used for the cursor, laser, and badge background
  /// (e.g. `#e03131` or `#1971c2`).
  final String color;

  /// Current cursor position in scene coordinates, or `null` when hidden.
  final Point2D? pointer;

  /// Ordered laser pointer trail points in scene coordinates (oldest to
  /// newest).
  final List<Point2D> laserTrail;

  /// Whether the laser pointer dot and [laserTrail] should be rendered.
  final bool isLaserActive;

  /// Whether the participant is currently pressing/dragging on the canvas.
  final bool isButtonDown;

  /// Whether this collaborator currently has anything visible to draw.
  bool get hasVisibleOverlay =>
      pointer != null || (isLaserActive && laserTrail.isNotEmpty);

  /// Returns a copy of this collaborator with the specified fields replaced.
  MiDrawCollaborator copyWith({
    String? id,
    String? name,
    String? color,
    Point2D? pointer,
    bool clearPointer = false,
    List<Point2D>? laserTrail,
    bool? isLaserActive,
    bool? isButtonDown,
  }) => MiDrawCollaborator(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    pointer: clearPointer ? null : (pointer ?? this.pointer),
    laserTrail: laserTrail ?? this.laserTrail,
    isLaserActive: isLaserActive ?? this.isLaserActive,
    isButtonDown: isButtonDown ?? this.isButtonDown,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MiDrawCollaborator &&
          id == other.id &&
          name == other.name &&
          color == other.color &&
          pointer == other.pointer &&
          isLaserActive == other.isLaserActive &&
          isButtonDown == other.isButtonDown &&
          _listEquals(laserTrail, other.laserTrail));

  @override
  int get hashCode => Object.hash(
    id,
    name,
    color,
    pointer,
    isLaserActive,
    isButtonDown,
    Object.hashAll(laserTrail),
  );

  static bool _listEquals(List<Point2D> a, List<Point2D> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}
