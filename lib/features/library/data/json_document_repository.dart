import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/storage/json_file_store.dart';
import '../domain/entities.dart';
import '../domain/library_contracts.dart';

/// Keeps document metadata in `documents.json` and each original file in
/// `files/<id>/`, under the app's private documents directory.
class JsonDocumentRepository implements DocumentRepository {
  JsonDocumentRepository(this.root)
    : _store = JsonFileStore(File(p.join(root.path, 'documents.json')));

  final Directory root;
  final JsonFileStore _store;

  @override
  Future<List<Document>> all() async {
    final raw = await _store.read();
    if (raw is! List) return [];
    final docs = [
      for (final item in raw)
        if (item is Map<String, Object?>) Document.fromJson(item),
    ]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return docs;
  }

  @override
  Future<void> save(Document document) async {
    final docs = await all();
    docs
      ..removeWhere((d) => d.id == document.id)
      ..add(document);
    await _store.write([for (final d in docs) d.toJson()]);
  }

  @override
  Future<void> delete(String documentId) async {
    final docs = await all();
    final before = docs.length;
    docs.removeWhere((d) => d.id == documentId);
    if (docs.length != before) {
      await _store.write([for (final d in docs) d.toJson()]);
    }
    final dir = Directory(p.join(root.path, 'files', documentId));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  @override
  Future<String> importFile(String sourcePath, String documentId) async {
    final dir = Directory(p.join(root.path, 'files', documentId));
    await dir.create(recursive: true);
    final target = p.join(dir.path, p.basename(sourcePath));
    await File(sourcePath).copy(target);
    return target;
  }
}
