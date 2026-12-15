import '../../ai/domain/ai_contracts.dart';
import '../../library/domain/entities.dart';
import '../../library/domain/library_contracts.dart';
import 'prompt_builder.dart';

/// What answering a question produces, in order: the sources once, then the
/// answer token by token, then timings.
sealed class AnswerEvent {
  const AnswerEvent();
}

final class AnswerSources extends AnswerEvent {
  const AnswerSources(this.sources, {required this.retrieval});
  final List<ScoredChunk> sources;
  final Duration retrieval;
}

final class AnswerToken extends AnswerEvent {
  const AnswerToken(this.text);
  final String text;
}

final class AnswerDone extends AnswerEvent {
  const AnswerDone({
    required this.retrieval,
    required this.firstToken,
    required this.total,
    required this.backend,
  });

  /// Embedding the question and searching the index.
  final Duration retrieval;

  /// From asking to the first answer token: what the user feels as latency.
  final Duration? firstToken;
  final Duration total;
  final String? backend;
}

/// Retrieval-augmented question answering over the user's documents.
class AskQuestion {
  AskQuestion({
    required TextEmbedder embedder,
    required VectorIndex index,
    required TextGenerator generator,
    PromptBuilder promptBuilder = const PromptBuilder(),
    this.topK = 4,
    Stopwatch Function() stopwatch = Stopwatch.new,
  }) : _embedder = embedder,
       _index = index,
       _generator = generator,
       _prompt = promptBuilder,
       _stopwatch = stopwatch;

  final TextEmbedder _embedder;
  final VectorIndex _index;
  final TextGenerator _generator;
  final PromptBuilder _prompt;
  final int topK;
  final Stopwatch Function() _stopwatch;

  Stream<AnswerEvent> call(String question) async* {
    final clock = _stopwatch()..start();
    final query = await _embedder.embedQuery(question);
    final hits = await _index.search(query, k: topK);
    final sources = _prompt.select(hits);
    final retrieval = clock.elapsed;
    yield AnswerSources(sources, retrieval: retrieval);

    if (sources.isEmpty) {
      // No passage is close enough: don't let the model guess.
      yield const AnswerToken(PromptBuilder.notFound);
      yield AnswerDone(
        retrieval: retrieval,
        firstToken: null,
        total: clock.elapsed,
        backend: _generator.backendLabel,
      );
      return;
    }

    Duration? firstToken;
    await for (final token in _generator.generate(
      _prompt.build(question, sources),
    )) {
      if (token.isEmpty) continue;
      firstToken ??= clock.elapsed;
      yield AnswerToken(token);
    }
    yield AnswerDone(
      retrieval: retrieval,
      firstToken: firstToken,
      total: clock.elapsed,
      backend: _generator.backendLabel,
    );
  }
}
