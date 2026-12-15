import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/qa/domain/ask_question.dart';
import 'package:papermind/features/qa/domain/prompt_builder.dart';

import '../../helpers/fakes.dart';
import '../../helpers/memory_index.dart';

void main() {
  late FakeEmbedder embedder;
  late MemoryIndex index;
  late FakeGenerator generator;
  late AskQuestion ask;

  setUp(() async {
    embedder = FakeEmbedder();
    index = MemoryIndex();
    generator = FakeGenerator();
    ask = AskQuestion(embedder: embedder, index: index, generator: generator);
    const texts = [
      'Rent is due on the fifth day of every month.',
      'The deposit is returned within thirty days.',
      'Pets need written consent from the landlord.',
    ];
    await index.add([
      for (var i = 0; i < texts.length; i++)
        DocChunk(
          id: '$i',
          documentId: 'd',
          documentTitle: 'Lease',
          page: i + 1,
          text: texts[i],
        ),
    ], await embedder.embedDocuments(texts));
  });

  test('emits sources, then tokens, then timings', () async {
    final events = await ask('When is the rent due each month?').toList();

    final sources = events.first as AnswerSources;
    expect(sources.sources.first.chunk.text, contains('Rent is due'));

    final tokens = events.whereType<AnswerToken>().map((t) => t.text).join();
    expect(tokens, 'The answer [1].');

    final done = events.last as AnswerDone;
    expect(done.firstToken, isNotNull);
    expect(done.total, greaterThanOrEqualTo(done.retrieval));
    expect(done.backend, 'GPU');

    expect(generator.prompts.single, contains('Rent is due on the fifth day'));
  });

  test(
    'answers "not found" without calling the model when nothing matches',
    () async {
      final empty = AskQuestion(
        embedder: embedder,
        index: MemoryIndex(),
        generator: generator,
      );
      final events = await empty('When is rent due?').toList();
      expect((events.first as AnswerSources).sources, isEmpty);
      expect(
        events.whereType<AnswerToken>().single.text,
        PromptBuilder.notFound,
      );
      expect(generator.prompts, isEmpty);
      expect((events.last as AnswerDone).firstToken, isNull);
    },
  );
}
