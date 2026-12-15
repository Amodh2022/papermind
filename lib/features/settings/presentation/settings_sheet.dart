import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/domain/ai_contracts.dart';
import 'settings_cubit.dart';

/// Model and backend choices, opened from the app bar.
class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    final cubit = context.read<SettingsCubit>();
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const SettingsSheet()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, state) {
        final cubit = context.read<SettingsCubit>();
        final busy = state.switchingTo != null;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Language model', style: theme.textTheme.titleMedium),
                RadioGroup<String>(
                  groupValue: state.switchingTo ?? state.settings.llmId,
                  onChanged: (id) {
                    if (id != null) cubit.selectModel(id);
                  },
                  child: Column(
                    children: [
                      for (final o in cubit.options)
                        RadioListTile<String>(
                          value: o.id,
                          enabled: !busy,
                          title: Text('${o.label} · ${o.sizeLabel}'),
                          subtitle: Text(o.blurb),
                        ),
                    ],
                  ),
                ),
                if (busy) ...[
                  Text('Preparing the model… ${state.percent}%'),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: state.percent / 100),
                ],
                const SizedBox(height: 16),
                Text('Run on', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                SegmentedButton<ComputeBackend>(
                  segments: const [
                    ButtonSegment(
                      value: ComputeBackend.gpu,
                      label: Text('GPU'),
                      icon: Icon(Icons.memory),
                    ),
                    ButtonSegment(
                      value: ComputeBackend.cpu,
                      label: Text('CPU'),
                      icon: Icon(Icons.developer_board),
                    ),
                  ],
                  selected: {state.settings.backend},
                  onSelectionChanged: busy
                      ? null
                      : (s) => cubit.setBackend(s.first),
                ),
                const SizedBox(height: 8),
                Text(
                  'GPU is usually faster. PaperMind falls back to CPU if this phone refuses the GPU.',
                  style: theme.textTheme.bodySmall,
                ),
                if (state.error != null) ...[
                  const SizedBox(height: 8),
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

/// App bar button that opens [SettingsSheet].
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Model settings',
    icon: const Icon(Icons.tune),
    onPressed: () => SettingsSheet.show(context),
  );
}
