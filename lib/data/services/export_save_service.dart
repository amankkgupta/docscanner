import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:flutter_media_store/flutter_media_store.dart';

class ExportSaveService {
  final FlutterMediaStore _mediaStore = FlutterMediaStore();

  Future<String> savePdf({
    required ScannerSession session,
    required File pdfFile,
  }) async {
    final bytes = await pdfFile.readAsBytes();
    final filePath = await _saveToMediaStore(
      fileData: bytes,
      mimeType: 'application/pdf',
      rootFolderName: 'Documents',
      folderName: 'DocScan',
      fileName: '${_safeName(session.name)}_${session.id}.pdf',
    );
    return 'PDF saved to $filePath';
  }

  Future<String> saveImages(ScannerSession session) async {
    final folderName = 'DocScan/${_safeName(session.name)}';
    for (final page in session.pages) {
      final bytes = await File(page.croppedImagePath).readAsBytes();
      await _saveToMediaStore(
        fileData: bytes,
        mimeType: 'image/jpeg',
        rootFolderName: 'Pictures',
        folderName: folderName,
        fileName: 'page_${page.pageIndex + 1}.jpg',
      );
    }
    return '${session.pages.length} JPG files saved to Pictures/$folderName';
  }

  Future<String> saveImage({
    required ScannerSession session,
    required ScannedPage page,
  }) async {
    final bytes = await File(page.croppedImagePath).readAsBytes();
    await _saveToMediaStore(
      fileData: bytes,
      mimeType: 'image/jpeg',
      rootFolderName: 'Pictures',
      folderName: 'DocScan/${_safeName(session.name)}',
      fileName: 'page_${page.pageIndex + 1}.jpg',
    );
    return 'Page ${page.pageIndex + 1} saved to Pictures/DocScan/${_safeName(session.name)}';
  }

  String _safeName(String input) {
    return input.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
  }

  Future<String> _saveToMediaStore({
    required Uint8List fileData,
    required String mimeType,
    required String rootFolderName,
    required String folderName,
    required String fileName,
  }) async {
    final completer = Completer<String>();
    await _mediaStore.saveFile(
      fileData: fileData,
      mimeType: mimeType,
      rootFolderName: rootFolderName,
      folderName: folderName,
      fileName: fileName,
      onSuccess: (_, filePath) {
        if (!completer.isCompleted) {
          completer.complete(filePath);
        }
      },
      onError: (errorMessage) {
        if (!completer.isCompleted) {
          completer.completeError(Exception(errorMessage));
        }
      },
    );
    return completer.future;
  }
}
