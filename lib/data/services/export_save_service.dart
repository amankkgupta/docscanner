import 'dart:io';

import 'package:docscan/data/models/scanner_session.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ExportSaveService {
  Future<Directory> _baseDirectory() async {
    final external = await getExternalStorageDirectory();
    final root = external ?? await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(root.path, 'exports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    return exportDir;
  }

  Future<File> savePdf({
    required ScannerSession session,
    required File pdfFile,
  }) async {
    final exportDir = await _baseDirectory();
    final target = File(
      p.join(exportDir.path, '${_safeName(session.name)}_${session.id}.pdf'),
    );
    return pdfFile.copy(target.path);
  }

  Future<List<File>> saveImages(ScannerSession session) async {
    final exportDir = await _baseDirectory();
    final sessionDir = Directory(
      p.join(exportDir.path, '${_safeName(session.name)}_${session.id}_jpg'),
    );
    if (!await sessionDir.exists()) {
      await sessionDir.create(recursive: true);
    }

    final saved = <File>[];
    for (final page in session.pages) {
      final target = File(
        p.join(sessionDir.path, 'page_${page.pageIndex + 1}.jpg'),
      );
      saved.add(await File(page.croppedImagePath).copy(target.path));
    }
    return saved;
  }

  String _safeName(String input) {
    return input.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
  }
}
