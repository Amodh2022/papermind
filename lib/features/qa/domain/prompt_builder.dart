import '../../library/domain/entities.dart';

/// Builds the grounded prompt a small on-device model answers from.
///
/// Small models drift when context is long or loosely framed, so the prompt
/// is short, numbers every passage, and spells out what to say when the
/// answer is not there.
class PromptBuilder {
  const PromptBuilder({this.maxContextChars = 3600, this.minScore = 0.2});

  /// About 900 tokens of context, which leaves room for the question and a
  /// full answer inside a 4096-token window.
  final int maxContextChars;

  /// Passages scoring below this cosine similarity are left out as noise.
  final double minScore;

  static const notFound = "I couldn't find that in your documents.";

  /// The passages that will be shown to the model, in citation order.
  List<ScoredChunk> select(List<ScoredChunk> hits) {
    final out = <ScoredChunk>[];
    var used = 0;
    for (final hit in hits) {
      if (hit.score < minScore) continue;
      final len = hit.chunk.text.length;
      if (out.isNotEmpty && used + len > maxContextChars) break;
      out.add(hit);
      used += len;
    }
    return out;
  }

  String build(String question, List<ScoredChunk> sources) {
    final buffer = StringBuffer()
      ..writeln('Answer the question using only the context below.')
      ..writeln('Cite the passages you use like [1] or [2].')
      ..writeln(
        'If the context does not contain the answer, reply exactly: $notFound',
      )
      ..writeln()
      ..writeln('Context:');
    for (var i = 0; i < sources.length; i++) {
      final c = sources[i].chunk;
      var text = c.text;
      if (text.length > maxContextChars) {
        text = text.substring(0, maxContextChars);
      }
      buffer
        ..writeln('[${i + 1}] (${c.documentTitle}, page ${c.page})')
        ..writeln(text)
        ..writeln();
    }
    buffer
      ..writeln('Question: ${question.trim()}')
      ..write('Answer:');
    return buffer.toString();
  }
}
