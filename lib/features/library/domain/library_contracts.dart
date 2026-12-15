import 'dart:typed_data';

import 'entities.dart';

/// Stores the list of imported documents and their original files.
abstract interface class DocumentRepository {
  Future<List<Document>> all();
  Future<void> save(Document document);
  Future<void> delete(String documentId);

  /// Copies [sourcePath] into the app's private storage and returns the copy's
  /// path, so the document still opens after the picker's temp file is gone.
  Future<String> importFile(String sourcePath, String documentId);
}

/// Nearest-neighbour search over chunk embeddings.
abstract interface class VectorIndex {
  int get dimension;
  Future<int> count();
  Future<void> add(List<DocChunk> chunks, List<Float32List> vectors);
  Future<void> removeDocument(String documentId);

  /// The [k] chunks most similar to [query], best first.
  Future<List<ScoredChunk>> search(Float32List query, {int k = 4});
}

/// Turns a file into page texts, running OCR where a page has no text layer.
abstract interface class TextExtractor {
  Future<List<PageText>> extract(
    String path,
    DocumentKind kind, {
    void Function(int done, int total)? onPage,
  });
}

/// A file the user chose to import.
class PickedFile {
  const PickedFile({
    required this.path,
    required this.name,
    required this.kind,
  });

  final String path;
  final String name;
  final DocumentKind kind;
}

/// Lets the user choose files (PDFs or photos) or scan a page with the camera.
abstract interface class DocumentPicker {
  Future<List<PickedFile>> pickFiles();
  Future<PickedFile?> scanWithCamera();
}

class ImportException implements Exception {
  const ImportException(this.message);
  final String message;
  @override
  String toString() => message;
}
