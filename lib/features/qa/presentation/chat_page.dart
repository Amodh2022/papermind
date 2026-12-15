import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../library/domain/entities.dart';
import '../../settings/presentation/settings_sheet.dart';
import 'bloc/chat_bloc.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    context.read<ChatBloc>().add(ChatQuestionAsked(text));
    _input.clear();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask'),
        actions: [
          IconButton(
            tooltip: 'Clear conversation',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => context.read<ChatBloc>().add(const ChatCleared()),
          ),
          const SettingsButton(),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: BlocConsumer<ChatBloc, ChatState>(
              listener: (_, _) => _scrollToEnd(),
              builder: (context, state) {
                if (state.turns.isEmpty) return const _ChatEmpty();
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: state.turns.length,
                  itemBuilder: (context, i) =>
                      ChatTurnView(turn: state.turns[i]),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: BlocSelector<ChatBloc, ChatState, bool>(
                selector: (s) => s.answering,
                builder: (context, answering) => Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('question-input'),
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: answering ? null : (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Ask about your documents',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const Key('send-button'),
                      tooltip: 'Ask',
                      onPressed: answering ? null : _send,
                      icon: answering
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.arrow_upward),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatEmpty extends StatelessWidget {
  const _ChatEmpty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Ask anything about your documents',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Answers cite the page they came from. Try "When does my lease end?"',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class ChatTurnView extends StatelessWidget {
  const ChatTurnView({required this.turn, super.key});

  final ChatTurn turn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                turn.question,
                style: TextStyle(color: scheme.onPrimaryContainer),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (turn.error != null)
            Text(turn.error!, style: TextStyle(color: scheme.error))
          else if (turn.answer.isEmpty)
            Row(
              children: [
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text(
                  turn.sources.isEmpty ? 'Searching…' : 'Thinking…',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            )
          else
            SelectableText(turn.answer, style: theme.textTheme.bodyLarge),
          if (turn.sources.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < turn.sources.length; i++)
                  SourceChip(index: i + 1, source: turn.sources[i]),
              ],
            ),
          ],
          if (turn.stats != null) ...[
            const SizedBox(height: 6),
            Text(
              turn.stats!.label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.outline,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class SourceChip extends StatelessWidget {
  const SourceChip({required this.index, required this.source, super.key});

  final int index;
  final ScoredChunk source;

  @override
  Widget build(BuildContext context) {
    final c = source.chunk;
    return ActionChip(
      avatar: CircleAvatar(child: Text('$index')),
      label: Text(
        '${c.documentTitle} · p.${c.page}',
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.5,
          builder: (context, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(
                '[$index] ${c.documentTitle}, page ${c.page}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Match ${(source.score * 100).round()}%',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 12),
              SelectableText(c.text),
            ],
          ),
        ),
      ),
    );
  }
}
