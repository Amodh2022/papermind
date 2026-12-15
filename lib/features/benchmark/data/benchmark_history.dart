import '../../../core/storage/json_file_store.dart';
import '../domain/benchmark_result.dart';

/// The last runs, newest first.
class BenchmarkHistory {
  BenchmarkHistory(this._store, {this.keep = 20});

  final JsonFileStore _store;
  final int keep;

  Future<List<BenchmarkResult>> all() async {
    final raw = await _store.read();
    if (raw is! List) return [];
    return [
      for (final item in raw)
        if (item is Map<String, Object?>) BenchmarkResult.fromJson(item),
    ];
  }

  Future<List<BenchmarkResult>> add(BenchmarkResult result) async {
    final runs = [result, ...await all()].take(keep).toList();
    await _store.write([for (final r in runs) r.toJson()]);
    return runs;
  }
}
