import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// Where inference runs. The engine may fall back from GPU to CPU; the
/// generator reports what it actually got through [TextGenerator.backendLabel].
enum ComputeBackend { gpu, cpu }

/// "345 MB", "2.6 GB".
String formatBytes(int bytes) => bytes >= 1 << 30
    ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
    : '${(bytes / (1 << 20)).round()} MB';

/// A language model the user can download and run.
class LlmOption extends Equatable {
  const LlmOption({
    required this.id,
    required this.label,
    required this.sizeBytes,
    required this.blurb,
  });

  final String id;
  final String label;
  final int sizeBytes;
  final String blurb;

  String get sizeLabel => formatBytes(sizeBytes);

  @override
  List<Object?> get props => [id];
}

/// Generates text from a prompt, fully on-device.
abstract interface class TextGenerator {
  /// Loads the model if it is not loaded yet. Safe to call repeatedly.
  Future<void> warmUp();

  /// Streams the reply to [prompt] chunk by chunk. Every call is a fresh
  /// conversation: a document answer must not lean on the previous one.
  Stream<String> generate(String prompt, {int maxOutputTokens = 384});

  /// The backend the loaded model reports, or null before [warmUp].
  String? get backendLabel;

  /// Releases the loaded model, e.g. before switching models or backends.
  Future<void> unload();
}

/// Turns text into vectors for retrieval.
abstract interface class TextEmbedder {
  /// Vectors for passages that will be searched.
  Future<List<Float32List>> embedDocuments(List<String> texts);

  /// The vector for a question that searches them.
  Future<Float32List> embedQuery(String text);
}

/// Downloads and activates the models.
abstract interface class ModelManager {
  List<LlmOption> get llmOptions;

  /// Size of the embedding model download.
  int get embedderSizeBytes;

  bool get embedderReady;
  bool get llmReady;

  Future<bool> isLlmDownloaded(String id);

  /// Downloads (once) and activates the embedding model.
  Future<void> installEmbedder({void Function(int percent)? onProgress});

  /// Downloads (once) and activates the language model [id].
  Future<void> installLlm(String id, {void Function(int percent)? onProgress});
}
