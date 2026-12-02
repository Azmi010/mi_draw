import 'package:material_ui/material_ui.dart';

import '../core/model/excalidraw_element.dart';

void saveElementTransform(Canvas canvas, ExcalidrawElement element) {
  canvas
    ..save()
    ..translate(element.x + element.width / 2, element.y + element.height / 2)
    ..rotate(element.angle)
    ..translate(-element.width / 2, -element.height / 2);
}
