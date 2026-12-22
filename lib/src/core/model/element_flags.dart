import 'excalidraw_element.dart';
import 'linear_elements.dart';
import 'opaque_element.dart';
import 'shape_elements.dart';
import 'special_elements.dart';

/// Returns a copy of [element] with `locked` set to [locked].
T copyWithLocked<T extends ExcalidrawElement>(
  T element, {
  required bool locked,
}) => switch (element) {
  ExcalidrawRectangleElement e => e.copyWith(locked: locked),
  ExcalidrawEllipseElement e => e.copyWith(locked: locked),
  ExcalidrawDiamondElement e => e.copyWith(locked: locked),
  ExcalidrawLineElement e => e.copyWith(locked: locked),
  ExcalidrawArrowElement e => e.copyWith(locked: locked),
  ExcalidrawFreedrawElement e => e.copyWith(locked: locked),
  ExcalidrawTextElement e => e.copyWith(locked: locked),
  ExcalidrawImageElement e => e.copyWith(locked: locked),
  ExcalidrawFrameElement e => e.copyWith(locked: locked),
  ExcalidrawOpaqueElement e => e.copyWith(locked: locked),
  RawExcalidrawElement e => e.copyWith(locked: locked),
  _ => element,
} as T;

/// Returns a copy of [element] with `link` set to [link].
T copyWithLink<T extends ExcalidrawElement>(T element, String? link) =>
    switch (element) {
      ExcalidrawRectangleElement e => e.copyWith(link: link),
      ExcalidrawEllipseElement e => e.copyWith(link: link),
      ExcalidrawDiamondElement e => e.copyWith(link: link),
      ExcalidrawLineElement e => e.copyWith(link: link),
      ExcalidrawArrowElement e => e.copyWith(link: link),
      ExcalidrawFreedrawElement e => e.copyWith(link: link),
      ExcalidrawTextElement e => e.copyWith(link: link),
      ExcalidrawImageElement e => e.copyWith(link: link),
      ExcalidrawFrameElement e => e.copyWith(link: link),
      ExcalidrawOpaqueElement e => e.copyWith(link: link),
      RawExcalidrawElement e => e.copyWith(link: link),
      _ => element,
    } as T;

const Set<String> _blockedLinkSchemes = <String>{
  'javascript',
  'vbscript',
  'data',
  'file',
};

/// Returns `true` if [url] is non-empty and does not use a dangerous scheme
/// (`javascript:`, `vbscript:`, `data:`, `file:`).
bool isSafeLinkUrl(String? url) {
  if (url == null) {
    return false;
  }
  final trimmed = url.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null) {
    return false;
  }
  if (uri.hasScheme && _blockedLinkSchemes.contains(uri.scheme.toLowerCase())) {
    return false;
  }
  return true;
}

/// Normalizes a user-entered element link URL to match Excalidraw conventions.
///
/// - Trims whitespace and returns `null` for empty strings.
/// - Rejects dangerous schemes (`javascript:`, `vbscript:`, `data:`, `file:`)
///   by returning `null`.
/// - Prepends `https://` to bare domain names (e.g. `example.com`).
/// - Preserves explicit schemes (`http:`, `https:`, `mailto:`, `tel:`) and
///   relative/fragment links (`/docs`, `#section`).
String? normalizeElementLink(String? raw) {
  if (raw == null) {
    return null;
  }
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (trimmed.startsWith('/') ||
      trimmed.startsWith('#') ||
      trimmed.startsWith('?')) {
    return trimmed;
  }
  final colonIdx = trimmed.indexOf(':');
  if (colonIdx > 0) {
    final candidateScheme = trimmed.substring(0, colonIdx).toLowerCase();
    if (_blockedLinkSchemes.contains(candidateScheme)) {
      return null;
    }
    if (RegExp(r'^[a-z][a-z0-9+.-]*$').hasMatch(candidateScheme)) {
      return trimmed;
    }
  }
  if (trimmed.contains('.') && !trimmed.contains(' ')) {
    return 'https://$trimmed';
  }
  return trimmed;
}
