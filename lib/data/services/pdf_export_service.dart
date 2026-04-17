import 'dart:io';

import 'package:docscan/data/models/scanner_session.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfExportService {
  Future<File> buildPdf(ScannerSession session) async {
    final pdf = pw.Document();

    for (final page in session.pages) {
      final bytes = await File(page.croppedImagePath).readAsBytes();
      final image = pw.MemoryImage(bytes);
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Center(
            child: pw.Image(image, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }

    final cacheDir = await getTemporaryDirectory();
    final file = File(p.join(cacheDir.path, '${session.name}_${session.id}.pdf'));
    await file.writeAsBytes(await pdf.save(), flush: true);
    return file;
  }
}
