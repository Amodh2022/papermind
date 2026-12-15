import 'entities.dart';

/// Splits page text into overlapping passages sized for the embedder.
///
/// Passages never cross a page, so every answer can cite a page number.
/// Boundaries prefer paragraph breaks, then sentence ends, then spaces, and
/// only cut a word when a single word is longer than [maxChars].
class TextChunker {
  const TextChunker({
    this.maxChars = 900,
    this.overlapChars = 150,
    this.minChars = 40,
  }) : assert(maxChars > 0),
       assert(overlapChars >= 0 && overlapChars < maxChars);

  /// About 225 tokens: well inside EmbeddingGemma 2's 1024-token limit, and
  /// small enough that four passages fit a small model's context.
  final int maxChars;
  final int overlapChars;

  /// Shorter leftovers (page numbers, stray headers) are dropped.
  final int minChars;

  static final _spaces = RegExp(r'[ \t\f\v ]+');
  static final _blankLines = RegExp(r'\n\s*\n+');

  /// Collapses runs of spaces and blank lines, and re-joins words split by a
  /// hyphen at a line end, which PDFs produce constantly.
  static String normalize(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAllMapped(RegExp(r'(\w)-\n(\w)'), (m) => '${m[1]}${m[2]}')
        .replaceAll(_spaces, ' ')
        .replaceAll(RegExp(r' ?\n ?'), '\n')
        .replaceAll(_blankLines, '\n\n')
        .trim();
  }

  List<DocChunk> chunk({
    required String documentId,
    required String documentTitle,
    required List<PageText> pages,
  }) {
    final out = <DocChunk>[];
    for (final page in pages) {
      final text = normalize(page.text);
      for (final passage in split(text)) {
        out.add(
          DocChunk(
            id: '$documentId#${out.length}',
            documentId: documentId,
            documentTitle: documentTitle,
            page: page.page,
            text: passage,
          ),
        );
      }
    }
    return out;
  }

  /// The passages of one normalised text.
  List<String> split(String text) {
    final passages = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = start + maxChars;
      if (end >= text.length) {
        end = text.length;
      } else {
        end = _boundary(text, start, end);
      }
      final passage = text.substring(start, end).trim();
      if (passage.length >= minChars) passages.add(passage);
      if (end >= text.length) break;
      // Step back by the overlap, but always move forward, and start the next
      // passage at a word.
      var next = end - overlapChars;
      if (next <= start) next = end;
      while (next < end &&
          next > 0 &&
          text[next - 1] != ' ' &&
          text[next - 1] != '\n') {
        next++;
      }
      start = next;
    }
    return passages;
  }

  /// The best cut point in (start, end]: the last paragraph break, sentence
  /// end or space in the back half of the window.
  int _boundary(String text, int start, int end) {
    final floor = start + maxChars ~/ 2;
    final para = text.lastIndexOf('\n\n', end);
    if (para > floor) return para;
    for (var i = end; i > floor; i--) {
      final c = text[i - 1];
      if ((c == '.' || c == '?' || c == '!') &&
          (i == text.length || text[i] == ' ' || text[i] == '\n')) {
        return i;
      }
    }
    final space = text.lastIndexOf(RegExp(r'[ \n]'), end);
    if (space > start) return space;
    return end;
  }
}
