import 'dart:io';

import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scan_analysis.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:docscan/features/camera/presentation/models/live_document_capture.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const _corners = DocumentCorners(
  topLeft: PointRatio(.15, .1),
  topRight: PointRatio(.85, .1),
  bottomRight: PointRatio(.85, .9),
  bottomLeft: PointRatio(.15, .9),
);
const _page = ScanAnalysis(
  corners: _corners,
  confidence: ScanConfidence.strong,
  width: 400,
  height: 800,
);
const _viewport = Size(400, 800);
const _projected = [
  Offset(60, 80),
  Offset(340, 80),
  Offset(340, 720),
  Offset(60, 720),
];

void main() {
  test('luma sampling drops row padding and honors pixel stride', () {
    final bytes = Uint8List.fromList([10, 99, 20, 99, 99, 30, 99, 40, 99, 99]);
    final frame = LumaFrame.sample(
      bytes: bytes,
      width: 2,
      height: 2,
      rowStride: 5,
      pixelStride: 2,
    );
    expect(frame?.bytes, [10, 20, 30, 40]);
    expect(
      LumaFrame.sample(
        bytes: bytes,
        width: 3,
        height: 2,
        rowStride: 4,
        pixelStride: 2,
      ),
      isNull,
    );
    final large = LumaFrame.sample(
      bytes: Uint8List(1920 * 1080),
      width: 1920,
      height: 1080,
      rowStride: 1920,
      pixelStride: 1,
    );
    expect((large?.width, large?.height), (640, 360));
  });

  test('preview rotation and centered cover projection stay aligned', () {
    expect(
      analysisRotation(90, DeviceOrientation.portraitUp, mirrored: false),
      90,
    );
    expect(
      analysisRotation(90, DeviceOrientation.landscapeLeft, mirrored: false),
      0,
    );
    expect(
      analysisRotation(270, DeviceOrientation.landscapeRight, mirrored: true),
      180,
    );
    expect(projectScanCorners(_page, _viewport, _viewport), _projected);
    final tall = projectScanCorners(_page, _viewport, const Size(300, 800))!;
    expect(tall.first, const Offset(10, 80));
    expect(tall[1], const Offset(290, 80));
  });

  test('auto readiness requires consistent, high-confidence corners and re-arms after the page leaves', () {
    final tracker = LiveCaptureTracker();
    LiveCaptureHint at(
      int ms, [
      ScanAnalysis analysis = _page,
      List<Offset>? points = _projected,
    ]) =>
        tracker.update(analysis, points, _viewport, Duration(milliseconds: ms));
    expect(at(0), LiveCaptureHint.holdSteady);
    expect(at(250), LiveCaptureHint.holdSteady);
    expect(at(500), LiveCaptureHint.ready);
    tracker.capturedPage();
    expect(at(750), LiveCaptureHint.moveToNextPage);
    expect(
      at(1000, const ScanAnalysis(), null),
      LiveCaptureHint.moveToNextPage,
    );
    expect(at(1250, const ScanAnalysis(), null), LiveCaptureHint.findPage);
    expect(at(1500), LiveCaptureHint.holdSteady);
    expect(at(1750), LiveCaptureHint.holdSteady);
    expect(at(2000), LiveCaptureHint.ready);
    expect(at(3000), LiveCaptureHint.holdSteady);
  });

  test(
    'movement, glare, low confidence and clipped corners prevent capture',
    () {
      final tracker = LiveCaptureTracker();
      LiveCaptureHint at(int ms, ScanAnalysis analysis, List<Offset> corners) =>
          tracker.update(
            analysis,
            corners,
            _viewport,
            Duration(milliseconds: ms),
          );
      expect(at(0, _page, _projected), LiveCaptureHint.holdSteady);
      expect(at(250, _page, _projected), LiveCaptureHint.holdSteady);
      final moved = _projected.map((point) => point.translate(15, 0)).toList();
      expect(at(500, _page, moved), LiveCaptureHint.holdSteady);
      const glare = ScanAnalysis(
        corners: _corners,
        confidence: ScanConfidence.strong,
        issue: ScanQualityIssue.glare,
      );
      expect(at(750, glare, moved), LiveCaptureHint.glare);
      const uncertain = ScanAnalysis(
        corners: _corners,
        confidence: ScanConfidence.tentative,
      );
      expect(at(1000, uncertain, moved), LiveCaptureHint.findPage);
      final clipped = [..._projected]..[0] = const Offset(0, 80);
      expect(at(1250, _page, clipped), LiveCaptureHint.includeCorners);
    },
  );

  test(
    'fallback enhancement lifts a shadow while retaining ink and color',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'scanner-quality-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final image = img.Image(width: 240, height: 160);
      for (final pixel in image) {
        final paper = pixel.x < 120 ? 130 : 232;
        if (pixel.x >= 24 && pixel.x < 104 && pixel.y >= 55 && pixel.y < 60) {
          pixel.setRgb(48, 48, 48);
        } else if (pixel.x >= 155 &&
            pixel.x < 170 &&
            pixel.y >= 30 &&
            pixel.y < 44) {
          pixel.setRgb(175, 73, 52);
        } else {
          pixel.setRgb(paper, paper, paper);
        }
      }
      final file = await File('${directory.path}/shadow.jpg')
          .writeAsBytes(img.encodeJpg(image, quality: 100));
      final service = CropService();
      Future<img.Image> render(ScanFilter filter) async => img.decodeJpg(
        await service.cropAndEnhance(
          sourcePath: file.path,
          corners: DocumentCorners.fullFrame(),
          filter: filter,
        ),
      )!;
      final color = await render(ScanFilter.autoEnhance);
      final shadow = color.getPixel(50, 35);
      final ink = color.getPixel(50, 57);
      final accent = color.getPixel(160, 37);
      expect(shadow.luminance, greaterThan(170));
      expect(ink.luminance, lessThan(125));
      expect(accent.r - accent.g, greaterThan(50));
      final blackWhite = await render(ScanFilter.blackWhite);
      expect(blackWhite.getPixel(50, 35).luminance, greaterThan(240));
      expect(blackWhite.getPixel(50, 57).luminance, lessThan(20));
    },
  );
}
