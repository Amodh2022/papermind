import 'package:equatable/equatable.dart';

import '../../features/ai/domain/ai_contracts.dart';
import '../storage/json_file_store.dart';

class AppSettings extends Equatable {
  const AppSettings({
    required this.llmId,
    this.backend = ComputeBackend.gpu,
    this.setupDone = false,
  });

  factory AppSettings.fromJson(
    Map<String, Object?> json, {
    required String defaultLlmId,
  }) => AppSettings(
    llmId: (json['llmId'] as String?) ?? defaultLlmId,
    backend:
        ComputeBackend.values.asNameMap()[json['backend']] ??
        ComputeBackend.gpu,
    setupDone: (json['setupDone'] as bool?) ?? false,
  );

  final String llmId;
  final ComputeBackend backend;

  /// True once both models were downloaded; the app opens on the library.
  final bool setupDone;

  AppSettings copyWith({
    String? llmId,
    ComputeBackend? backend,
    bool? setupDone,
  }) => AppSettings(
    llmId: llmId ?? this.llmId,
    backend: backend ?? this.backend,
    setupDone: setupDone ?? this.setupDone,
  );

  Map<String, Object?> toJson() => {
    'llmId': llmId,
    'backend': backend.name,
    'setupDone': setupDone,
  };

  @override
  List<Object?> get props => [llmId, backend, setupDone];
}

/// Holds the settings in memory and saves every change.
class SettingsRepository {
  SettingsRepository(this._store, {required this.defaultLlmId});

  final JsonFileStore _store;
  final String defaultLlmId;
  late AppSettings _current = AppSettings(llmId: defaultLlmId);

  AppSettings get current => _current;

  Future<AppSettings> load() async {
    final raw = await _store.read();
    if (raw is Map<String, Object?>) {
      _current = AppSettings.fromJson(raw, defaultLlmId: defaultLlmId);
    }
    return _current;
  }

  Future<void> save(AppSettings settings) async {
    _current = settings;
    await _store.write(settings.toJson());
  }
}
