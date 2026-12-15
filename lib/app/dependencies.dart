import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/native/native_bridge.dart';
import '../core/settings/app_settings.dart';
import '../core/storage/json_file_store.dart';
import '../features/ai/data/edge_ai_models.dart';
import '../features/ai/domain/ai_contracts.dart';
import '../features/benchmark/data/benchmark_history.dart';
import '../features/benchmark/data/benchmark_runner.dart';
import '../features/library/data/document_text_extractor.dart';
import '../features/library/data/file_vector_index.dart';
import '../features/library/data/json_document_repository.dart';
import '../features/library/data/platform_document_picker.dart';
import '../features/library/domain/import_document.dart';
import '../features/library/domain/library_contracts.dart';
import '../features/qa/domain/ask_question.dart';

/// The composition root: every concrete class is built here and nowhere
/// else, so features depend only on the domain interfaces.
class AppDependencies {
  AppDependencies({
    required this.settings,
    required this.models,
    required this.native,
    required this.documents,
    required this.index,
    required this.picker,
    required this.embedder,
    required this.generator,
    required this.importDocument,
    required this.deleteDocument,
    required this.askQuestion,
    required this.benchmarkRunner,
    required this.benchmarkHistory,
  });

  final SettingsRepository settings;
  final ModelManager models;
  final NativeBridge native;
  final DocumentRepository documents;
  final VectorIndex index;
  final DocumentPicker picker;
  final TextEmbedder embedder;
  final TextGenerator generator;
  final ImportDocument importDocument;
  final DeleteDocument deleteDocument;
  final AskQuestion askQuestion;
  final BenchmarkRunner benchmarkRunner;
  final BenchmarkHistory benchmarkHistory;

  static Future<AppDependencies> create() async {
    final support = await getApplicationSupportDirectory();
    final temp = Directory(
      p.join((await getTemporaryDirectory()).path, 'papermind'),
    );
    final root = Directory(p.join(support.path, 'papermind'));

    final settings = SettingsRepository(
      JsonFileStore(File(p.join(root.path, 'settings.json'))),
      defaultLlmId: PaperMindCatalog.defaultLlmId,
    );
    await settings.load();

    final native = MethodChannelNativeBridge();
    final generator = EdgeAiTextGenerator(
      activeLlmId: () => settings.current.llmId,
      backend: () => settings.current.backend,
    );
    // A newly activated model must not be served by the old loaded one.
    final models = EdgeAiModelManager(
      onLlmChanged: () => unawaited(generator.unload()),
    );
    final embedder = EdgeAiTextEmbedder();
    final documents = JsonDocumentRepository(root);
    final index = FileVectorIndex(
      Directory(p.join(root.path, 'index')),
      dimension: PaperMindCatalog.embedder.dimension,
    );

    return AppDependencies(
      settings: settings,
      models: models,
      native: native,
      documents: documents,
      index: index,
      picker: PlatformDocumentPicker(tempDir: temp),
      embedder: embedder,
      generator: generator,
      importDocument: ImportDocument(
        documents: documents,
        index: index,
        extractor: DocumentTextExtractor(native: native, tempDir: temp),
        embedder: embedder,
      ),
      deleteDocument: DeleteDocument(documents, index),
      askQuestion: AskQuestion(
        embedder: embedder,
        index: index,
        generator: generator,
      ),
      benchmarkRunner: BenchmarkRunner(
        native: native,
        embedder: embedder,
        generator: generator,
        llmLabel: () => models.llmOptions
            .firstWhere(
              (o) => o.id == settings.current.llmId,
              orElse: () => models.llmOptions.first,
            )
            .label,
        dimension: PaperMindCatalog.embedder.dimension,
      ),
      benchmarkHistory: BenchmarkHistory(
        JsonFileStore(File(p.join(root.path, 'benchmarks.json'))),
      ),
    );
  }

  /// Re-activates downloaded models after a restart. Files already on disk
  /// are not downloaded again. Returns false if setup has to run.
  Future<bool> restoreModels() async {
    if (!settings.current.setupDone) return false;
    try {
      await models.installEmbedder();
      await models.installLlm(settings.current.llmId);
      return true;
    } catch (_) {
      return false;
    }
  }
}
