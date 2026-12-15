import 'dart:convert';
import 'dart:io';

/// Reads and writes one JSON document on disk, atomically.
///
/// Writes go to a temp file that is then renamed over the target, so a crash
/// mid-write never leaves half a file behind.
class JsonFileStore {
  JsonFileStore(this.file);

  final File file;

  Future<Object?> read() async {
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    if (text.trim().isEmpty) return null;
    return jsonDecode(text);
  }

  Future<void> write(Object? value) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(file.path);
  }
}
