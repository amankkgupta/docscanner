import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/data/services/local_storage_service.dart';

class SessionRepository {
  const SessionRepository();

  Future<List<ScannerSession>> getSessions() async {
    final box = LocalStorageService.sessionsBox;
    final sessions = box.values
        .map((value) => ScannerSession.fromJson(Map<dynamic, dynamic>.from(value)))
        .toList();
    sessions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sessions;
  }

  Future<void> upsertSession(ScannerSession session) async {
    await LocalStorageService.sessionsBox.put(session.id, session.toJson());
  }

  Future<void> deleteSession(String sessionId) async {
    await LocalStorageService.sessionsBox.delete(sessionId);
  }

  Future<ScannerSession?> getSession(String sessionId) async {
    final raw = LocalStorageService.sessionsBox.get(sessionId);
    if (raw == null) {
      return null;
    }
    return ScannerSession.fromJson(Map<dynamic, dynamic>.from(raw));
  }
}
