import 'dart:io';

import 'package:docscan/core/utils/file_utils.dart';
import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/data/repositories/session_repository.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

class SessionManagementService {
  SessionManagementService(this._repository, this._cropService);

  final SessionRepository _repository;
  final CropService _cropService;
  static const _managedMarker = '.indexed-scan';
  static final _scanId = RegExp(r'^[a-f0-9-]{36}$');
  static final _imageName = RegExp(
    r'^([a-f0-9-]{36})_(original|cropped|base)\.jpg$',
  );

  final Uuid _uuid = const Uuid();
  Future<void> _pendingWrite = Future.value();

  Future<List<ScannerSession>> loadSessions() => _repository.getSessions();

  Future<T> _write<T>(Future<T> Function() action) {
    final result = _pendingWrite.then((_) => action());
    _pendingWrite = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<ScannerSession> _requireSession(String id) async =>
      await _repository.getSession(id) ??
      (throw StateError('Scan no longer exists.'));

  Future<ScannerSession> addPage({
    required String? sessionId,
    required File originalFile,
    required List<int> croppedBytes,
    required DocumentCorners corners,
    required ScanFilter filter,
  }) => _write(() async {
    final now = DateTime.now();
    final session = sessionId == null
        ? ScannerSession(
            id: _uuid.v4(),
            name: 'Scan ${now.day}-${now.month}-${now.year}',
            createdAt: now,
            pages: const [],
            isDraft: true,
          )
        : await _requireSession(sessionId);
    final directory = await FileUtils.ensureSessionDirectory(session.id);
    if (sessionId == null) await _markManaged(directory);
    final id = _uuid.v4();
    final original = p.join(directory.path, '${id}_original.jpg');
    final cropped = p.join(directory.path, '${id}_cropped.jpg');
    final updated = session.copyWith(
      pages: [
        ...session.pages,
        ScannedPage(
          id: id,
          originalImagePath: original,
          croppedImagePath: cropped,
          createdAt: now,
          pageIndex: session.pages.length,
          appliedFilter: filter,
          corners: corners,
        ),
      ],
    );
    try {
      await originalFile.copy(original);
      await File(cropped).writeAsBytes(croppedBytes, flush: true);
      await _repository.upsertSession(updated);
    } catch (_) {
      await _removeFiles([original, cropped]);
      rethrow;
    }
    return updated;
  });

  Future<ScannerSession> completeSession(String id) => _write(() async {
    final session = await _requireSession(id);
    final saved = session.copyWith(isDraft: false);
    await _repository.upsertSession(saved);
    return saved;
  });

  Future<ScannerSession> renameSession(String id, String name) =>
      _write(() async {
        final updated = (await _requireSession(id)).copyWith(name: name);
        await _repository.upsertSession(updated);
        return updated;
      });

  Future<void> deleteSession(String id) => _write(() async {
    await _requireSession(id);
    final directory = await FileUtils.sessionDirectory(id);
    final exists = await directory.exists();
    if (exists) await _markManaged(directory);
    await _repository.deleteSession(id);
    try {
      if (exists) await directory.delete(recursive: true);
    } on FileSystemException catch (error) {
      debugPrint('Scan directory cleanup will be retried: ${error.message}');
    }
  });

  Future<ScannerSession> deletePage(String sessionId, String pageId) =>
      _write(() async {
        final session = await _requireSession(sessionId);
        final page = _requirePage(session, pageId);
        final remaining = session.pages.where((item) => item.id != pageId);
        final updated = session.copyWith(pages: _numberPages(remaining));
        await _repository.upsertSession(updated);
        await _removeFiles(page.imagePaths.toSet());
        return updated;
      });

  Future<ScannerSession> reorderPage(
    String sessionId,
    String pageId,
    int index,
  ) => _write(() async {
    final session = await _requireSession(sessionId);
    final page = _requirePage(session, pageId);
    final pages = session.pages.where((item) => item.id != pageId).toList();
    pages.insert(index.clamp(0, pages.length), page);
    final updated = session.copyWith(pages: _numberPages(pages));
    await _repository.upsertSession(updated);
    return updated;
  });

  Future<ScannerSession> replacePage({
    required String sessionId,
    required String pageId,
    required List<int> croppedBytes,
    required ScanFilter filter,
    required DocumentCorners corners,
    File? replacementOriginal,
  }) => _write(() async {
    final session = await _requireSession(sessionId);
    final page = _requirePage(session, pageId);
    final directory = await FileUtils.ensureSessionDirectory(sessionId);
    final revision = _uuid.v4();
    final processed = p.join(directory.path, '${revision}_cropped.jpg');
    final original = replacementOriginal == null
        ? page.originalImagePath
        : p.join(directory.path, '${revision}_original.jpg');
    final turns =
        replacementOriginal == null && page.rotationBaseImagePath != null
        ? page.rotationQuarterTurns
        : 0;
    final base = turns == 0
        ? null
        : p.join(directory.path, '${revision}_base.jpg');
    try {
      if (replacementOriginal != null) await replacementOriginal.copy(original);
      if (base != null) {
        await File(base).writeAsBytes(croppedBytes, flush: true);
      }
      final output = base == null
          ? croppedBytes
          : await _cropService.rotate(imagePath: base, quarterTurns: turns);
      await File(processed).writeAsBytes(output, flush: true);
      final updated = await _commitPage(
        session,
        ScannedPage(
          id: page.id,
          originalImagePath: original,
          croppedImagePath: processed,
          pageIndex: page.pageIndex,
          createdAt: page.createdAt,
          appliedFilter: filter,
          corners: corners,
          rotationQuarterTurns: turns,
          rotationBaseImagePath: base,
        ),
      );
      await _removeFiles(
        page.imagePaths.toSet().difference({original, processed, ?base}),
      );
      return updated;
    } catch (_) {
      await _removeFiles([
        processed,
        ?base,
        if (replacementOriginal != null) original,
      ]);
      rethrow;
    }
  });

  Future<ScannerSession> rotatePage(String sessionId, String pageId) =>
      _write(() async {
        final session = await _requireSession(sessionId);
        final page = _requirePage(session, pageId);
        // Legacy pages have baked rotations. Start from their currently visible image.
        final base = page.rotationBaseImagePath ?? page.croppedImagePath;
        final turns = page.rotationBaseImagePath == null
            ? 1
            : (page.rotationQuarterTurns + 1) % 4;
        final directory = await FileUtils.ensureSessionDirectory(sessionId);
        final nextPath = turns == 0
            ? base
            : p.join(directory.path, '${_uuid.v4()}_cropped.jpg');
        try {
          if (nextPath != base) {
            final bytes = await _cropService.rotate(
              imagePath: base,
              quarterTurns: turns,
            );
            await File(nextPath).writeAsBytes(bytes, flush: true);
          }
          final updated = await _commitPage(
            session,
            page.copyWith(
              croppedImagePath: nextPath,
              rotationBaseImagePath: base,
              rotationQuarterTurns: turns,
            ),
          );
          if (page.croppedImagePath != base) {
            await _removeFiles([page.croppedImagePath]);
          }
          return updated;
        } catch (_) {
          if (nextPath != base) await _removeFiles([nextPath]);
          rethrow;
        }
      });

  Future<void> reconcileFiles() => _write(() async {
    final sessions = await _repository.getSessions();
    final indexed = {for (final session in sessions) session.id: session};
    final root = await FileUtils.sessionsDirectory();
    if (!await root.exists()) return;

    await for (final directory in root.list(followLinks: false)) {
      if (directory is! Directory) continue;
      final id = p.basename(directory.path);
      if (!_scanId.hasMatch(id)) continue;

      final known = indexed[id];
      final files = await directory
          .list(followLinks: false)
          .where((entry) => entry is File)
          .cast<File>()
          .toList();
      final managed = files.any(
        (file) => p.basename(file.path) == _managedMarker,
      );
      if (known == null && !managed) {
        await _recoverLegacyDraft(id, files);
        continue;
      }

      final used =
          known?.pages.expand((page) => page.imagePaths).toSet() ??
          const <String>{};
      await _removeFiles(
        files
            .where(
              (file) =>
                  _imageName.hasMatch(p.basename(file.path)) &&
                  !used.contains(file.path),
            )
            .map((file) => file.path),
      );

      if (known != null ||
          await directory
              .list(followLinks: false)
              .any((entry) => p.basename(entry.path) != _managedMarker)) {
        continue;
      }
      try {
        await directory.delete(recursive: true);
      } on FileSystemException catch (error) {
        debugPrint('Scan directory cleanup will be retried: ${error.message}');
      }
    }
  });

  Future<void> _markManaged(Directory directory) async {
    await File(p.join(directory.path, _managedMarker))
        .writeAsString('', flush: true);
  }

  Future<void> _recoverLegacyDraft(String sessionId, List<File> files) async {
    // Before drafts were indexed, accepted pages already had their own JPGs.
    final originals = <String, File>{};
    final crops = <String, File>{};
    for (final file in files) {
      final match = _imageName.firstMatch(p.basename(file.path));
      if (match == null) continue;
      final pageId = match[1]!;
      switch (match[2]) {
        case 'original':
          originals[pageId] = file;
        case 'cropped':
          crops[pageId] = file;
      }
    }
    final pages = <ScannedPage>[];
    for (final id in {...originals.keys, ...crops.keys}) {
      final original = originals[id] ?? crops[id]!;
      final cropped = crops[id] ?? original;
      pages.add(
        ScannedPage(
          id: id,
          originalImagePath: original.path,
          croppedImagePath: cropped.path,
          createdAt: await original.lastModified(),
          pageIndex: 0,
          appliedFilter: ScanFilter.original,
        ),
      );
    }
    if (pages.isEmpty) return;
    pages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    await _repository.upsertSession(
      ScannerSession(
        id: sessionId,
        name: 'Recovered scan',
        createdAt: pages.first.createdAt,
        pages: _numberPages(pages),
        isDraft: true,
      ),
    );
  }

  ScannedPage _requirePage(ScannerSession session, String id) =>
      session.pages.firstWhere(
        (page) => page.id == id,
        orElse: () => throw StateError('Page no longer exists.'),
      );

  List<ScannedPage> _numberPages(Iterable<ScannedPage> pages) => [
    for (final (index, page) in pages.indexed) page.copyWith(pageIndex: index),
  ];

  Future<ScannerSession> _commitPage(
    ScannerSession session,
    ScannedPage page,
  ) async {
    final updated = session.copyWith(
      pages: [
        for (final current in session.pages)
          current.id == page.id ? page : current,
      ],
    );
    await _repository.upsertSession(updated);
    return updated;
  }

  Future<void> _removeFiles(Iterable<String> paths) async {
    for (final path in paths) {
      try {
        await FileUtils.safeDelete(path);
      } on FileSystemException catch (error) {
        debugPrint('Scan image cleanup will be retried: ${error.message}');
      }
    }
  }
}
