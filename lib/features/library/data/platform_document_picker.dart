import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart' hide PickedFile;
import 'package:path/path.dart' as p;

import '../domain/entities.dart';
import '../domain/library_contracts.dart';

/// Picks PDFs and photos with the system file picker, and scans pages with
/// the camera.
class PlatformDocumentPicker implements DocumentPicker {
  PlatformDocumentPicker({required Directory tempDir, ImagePicker? imagePicker})
    : _tempDir = tempDir,
      _imagePicker = imagePicker ?? ImagePicker();

  final Directory _tempDir;
  final ImagePicker _imagePicker;

  static const pdfExtensions = {'pdf'};
  static const imageExtensions = {'jpg', 'jpeg', 'png', 'heic', 'webp'};

  @override
  Future<List<PickedFile>> pickFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [...pdfExtensions, ...imageExtensions],
    );
    final picked = <PickedFile>[];
    for (final file in files) {
      final kind = kindOf(file.name);
      if (kind == null) continue;
      // Some providers hand out content URIs without a file path: copy the
      // bytes to a temp file the extractor can open.
      var path = file.path;
      if (path == null) {
        await _tempDir.create(recursive: true);
        final copy = File(
          p.join(
            _tempDir.path,
            '${DateTime.now().microsecondsSinceEpoch}_${file.name}',
          ),
        );
        await copy.writeAsBytes(await file.readAsBytes());
        path = copy.path;
      }
      picked.add(PickedFile(path: path, name: file.name, kind: kind));
    }
    return picked;
  }

  @override
  Future<PickedFile?> scanWithCamera() async {
    final shot = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 92,
      maxWidth: 2400,
    );
    if (shot == null) return null;
    final stamp = DateTime.now();
    final name =
        'Scan ${stamp.year}-${_two(stamp.month)}-${_two(stamp.day)} '
        '${_two(stamp.hour)}.${_two(stamp.minute)}.jpg';
    return PickedFile(path: shot.path, name: name, kind: DocumentKind.image);
  }

  static DocumentKind? kindOf(String fileName) {
    final ext = p.extension(fileName).replaceFirst('.', '').toLowerCase();
    if (pdfExtensions.contains(ext)) return DocumentKind.pdf;
    if (imageExtensions.contains(ext)) return DocumentKind.image;
    return null;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
