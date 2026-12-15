import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/core/native/device_profile.dart';
import 'package:papermind/core/storage/json_file_store.dart';
import 'package:papermind/features/benchmark/data/benchmark_history.dart';
import 'package:papermind/features/benchmark/data/benchmark_runner.dart';
import 'package:papermind/features/benchmark/domain/benchmark_result.dart';

import '../../helpers/fakes.dart';

void main() {
  test(
    'runner measures every stage, in order, with the live backend',
    () async {
      final generator = FakeGenerator(tokens: ['a', 'b', 'c', 'd']);
      final steps = <BenchmarkStep>[];
      final runner = BenchmarkRunner(
        native: FakeNativeBridge(),
        embedder: FakeEmbedder(),
        generator: generator,
        llmLabel: () => 'Qwen3 0.6B',
        dimension: 32,
        searchCorpus: 500,
      );
      final r = await runner.run(onStep: steps.add);

      expect(steps, BenchmarkStep.values);
      expect(generator.unloads, 1, reason: 'load time is measured from cold');
      expect(r.llm, 'Qwen3 0.6B');
      expect(r.backend, 'GPU');
      expect(r.device.model, 'Pixel 9');
      expect(r.searchCorpus, 500);
      expect(r.searchMs, greaterThanOrEqualTo(0));
      expect(r.firstTokenMs, isNotNull);
    },
  );

  test('measureSearch returns a time for a real scan', () {
    expect(
      BenchmarkRunner.measureSearch(dimension: 16, corpus: 200, queries: 3),
      greaterThanOrEqualTo(0),
    );
  });

  final result = BenchmarkResult(
    at: DateTime(2026, 12, 15, 10),
    device: const DeviceProfile(
      model: 'Pixel 9',
      manufacturer: 'Google',
      os: 'Android 16 (API 36)',
      cpuCores: 8,
      totalRamBytes: 12 << 30,
    ),
    llm: 'Qwen3 0.6B',
    backend: 'GPU',
    embedMsPerPassage: 41.2,
    searchMs: 3.5,
    searchCorpus: 10000,
    loadMs: 1800,
    firstTokenMs: 950,
    chunksPerSecond: 18.4,
  );

  test('results round-trip through JSON and render a Markdown row', () {
    expect(BenchmarkResult.fromJson(result.toJson()), result);
    expect(
      result.toMarkdownRow(),
      '| Google Pixel 9 | 12.0 GB RAM | Qwen3 0.6B | GPU | 41.2 | 3.50 | 1800 | 950 | 18.4 |',
    );
  });

  test('history keeps the newest runs first and caps the list', () async {
    final dir = await Directory.systemTemp.createTemp('pm_bench');
    addTearDown(() => dir.delete(recursive: true));
    final history = BenchmarkHistory(
      JsonFileStore(File('${dir.path}/b.json')),
      keep: 2,
    );
    await history.add(result);
    await history.add(result);
    final newest = BenchmarkResult.fromJson({...result.toJson(), 'loadMs': 1});
    final runs = await history.add(newest);
    expect(runs, hasLength(2));
    expect((await history.all()).first.loadMs, 1);
  });
}
