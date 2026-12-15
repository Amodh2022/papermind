import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/library/domain/import_document.dart';
import 'package:papermind/features/library/domain/library_contracts.dart';
import 'package:papermind/features/library/domain/text_chunker.dart';

import '../../helpers/fakes.dart';
import '../../helpers/memory_index.dart';

void main() {
  late InMemoryDocumentRepository docs;
  late MemoryIndex index;
  late FakeEmbedder embedder;

  setUp(() {
    docs = InMemoryDocumentRepository();
    index = MemoryIndex();
    embedder = FakeEmbedder();
  });

  ImportDocument make(TextExtractor extractor) => ImportDocument(
    documents: docs,
    index: index,
    extractor: extractor,
    embedder: embedder,
    chunker: const TextChunker(maxChars: 120, overlapChars: 20, minChars: 10),
    clock: () => DateTime(2026, 12, 15),
    batchSize: 2,
  );

  const file = PickedFile(
    path: 'my_lease-2026.pdf',
    name: 'my_lease-2026.pdf',
    kind: DocumentKind.pdf,
  );

  test('reads, embeds in batches, indexes and saves the document', () async {
    final import = make(
      FakeExtractor([
        const PageText(page: 1, text: longPage),
        const PageText(
          page: 2,
          text: 'Scanned signature page with enough words.',
          fromOcr: true,
        ),
      ]),
    );
    final events = await import(file).toList();

    final fractions = events.map((e) => e.fraction).toList();
    expect(fractions, orderedEquals([...fractions]..sort()));
    expect(events.last.stage, ImportStage.done);

    final doc = events.last.document!;
    expect(doc.title, 'my lease 2026');
    expect(doc.pageCount, 2);
    expect(doc.ocrPageCount, 1);
    expect(doc.chunkCount, index.chunks.length);
    expect(embedder.documentCalls, (index.chunks.length / 2).ceil());
    expect(docs.docs[doc.id], doc);
  });

  test('a file with no text fails and leaves nothing behind', () async {
    final import = make(FakeExtractor(const [PageText(page: 1, text: '  ')]));
    await expectLater(
      import(file).drain<void>(),
      throwsA(isA<ImportException>()),
    );
    expect(docs.docs, isEmpty);
    expect(docs.deleted, hasLength(1));
    expect(index.chunks, isEmpty);
  });

  test('an extraction error cleans up the copied file', () async {
    final import = make(
      FakeExtractor(const [], error: const ImportException('locked')),
    );
    await expectLater(
      import(file).drain<void>(),
      throwsA(isA<ImportException>()),
    );
    expect(docs.deleted, hasLength(1));
  });

  test('DeleteDocument removes vectors and metadata', () async {
    final events = await make(
      FakeExtractor(const [PageText(page: 1, text: longPage)]),
    )(file).toList();
    final id = events.last.document!.id;
    await DeleteDocument(docs, index)(id);
    expect(index.chunks, isEmpty);
    expect(docs.docs, isEmpty);
  });
}
