import 'package:equatable/equatable.dart';

enum DocumentKind { pdf, image }

/// A document the user imported.
class Document extends Equatable {
  const Document({
    required this.id,
    required this.title,
    required this.kind,
    required this.pageCount,
    required this.chunkCount,
    required this.ocrPageCount,
    required this.addedAt,
  });

  factory Document.fromJson(Map<String, Object?> json) => Document(
    id: json['id']! as String,
    title: json['title']! as String,
    kind: DocumentKind.values.byName(json['kind']! as String),
    pageCount: json['pageCount']! as int,
    chunkCount: json['chunkCount']! as int,
    ocrPageCount: (json['ocrPageCount'] as int?) ?? 0,
    addedAt: DateTime.parse(json['addedAt']! as String),
  );

  final String id;
  final String title;
  final DocumentKind kind;
  final int pageCount;
  final int chunkCount;

  /// Pages whose text came from OCR rather than the PDF's text layer.
  final int ocrPageCount;
  final DateTime addedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.name,
    'pageCount': pageCount,
    'chunkCount': chunkCount,
    'ocrPageCount': ocrPageCount,
    'addedAt': addedAt.toIso8601String(),
  };

  @override
  List<Object?> get props => [
    id,
    title,
    kind,
    pageCount,
    chunkCount,
    ocrPageCount,
    addedAt,
  ];
}

/// The text of one page, and whether it was read by OCR.
class PageText extends Equatable {
  const PageText({
    required this.page,
    required this.text,
    this.fromOcr = false,
  });

  /// 1-based page number.
  final int page;
  final String text;
  final bool fromOcr;

  @override
  List<Object?> get props => [page, text, fromOcr];
}

/// A retrievable passage of a document.
class DocChunk extends Equatable {
  const DocChunk({
    required this.id,
    required this.documentId,
    required this.documentTitle,
    required this.page,
    required this.text,
  });

  factory DocChunk.fromJson(Map<String, Object?> json) => DocChunk(
    id: json['id']! as String,
    documentId: json['documentId']! as String,
    documentTitle: json['documentTitle']! as String,
    page: json['page']! as int,
    text: json['text']! as String,
  );

  final String id;
  final String documentId;
  final String documentTitle;
  final int page;
  final String text;

  Map<String, Object?> toJson() => {
    'id': id,
    'documentId': documentId,
    'documentTitle': documentTitle,
    'page': page,
    'text': text,
  };

  @override
  List<Object?> get props => [id, documentId, documentTitle, page, text];
}

/// A chunk and how well it matched a query (cosine similarity, -1 to 1).
class ScoredChunk extends Equatable {
  const ScoredChunk(this.chunk, this.score);

  final DocChunk chunk;
  final double score;

  @override
  List<Object?> get props => [chunk, score];
}
