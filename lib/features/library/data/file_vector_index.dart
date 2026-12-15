import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../core/math/vector_math.dart';
import '../../../core/storage/json_file_store.dart';
import '../domain/entities.dart';
import '../domain/library_contracts.dart';

/// A brute-force vector index kept in memory and persisted to two files:
///
/// * `index.vec`: magic `PMV1`, uint32 dimension, uint32 count, then
///   `count × dimension` little-endian float32 values, L2-normalised.
/// * `index.chunks.json`: the passages, in the same order as the vectors.
///
/// A phone library of a few hundred documents is tens of thousands of
/// passages: a linear scan of normalised float32 rows takes a few
/// milliseconds, so an ANN structure would add complexity for no visible
/// gain. The benchmark screen measures this on the device.
class FileVectorIndex implements VectorIndex {
  FileVectorIndex(Directory dir, {required this.dimension})
    : _vecFile = File(p.join(dir.path, 'index.vec')),
      _chunks = JsonFileStore(File(p.join(dir.path, 'index.chunks.json')));

  static const _magic = 0x31564D50; // 'PMV1' little-endian.

  @override
  final int dimension;
  final File _vecFile;
  final JsonFileStore _chunks;

  Float32List _matrix = Float32List(0);
  List<DocChunk> _meta = [];
  Future<void>? _loaded;

  Future<void> _ensureLoaded() => _loaded ??= _load();

  Future<void> _load() async {
    final raw = await _chunks.read();
    final meta = raw is List
        ? [
            for (final m in raw)
              if (m is Map<String, Object?>) DocChunk.fromJson(m),
          ]
        : <DocChunk>[];
    if (!await _vecFile.exists()) {
      _meta = [];
      _matrix = Float32List(0);
      return;
    }
    final bytes = await _vecFile.readAsBytes();
    if (bytes.length < 12) {
      throw const FormatException('index.vec is too short');
    }
    final header = ByteData.sublistView(bytes, 0, 12);
    if (header.getUint32(0, Endian.little) != _magic) {
      throw const FormatException('index.vec is not a PaperMind index');
    }
    final dim = header.getUint32(4, Endian.little);
    final count = header.getUint32(8, Endian.little);
    if (dim != dimension) {
      throw FormatException('Index has dimension $dim, expected $dimension');
    }
    if (count != meta.length || bytes.length != 12 + count * dim * 4) {
      throw const FormatException('index.vec and index.chunks.json disagree');
    }
    // Copy so the matrix is 4-byte aligned whatever the file buffer was.
    _matrix = Float32List(count * dim);
    final data = ByteData.sublistView(bytes, 12);
    for (var i = 0; i < _matrix.length; i++) {
      _matrix[i] = data.getFloat32(i * 4, Endian.little);
    }
    _meta = meta;
  }

  Future<void> _persist() async {
    await _vecFile.parent.create(recursive: true);
    final out = ByteData(12 + _matrix.length * 4)
      ..setUint32(0, _magic, Endian.little)
      ..setUint32(4, dimension, Endian.little)
      ..setUint32(8, _meta.length, Endian.little);
    for (var i = 0; i < _matrix.length; i++) {
      out.setFloat32(12 + i * 4, _matrix[i], Endian.little);
    }
    final tmp = File('${_vecFile.path}.tmp');
    await tmp.writeAsBytes(out.buffer.asUint8List(), flush: true);
    await tmp.rename(_vecFile.path);
    await _chunks.write([for (final c in _meta) c.toJson()]);
  }

  @override
  Future<int> count() async {
    await _ensureLoaded();
    return _meta.length;
  }

  @override
  Future<void> add(List<DocChunk> chunks, List<Float32List> vectors) async {
    if (chunks.length != vectors.length) {
      throw ArgumentError(
        '${chunks.length} chunks but ${vectors.length} vectors',
      );
    }
    if (chunks.isEmpty) return;
    await _ensureLoaded();
    final grown = Float32List(_matrix.length + vectors.length * dimension)
      ..setAll(0, _matrix);
    var offset = _matrix.length;
    for (final v in vectors) {
      if (v.length != dimension) {
        throw ArgumentError(
          'Vector has ${v.length} values, expected $dimension',
        );
      }
      grown.setAll(offset, VectorMath.normalize(v));
      offset += dimension;
    }
    _matrix = grown;
    _meta = [..._meta, ...chunks];
    await _persist();
  }

  @override
  Future<void> removeDocument(String documentId) async {
    await _ensureLoaded();
    final keep = <int>[
      for (var i = 0; i < _meta.length; i++)
        if (_meta[i].documentId != documentId) i,
    ];
    if (keep.length == _meta.length) return;
    final matrix = Float32List(keep.length * dimension);
    for (var j = 0; j < keep.length; j++) {
      matrix.setRange(
        j * dimension,
        (j + 1) * dimension,
        _matrix,
        keep[j] * dimension,
      );
    }
    _matrix = matrix;
    _meta = [for (final i in keep) _meta[i]];
    await _persist();
  }

  @override
  Future<List<ScoredChunk>> search(Float32List query, {int k = 4}) async {
    await _ensureLoaded();
    if (query.length != dimension) {
      throw ArgumentError(
        'Query has ${query.length} values, expected $dimension',
      );
    }
    if (_meta.isEmpty) return const [];
    final q = VectorMath.normalize(query);
    return [
      for (final r in VectorMath.topRows(q, _matrix, k))
        ScoredChunk(_meta[r.item], r.score),
    ];
  }
}
