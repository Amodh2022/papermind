import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/library/domain/text_chunker.dart';

void main() {
  group('TextChunker', () {
    test(
      'normalize collapses whitespace and rejoins hyphenated line breaks',
      () {
        expect(
          TextChunker.normalize('Termi-\nnation   clause\r\n\r\n\r\nnext'),
          'Termination clause\n\nnext',
        );
      },
    );

    test('short text is one passage; tiny leftovers are dropped', () {
      const chunker = TextChunker();
      expect(
        chunker.split('A short paragraph that is long enough to keep.'),
        hasLength(1),
      );
      expect(chunker.split('12'), isEmpty);
    });

    test('long text splits under the limit with overlap, at sentence ends', () {
      const chunker = TextChunker(
        maxChars: 200,
        overlapChars: 40,
        minChars: 10,
      );
      final text = List.generate(
        30,
        (i) => 'Sentence number $i is here.',
      ).join(' ');
      final parts = chunker.split(text);
      expect(parts.length, greaterThan(3));
      for (final part in parts) {
        expect(part.length, lessThanOrEqualTo(200));
      }
      // Every passage but the last ends a sentence.
      for (final part in parts.take(parts.length - 1)) {
        expect(part.endsWith('.'), isTrue, reason: part);
      }
      // Consecutive passages share text.
      final tail = parts[0].substring(parts[0].length - 20);
      expect(parts[1].contains(tail.split(' ').last), isTrue);
    });

    test('never loops on a single word longer than the limit', () {
      const chunker = TextChunker(maxChars: 50, overlapChars: 10, minChars: 1);
      final parts = chunker.split('x' * 180);
      expect(parts.join().length, greaterThanOrEqualTo(180));
      expect(parts.length, lessThan(10));
    });

    test('chunks keep their page and get unique ids', () {
      const chunker = TextChunker(
        maxChars: 120,
        overlapChars: 20,
        minChars: 10,
      );
      final chunks = chunker.chunk(
        documentId: 'd1',
        documentTitle: 'Lease',
        pages: [
          PageText(page: 1, text: 'Page one text. ' * 20),
          const PageText(page: 2, text: 'Second page, short but kept.'),
        ],
      );
      expect(chunks.last.page, 2);
      expect(chunks.first.page, 1);
      expect(chunks.map((c) => c.id).toSet(), hasLength(chunks.length));
      expect(chunks.every((c) => c.documentTitle == 'Lease'), isTrue);
    });
  });
}
