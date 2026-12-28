import 'dart:io';

import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/data/repositories/session_repository.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:docscan/data/services/edge_detection_service.dart';
import 'package:docscan/data/services/export_save_service.dart';
import 'package:docscan/data/services/image_share_service.dart';
import 'package:docscan/data/services/local_storage_service.dart';
import 'package:docscan/data/services/pdf_export_service.dart';
import 'package:docscan/data/services/session_management_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final sessionRepositoryProvider = Provider((ref) => const SessionRepository());
final cropServiceProvider = Provider((ref) => CropService());
final sessionManagementServiceProvider = Provider(
  (ref) => SessionManagementService(
    ref.watch(sessionRepositoryProvider),
    ref.watch(cropServiceProvider),
  ),
);
final edgeDetectionServiceProvider = Provider((ref) => EdgeDetectionService());
final pdfExportServiceProvider = Provider((ref) => PdfExportService());
final imageShareServiceProvider = Provider((ref) => ImageShareService());
final exportSaveServiceProvider = Provider((ref) => ExportSaveService());

final sessionsProvider =
    AsyncNotifierProvider<SessionsNotifier, List<ScannerSession>>(
      SessionsNotifier.new,
    );

final sessionProvider = Provider.family<ScannerSession?, String>((ref, id) {
  final sessions = ref.watch(sessionsProvider).valueOrNull;
  if (sessions == null) return null;
  return sessions.where((session) => session.id == id).firstOrNull;
});

class SessionsNotifier extends AsyncNotifier<List<ScannerSession>> {
  SessionManagementService get _service =>
      ref.read(sessionManagementServiceProvider);

  @override
  Future<List<ScannerSession>> build() async {
    await LocalStorageService.initialize();
    try {
      await ref.read(sessionManagementServiceProvider).reconcileFiles();
    } on FileSystemException catch (error) {
      debugPrint('Could not reconcile scan files: ${error.message}');
    }
    return _service.loadSessions();
  }

  Future<void> refresh() async {
    if (!LocalStorageService.isInitialized) {
      ref.invalidateSelf();
      await future;
      return;
    }
    state = await AsyncValue.guard(_service.loadSessions);
  }

  Future<T> _publish<T>(Future<T> mutation) async {
    final result = await mutation;
    state = AsyncData(await _service.loadSessions());
    return result;
  }

  Future<ScannerSession> addPage({
    required String? sessionId,
    required File originalFile,
    required List<int> croppedBytes,
    required DocumentCorners corners,
    required ScanFilter filter,
  }) => _publish(
    _service.addPage(
      sessionId: sessionId,
      originalFile: originalFile,
      croppedBytes: croppedBytes,
      corners: corners,
      filter: filter,
    ),
  );

  Future<ScannerSession> replacePage({
    required String sessionId,
    required String pageId,
    required List<int> croppedBytes,
    required ScanFilter filter,
    required DocumentCorners corners,
    File? replacementOriginal,
  }) => _publish(
    _service.replacePage(
      sessionId: sessionId,
      pageId: pageId,
      croppedBytes: croppedBytes,
      filter: filter,
      corners: corners,
      replacementOriginal: replacementOriginal,
    ),
  );

  Future<ScannerSession> completeSession(String id) =>
      _publish(_service.completeSession(id));

  Future<ScannerSession> renameSession(String id, String name) =>
      _publish(_service.renameSession(id, name));

  Future<void> deleteSession(String id) => _publish(_service.deleteSession(id));

  Future<ScannerSession> deletePage(String sessionId, String pageId) =>
      _publish(_service.deletePage(sessionId, pageId));

  Future<ScannerSession> rotatePage(String sessionId, String pageId) =>
      _publish(_service.rotatePage(sessionId, pageId));

  Future<ScannerSession> reorderPage(
    String sessionId,
    String pageId,
    int index,
  ) => _publish(_service.reorderPage(sessionId, pageId, index));
}
