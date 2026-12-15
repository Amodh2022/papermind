import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/math/vector_math.dart';
import '../../../core/native/native_bridge.dart';
import '../../ai/domain/ai_contracts.dart';
import '../domain/benchmark_result.dart';

enum BenchmarkStep { device, embedding, search, loading, generating }

/// Measures this phone: embedding, vector search, model load and generation.
///
/// Every number comes from the same code paths the app uses for real
/// questions, so the screen tells a user what to expect, not a lab figure.
class BenchmarkRunner {
  BenchmarkRunner({
    required NativeBridge native,
    required TextEmbedder embedder,
    required TextGenerator generator,
    required String Function() llmLabel,
    this.dimension = 768,
    this.searchCorpus = 10000,
    Stopwatch Function() stopwatch = Stopwatch.new,
  }) : _native = native,
       _embedder = embedder,
       _generator = generator,
       _llmLabel = llmLabel,
       _stopwatch = stopwatch;

  final NativeBridge _native;
  final TextEmbedder _embedder;
  final TextGenerator _generator;
  final String Function() _llmLabel;
  final int dimension;
  final int searchCorpus;
  final Stopwatch Function() _stopwatch;

  static const samplePassages = [
    'The tenancy begins on 1 March and runs for twelve months, after which it continues month to month.',
    'Rent of 28,000 rupees is due on the fifth day of each month by bank transfer to the landlord.',
    'Either party may end the agreement with two months of written notice after the first six months.',
    'The security deposit is returned within thirty days of the keys being handed back, less any repairs.',
    'Pets are allowed with written consent. The tenant pays for any damage a pet causes.',
    'The landlord handles structural repairs. The tenant handles minor repairs under 2,000 rupees.',
    'Electricity and water are billed separately and paid by the tenant directly to the provider.',
    'Subletting any part of the flat needs the landlord\'s written permission.',
  ];

  static const sampleQuestion =
      'Context:\n[1] Rent of 28,000 rupees is due on the fifth day of each month by bank transfer.\n\n'
      'Question: When is rent due?\nAnswer:';

  Future<BenchmarkResult> run({
    void Function(BenchmarkStep step)? onStep,
  }) async {
    onStep?.call(BenchmarkStep.device);
    final device = await _native.deviceProfile();

    onStep?.call(BenchmarkStep.embedding);
    await _embedder.embedDocuments(samplePassages.take(1).toList()); // Warm up.
    final embedClock = _stopwatch()..start();
    await _embedder.embedDocuments(samplePassages);
    final embedMs =
        embedClock.elapsedMicroseconds / 1000 / samplePassages.length;

    onStep?.call(BenchmarkStep.search);
    final searchMs = await _searchOffThread(dimension, searchCorpus);

    onStep?.call(BenchmarkStep.loading);
    await _generator.unload();
    final loadClock = _stopwatch()..start();
    await _generator.warmUp();
    final loadMs = loadClock.elapsedMilliseconds;

    onStep?.call(BenchmarkStep.generating);
    final genClock = _stopwatch()..start();
    int? firstTokenMs;
    var chunks = 0;
    await for (final token in _generator.generate(
      sampleQuestion,
      maxOutputTokens: 96,
    )) {
      if (token.isEmpty) continue;
      firstTokenMs ??= genClock.elapsedMilliseconds;
      chunks++;
    }
    final totalMs = genClock.elapsedMilliseconds;
    final streamMs = firstTokenMs == null ? 0 : totalMs - firstTokenMs;
    final chunksPerSecond = chunks > 1 && streamMs > 0
        ? (chunks - 1) * 1000 / streamMs
        : null;

    return BenchmarkResult(
      at: DateTime.now(),
      device: device,
      llm: _llmLabel(),
      backend: _generator.backendLabel ?? 'unknown',
      embedMsPerPassage: embedMs,
      searchMs: searchMs,
      searchCorpus: searchCorpus,
      loadMs: loadMs,
      firstTokenMs: firstTokenMs,
      chunksPerSecond: chunksPerSecond,
    );
  }

  // Off the UI thread: building 10k random vectors takes a moment. Static,
  // so the closure captures nothing but two ints.
  static Future<double> _searchOffThread(int dimension, int corpus) =>
      Isolate.run(() => measureSearch(dimension: dimension, corpus: corpus));

  /// Mean milliseconds for a top-4 search over [corpus] random unit vectors,
  /// using the same scan as the real index.
  static double measureSearch({
    required int dimension,
    required int corpus,
    int queries = 20,
    int seed = 42,
  }) {
    final rnd = math.Random(seed);
    final matrix = Float32List(corpus * dimension);
    final row = List<double>.filled(dimension, 0);
    for (var r = 0; r < corpus; r++) {
      for (var i = 0; i < dimension; i++) {
        row[i] = rnd.nextDouble() * 2 - 1;
      }
      matrix.setAll(r * dimension, VectorMath.normalize(row));
    }
    final qs = [
      for (var q = 0; q < queries; q++)
        VectorMath.normalize([
          for (var i = 0; i < dimension; i++) rnd.nextDouble() * 2 - 1,
        ]),
    ];
    VectorMath.topRows(qs.first, matrix, 4); // Warm up.
    final clock = Stopwatch()..start();
    for (final q in qs) {
      VectorMath.topRows(q, matrix, 4);
    }
    return clock.elapsedMicroseconds / 1000 / queries;
  }
}
