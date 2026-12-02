import '../core/model/excalidraw_element.dart';

List<T> elementsInZOrder<T extends ExcalidrawElement>(List<T> elements) {
  if (elements.any((element) => element.index == null)) return elements;
  final ordered = <(int, T)>[
    for (var i = 0; i < elements.length; i++) (i, elements[i]),
  ];
  return (ordered..sort((a, b) {
        final byIndex = a.$2.index!.compareTo(b.$2.index!);
        return byIndex != 0 ? byIndex : a.$1.compareTo(b.$1);
      }))
      .map((entry) => entry.$2)
      .toList();
}
