import 'dart:typed_data';

import 'package:papermind/core/native/device_profile.dart';
import 'package:papermind/core/native/native_bridge.dart';
import 'package:papermind/features/ai/domain/ai_contracts.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/library/domain/library_contracts.dart';

/// A deterministic bag-of-words embedder: shared words give similar vectors,
/// which is all retrieval tests need.
class FakeEmbedder implements TextEmbedder {
  FakeEmbedder({this.dimension = 1024});

  final int dimension;
  int documentCalls = 0;

  Float32List vectorOf(String text) {
    final v = Float32List(dimension);
    for (final word in RegExp(r'[a-z0-9]+').allMatches(text.toLowerCase())) {
      final w = word.group(0)!;
      if (w.length < 3) continue;
      v[w.hashCode.abs() % dimension] += 1;
    }
    return v;
  }

  @override
  Future<List<Float32List>> embedDocuments(List<String> texts) async {
    documentCalls++;
    return [for (final t in texts) vectorOf(t)];
  }

  @override
  Future<Float32List> embedQuery(String text) async => vectorOf(text);
}

class FakeGenerator implements TextGenerator {
  FakeGenerator({this.tokens = const ['The ', 'answer ', '[1].']});

  final List<String> tokens;
  final prompts = <String>[];
  bool loaded = false;
  int unloads = 0;

  @override
  String? get backendLabel => loaded ? 'GPU' : null;

  @override
  Stream<String> generate(String prompt, {int maxOutputTokens = 384}) async* {
    loaded = true;
    prompts.add(prompt);
    for (final t in tokens) {
      yield t;
    }
  }

  @override
  Future<void> unload() async {
    loaded = false;
    unloads++;
  }

  @override
  Future<void> warmUp() async => loaded = true;
}

class InMemoryDocumentRepository implements DocumentRepository {
  final docs = <String, Document>{};
  final deleted = <String>[];

  @override
  Future<List<Document>> all() async => docs.values.toList();

  @override
  Future<void> delete(String documentId) async {
    deleted.add(documentId);
    docs.remove(documentId);
  }

  @override
  Future<String> importFile(String sourcePath, String documentId) async =>
      '/stored/$documentId/$sourcePath';

  @override
  Future<void> save(Document document) async => docs[document.id] = document;
}

class FakeExtractor implements TextExtractor {
  FakeExtractor(this.pages, {this.error});

  final List<PageText> pages;
  final Object? error;

  @override
  Future<List<PageText>> extract(
    String path,
    DocumentKind kind, {
    void Function(int done, int total)? onPage,
  }) async {
    if (error != null) throw error!;
    for (var i = 0; i < pages.length; i++) {
      onPage?.call(i + 1, pages.length);
    }
    return pages;
  }
}

class FakeNativeBridge implements NativeBridge {
  @override
  Future<DeviceProfile> deviceProfile() async => const DeviceProfile(
    model: 'Pixel 9',
    manufacturer: 'Google',
    os: 'Android 16 (API 36)',
    cpuCores: 8,
    totalRamBytes: 12 << 30,
  );

  @override
  Future<String> recognizeText(String imagePath) async => 'scanned text';
}

const longPage =
    'The lease starts on 1 March 2026 and runs for twelve months. Rent is 28000 rupees a month, '
    'due on the fifth. The deposit is two months of rent and is returned within thirty days of '
    'the end of the tenancy, less the cost of any repairs.';
