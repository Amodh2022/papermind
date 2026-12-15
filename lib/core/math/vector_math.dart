import 'dart:math' as math;
import 'dart:typed_data';

/// Small, allocation-light vector helpers for brute-force retrieval.
///
/// Vectors are L2-normalised once, when they are stored, so a dot product is
/// the cosine similarity at query time.
abstract final class VectorMath {
  /// A copy of [v] scaled to unit length. A zero vector stays zero.
  static Float32List normalize(List<double> v) {
    var sum = 0.0;
    for (final x in v) {
      sum += x * x;
    }
    final out = Float32List(v.length);
    if (sum == 0) return out;
    final inv = 1 / math.sqrt(sum);
    for (var i = 0; i < v.length; i++) {
      out[i] = v[i] * inv;
    }
    return out;
  }

  /// Dot product of [a] and the row of [matrix] starting at [offset].
  static double dotAt(Float32List a, Float32List matrix, int offset) {
    var sum = 0.0;
    for (var i = 0; i < a.length; i++) {
      sum += a[i] * matrix[offset + i];
    }
    return sum;
  }

  /// The [k] rows of [matrix] (row length `query.length`) with the highest
  /// dot product against [query], best first. This is the whole search.
  static List<({double score, int item})> topRows(
    Float32List query,
    Float32List matrix,
    int k,
  ) {
    final dim = query.length;
    final rows = dim == 0 ? 0 : matrix.length ~/ dim;
    final top = TopK<int>(k);
    for (var i = 0; i < rows; i++) {
      top.offer(dotAt(query, matrix, i * dim), i);
    }
    return top.results;
  }

  static double cosine(List<double> a, List<double> b) {
    if (a.length != b.length) {
      throw ArgumentError(
        'Vectors differ in length: ${a.length} vs ${b.length}',
      );
    }
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na == 0 || nb == 0) return 0;
    return dot / (math.sqrt(na) * math.sqrt(nb));
  }
}

/// Keeps the [k] highest-scoring items seen so far, best first.
///
/// Insertion into a sorted list of length k: O(n·k), which beats sorting all
/// n scores for the small k retrieval uses.
class TopK<T> {
  TopK(this.k) : assert(k > 0);

  final int k;
  final List<({double score, T item})> _items = [];

  void offer(double score, T item) {
    if (_items.length == k && score <= _items.last.score) return;
    var i = _items.length;
    while (i > 0 && _items[i - 1].score < score) {
      i--;
    }
    _items.insert(i, (score: score, item: item));
    if (_items.length > k) _items.removeLast();
  }

  List<({double score, T item})> get results => List.unmodifiable(_items);
}
