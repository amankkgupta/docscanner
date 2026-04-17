import 'dart:io';

import 'package:docscan/core/utils/file_utils.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/data/repositories/session_repository.dart';
import 'package:uuid/uuid.dart';

class SessionManagementService {
  SessionManagementService(this._repository);

  final SessionRepository _repository;
  final Uuid _uuid = const Uuid();

  Future<List<ScannerSession>> loadSessions() {
    return _repository.getSessions();
  }

  Future<ScannerSession> createSession() async {
    final now = DateTime.now();
    return ScannerSession(
      id: _uuid.v4(),
      name: 'Scan ${now.day}-${now.month}-${now.year}',
      createdAt: now,
      pages: const [],
    );
  }

  Future<void> saveSession(ScannerSession session) {
    return _repository.upsertSession(session);
  }

  Future<void> renameSession(ScannerSession session, String name) {
    return _repository.upsertSession(session.copyWith(name: name));
  }

  Future<void> deleteSession(ScannerSession session) async {
    for (final page in session.pages) {
      await FileUtils.safeDelete(page.originalImagePath);
      await FileUtils.safeDelete(page.croppedImagePath);
    }
    final sessionDir = await FileUtils.ensureSessionDirectory(session.id);
    if (await sessionDir.exists()) {
      await sessionDir.delete(recursive: true);
    }
    await _repository.deleteSession(session.id);
  }

  Future<ScannedPage> persistPage({
    required String sessionId,
    required File originalFile,
    required List<int> croppedBytes,
    required ScanFilter filter,
    required int pageIndex,
    String? pageId,
    DateTime? createdAt,
  }) async {
    final id = pageId ?? _uuid.v4();
    final originalPath = await FileUtils.uniqueFilePath(
      sessionId: sessionId,
      fileName: '${id}_original.jpg',
    );
    final croppedPath = await FileUtils.uniqueFilePath(
      sessionId: sessionId,
      fileName: '${id}_cropped.jpg',
    );

    await originalFile.copy(originalPath);
    await File(croppedPath).writeAsBytes(croppedBytes, flush: true);

    return ScannedPage(
      id: id,
      originalImagePath: originalPath,
      croppedImagePath: croppedPath,
      createdAt: createdAt ?? DateTime.now(),
      pageIndex: pageIndex,
      appliedFilter: filter,
    );
  }

  Future<ScannedPage> overwritePage({
    required ScannedPage page,
    required List<int> croppedBytes,
    required ScanFilter filter,
    int? rotationQuarterTurns,
  }) async {
    await File(page.croppedImagePath).writeAsBytes(croppedBytes, flush: true);
    return page.copyWith(
      appliedFilter: filter,
      rotationQuarterTurns:
          rotationQuarterTurns ?? page.rotationQuarterTurns,
    );
  }
}
