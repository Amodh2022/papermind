import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/features/library/data/file_vector_index.dart';
import 'package:papermind/features/library/domain/entities.dart';

DocChunk chunk(String doc, int i) => DocChunk(
  id: '$doc#$i',
  documentId: doc,
  documentTitle: doc,
  page: i + 1,
  text: 'text $i',
);

void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('pm_index'));
  tearDown(() async => dir.delete(recursive: true));

  test('search returns the nearest chunks, best first', () async {
    final index = FileVectorIndex(dir, dimension: 3);
    await index.add(
      [chunk('a', 0), chunk('a', 1), chunk('b', 0)],
      [
        Float32List.fromList([1, 0, 0]),
        Float32List.fromList([0, 1, 0]),
        Float32List.fromList([0.9, 0.1, 0]),
      ],
    );
    final hits = await index.search(Float32List.fromList([1, 0, 0]), k: 2);
    expect(hits.map((h) => h.chunk.id), ['a#0', 'b#0']);
    expect(hits.first.score, closeTo(1, 1e-6));
  });

  test('persists to disk and reloads', () async {
    await FileVectorIndex(dir, dimension: 2).add(
      [chunk('a', 0), chunk('b', 0)],
      [
        Float32List.fromList([1, 0]),
        Float32List.fromList([0, 1]),
      ],
    );
    final reopened = FileVectorIndex(dir, dimension: 2);
    expect(await reopened.count(), 2);
    final hits = await reopened.search(Float32List.fromList([0, 2]), k: 1);
    expect(hits.single.chunk.id, 'b#0');
  });

  test('removeDocument drops only that document', () async {
    final index = FileVectorIndex(dir, dimension: 2);
    await index.add(
      [chunk('a', 0), chunk('b', 0), chunk('a', 1)],
      [
        Float32List.fromList([1, 0]),
        Float32List.fromList([0, 1]),
        Float32List.fromList([1, 1]),
      ],
    );
    await index.removeDocument('a');
    expect(await index.count(), 1);
    final reopened = FileVectorIndex(dir, dimension: 2);
    final hits = await reopened.search(Float32List.fromList([1, 0]), k: 5);
    expect(hits.single.chunk.documentId, 'b');
  });

  test('rejects vectors and queries of the wrong size', () async {
    final index = FileVectorIndex(dir, dimension: 2);
    expect(
      () => index.add([chunk('a', 0)], [Float32List(3)]),
      throwsArgumentError,
    );
    expect(() => index.add([chunk('a', 0)], []), throwsArgumentError);
    expect(() => index.search(Float32List(3)), throwsArgumentError);
  });

  test('empty index returns no hits', () async {
    expect(
      await FileVectorIndex(dir, dimension: 2).search(Float32List(2)),
      isEmpty,
    );
  });
}
