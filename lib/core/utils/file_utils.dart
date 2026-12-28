import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FileUtils {
  const FileUtils._();

  static Future<Directory> sessionsDirectory() async => Directory(
    p.join((await getApplicationDocumentsDirectory()).path, 'sessions'),
  );

  static Future<Directory> sessionDirectory(String sessionId) async =>
      Directory(p.join((await sessionsDirectory()).path, sessionId));

  static Future<Directory> ensureSessionDirectory(String sessionId) async =>
      (await sessionDirectory(sessionId)).create(recursive: true);

  static Future<void> safeDelete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  static String exportName(String title) {
    final clean = title.trim().replaceAll(
      RegExp(r'[\x00-\x1F\x7F/\\:*?"<>|]+'),
      '_',
    );
    final limited = String.fromCharCodes(clean.runes.take(50))
        .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
    return limited.isEmpty ? 'Scan' : limited;
  }
}
