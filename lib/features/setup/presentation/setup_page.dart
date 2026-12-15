import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/domain/ai_contracts.dart';
import 'bloc/setup_cubit.dart';

/// First run: pick a model and download it. This is the only time the app
/// uses the network.
class SetupPage extends StatelessWidget {
  const SetupPage({
    required this.embedderSizeBytes,
    required this.onDone,
    super.key,
  });

  final int embedderSizeBytes;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocConsumer<SetupCubit, SetupState>(
      listenWhen: (a, b) => b.phase == SetupPhase.done && a.phase != b.phase,
      listener: (_, _) => onDone(),
      builder: (context, state) {
        final cubit = context.read<SetupCubit>();
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 48,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text('PaperMind', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                Text(
                  'Questions about your documents, answered on this phone. '
                  'The models download once; after that PaperMind works in airplane mode.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),
                Text(
                  'Choose a language model',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                RadioGroup<String>(
                  groupValue: state.selectedId,
                  onChanged: (id) {
                    if (id != null) cubit.select(id);
                  },
                  child: Column(
                    children: [
                      for (final o in state.options)
                        RadioListTile<String>(
                          value: o.id,
                          enabled: !state.busy,
                          title: Text('${o.label} · ${o.sizeLabel}'),
                          subtitle: Text(o.blurb),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Plus the EmbeddingGemma search model, ${formatBytes(embedderSizeBytes)}. '
                  'Use Wi-Fi.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                if (state.busy) ...[
                  Text(
                    state.phase == SetupPhase.downloadingEmbedder
                        ? 'Downloading the search model… ${state.percent}%'
                        : 'Downloading the language model… ${state.percent}%',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: state.percent / 100),
                ] else
                  FilledButton.icon(
                    onPressed: cubit.start,
                    icon: const Icon(Icons.download),
                    label: Text(
                      state.phase == SetupPhase.failure
                          ? 'Try again'
                          : 'Download and start',
                    ),
                  ),
                if (state.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    state.error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
