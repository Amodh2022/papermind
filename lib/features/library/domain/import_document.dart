import 'dart:async';
import 'dart:typed_data';

import '../../ai/domain/ai_contracts.dart';
import 'entities.dart';
import 'library_contracts.dart';
import 'text_chunker.dart';

enum ImportStage { copying, reading, embedding, saving, done }

/// Progress of one import. [fraction] runs from 0 to 1 across all stages.
class ImportProgress {
  const ImportProgress(this.stage, this.fraction, {this.document});

  final ImportStage stage;
  final double fraction;

  /// Set once [stage] is [ImportStage.done].
  final Document? document;
}

/// Copy, read (with OCR fallback), chunk, embed and index one file.
class ImportDocument {
  ImportDocument({
    required DocumentRepository documents,
    required VectorIndex index,
    required TextExtractor extractor,
    required TextEmbedder embedder,
    TextChunker chunker = const TextChunker(),
    DateTime Function() clock = DateTime.now,
    this.batchSize = 16,
  }) : _documents = documents,
       _index = index,
       _extractor = extractor,
       _embedder = embedder,
       _chunker = chunker,
       _clock = clock;

  final DocumentRepository _documents;
  final VectorIndex _index;
  final TextExtractor _extractor;
  final TextEmbedder _embedder;
  final TextChunker _chunker;
  final DateTime Function() _clock;
  final int batchSize;

  // Stage weights: reading and embedding dominate on a phone.
  static const _copyEnd = 0.05;
  static const _readEnd = 0.45;
  static const _embedEnd = 0.95;

  Stream<ImportProgress> call(PickedFile file) async* {
    final now = _clock();
    final id = 'doc_${now.microsecondsSinceEpoch}';
    final title = _titleOf(file.name);

    yield const ImportProgress(ImportStage.copying, 0);
    final storedPath = await _documents.importFile(file.path, id);
    yield const ImportProgress(ImportStage.reading, _copyEnd);

    // Pages arrive one by one; forward them as progress events while the
    // extraction runs.
    final pageProgress = StreamController<ImportProgress>();
    final extraction =
        _extractor
            .extract(
              storedPath,
              file.kind,
              onPage: (done, total) => pageProgress.add(
                ImportProgress(
                  ImportStage.reading,
                  _copyEnd +
                      (_readEnd - _copyEnd) * done / (total == 0 ? 1 : total),
                ),
              ),
            )
            .whenComplete(pageProgress.close)
          ..ignore(); // Errors are rethrown by the await below.
    yield* pageProgress.stream;
    final List<PageText> pages;
    try {
      pages = await extraction;
    } catch (_) {
      await _documents.delete(id);
      rethrow;
    }

    final chunks = _chunker.chunk(
      documentId: id,
      documentTitle: title,
      pages: pages,
    );
    if (chunks.isEmpty) {
      await _documents.delete(id);
      throw const ImportException(
        'No readable text found. Try a sharper photo or a PDF with a text layer.',
      );
    }

    final vectors = <Float32List>[];
    for (var i = 0; i < chunks.length; i += batchSize) {
      final batch = chunks.skip(i).take(batchSize).map((c) => c.text).toList();
      vectors.addAll(await _embedder.embedDocuments(batch));
      yield ImportProgress(
        ImportStage.embedding,
        _readEnd + (_embedEnd - _readEnd) * vectors.length / chunks.length,
      );
    }

    yield const ImportProgress(ImportStage.saving, _embedEnd);
    await _index.add(chunks, vectors);
    final document = Document(
      id: id,
      title: title,
      kind: file.kind,
      pageCount: pages.length,
      chunkCount: chunks.length,
      ocrPageCount: pages.where((p) => p.fromOcr).length,
      addedAt: now,
    );
    await _documents.save(document);
    yield ImportProgress(ImportStage.done, 1, document: document);
  }

  static String _titleOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final cleaned = base.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    return cleaned.isEmpty ? 'Untitled' : cleaned;
  }
}

/// Removes a document and its passages.
class DeleteDocument {
  const DeleteDocument(this._documents, this._index);
  final DocumentRepository _documents;
  final VectorIndex _index;

  Future<void> call(String documentId) async {
    await _index.removeDocument(documentId);
    await _documents.delete(documentId);
  }
}
