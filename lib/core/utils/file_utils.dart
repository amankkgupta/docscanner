import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FileUtils {
  const FileUtils._();

  static Future<Directory> appDocumentsDirectory() async {
    return getApplicationDocumentsDirectory();
  }

  static Future<Directory> ensureSessionDirectory(String sessionId) async {
    final root = await appDocumentsDirectory();
    final sessionDir = Directory(p.join(root.path, 'sessions', sessionId));
    if (!await sessionDir.exists()) {
      await sessionDir.create(recursive: true);
    }
    return sessionDir;
  }

  static Future<String> uniqueFilePath({
    required String sessionId,
    required String fileName,
  }) async {
    final directory = await ensureSessionDirectory(sessionId);
    return p.join(directory.path, fileName);
  }

  static Future<void> safeDelete(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
