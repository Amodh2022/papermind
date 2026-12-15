import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/qa/domain/prompt_builder.dart';

ScoredChunk hit(String text, double score, {int page = 1}) => ScoredChunk(
  DocChunk(
    id: text,
    documentId: 'd',
    documentTitle: 'Lease',
    page: page,
    text: text,
  ),
  score,
);

void main() {
  const builder = PromptBuilder(maxContextChars: 100, minScore: 0.3);

  test('select drops weak matches and stops at the context budget', () {
    final picked = builder.select([
      hit('a' * 60, 0.9),
      hit('weak', 0.1),
      hit('b' * 30, 0.8),
      hit('c' * 30, 0.7), // Would pass the 100-char budget.
    ]);
    expect(picked.map((h) => h.chunk.text.substring(0, 1)), ['a', 'b']);
  });

  test('select always keeps the best match even if it is long', () {
    expect(builder.select([hit('x' * 500, 0.9)]), hasLength(1));
  });

  test(
    'build numbers sources with title and page, and ends on the question',
    () {
      final prompt = builder.build('  When is rent due? ', [
        hit('Rent is due on the fifth.', 0.9, page: 3),
        hit('Deposit is two months.', 0.8, page: 4),
      ]);
      expect(
        prompt,
        contains('[1] (Lease, page 3)\nRent is due on the fifth.'),
      );
      expect(prompt, contains('[2] (Lease, page 4)'));
      expect(prompt, contains(PromptBuilder.notFound));
      expect(
        prompt.trimRight(),
        endsWith('Question: When is rent due?\nAnswer:'),
      );
    },
  );
}
