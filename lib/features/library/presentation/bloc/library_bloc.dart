import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities.dart';
import '../../domain/import_document.dart';
import '../../domain/library_contracts.dart';

sealed class LibraryEvent extends Equatable {
  const LibraryEvent();
  @override
  List<Object?> get props => [];
}

final class LibraryStarted extends LibraryEvent {
  const LibraryStarted();
}

final class LibraryPickRequested extends LibraryEvent {
  const LibraryPickRequested();
}

final class LibraryScanRequested extends LibraryEvent {
  const LibraryScanRequested();
}

final class LibraryFilesImported extends LibraryEvent {
  const LibraryFilesImported(this.files);
  final List<PickedFile> files;
  @override
  List<Object?> get props => [files];
}

final class LibraryDeleteRequested extends LibraryEvent {
  const LibraryDeleteRequested(this.documentId);
  final String documentId;
  @override
  List<Object?> get props => [documentId];
}

final class LibraryMessageShown extends LibraryEvent {
  const LibraryMessageShown();
}

/// The file being imported right now.
class ImportJob extends Equatable {
  const ImportJob({
    required this.name,
    required this.stage,
    required this.fraction,
    this.queued = 0,
  });

  final String name;
  final ImportStage stage;
  final double fraction;

  /// Files still waiting after this one.
  final int queued;

  @override
  List<Object?> get props => [name, stage, fraction, queued];
}

enum LibraryStatus { loading, ready, failure }

class LibraryState extends Equatable {
  const LibraryState({
    this.status = LibraryStatus.loading,
    this.documents = const [],
    this.job,
    this.message,
  });

  final LibraryStatus status;
  final List<Document> documents;
  final ImportJob? job;

  /// A one-off message for a snackbar, cleared by [LibraryMessageShown].
  final String? message;

  bool get importing => job != null;

  LibraryState copyWith({
    LibraryStatus? status,
    List<Document>? documents,
    ImportJob? Function()? job,
    String? Function()? message,
  }) => LibraryState(
    status: status ?? this.status,
    documents: documents ?? this.documents,
    job: job != null ? job() : this.job,
    message: message != null ? message() : this.message,
  );

  @override
  List<Object?> get props => [status, documents, job, message];
}

class LibraryBloc extends Bloc<LibraryEvent, LibraryState> {
  LibraryBloc({
    required DocumentRepository documents,
    required DocumentPicker picker,
    required ImportDocument importDocument,
    required DeleteDocument deleteDocument,
  }) : _documents = documents,
       _picker = picker,
       _import = importDocument,
       _delete = deleteDocument,
       super(const LibraryState()) {
    on<LibraryStarted>(_onStarted);
    on<LibraryPickRequested>(_onPick);
    on<LibraryScanRequested>(_onScan);
    on<LibraryFilesImported>(_onImport);
    on<LibraryDeleteRequested>(_onDelete);
    on<LibraryMessageShown>(
      (_, emit) => emit(state.copyWith(message: () => null)),
    );
  }

  final DocumentRepository _documents;
  final DocumentPicker _picker;
  final ImportDocument _import;
  final DeleteDocument _delete;

  Future<void> _onStarted(
    LibraryStarted event,
    Emitter<LibraryState> emit,
  ) async {
    try {
      emit(
        state.copyWith(
          status: LibraryStatus.ready,
          documents: await _documents.all(),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: LibraryStatus.failure,
          message: () => 'Could not load your library: $e',
        ),
      );
    }
  }

  Future<void> _onPick(
    LibraryPickRequested event,
    Emitter<LibraryState> emit,
  ) async {
    if (state.importing) return;
    try {
      final files = await _picker.pickFiles();
      if (files.isNotEmpty) add(LibraryFilesImported(files));
    } catch (e) {
      emit(state.copyWith(message: () => 'Could not open the file picker: $e'));
    }
  }

  Future<void> _onScan(
    LibraryScanRequested event,
    Emitter<LibraryState> emit,
  ) async {
    if (state.importing) return;
    try {
      final file = await _picker.scanWithCamera();
      if (file != null) add(LibraryFilesImported([file]));
    } catch (e) {
      emit(state.copyWith(message: () => 'Could not open the camera: $e'));
    }
  }

  Future<void> _onImport(
    LibraryFilesImported event,
    Emitter<LibraryState> emit,
  ) async {
    final failures = <String>[];
    var imported = 0;
    for (var i = 0; i < event.files.length; i++) {
      final file = event.files[i];
      final queued = event.files.length - i - 1;
      emit(
        state.copyWith(
          job: () => ImportJob(
            name: file.name,
            stage: ImportStage.copying,
            fraction: 0,
            queued: queued,
          ),
        ),
      );
      try {
        await for (final progress in _import(file)) {
          emit(
            state.copyWith(
              job: () => ImportJob(
                name: file.name,
                stage: progress.stage,
                fraction: progress.fraction,
                queued: queued,
              ),
            ),
          );
          final doc = progress.document;
          if (doc != null) {
            imported++;
            emit(state.copyWith(documents: [doc, ...state.documents]));
          }
        }
      } on ImportException catch (e) {
        failures.add('${file.name}: ${e.message}');
      } catch (e) {
        failures.add('${file.name}: $e');
      }
    }
    final message = failures.isEmpty
        ? (imported == 1 ? 'Added 1 document' : 'Added $imported documents')
        : failures.join('\n');
    emit(state.copyWith(job: () => null, message: () => message));
  }

  Future<void> _onDelete(
    LibraryDeleteRequested event,
    Emitter<LibraryState> emit,
  ) async {
    try {
      await _delete(event.documentId);
      emit(
        state.copyWith(
          documents: [
            for (final d in state.documents)
              if (d.id != event.documentId) d,
          ],
        ),
      );
    } catch (e) {
      emit(state.copyWith(message: () => 'Could not delete: $e'));
    }
  }
}
