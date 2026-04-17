import 'dart:io';

import 'package:camera/camera.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/data/repositories/session_repository.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:docscan/data/services/edge_detection_service.dart';
import 'package:docscan/data/services/export_save_service.dart';
import 'package:docscan/data/services/image_share_service.dart';
import 'package:docscan/data/services/pdf_export_service.dart';
import 'package:docscan/data/services/session_management_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final sessionRepositoryProvider = Provider((ref) => const SessionRepository());

final sessionManagementServiceProvider = Provider(
  (ref) => SessionManagementService(ref.read(sessionRepositoryProvider)),
);

final edgeDetectionServiceProvider = Provider((ref) => EdgeDetectionService());
final cropServiceProvider = Provider((ref) => CropService());
final pdfExportServiceProvider = Provider((ref) => PdfExportService());
final imageShareServiceProvider = Provider((ref) => ImageShareService());
final exportSaveServiceProvider = Provider((ref) => ExportSaveService());

final availableCamerasProvider = FutureProvider<List<CameraDescription>>((
  ref,
) async {
  try {
    return await availableCameras();
  } catch (_) {
    return [];
  }
});

class SessionsNotifier extends AsyncNotifier<List<ScannerSession>> {
  SessionManagementService get _service =>
      ref.read(sessionManagementServiceProvider);

  @override
  Future<List<ScannerSession>> build() => _service.loadSessions();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_service.loadSessions);
  }

  Future<void> saveSession(ScannerSession session) async {
    await _service.saveSession(session);
    await refresh();
  }

  Future<void> renameSession(ScannerSession session, String name) async {
    await _service.renameSession(session, name);
    await refresh();
  }

  Future<void> deleteSession(ScannerSession session) async {
    await _service.deleteSession(session);
    await refresh();
  }
}

final sessionsProvider =
    AsyncNotifierProvider<SessionsNotifier, List<ScannerSession>>(
  SessionsNotifier.new,
);

@immutable
class ActiveScanState {
  const ActiveScanState({
    this.activeSession,
    this.isProcessing = false,
    this.lastMessage,
  });

  final ScannerSession? activeSession;
  final bool isProcessing;
  final String? lastMessage;

  bool get hasActiveSession =>
      activeSession != null && activeSession!.pages.isNotEmpty;

  ActiveScanState copyWith({
    ScannerSession? activeSession,
    bool? isProcessing,
    String? lastMessage,
    bool clearMessage = false,
  }) {
    return ActiveScanState(
      activeSession: activeSession ?? this.activeSession,
      isProcessing: isProcessing ?? this.isProcessing,
      lastMessage: clearMessage ? null : lastMessage ?? this.lastMessage,
    );
  }
}

class ActiveScanNotifier extends Notifier<ActiveScanState> {
  SessionManagementService get _service =>
      ref.read(sessionManagementServiceProvider);

  @override
  ActiveScanState build() => const ActiveScanState();

  Future<ScannerSession> ensureSession() async {
    if (state.activeSession != null) {
      return state.activeSession!;
    }
    final session = await _service.createSession();
    state = state.copyWith(activeSession: session);
    return session;
  }

  Future<void> addPage({
    required File originalFile,
    required List<int> croppedBytes,
    required ScanFilter filter,
  }) async {
    state = state.copyWith(isProcessing: true, clearMessage: true);
    final session = await ensureSession();
    final newPage = await _service.persistPage(
      sessionId: session.id,
      originalFile: originalFile,
      croppedBytes: croppedBytes,
      filter: filter,
      pageIndex: session.pages.length,
    );

    final updated = session.copyWith(pages: [...session.pages, newPage]);
    state = state.copyWith(
      activeSession: updated,
      isProcessing: false,
      lastMessage: '1 page added',
    );
  }

  Future<void> replacePage({
    required ScannerSession session,
    required ScannedPage page,
    required List<int> croppedBytes,
    required ScanFilter filter,
  }) async {
    final updatedPage = await _service.overwritePage(
      page: page,
      croppedBytes: croppedBytes,
      filter: filter,
    );
    final updatedPages = session.pages
        .map((item) => item.id == page.id ? updatedPage : item)
        .toList();
    final updatedSession = session.copyWith(pages: updatedPages);
    await _service.saveSession(updatedSession);
    await ref.read(sessionsProvider.notifier).refresh();
    if (state.activeSession?.id == session.id) {
      state = state.copyWith(activeSession: updatedSession);
    }
  }

  Future<ScannerSession?> completeSession() async {
    final session = state.activeSession;
    if (session == null || session.pages.isEmpty) {
      state = const ActiveScanState();
      return null;
    }
    await _service.saveSession(session);
    await ref.read(sessionsProvider.notifier).refresh();
    state = const ActiveScanState(lastMessage: 'Session saved');
    return session;
  }

  void clearMessage() {
    state = state.copyWith(clearMessage: true);
  }

  void reset() {
    state = const ActiveScanState();
  }
}

final activeScanProvider =
    NotifierProvider<ActiveScanNotifier, ActiveScanState>(
  ActiveScanNotifier.new,
);
