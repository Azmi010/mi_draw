import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('MiDrawTool', () {
    test(
      'isDrawingTool distinguishes drawing tools from navigation/eraser',
      () {
        expect(MiDrawTool.selection.isDrawingTool, isFalse);
        expect(MiDrawTool.hand.isDrawingTool, isFalse);
        expect(MiDrawTool.eraser.isDrawingTool, isFalse);

        expect(MiDrawTool.rectangle.isDrawingTool, isTrue);
        expect(MiDrawTool.ellipse.isDrawingTool, isTrue);
        expect(MiDrawTool.diamond.isDrawingTool, isTrue);
        expect(MiDrawTool.line.isDrawingTool, isTrue);
        expect(MiDrawTool.arrow.isDrawingTool, isTrue);
        expect(MiDrawTool.freedraw.isDrawingTool, isTrue);
        expect(MiDrawTool.text.isDrawingTool, isTrue);
        expect(MiDrawTool.image.isDrawingTool, isTrue);
      },
    );
  });

  group('EditorStyleState', () {
    test(
      'has expected defaults and supports copyWith including null fields',
      () {
        const style = EditorStyleState();
        expect(style.strokeColor, '#1e1e1e');
        expect(style.backgroundColor, 'transparent');
        expect(style.fillStyle, FillStyle.solid);
        expect(style.strokeWidth, 2.0);
        expect(style.strokeStyle, StrokeStyle.solid);
        expect(style.roughness, 1.0);
        expect(style.opacity, 100);
        expect(style.roundness, RoundnessType.adaptiveRadius);
        expect(style.fontFamily, 5);
        expect(style.fontSize, 20.0);
        expect(style.textAlign, TextAlign.left);
        expect(style.startArrowhead, isNull);
        expect(style.endArrowhead, Arrowhead.arrow);

        final updated = style.copyWith(
          strokeColor: '#e03131',
          backgroundColor: '#ffc9c9',
          fillStyle: FillStyle.hachure,
          strokeWidth: 4,
          strokeStyle: StrokeStyle.dashed,
          roughness: 2,
          opacity: 80,
          roundness: null,
          fontFamily: 6,
          fontSize: 28,
          textAlign: TextAlign.center,
          startArrowhead: Arrowhead.dot,
          endArrowhead: null,
        );

        expect(updated.strokeColor, '#e03131');
        expect(updated.backgroundColor, '#ffc9c9');
        expect(updated.fillStyle, FillStyle.hachure);
        expect(updated.strokeWidth, 4.0);
        expect(updated.strokeStyle, StrokeStyle.dashed);
        expect(updated.roughness, 2.0);
        expect(updated.opacity, 80);
        expect(updated.roundness, isNull);
        expect(updated.fontFamily, 6);
        expect(updated.fontSize, 28.0);
        expect(updated.textAlign, TextAlign.center);
        expect(updated.startArrowhead, Arrowhead.dot);
        expect(updated.endArrowhead, isNull);
        expect(updated, isNot(equals(style)));
      },
    );

    test('value equality and hashCode', () {
      const a = EditorStyleState(strokeColor: '#1971c2', opacity: 90);
      const b = EditorStyleState(strokeColor: '#1971c2', opacity: 90);
      const c = EditorStyleState(strokeColor: '#2f9e44', opacity: 90);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });

  group('EditorState', () {
    test('defaults, unmodifiable selection, and copyWith', () {
      final state = EditorState();
      expect(state.activeTool, MiDrawTool.selection);
      expect(state.toolLocked, isFalse);
      expect(state.selectedElementIds, isEmpty);
      expect(state.hasSelection, isFalse);
      expect(state.editingElementId, isNull);
      expect(state.viewModeEnabled, isFalse);
      expect(state.currentStyle, const EditorStyleState());

      expect(() => state.selectedElementIds.add('x'), throwsUnsupportedError);

      final updated = state.copyWith(
        activeTool: MiDrawTool.rectangle,
        toolLocked: true,
        selectedElementIds: <String>{'a', 'b'},
        editingElementId: 't1',
        viewModeEnabled: true,
      );

      expect(updated.activeTool, MiDrawTool.rectangle);
      expect(updated.toolLocked, isTrue);
      expect(updated.selectedElementIds, <String>{'a', 'b'});
      expect(updated.hasSelection, isTrue);
      expect(updated.isSelected('a'), isTrue);
      expect(updated.isSelected('c'), isFalse);
      expect(updated.editingElementId, 't1');
      expect(updated.viewModeEnabled, isTrue);

      final clearedEditing = updated.copyWith(editingElementId: null);
      expect(clearedEditing.editingElementId, isNull);
    });

    test('value equality and hashCode', () {
      final a = EditorState(
        activeTool: MiDrawTool.arrow,
        selectedElementIds: <String>{'e1', 'e2'},
      );
      final b = EditorState(
        activeTool: MiDrawTool.arrow,
        selectedElementIds: <String>{'e2', 'e1'},
      );
      final c = EditorState(
        activeTool: MiDrawTool.line,
        selectedElementIds: <String>{'e1', 'e2'},
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });
}
