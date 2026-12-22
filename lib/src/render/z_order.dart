import '../core/model/excalidraw_element.dart';
import '../core/z_order/z_order.dart';

/// Returns [elements] ordered by Excalidraw fractional `index` (stable on ties).
///
/// Fast-paths in $O(N)$ with zero allocations when [elements] are already
/// ordered or when any element lacks an `index`.
List<T> elementsInZOrder<T extends ExcalidrawElement>(List<T> elements) =>
    sortElementsByZOrder(elements);
