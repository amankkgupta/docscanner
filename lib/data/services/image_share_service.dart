import 'dart:io';

import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:share_plus/share_plus.dart';

class ImageShareService {
  Future<void> sharePdf(File pdfFile) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(pdfFile.path)]),
    );
  }

  Future<void> shareImages(ScannerSession session) async {
    final files = session.pages.map((page) => XFile(page.croppedImagePath)).toList();
    await SharePlus.instance.share(ShareParams(files: files));
  }

  Future<void> shareImage(ScannedPage page) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(page.croppedImagePath)]),
    );
  }
}
