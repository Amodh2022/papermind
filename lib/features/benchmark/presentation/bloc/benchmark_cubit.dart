import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/benchmark_history.dart';
import '../../data/benchmark_runner.dart';
import '../../domain/benchmark_result.dart';

class BenchmarkState extends Equatable {
  const BenchmarkState({this.runs = const [], this.step, this.error});

  final List<BenchmarkResult> runs;

  /// The step running now, or null when idle.
  final BenchmarkStep? step;
  final String? error;

  bool get running => step != null;

  @override
  List<Object?> get props => [runs, step, error];
}

class BenchmarkCubit extends Cubit<BenchmarkState> {
  BenchmarkCubit({
    required BenchmarkRunner runner,
    required BenchmarkHistory history,
  }) : _runner = runner,
       _history = history,
       super(const BenchmarkState());

  final BenchmarkRunner _runner;
  final BenchmarkHistory _history;

  Future<void> load() async {
    try {
      emit(BenchmarkState(runs: await _history.all()));
    } catch (_) {
      emit(const BenchmarkState());
    }
  }

  Future<void> run() async {
    if (state.running) return;
    emit(BenchmarkState(runs: state.runs, step: BenchmarkStep.device));
    try {
      final result = await _runner.run(
        onStep: (s) {
          if (!isClosed) emit(BenchmarkState(runs: state.runs, step: s));
        },
      );
      final runs = await _history.add(result);
      emit(BenchmarkState(runs: runs));
    } catch (e) {
      emit(BenchmarkState(runs: state.runs, error: 'Benchmark failed: $e'));
    }
  }

  /// All runs as a Markdown table, ready to paste into a README or issue.
  String markdown() => [
    BenchmarkResult.markdownHeader,
    for (final r in state.runs) r.toMarkdownRow(),
  ].join('\n');
}
