import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/settings/app_settings.dart';
import '../../ai/domain/ai_contracts.dart';

class SettingsState extends Equatable {
  const SettingsState({
    required this.settings,
    this.switchingTo,
    this.percent = 0,
    this.error,
  });

  final AppSettings settings;

  /// The model being downloaded or activated, if any.
  final String? switchingTo;
  final int percent;
  final String? error;

  @override
  List<Object?> get props => [settings, switchingTo, percent, error];
}

/// Switches the language model and the compute backend.
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit({
    required SettingsRepository settings,
    required ModelManager models,
    required TextGenerator generator,
  }) : _settings = settings,
       _models = models,
       _generator = generator,
       super(SettingsState(settings: settings.current));

  final SettingsRepository _settings;
  final ModelManager _models;
  final TextGenerator _generator;

  List<LlmOption> get options => _models.llmOptions;

  Future<void> setBackend(ComputeBackend backend) async {
    if (backend == state.settings.backend) return;
    final next = state.settings.copyWith(backend: backend);
    await _settings.save(next);
    await _generator.unload(); // Reloads on the next question.
    emit(SettingsState(settings: next));
  }

  Future<void> selectModel(String id) async {
    if (id == state.settings.llmId || state.switchingTo != null) return;
    emit(SettingsState(settings: state.settings, switchingTo: id));
    try {
      await _generator.unload();
      await _models.installLlm(
        id,
        onProgress: (p) {
          if (!isClosed) {
            emit(
              SettingsState(
                settings: state.settings,
                switchingTo: id,
                percent: p,
              ),
            );
          }
        },
      );
      final next = state.settings.copyWith(llmId: id);
      await _settings.save(next);
      emit(SettingsState(settings: next));
    } catch (e) {
      emit(
        SettingsState(
          settings: state.settings,
          error: 'Could not switch model: $e',
        ),
      );
    }
  }
}
