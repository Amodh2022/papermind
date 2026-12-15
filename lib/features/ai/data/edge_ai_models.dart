import 'dart:typed_data';

import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../domain/ai_contracts.dart';

/// The models PaperMind offers, pinned to exact Hugging Face commits by the
/// flutter_edge_ai catalog. Neither repo is gated, so no token is needed.
abstract final class PaperMindCatalog {
  static final Map<String, LiteRtLmVariant> llms = {
    'qwen3-0.6b': LiteRtLmModels.qwen3_0_6b.dynamicInt4,
    'gemma4-e2b': LiteRtLmModels.gemma4E2bIt.generic,
  };

  static final List<LlmOption> llmOptions = [
    LlmOption(
      id: 'qwen3-0.6b',
      label: 'Qwen3 0.6B',
      sizeBytes: llms['qwen3-0.6b']!.file.sizeBytes,
      blurb:
          'Fast and small. Good for short factual answers on mid-range phones.',
    ),
    LlmOption(
      id: 'gemma4-e2b',
      label: 'Gemma 4 E2B',
      sizeBytes: llms['gemma4-e2b']!.file.sizeBytes,
      blurb: 'Better answers and reasoning. Needs a phone with 6 GB of RAM or more.',
    ),
  ];

  static const defaultLlmId = 'qwen3-0.6b';

  /// EmbeddingGemma 2 text, 270M: 768-dim vectors, 1024-token inputs, one
  /// self-contained `.litertlm` file with its own tokenizer.
  static final LiteRtEmbedderVariant embedder =
      LiteRtEmbedders.embeddinggemma2Text270m.generic;
}

class EdgeAiModelManager implements ModelManager {
  EdgeAiModelManager({required void Function() onLlmChanged})
    : _onLlmChanged = onLlmChanged;

  final void Function() _onLlmChanged;

  @override
  List<LlmOption> get llmOptions => PaperMindCatalog.llmOptions;

  @override
  int get embedderSizeBytes => PaperMindCatalog.embedder.model.sizeBytes;

  @override
  bool get embedderReady => FlutterEdgeAi.hasActiveEmbedder();

  @override
  bool get llmReady => FlutterEdgeAi.hasActiveModel();

  @override
  Future<bool> isLlmDownloaded(String id) {
    final variant = _variant(id);
    return FlutterEdgeAi.isModelInstalled(variant.file.installFilename);
  }

  @override
  Future<void> installEmbedder({void Function(int percent)? onProgress}) async {
    await FlutterEdgeAi.installEmbedder()
        .fromCatalog(PaperMindCatalog.embedder)
        .withProgress((p) => onProgress?.call(p))
        .install();
  }

  @override
  Future<void> installLlm(
    String id, {
    void Function(int percent)? onProgress,
  }) async {
    // A file that is already on disk is not downloaded again: install()
    // checks it and makes it the active model, which is how switching works.
    await FlutterEdgeAi.installModelFromCatalog(_variant(id))
        .withProgress((p) => onProgress?.call(p))
        .install();
    _onLlmChanged();
  }

  LiteRtLmVariant _variant(String id) {
    final variant = PaperMindCatalog.llms[id];
    if (variant == null) throw ArgumentError.value(id, 'id', 'Unknown model');
    return variant;
  }
}

class EdgeAiTextGenerator implements TextGenerator {
  EdgeAiTextGenerator({
    required String Function() activeLlmId,
    required ComputeBackend Function() backend,
  }) : _activeLlmId = activeLlmId,
       _backend = backend;

  final String Function() _activeLlmId;
  final ComputeBackend Function() _backend;

  InferenceModel? _model;
  Future<InferenceModel>? _loading;
  String? _backendLabel;

  static const _system =
      'You answer questions about the user\'s documents. Use only the '
      'numbered context you are given, cite it like [1], and keep answers '
      'short and factual.';

  @override
  String? get backendLabel => _backendLabel;

  @override
  Future<void> warmUp() async => _load();

  Future<InferenceModel> _load() {
    final loaded = _model;
    if (loaded != null) return Future.value(loaded);
    return _loading ??= _open().whenComplete(() => _loading = null);
  }

  Future<InferenceModel> _open() async {
    final variant = PaperMindCatalog.llms[_activeLlmId()]!;
    final wanted = _backend() == ComputeBackend.gpu
        ? PreferredBackend.gpu
        : PreferredBackend.cpu;
    InferenceModel model;
    try {
      model = await FlutterEdgeAi.getActiveModel(
        defaults: variant.runtimeDefaults,
        preferredBackend: wanted,
      );
    } catch (_) {
      if (wanted == PreferredBackend.cpu) rethrow;
      // Emulators and some GPUs refuse the GPU delegate: fall back to CPU
      // rather than fail the user's question.
      model = await FlutterEdgeAi.getActiveModel(
        defaults: variant.runtimeDefaults,
        preferredBackend: PreferredBackend.cpu,
      );
    }
    _backendLabel = (model.activeBackend ?? wanted).name.toUpperCase();
    return _model = model;
  }

  @override
  Stream<String> generate(String prompt, {int maxOutputTokens = 384}) async* {
    final model = await _load();
    final variant = PaperMindCatalog.llms[_activeLlmId()]!;
    final chat = await model.openChat(
      modelType: variant.modelType,
      temperature: 0.2,
      maxOutputTokens: maxOutputTokens,
      systemInstruction: _system,
    );
    try {
      await chat.addQueryChunk(Message.text(text: prompt, isUser: true));
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) yield response.token;
      }
    } finally {
      await chat.close();
    }
  }

  @override
  Future<void> unload() async {
    final model = _model;
    _model = null;
    _backendLabel = null;
    await model?.close();
  }
}

class EdgeAiTextEmbedder implements TextEmbedder {
  EmbeddingModel? _model;

  Future<EmbeddingModel> _load() async =>
      _model ??= await FlutterEdgeAi.getActiveEmbedder();

  @override
  Future<List<Float32List>> embedDocuments(List<String> texts) async {
    if (texts.isEmpty) return const [];
    final model = await _load();
    final vectors = await model.embedAll([
      for (final t in texts) EmbeddingInput.text(t),
    ], taskType: TaskType.retrievalDocument);
    return [for (final v in vectors) Float32List.fromList(v)];
  }

  @override
  Future<Float32List> embedQuery(String text) async {
    final model = await _load();
    final v = await model.embed(
      EmbeddingInput.text(text),
      taskType: TaskType.retrievalQuery,
    );
    return Float32List.fromList(v);
  }
}
