import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/core/math/vector_math.dart';

void main() {
  group('VectorMath', () {
    test('normalize gives a unit vector and keeps zero vectors at zero', () {
      final v = VectorMath.normalize([3, 4]);
      expect(v[0], closeTo(0.6, 1e-6));
      expect(v[1], closeTo(0.8, 1e-6));
      expect(VectorMath.normalize([0, 0]), [0, 0]);
    });

    test('cosine is 1 for parallel, 0 for orthogonal, -1 for opposite', () {
      expect(VectorMath.cosine([1, 2], [2, 4]), closeTo(1, 1e-9));
      expect(VectorMath.cosine([1, 0], [0, 1]), closeTo(0, 1e-9));
      expect(VectorMath.cosine([1, 1], [-1, -1]), closeTo(-1, 1e-9));
      expect(() => VectorMath.cosine([1], [1, 2]), throwsArgumentError);
    });

    test('topRows finds the best rows in order', () {
      final matrix = Float32List.fromList([
        1, 0, // row 0
        0, 1, // row 1
        0.7, 0.7, // row 2
      ]);
      final q = VectorMath.normalize([1, 0.2]);
      final top = VectorMath.topRows(q, matrix, 2);
      expect(top.map((r) => r.item), [0, 2]);
    });
  });

  group('TopK', () {
    test('keeps the k best, best first, whatever the order offered', () {
      final rnd = math.Random(1);
      final scores = List.generate(200, (_) => rnd.nextDouble());
      final top = TopK<int>(5);
      for (var i = 0; i < scores.length; i++) {
        top.offer(scores[i], i);
      }
      final expected = [...scores]..sort((a, b) => b.compareTo(a));
      expect(top.results.map((r) => r.score), expected.take(5));
    });

    test('returns fewer than k when fewer were offered', () {
      final top = TopK<String>(3)..offer(0.5, 'a');
      expect(top.results.single.item, 'a');
    });
  });
}
