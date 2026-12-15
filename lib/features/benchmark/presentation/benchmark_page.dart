import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings/presentation/settings_sheet.dart';
import '../data/benchmark_runner.dart';
import '../domain/benchmark_result.dart';
import 'bloc/benchmark_cubit.dart';

class BenchmarkPage extends StatelessWidget {
  const BenchmarkPage({super.key});

  static String stepLabel(BenchmarkStep step) => switch (step) {
    BenchmarkStep.device => 'Reading device info',
    BenchmarkStep.embedding => 'Timing embeddings',
    BenchmarkStep.search => 'Timing vector search',
    BenchmarkStep.loading => 'Loading the language model',
    BenchmarkStep.generating => 'Timing generation',
  };

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BenchmarkCubit, BenchmarkState>(
      builder: (context, state) {
        final cubit = context.read<BenchmarkCubit>();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Benchmark'),
            actions: [
              if (state.runs.isNotEmpty)
                IconButton(
                  tooltip: 'Copy as Markdown',
                  icon: const Icon(Icons.copy_all_outlined),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: cubit.markdown()),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Copied the results table'),
                        ),
                      );
                    }
                  },
                ),
              const SettingsButton(),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Measures this phone with the models you installed. Plug in and '
                'close other apps for steady numbers.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (state.running) ...[
                Text(stepLabel(state.step!)),
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ] else
                FilledButton.icon(
                  key: const Key('run-benchmark'),
                  onPressed: cubit.run,
                  icon: const Icon(Icons.speed),
                  label: const Text('Run benchmark'),
                ),
              if (state.error != null) ...[
                const SizedBox(height: 12),
                Text(
                  state.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              for (final r in state.runs) BenchmarkCard(result: r),
            ],
          ),
        );
      },
    );
  }
}

class BenchmarkCard extends StatelessWidget {
  const BenchmarkCard({required this.result, super.key});

  final BenchmarkResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;
    String ms(num? v, [int d = 0]) =>
        v == null ? 'n/a' : '${v.toStringAsFixed(d)} ms';
    final rows = <(String, String)>[
      ('Embedding', '${ms(r.embedMsPerPassage, 1)} per passage'),
      ('Search (${r.searchCorpus ~/ 1000}k passages)', ms(r.searchMs, 2)),
      ('Model load', ms(r.loadMs)),
      ('First token', ms(r.firstTokenMs)),
      (
        'Generation',
        r.chunksPerSecond == null
            ? 'n/a'
            : '≈ ${r.chunksPerSecond!.toStringAsFixed(1)} tokens/s',
      ),
    ];
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${r.llm} on ${r.backend}',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '${r.device.displayName} · ${r.device.ramLabel} · ${r.device.cpuCores} cores'
              '${r.device.thermalState == null ? '' : ' · thermal ${r.device.thermalState}'}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(label)),
                    Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
