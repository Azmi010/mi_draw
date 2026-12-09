import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/geometry/viewport.dart';
import '../core/math/math.dart';
import '../core/model/element_enums.dart' as model;
import '../core/model/point_2d.dart';
import '../core/model/special_elements.dart';
import '../render/excalidraw_font.dart';
import '../render/mi_draw_controller.dart';

/// Synchronized inline [EditableText] overlay for an [ExcalidrawTextElement].
///
/// Lays out [EditableText] in `1.0x` scene coordinates and applies a [Matrix4]
/// transform (`translate(screenTopLeft) -> scale(zoom) -> rotateZ(angle)`) so
/// line wrapping and glyph metrics match [ExcalidrawTextPainter] across zoom
/// and rotation, while avoiding internal scroll drift and soft-keyboard overlap.
class MiDrawTextOverlay extends StatefulWidget {
  /// Creates a [MiDrawTextOverlay] for [element] managed by [controller].
  const MiDrawTextOverlay({
    required this.controller,
    required this.element,
    required this.viewportSize,
    required this.onCommit,
    this.onChanged,
    this.onInternalScrollChanged,
    this.topAvoidanceMargin = 12.0,
    this.keyboardAvoidanceMargin = 16.0,
    super.key,
  });

  /// Controller owning the scene and viewport.
  final MiDrawController controller;

  /// Active text element being edited.
  final ExcalidrawTextElement element;

  /// Current logical size of the canvas viewport.
  final Size viewportSize;

  /// Called when the user commits editing via `Escape` or `Ctrl/Cmd + Enter`.
  final VoidCallback onCommit;

  /// Called whenever the text content changes in the [EditableText].
  final ValueChanged<String>? onChanged;

  /// Optional diagnostic callback invoked when [EditableText] scrolls
  /// internally (used in tests to assert zero scroll drift).
  final ValueChanged<double>? onInternalScrollChanged;

  /// Minimum top clearance in logical pixels when shifting for keyboard.
  final double topAvoidanceMargin;

  /// Minimum bottom clearance above the soft keyboard in logical pixels.
  final double keyboardAvoidanceMargin;

  /// Measures updated `(x, width, height)` for [element] given [text],
  /// matching [ExcalidrawTextPainter] and preserving center/right alignment
  /// anchors during `autoResize`.
  static ({double x, double width, double height}) measureTextBounds(
    ExcalidrawTextElement element,
    String text,
  ) {
    final effectiveText = text.isEmpty ? ' ' : text;
    final maxWidth = !element.autoResize && element.width > 0
        ? math.max(12, element.width).toDouble()
        : double.infinity;
    final painter = TextPainter(
      text: TextSpan(text: effectiveText, style: buildTextStyle(element)),
      textAlign: _toFlutterTextAlign(element.textAlign),
      textDirection: TextDirection.ltr,
      strutStyle: StrutStyle.disabled,
    )..layout(minWidth: 0, maxWidth: maxWidth);

    final explicitLines = '\n'.allMatches(text).length + 1;
    final wrappedLines = painter.computeLineMetrics().length;
    final lineCount = element.autoResize
        ? explicitLines
        : math.max(explicitLines, wrappedLines);
    final unscaledLineHeight = element.fontSize * element.lineHeight;
    final newHeight = math.max(
      unscaledLineHeight,
      lineCount * unscaledLineHeight,
    );

    final rawWidth = painter.width;
    painter.dispose();

    final newWidth = element.autoResize
        ? math.max(12, rawWidth).toDouble()
        : math.max(12, element.width).toDouble();

    final deltaW = newWidth - element.width;
    final newX = switch (element.textAlign) {
      model.TextAlign.center => element.x - deltaW / 2,
      model.TextAlign.right => element.x - deltaW,
      model.TextAlign.left => element.x,
    };

    return (x: newX, width: newWidth, height: newHeight);
  }

  /// Builds the shared [TextStyle] matching [ExcalidrawTextPainter].
  static TextStyle buildTextStyle(ExcalidrawTextElement element) =>
      excalidrawFontStyle(element.fontFamily).copyWith(
        color: _parseTextColor(element.strokeColor, element.opacity),
        fontSize: element.fontSize,
        height: element.lineHeight,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// Computes the axis-aligned bounding box of [element] in screen space.
  static Rect screenAabbOf(
    ExcalidrawTextElement element,
    SceneViewport viewport,
  ) {
    final center = viewport.sceneToViewport(
      Point2D(
        element.x + element.width / 2.0,
        element.y + element.height / 2.0,
      ),
    );
    final hw = (element.width * viewport.zoom) / 2.0;
    final hh = (element.height * viewport.zoom) / 2.0;
    final cosA = math.cos(element.angle).abs();
    final sinA = math.sin(element.angle).abs();
    final ex = hw * cosA + hh * sinA;
    final ey = hw * sinA + hh * cosA;
    return Rect.fromLTRB(
      center.x - ex,
      center.y - ey,
      center.x + ex,
      center.y + ey,
    );
  }

  /// Computes the [Matrix4] mapping `1.0x` local text coordinates to screen
  /// coordinates for [element] under [viewport].
  static Matrix4 buildOverlayTransform(
    ExcalidrawTextElement element,
    SceneViewport viewport,
  ) {
    final screenTopLeft = viewport.sceneToViewport(
      Point2D(element.x, element.y),
    );
    final boxWidth = math.max(12, element.width).toDouble();
    final boxHeight = math.max(
      element.fontSize * element.lineHeight,
      element.height,
    );
    final zoom = viewport.zoom;

    final matrix = Matrix4.identity()
      ..translateByDouble(screenTopLeft.x, screenTopLeft.y, 0, 1);
    if (zoom != 1.0) {
      matrix.scaleByDouble(zoom, zoom, 1, 1);
    }
    if (element.angle != 0.0) {
      matrix
        ..translateByDouble(boxWidth / 2.0, boxHeight / 2.0, 0, 1)
        ..rotateZ(element.angle)
        ..translateByDouble(-boxWidth / 2.0, -boxHeight / 2.0, 0, 1);
    }
    return matrix;
  }

  @override
  State<MiDrawTextOverlay> createState() => MiDrawTextOverlayState();
}

/// State for [MiDrawTextOverlay], exposing [currentText] for commit handling.
class MiDrawTextOverlayState extends State<MiDrawTextOverlay> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'MiDrawEditableTextFocus');
  final ScrollController _scrollController = ScrollController();

  bool _suppressTextNotification = false;
  double _lastKeyboardInset = 0;
  double _baselineViewportHeight = 0;
  double _lastViewportHeight = 0;
  double? _preKeyboardScrollY;
  double? _lastAdjustedScrollY;

  /// Current text inside the [EditableText] overlay.
  String get currentText => _textController.text;

  /// Focus node attached to the [EditableText].
  FocusNode get focusNode => _focusNode;

  /// Text controller attached to the [EditableText].
  TextEditingController get textController => _textController;

  @override
  void initState() {
    super.initState();
    _baselineViewportHeight = widget.viewportSize.height;
    _lastViewportHeight = widget.viewportSize.height;
    _textController.addListener(_onTextChanged);
    _scrollController.addListener(_onScrollChanged);
    _syncTextFromElement(requestFocus: true);
  }

  @override
  void didUpdateWidget(MiDrawTextOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.element.id != widget.element.id) {
      _restorePreKeyboardPan();
      _baselineViewportHeight = widget.viewportSize.height;
      _syncTextFromElement(requestFocus: true);
    }
    final nextHeight = widget.viewportSize.height;
    final shrunk =
        _lastViewportHeight > 0 && nextHeight < _lastViewportHeight - 20.0;
    final recovered =
        _preKeyboardScrollY != null &&
        _baselineViewportHeight > 0 &&
        nextHeight >= _baselineViewportHeight - 5.0 &&
        _lastKeyboardInset == 0.0;
    if (nextHeight > _baselineViewportHeight) {
      _baselineViewportHeight = nextHeight;
    }
    _lastViewportHeight = nextHeight;

    if (shrunk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensureVisibleAboveKeyboard();
      });
    } else if (recovered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _restorePreKeyboardPan();
      });
    }
  }

  @override
  void dispose() {
    _restorePreKeyboardPan();
    _textController.removeListener(_onTextChanged);
    _scrollController.removeListener(_onScrollChanged);
    _textController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _syncTextFromElement({required bool requestFocus}) {
    _suppressTextNotification = true;
    _textController.value = TextEditingValue(
      text: widget.element.text,
      selection: TextSelection.collapsed(offset: widget.element.text.length),
    );
    _suppressTextNotification = false;
    if (requestFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusNode.requestFocus();
        _ensureVisibleAboveKeyboard();
      });
    }
  }

  void _onTextChanged() {
    if (_suppressTextNotification) return;
    // Never rewrite _textController.value here so active IME composing ranges
    // (CJK, predictive/swipe keyboards) remain intact.
    widget.onChanged?.call(_textController.text);
    _ensureVisibleAboveKeyboard();
  }

  void _onScrollChanged() {
    if (_scrollController.hasClients) {
      widget.onInternalScrollChanged?.call(_scrollController.offset);
    }
  }

  void _ensureVisibleAboveKeyboard() {
    if (!mounted || widget.viewportSize == Size.zero) return;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom =
        widget.viewportSize.height -
        keyboardInset -
        widget.keyboardAvoidanceMargin;
    final viewport = widget.controller.viewport;
    final screenAabb = MiDrawTextOverlay.screenAabbOf(widget.element, viewport);
    if (screenAabb.bottom <= safeBottom) {
      return;
    }

    var deltaY = safeBottom - screenAabb.bottom;
    if (screenAabb.top + deltaY < widget.topAvoidanceMargin) {
      deltaY = math.min(0, widget.topAvoidanceMargin - screenAabb.top);
    }
    if (deltaY >= -0.5) {
      return;
    }

    _preKeyboardScrollY ??= viewport.scrollY;
    widget.controller.viewportController.panBy(Vector2D(0, deltaY));
    _lastAdjustedScrollY = widget.controller.viewport.scrollY;
  }

  void _restorePreKeyboardPan() {
    final savedScrollY = _preKeyboardScrollY;
    if (savedScrollY == null) return;
    final currentViewport = widget.controller.viewport;
    final lastAdjusted = _lastAdjustedScrollY;
    _preKeyboardScrollY = null;
    _lastAdjustedScrollY = null;

    // Only restore if the user did not manually pan away during editing.
    if (lastAdjusted != null &&
        (currentViewport.scrollY - lastAdjusted).abs() > 1.0) {
      return;
    }
    final deltaY =
        (savedScrollY - currentViewport.scrollY) * currentViewport.zoom;
    if (deltaY.abs() > 0.5) {
      widget.controller.viewportController.panBy(Vector2D(0, deltaY));
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onCommit();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final keys = HardwareKeyboard.instance;
      if (keys.isMetaPressed || keys.isControlPressed) {
        widget.onCommit();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    if (bottomInset != _lastKeyboardInset) {
      final wasOpen = _lastKeyboardInset > 0;
      _lastKeyboardInset = bottomInset;
      if (bottomInset > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _ensureVisibleAboveKeyboard();
        });
      } else if (wasOpen &&
          widget.viewportSize.height >= _baselineViewportHeight - 5.0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _restorePreKeyboardPan();
        });
      }
    }

    final viewport = widget.controller.viewport;
    final zoom = viewport.zoom;
    final element = widget.element;
    final boxWidth =
        math.max(12, element.width).toDouble() +
        (element.autoResize ? 4.0 : 0.0);
    final boxHeight = math.max(
      element.fontSize * element.lineHeight,
      element.height,
    );
    final matrix = MiDrawTextOverlay.buildOverlayTransform(element, viewport);
    final textStyle = MiDrawTextOverlay.buildTextStyle(element);

    return Positioned(
      left: 0,
      top: 0,
      child: Transform(
        transform: matrix,
        alignment: Alignment.topLeft,
        child: Focus(
          onKeyEvent: _handleKeyEvent,
          child: Container(
            width: boxWidth,
            constraints: BoxConstraints(minHeight: boxHeight + 2.0),
            decoration: BoxDecoration(
              border: Border.all(
                color: const Color(0xFF1971C2),
                width: (1.5 / zoom).clamp(0.5, 3.0),
              ),
              color: const Color(0x0A1971C2),
            ),
            child: EditableText(
              controller: _textController,
              focusNode: _focusNode,
              scrollController: _scrollController,
              scrollPhysics: const NeverScrollableScrollPhysics(),
              style: textStyle,
              cursorColor: const Color(0xFF1971C2),
              cursorWidth: (2.0 / zoom).clamp(1.0, 4.0),
              backgroundCursorColor: const Color(0xFFCCCCCC),
              selectionColor: const Color(0x441971C2),
              textAlign: _toFlutterTextAlign(element.textAlign),
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              strutStyle: StrutStyle.disabled,
            ),
          ),
        ),
      ),
    );
  }
}

TextAlign _toFlutterTextAlign(model.TextAlign value) => switch (value) {
  model.TextAlign.left => TextAlign.left,
  model.TextAlign.center => TextAlign.center,
  model.TextAlign.right => TextAlign.right,
};

Color _parseTextColor(String value, int opacity) {
  final hex = value.startsWith('#') ? value.substring(1) : value;
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return const Color(0xFF1E1E1E);
  final color = Color((hex.length == 6 ? 0xff000000 : 0) | parsed);
  return color.withValues(alpha: color.a * opacity / 100);
}
