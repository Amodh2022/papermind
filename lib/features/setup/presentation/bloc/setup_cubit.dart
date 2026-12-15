import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/settings/app_settings.dart';
import '../../../ai/domain/ai_contracts.dart';

enum SetupPhase { choosing, downloadingEmbedder, downloadingLlm, done, failure }

class SetupState extends Equatable {
  const SetupState({
    required this.options,
    required this.selectedId,
    this.phase = SetupPhase.choosing,
    this.percent = 0,
    this.error,
  });

  final List<LlmOption> options;
  final String selectedId;
  final SetupPhase phase;
  final int percent;
  final String? error;

  bool get busy =>
      phase == SetupPhase.downloadingEmbedder ||
      phase == SetupPhase.downloadingLlm;

  SetupState copyWith({
    String? selectedId,
    SetupPhase? phase,
    int? percent,
    String? Function()? error,
  }) => SetupState(
    options: options,
    selectedId: selectedId ?? this.selectedId,
    phase: phase ?? this.phase,
    percent: percent ?? this.percent,
    error: error != null ? error() : this.error,
  );

  @override
  List<Object?> get props => [options, selectedId, phase, percent, error];
}

/// Downloads the embedder and the chosen language model, once.
class SetupCubit extends Cubit<SetupState> {
  SetupCubit({
    required ModelManager models,
    required SettingsRepository settings,
  }) : _models = models,
       _settings = settings,
       super(
         SetupState(
           options: models.llmOptions,
           selectedId: settings.current.llmId,
         ),
       );

  final ModelManager _models;
  final SettingsRepository _settings;

  void select(String id) {
    if (!state.busy) emit(state.copyWith(selectedId: id));
  }

  Future<void> start() async {
    if (state.busy) return;
    try {
      emit(
        state.copyWith(
          phase: SetupPhase.downloadingEmbedder,
          percent: 0,
          error: () => null,
        ),
      );
      await _models.installEmbedder(
        onProgress: (p) => _progress(SetupPhase.downloadingEmbedder, p),
      );
      emit(state.copyWith(phase: SetupPhase.downloadingLlm, percent: 0));
      await _models.installLlm(
        state.selectedId,
        onProgress: (p) => _progress(SetupPhase.downloadingLlm, p),
      );
      await _settings.save(
        _settings.current.copyWith(llmId: state.selectedId, setupDone: true),
      );
      emit(state.copyWith(phase: SetupPhase.done, percent: 100));
    } catch (e) {
      emit(
        state.copyWith(
          phase: SetupPhase.failure,
          error: () =>
              'Download failed. Check your connection and try again. ($e)',
        ),
      );
    }
  }

  void _progress(SetupPhase phase, int percent) {
    if (!isClosed && state.phase == phase) {
      emit(state.copyWith(percent: percent));
    }
  }
}
