import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papermind/core/settings/app_settings.dart';
import 'package:papermind/core/storage/json_file_store.dart';
import 'package:papermind/features/ai/domain/ai_contracts.dart';
import 'package:papermind/features/setup/presentation/bloc/setup_cubit.dart';

class MockModels extends Mock implements ModelManager {}

const options = [
  LlmOption(id: 'small', label: 'Small', sizeBytes: 300 << 20, blurb: 'fast'),
  LlmOption(id: 'big', label: 'Big', sizeBytes: 3 << 30, blurb: 'smart'),
];

void main() {
  late MockModels models;
  late SettingsRepository settings;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pm_setup');
    models = MockModels();
    when(() => models.llmOptions).thenReturn(options);
    settings = SettingsRepository(
      JsonFileStore(File('${dir.path}/s.json')),
      defaultLlmId: 'small',
    );
  });
  tearDown(() => dir.delete(recursive: true));

  blocTest<SetupCubit, SetupState>(
    'downloads the embedder, then the chosen model, and saves the choice',
    setUp: () {
      when(() => models.installEmbedder(onProgress: any(named: 'onProgress')))
          .thenAnswer((i) async {
            (i.namedArguments[#onProgress] as void Function(int))(50);
          });
      when(() => models.installLlm('big', onProgress: any(named: 'onProgress')))
          .thenAnswer((_) async {});
    },
    build: () => SetupCubit(models: models, settings: settings),
    act: (c) async {
      c.select('big');
      await c.start();
    },
    expect: () => [
      isA<SetupState>().having((s) => s.selectedId, 'selected', 'big'),
      isA<SetupState>().having(
        (s) => s.phase,
        'phase',
        SetupPhase.downloadingEmbedder,
      ),
      isA<SetupState>().having((s) => s.percent, 'percent', 50),
      isA<SetupState>().having(
        (s) => s.phase,
        'phase',
        SetupPhase.downloadingLlm,
      ),
      isA<SetupState>().having((s) => s.phase, 'phase', SetupPhase.done),
    ],
    verify: (_) async {
      final saved = await SettingsRepository(
        JsonFileStore(File('${dir.path}/s.json')),
        defaultLlmId: 'small',
      ).load();
      expect(saved, const AppSettings(llmId: 'big', setupDone: true));
    },
  );

  blocTest<SetupCubit, SetupState>(
    'a failed download can be retried',
    setUp: () =>
        when(() => models.installEmbedder(onProgress: any(named: 'onProgress')))
            .thenThrow(const SocketException('offline')),
    build: () => SetupCubit(models: models, settings: settings),
    act: (c) => c.start(),
    expect: () => [
      isA<SetupState>().having((s) => s.busy, 'busy', isTrue),
      isA<SetupState>()
          .having((s) => s.phase, 'phase', SetupPhase.failure)
          .having((s) => s.error, 'error', contains('offline')),
    ],
  );
}
