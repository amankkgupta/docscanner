import 'dart:io';
import 'dart:isolate';

import 'package:docscan/core/utils/file_utils.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfExportService {
  Future<T> usePdf<T>(
    ScannerSession session,
    Future<T> Function(File) action,
  ) async {
    final pdf = await buildPdf(session);
    try {
      return await action(pdf);
    } finally {
      if (Platform.isAndroid) {
        try {
          await pdf.parent.delete(recursive: true);
        } on FileSystemException catch (error) {
          debugPrint('Temporary PDF cleanup failed: ${error.message}');
        }
      }
    }
  }

  Future<File> buildPdf(ScannerSession session) async {
    if (session.pages.isEmpty) {
      throw StateError('Add a page before exporting this scan.');
    }
    final cacheDir = await getTemporaryDirectory();
    final directory = await cacheDir.createTemp('docscanner-export-');
    final path = p.join(
      directory.path,
      '${FileUtils.exportName(session.name)}.pdf',
    );
    final images = session.pages.map((page) => page.croppedImagePath).toList();
    try {
      await Isolate.run(() => _writePdf(path, images));
      return File(path);
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  static Future<void> _writePdf(String path, List<String> images) async {
    final pdf = pw.Document();
    for (final imagePath in images) {
      final image = pw.MemoryImage(await File(imagePath).readAsBytes());
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) =>
              pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
      );
    }
    await File(path).writeAsBytes(await pdf.save(), flush: true);
  }
}
