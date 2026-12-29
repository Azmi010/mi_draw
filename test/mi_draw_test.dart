import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  test('exports core, render, and editor entry points', () {
    final controller = MiDrawController();
    addTearDown(controller.dispose);

    expect(controller.scene.elements, isEmpty);
    expect(controller.activeTool, MiDrawTool.selection);

    const config = MiDrawConfig(viewMode: true, theme: MiDrawTheme.dark);
    expect(config.viewMode, isTrue);
    expect(config.theme, MiDrawTheme.dark);

    const tokens = MiDrawUiTokens.light;
    expect(tokens.brightness, isNotNull);
  });
}
