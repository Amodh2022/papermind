import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings/presentation/settings_sheet.dart';
import '../domain/entities.dart';
import '../domain/import_document.dart';
import 'bloc/library_bloc.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<LibraryBloc, LibraryState>(
      listenWhen: (a, b) => b.message != null && a.message != b.message,
      listener: (context, state) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.message!)));
        context.read<LibraryBloc>().add(const LibraryMessageShown());
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Library'),
          actions: const [SettingsButton()],
        ),
        floatingActionButton: const _AddButton(),
        body: BlocBuilder<LibraryBloc, LibraryState>(
          builder: (context, state) {
            if (state.status == LibraryStatus.loading) {
              return const Center(child: CircularProgressIndicator());
            }
            final job = state.job;
            return CustomScrollView(
              slivers: [
                if (job != null)
                  SliverToBoxAdapter(child: ImportProgressCard(job: job)),
                if (state.documents.isEmpty && job == null)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyLibrary(),
                  )
                else
                  SliverList.builder(
                    itemCount: state.documents.length,
                    itemBuilder: (context, i) =>
                        DocumentTile(document: state.documents[i]),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton();

  @override
  Widget build(BuildContext context) {
    final importing = context.select((LibraryBloc b) => b.state.importing);
    return FloatingActionButton.extended(
      onPressed: importing ? null : () => _showAddSheet(context),
      icon: const Icon(Icons.add),
      label: const Text('Add'),
    );
  }

  Future<void> _showAddSheet(BuildContext context) async {
    final bloc = context.read<LibraryBloc>();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('Import PDFs or photos'),
              subtitle: const Text('Scanned PDFs are read with on-device OCR'),
              onTap: () {
                Navigator.pop(sheetContext);
                bloc.add(const LibraryPickRequested());
              },
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Scan a page'),
              subtitle: const Text('Take a photo of a paper document'),
              onTap: () {
                Navigator.pop(sheetContext);
                bloc.add(const LibraryScanRequested());
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_stories_outlined,
            size: 72,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text('Your library is empty', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Add PDFs, photos or scans. Everything is read, indexed and '
            'answered on this phone. Nothing leaves it.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class ImportProgressCard extends StatelessWidget {
  const ImportProgressCard({required this.job, super.key});

  final ImportJob job;

  static String stageLabel(ImportStage stage) => switch (stage) {
    ImportStage.copying => 'Copying',
    ImportStage.reading => 'Reading pages',
    ImportStage.embedding => 'Embedding passages',
    ImportStage.saving => 'Saving index',
    ImportStage.done => 'Done',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              job.name,
              style: theme.textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              job.queued > 0
                  ? '${stageLabel(job.stage)} · ${job.queued} more queued'
                  : stageLabel(job.stage),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: job.fraction),
          ],
        ),
      ),
    );
  }
}

class DocumentTile extends StatelessWidget {
  const DocumentTile({required this.document, super.key});

  final Document document;

  @override
  Widget build(BuildContext context) {
    final d = document;
    final pages = d.pageCount == 1 ? '1 page' : '${d.pageCount} pages';
    final ocr = d.ocrPageCount > 0 ? ' · ${d.ocrPageCount} OCR' : '';
    return Dismissible(
      key: ValueKey(d.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Icon(Icons.delete_outline),
      ),
      confirmDismiss: (_) => _confirmDelete(context),
      onDismissed: (_) =>
          context.read<LibraryBloc>().add(LibraryDeleteRequested(d.id)),
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(
            d.kind == DocumentKind.pdf
                ? Icons.picture_as_pdf_outlined
                : Icons.image_outlined,
          ),
        ),
        title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('$pages · ${d.chunkCount} passages$ocr'),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove document?'),
        content: Text(
          '"${document.title}" and its index will be deleted from this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }
}
