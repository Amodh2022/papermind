import 'dart:typed_data';

import 'package:papermind/core/math/vector_math.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/library/domain/library_contracts.dart';

/// An in-memory [VectorIndex] for use-case tests.
class MemoryIndex implements VectorIndex {
  final chunks = <DocChunk>[];
  final vectors = <Float32List>[];

  @override
  int get dimension => 1024;

  @override
  Future<void> add(List<DocChunk> c, List<Float32List> v) async {
    chunks.addAll(c);
    vectors.addAll(v);
  }

  @override
  Future<int> count() async => chunks.length;

  @override
  Future<void> removeDocument(String documentId) async {
    for (var i = chunks.length - 1; i >= 0; i--) {
      if (chunks[i].documentId == documentId) {
        chunks.removeAt(i);
        vectors.removeAt(i);
      }
    }
  }

  @override
  Future<List<ScoredChunk>> search(Float32List query, {int k = 4}) async {
    final top = TopK<int>(k);
    for (var i = 0; i < chunks.length; i++) {
      top.offer(VectorMath.cosine(query, vectors[i]), i);
    }
    return [for (final r in top.results) ScoredChunk(chunks[r.item], r.score)];
  }
}
