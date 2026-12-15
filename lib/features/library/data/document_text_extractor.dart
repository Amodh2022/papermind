import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../../core/native/native_bridge.dart';
import '../domain/entities.dart';
import '../domain/library_contracts.dart';

/// Reads PDFs with pdfrx (PDFium) and falls back to the platform's own OCR,
/// ML Kit on Android and Vision on iOS, for scanned pages and photos.
class DocumentTextExtractor implements TextExtractor {
  DocumentTextExtractor({
    required NativeBridge native,
    required Directory tempDir,
  }) : _native = native,
       _tempDir = tempDir;

  final NativeBridge _native;
  final Directory _tempDir;

  /// A page with less text than this is treated as a scan and OCR'd.
  static const minTextLayerChars = 20;

  /// Render scale for OCR: about 180 dpi, which OCR engines like.
  static const _ocrScale = 2.5;
  static const _maxOcrPixels = 2400;

  @override
  Future<List<PageText>> extract(
    String path,
    DocumentKind kind, {
    void Function(int done, int total)? onPage,
  }) async {
    switch (kind) {
      case DocumentKind.image:
        final String text;
        try {
          text = await _native.recognizeText(path);
        } on NativeBridgeException catch (e) {
          throw ImportException(
            'Could not read text from this image (${e.message ?? e.code}).',
          );
        }
        onPage?.call(1, 1);
        return [PageText(page: 1, text: text, fromOcr: true)];
      case DocumentKind.pdf:
        return _extractPdf(path, onPage);
    }
  }

  Future<List<PageText>> _extractPdf(
    String path,
    void Function(int done, int total)? onPage,
  ) async {
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(path);
    } on PdfPasswordException {
      throw const ImportException('This PDF is password protected.');
    } catch (_) {
      throw const ImportException('This file could not be opened as a PDF.');
    }
    try {
      final pages = doc.pages;
      final out = <PageText>[];
      for (var i = 0; i < pages.length; i++) {
        final page = pages[i];
        final layer = (await page.loadText())?.fullText.trim() ?? '';
        if (layer.length >= minTextLayerChars) {
          out.add(PageText(page: i + 1, text: layer));
        } else {
          final ocr = await _ocrPage(page, i + 1);
          out.add(PageText(page: i + 1, text: ocr, fromOcr: ocr.isNotEmpty));
        }
        onPage?.call(i + 1, pages.length);
      }
      return out;
    } finally {
      await doc.dispose();
    }
  }

  Future<String> _ocrPage(PdfPage page, int number) async {
    final longest = math.max(page.width, page.height) * _ocrScale;
    final scale = longest > _maxOcrPixels
        ? _ocrScale * _maxOcrPixels / longest
        : _ocrScale;
    final w = (page.width * scale).round();
    final h = (page.height * scale).round();
    final image = await page.render(
      width: w,
      height: h,
      fullWidth: w.toDouble(),
      fullHeight: h.toDouble(),
      backgroundColor: 0xffffffff,
    );
    if (image == null) return '';
    final File file;
    try {
      final pixels = Uint8List.fromList(image.pixels);
      final width = image.width;
      final height = image.height;
      final png = await Isolate.run(() => _encodePng(pixels, width, height));
      await _tempDir.create(recursive: true);
      file = File(
        p.join(
          _tempDir.path,
          'ocr_${DateTime.now().microsecondsSinceEpoch}_$number.png',
        ),
      );
      await file.writeAsBytes(png);
    } finally {
      image.dispose();
    }
    try {
      return await _native.recognizeText(file.path);
    } on NativeBridgeException {
      // One unreadable page should not sink the whole document.
      return '';
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  static Uint8List _encodePng(Uint8List bgra, int width, int height) {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: bgra.buffer,
      numChannels: 4,
      order: img.ChannelOrder.bgra,
    );
    return img.encodePng(image, level: 1);
  }
}
