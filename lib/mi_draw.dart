/// Native Flutter hand-drawn canvas package compatible with the Excalidraw
/// format (`@excalidraw/excalidraw@0.18.1`, schema & library `v2`).
///
/// This barrel library exports the three architectural layers:
/// - `package:mi_draw/src/core/core.dart`: pure-Dart models, serialization,
///   geometry, rough/freehand generators, hit-testing, history, and sync.
/// - `package:mi_draw/render.dart`: Flutter `CustomPainter` renderers, font
///   loader, image/shape caches, SVG/PNG exporters, [MiDrawViewer], and
///   [MiDrawController].
/// - `package:mi_draw/editor.dart`: interactive [MiDrawCanvas], [MiDrawConfig],
///   gesture arena, text overlay, UI tokens, and built-in toolbar/panels.
library;

export 'editor.dart';
export 'render.dart';
export 'src/core/core.dart';
