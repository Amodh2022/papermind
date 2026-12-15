import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../features/benchmark/presentation/bloc/benchmark_cubit.dart';
import '../features/library/presentation/bloc/library_bloc.dart';
import '../features/qa/presentation/bloc/chat_bloc.dart';
import '../features/settings/presentation/settings_cubit.dart';
import '../features/setup/presentation/bloc/setup_cubit.dart';
import '../features/setup/presentation/setup_page.dart';
import 'dependencies.dart';
import 'home_shell.dart';
import 'theme.dart';

class PaperMindApp extends StatefulWidget {
  const PaperMindApp({
    required this.deps,
    required this.modelsReady,
    super.key,
  });

  final AppDependencies deps;

  /// False on first run, or if a model file went missing: show setup.
  final bool modelsReady;

  @override
  State<PaperMindApp> createState() => _PaperMindAppState();
}

class _PaperMindAppState extends State<PaperMindApp> {
  late bool _ready = widget.modelsReady;

  @override
  Widget build(BuildContext context) {
    final d = widget.deps;
    return MaterialApp(
      title: 'PaperMind',
      debugShowCheckedModeBanner: false,
      theme: PaperMindTheme.light(),
      darkTheme: PaperMindTheme.dark(),
      home: _ready
          ? MultiBlocProvider(
              providers: [
                BlocProvider(
                  create: (_) => LibraryBloc(
                    documents: d.documents,
                    picker: d.picker,
                    importDocument: d.importDocument,
                    deleteDocument: d.deleteDocument,
                  )..add(const LibraryStarted()),
                ),
                BlocProvider(
                  create: (_) => ChatBloc(askQuestion: d.askQuestion),
                ),
                BlocProvider(
                  create: (_) => BenchmarkCubit(
                    runner: d.benchmarkRunner,
                    history: d.benchmarkHistory,
                  )..load(),
                ),
                BlocProvider(
                  create: (_) => SettingsCubit(
                    settings: d.settings,
                    models: d.models,
                    generator: d.generator,
                  ),
                ),
              ],
              child: const HomeShell(),
            )
          : BlocProvider(
              create: (_) => SetupCubit(models: d.models, settings: d.settings),
              child: SetupPage(
                embedderSizeBytes: d.models.embedderSizeBytes,
                onDone: () => setState(() => _ready = true),
              ),
            ),
    );
  }
}
