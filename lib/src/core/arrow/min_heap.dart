/// Binary min-heap supporting priority rescoring, matching Excalidraw's
/// `BinaryHeap` used by the elbow arrow A* router.
class BinaryHeap<T> {
  /// Creates a [BinaryHeap] ordered by [scoreOf].
  BinaryHeap(this.scoreOf);

  /// Function returning the numeric priority score of an element (lower pops
  /// first).
  final double Function(T element) scoreOf;

  final List<T> _content = <T>[];

  /// Number of elements currently in the heap.
  int get length => _content.length;

  /// Whether the heap has no elements.
  bool get isEmpty => _content.isEmpty;

  /// Inserts [element] into the heap.
  void push(T element) {
    _content.add(element);
    _sinkDown(_content.length - 1);
  }

  /// Removes and returns the element with the lowest score, or `null` if empty.
  T? pop() {
    if (_content.isEmpty) {
      return null;
    }
    final result = _content[0];
    final end = _content.removeLast();
    if (_content.isNotEmpty) {
      _content[0] = end;
      _bubbleUp(0);
    }
    return result;
  }

  /// Restores heap order after [element]'s score has decreased.
  void rescoreElement(T element) {
    final index = _content.indexOf(element);
    if (index >= 0) {
      _sinkDown(index);
    }
  }

  void _sinkDown(int n) {
    final element = _content[n];
    final score = scoreOf(element);
    var index = n;
    while (index > 0) {
      final parentIndex = ((index + 1) >> 1) - 1;
      final parent = _content[parentIndex];
      if (score < scoreOf(parent)) {
        _content[parentIndex] = element;
        _content[index] = parent;
        index = parentIndex;
      } else {
        break;
      }
    }
  }

  void _bubbleUp(int n) {
    final len = _content.length;
    final element = _content[n];
    final elemScore = scoreOf(element);
    var index = n;

    while (true) {
      final child2Index = (index + 1) << 1;
      final child1Index = child2Index - 1;
      int? swap;
      double? child1Score;

      if (child1Index < len) {
        final child1 = _content[child1Index];
        child1Score = scoreOf(child1);
        if (child1Score < elemScore) {
          swap = child1Index;
        }
      }
      if (child2Index < len) {
        final child2 = _content[child2Index];
        final child2Score = scoreOf(child2);
        if (child2Score < (swap == null ? elemScore : child1Score!)) {
          swap = child2Index;
        }
      }
      if (swap == null) {
        break;
      }
      _content[index] = _content[swap];
      _content[swap] = element;
      index = swap;
    }
  }
}
