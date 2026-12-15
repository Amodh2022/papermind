import 'package:equatable/equatable.dart';

import '../../../core/native/device_profile.dart';

/// One run of the on-device benchmark.
class BenchmarkResult extends Equatable {
  const BenchmarkResult({
    required this.at,
    required this.device,
    required this.llm,
    required this.backend,
    required this.embedMsPerPassage,
    required this.searchMs,
    required this.searchCorpus,
    required this.loadMs,
    required this.firstTokenMs,
    required this.chunksPerSecond,
  });

  factory BenchmarkResult.fromJson(Map<String, Object?> j) => BenchmarkResult(
    at: DateTime.parse(j['at']! as String),
    device: DeviceProfile.fromMap(
      (j['device'] as Map<Object?, Object?>?) ?? const {},
    ),
    llm: j['llm']! as String,
    backend: j['backend']! as String,
    embedMsPerPassage: (j['embedMsPerPassage']! as num).toDouble(),
    searchMs: (j['searchMs']! as num).toDouble(),
    searchCorpus: j['searchCorpus']! as int,
    loadMs: j['loadMs']! as int,
    firstTokenMs: j['firstTokenMs'] as int?,
    chunksPerSecond: (j['chunksPerSecond'] as num?)?.toDouble(),
  );

  final DateTime at;
  final DeviceProfile device;
  final String llm;

  /// The backend the engine actually used, e.g. GPU or CPU.
  final String backend;
  final double embedMsPerPassage;

  /// Mean time to search [searchCorpus] vectors for the top 4.
  final double searchMs;
  final int searchCorpus;

  /// Time to load the language model into memory.
  final int loadMs;
  final int? firstTokenMs;

  /// Streamed chunks per second after the first one. The engine streams
  /// about one token per chunk, so this approximates tokens per second.
  final double? chunksPerSecond;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'device': device.toMap(),
    'llm': llm,
    'backend': backend,
    'embedMsPerPassage': embedMsPerPassage,
    'searchMs': searchMs,
    'searchCorpus': searchCorpus,
    'loadMs': loadMs,
    'firstTokenMs': firstTokenMs,
    'chunksPerSecond': chunksPerSecond,
  };

  /// A table row for the README's benchmark section.
  String toMarkdownRow() {
    String n(num? v, [int digits = 0]) =>
        v == null ? 'n/a' : v.toStringAsFixed(digits);
    return '| ${device.displayName} | ${device.ramLabel} | $llm | $backend | '
        '${n(embedMsPerPassage, 1)} | ${n(searchMs, 2)} | ${n(loadMs)} | '
        '${n(firstTokenMs)} | ${n(chunksPerSecond, 1)} |';
  }

  static const markdownHeader =
      '| Device | RAM | Model | Backend | Embed ms/passage | Search ms (10k) | Load ms | First token ms | ≈ tokens/s |\n'
      '|---|---|---|---|---|---|---|---|---|';

  @override
  List<Object?> get props => [
    at,
    device,
    llm,
    backend,
    embedMsPerPassage,
    searchMs,
    searchCorpus,
    loadMs,
    firstTokenMs,
    chunksPerSecond,
  ];
}
