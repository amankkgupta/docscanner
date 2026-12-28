import 'dart:io';

import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/data/repositories/session_repository.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:docscan/data/services/export_save_service.dart';
import 'package:docscan/data/services/local_storage_service.dart';
import 'package:docscan/data/services/pdf_export_service.dart';
import 'package:docscan/data/services/session_management_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestDirectories extends PathProviderPlatform {
  _TestDirectories(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final platform = PathProviderPlatform.instance;
  const repository = SessionRepository();
  late Directory storage;
  late SessionManagementService service;
  late File source;
  late Uint8List jpeg;

  setUp(() async {
    storage = await Directory.systemTemp.createTemp('docscanner-test-');
    PathProviderPlatform.instance = _TestDirectories(storage.path);
    await LocalStorageService.initialize();
    service = SessionManagementService(repository, CropService());
    jpeg = img.encodeJpg(img.Image(width: 24, height: 40));
    source = await File('${storage.path}/photo.jpg').writeAsBytes(jpeg);
  });

  tearDown(() async {
    await Hive.close();
    PathProviderPlatform.instance = platform;
    await storage.delete(recursive: true);
  });

  Future<ScannerSession> addPage({String? sessionId}) => service.addPage(
    sessionId: sessionId,
    originalFile: source,
    croppedBytes: jpeg,
    corners: DocumentCorners.fullFrame(),
    filter: ScanFilter.original,
  );

  test('accepted draft survives closing and reopening storage', () async {
    final accepted = await addPage();
    await Hive.close();
    await LocalStorageService.initialize();
    final draft = (await repository.getSession(accepted.id))!;
    expect(draft.isDraft, isTrue);
    expect(await File(draft.pages.single.croppedImagePath).exists(), isTrue);
    await service.completeSession(draft.id);
    expect((await repository.getSession(draft.id))!.isDraft, isFalse);
    expect((await addPage(sessionId: draft.id)).isDraft, isFalse);
  });

  test('concurrent page adds use the latest committed session', () async {
    final draft = await addPage();
    await Future.wait([
      addPage(sessionId: draft.id),
      addPage(sessionId: draft.id),
    ]);
    final pages = (await repository.getSession(draft.id))!.pages;
    expect(pages.map((page) => page.pageIndex), [0, 1, 2]);
    expect(pages.map((page) => page.id).toSet(), hasLength(3));
  });

  test('a file write failure creates no draft and can be retried', () async {
    await source.delete();
    await expectLater(addPage(), throwsA(isA<FileSystemException>()));
    expect(await repository.getSessions(), isEmpty);
    await source.writeAsBytes(jpeg);
    expect((await addPage()).pages, hasLength(1));
  });

  test(
    'rescan replaces the editable original and removes both previous files',
    () async {
      final draft = await addPage();
      final old = draft.pages.single;
      final replacement = img.encodeJpg(img.Image(width: 48, height: 36));
      await source.writeAsBytes(replacement);
      final result = await service.replacePage(
        sessionId: draft.id,
        pageId: old.id,
        croppedBytes: replacement,
        filter: ScanFilter.blackWhite,
        corners: DocumentCorners.fullFrame(),
        replacementOriginal: source,
      );
      final page = result.pages.single;
      expect(page.id, old.id);
      expect(await File(page.originalImagePath).readAsBytes(), replacement);
      expect(await File(page.croppedImagePath).readAsBytes(), replacement);
      expect(page.appliedFilter, ScanFilter.blackWhite);
      expect(await File(old.originalImagePath).exists(), isFalse);
      expect(await File(old.croppedImagePath).exists(), isFalse);
    },
  );

  test('four rotates use the same base and restore the exact JPEG', () async {
    final draft = await addPage();
    final widths = <int>[];
    var page = draft.pages.single;
    final original = page.originalImagePath;
    for (var turn = 0; turn < 4; turn++) {
      page = (await service.rotatePage(draft.id, page.id)).pages.single;
      final bytes = await File(page.croppedImagePath).readAsBytes();
      widths.add(img.decodeJpg(bytes)!.width);
    }
    expect(widths, [40, 24, 40, 24]);
    expect(await File(page.croppedImagePath).readAsBytes(), jpeg);
    expect(await File(original).readAsBytes(), jpeg);
    expect(page.rotationQuarterTurns, 0);
  });

  test(
    'an existing baked rotation uses the currently visible image as its base',
    () async {
      final draft = await addPage();
      final legacy = draft.pages.single.copyWith(rotationQuarterTurns: 3);
      await repository.upsertSession(draft.copyWith(pages: [legacy]));
      final updated = (await service.rotatePage(
        draft.id,
        legacy.id,
      )).pages.single;
      expect(updated.rotationQuarterTurns, 1);
      expect(
        img
            .decodeJpg(await File(updated.croppedImagePath).readAsBytes())!
            .width,
        40,
      );
    },
  );

  test('recrop preserves the current turn and the original image', () async {
    final draft = await addPage();
    final page = (await service.rotatePage(
      draft.id,
      draft.pages.single.id,
    )).pages.single;
    final cropped = img.encodeJpg(img.Image(width: 16, height: 28));
    final updated = (await service.replacePage(
      sessionId: draft.id,
      pageId: page.id,
      croppedBytes: cropped,
      filter: ScanFilter.original,
      corners: DocumentCorners.fullFrame(),
    )).pages.single;
    expect(updated.originalImagePath, page.originalImagePath);
    expect(updated.rotationQuarterTurns, 1);
    expect(
      img.decodeJpg(await File(updated.croppedImagePath).readAsBytes())!.width,
      28,
    );
    expect(await File(page.croppedImagePath).exists(), isFalse);
  });

  test(
    'deleting the last page removes its original, render and rotation base',
    () async {
      final draft = await addPage();
      final page = (await service.rotatePage(
        draft.id,
        draft.pages.single.id,
      )).pages.single;
      final empty = await service.deletePage(draft.id, page.id);
      expect(empty.pages, isEmpty);
      for (final path in page.imagePaths) {
        expect(await File(path).exists(), isFalse);
      }
      expect((await repository.getSession(draft.id))!.pages, isEmpty);
      await expectLater(PdfExportService().buildPdf(empty), throwsStateError);
    },
  );

  test(
    'reconciliation clears uncommitted image files and preserves a draft',
    () async {
      final draft = await addPage();
      final page = draft.pages.single;
      final dir = File(page.originalImagePath).parent;
      final orphan = await File(
        '${dir.path}/00000000-0000-0000-0000-000000000000_cropped.jpg',
      ).writeAsBytes(jpeg);
      await service.reconcileFiles();
      expect(await orphan.exists(), isFalse);
      for (final path in page.imagePaths) {
        expect(await File(path).exists(), isTrue);
      }
    },
  );

  test(
    'legacy accepted files without an index are recovered as a draft',
    () async {
      const sessionId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
      const pageId = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
      final dir = await Directory('${storage.path}/sessions/$sessionId')
          .create(recursive: true);
      final original = await File('${dir.path}/${pageId}_original.jpg')
          .writeAsBytes(jpeg);
      final cropped = await File('${dir.path}/${pageId}_cropped.jpg')
          .writeAsBytes(jpeg);
      await service.reconcileFiles();
      final draft = (await repository.getSession(sessionId))!;
      expect(draft.isDraft, isTrue);
      expect(draft.pages.single.originalImagePath, original.path);
      expect(draft.pages.single.croppedImagePath, cropped.path);
      await service.deleteSession(sessionId);
      await service.reconcileFiles();
      expect(await repository.getSession(sessionId), isNull);
    },
  );

  test(
    'PDF generation accepts a scan name that contains a path separator',
    () async {
      final session = (await addPage()).copyWith(name: 'Bills / January');
      final pdf = await PdfExportService().buildPdf(session);
      expect(pdf.uri.pathSegments.last, 'Bills _ January.pdf');
      expect(String.fromCharCodes((await pdf.readAsBytes()).take(4)), '%PDF');
    },
  );

  test(
    'native export passes staged paths and treats a canceled picker as success',
    () async {
      const channel = MethodChannel('document_scanner/export');
      final calls = <MethodCall>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'savePdf' ? null : '1 JPG saved';
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final session = (await addPage()).copyWith(name: 'Bills / January');
      final save = ExportSaveService();
      final pdf = await PdfExportService().buildPdf(session);
      expect(await save.savePdf(session: session, pdfFile: pdf), isNull);
      expect(await save.saveImages(session), '1 JPG saved');
      expect(calls[0].arguments, {
        'path': pdf.path,
        'name': 'Bills _ January.pdf',
      });
      expect(calls[1].arguments['folder'], contains(session.id));
      expect(calls[1].arguments['images'], [
        {'path': session.pages.single.croppedImagePath, 'name': 'page_1.jpg'},
      ]);
    },
  );
}
