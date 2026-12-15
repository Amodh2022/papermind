import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/library/domain/import_document.dart';
import 'package:papermind/features/library/domain/library_contracts.dart';
import 'package:papermind/features/library/presentation/bloc/library_bloc.dart';

class MockRepo extends Mock implements DocumentRepository {}

class MockPicker extends Mock implements DocumentPicker {}

class MockImport extends Mock implements ImportDocument {}

class MockDelete extends Mock implements DeleteDocument {}

final doc = Document(
  id: 'd1',
  title: 'Lease',
  kind: DocumentKind.pdf,
  pageCount: 3,
  chunkCount: 7,
  ocrPageCount: 0,
  addedAt: DateTime(2026, 12, 15),
);

const file = PickedFile(
  path: '/tmp/lease.pdf',
  name: 'lease.pdf',
  kind: DocumentKind.pdf,
);

void main() {
  late MockRepo repo;
  late MockPicker picker;
  late MockImport importDocument;
  late MockDelete deleteDocument;

  setUpAll(() => registerFallbackValue(file));

  setUp(() {
    repo = MockRepo();
    picker = MockPicker();
    importDocument = MockImport();
    deleteDocument = MockDelete();
  });

  LibraryBloc build() => LibraryBloc(
    documents: repo,
    picker: picker,
    importDocument: importDocument,
    deleteDocument: deleteDocument,
  );

  blocTest<LibraryBloc, LibraryState>(
    'loads saved documents on start',
    setUp: () => when(() => repo.all()).thenAnswer((_) async => [doc]),
    build: build,
    act: (b) => b.add(const LibraryStarted()),
    expect: () => [
      LibraryState(status: LibraryStatus.ready, documents: [doc]),
    ],
  );

  blocTest<LibraryBloc, LibraryState>(
    'imports picked files, showing progress, then the new document',
    setUp: () {
      when(() => picker.pickFiles()).thenAnswer((_) async => [file]);
      when(() => importDocument(any())).thenAnswer(
        (_) => Stream.fromIterable([
          const ImportProgress(ImportStage.reading, 0.3),
          ImportProgress(ImportStage.done, 1, document: doc),
        ]),
      );
    },
    build: build,
    seed: () => const LibraryState(status: LibraryStatus.ready),
    act: (b) => b.add(const LibraryPickRequested()),
    expect: () => [
      isA<LibraryState>().having(
        (s) => s.job?.stage,
        'stage',
        ImportStage.copying,
      ),
      isA<LibraryState>().having((s) => s.job?.fraction, 'fraction', 0.3),
      isA<LibraryState>().having(
        (s) => s.job?.stage,
        'stage',
        ImportStage.done,
      ),
      isA<LibraryState>().having((s) => s.documents, 'documents', [doc]),
      isA<LibraryState>()
          .having((s) => s.importing, 'importing', isFalse)
          .having((s) => s.message, 'message', 'Added 1 document'),
    ],
  );

  blocTest<LibraryBloc, LibraryState>(
    'reports a failed import without losing the library',
    setUp: () => when(() => importDocument(any())).thenAnswer(
      (_) => Stream.error(
        const ImportException('This PDF is password protected.'),
      ),
    ),
    build: build,
    seed: () => LibraryState(status: LibraryStatus.ready, documents: [doc]),
    act: (b) => b.add(const LibraryFilesImported([file])),
    skip: 1,
    expect: () => [
      LibraryState(
        status: LibraryStatus.ready,
        documents: [doc],
        message: 'lease.pdf: This PDF is password protected.',
      ),
    ],
  );

  blocTest<LibraryBloc, LibraryState>(
    'deletes a document',
    setUp: () => when(() => deleteDocument('d1')).thenAnswer((_) async {}),
    build: build,
    seed: () => LibraryState(status: LibraryStatus.ready, documents: [doc]),
    act: (b) => b.add(const LibraryDeleteRequested('d1')),
    expect: () => [const LibraryState(status: LibraryStatus.ready)],
    verify: (_) => verify(() => deleteDocument('d1')).called(1),
  );
}
