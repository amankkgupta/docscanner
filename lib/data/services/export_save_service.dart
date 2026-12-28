import 'dart:io';

import 'package:docscan/core/constants/channel_constants.dart';
import 'package:docscan/core/utils/file_utils.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:flutter/services.dart';

class ExportSaveService {
  final MethodChannel _channel = const MethodChannel(ChannelConstants.export);

  Future<String?> savePdf({
    required ScannerSession session,
    required File pdfFile,
  }) => _channel.invokeMethod<String>('savePdf', {
    'path': pdfFile.path,
    'name': '${FileUtils.exportName(session.name)}.pdf',
  });

  Future<String?> saveImages(ScannerSession session) =>
      _saveImages(session, session.pages);

  Future<String?> saveImage({
    required ScannerSession session,
    required ScannedPage page,
  }) => _saveImages(session, [page]);

  Future<String?> _saveImages(ScannerSession session, List<ScannedPage> pages) {
    if (pages.isEmpty) {
      throw StateError('Add a page before exporting this scan.');
    }
    final folder = '${FileUtils.exportName(session.name)}-${session.id}';
    return _channel.invokeMethod<String>('saveImages', {
      'folder': folder,
      'images': [
        for (final page in pages)
          {
            'path': page.croppedImagePath,
            'name': 'page_${page.pageIndex + 1}.jpg',
          },
      ],
    });
  }
}
