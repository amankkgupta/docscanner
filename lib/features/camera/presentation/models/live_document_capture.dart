import 'dart:math' as math;

import 'package:docscan/data/models/scan_analysis.dart';
import 'package:flutter/services.dart';

class LumaFrame {
  const LumaFrame(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;

  static LumaFrame? sample({
    required Uint8List bytes,
    required int width,
    required int height,
    required int rowStride,
    required int pixelStride,
  }) {
    if (width < 2 ||
        height < 2 ||
        pixelStride < 1 ||
        rowStride < width * pixelStride - pixelStride + 1) {
      return null;
    }
    if ((height - 1) * rowStride + (width - 1) * pixelStride >= bytes.length) {
      return null;
    }
    const maxSide = 640;
    final scale = math.min(1.0, maxSide / math.max(width, height));
    final columns = (width * scale).round().clamp(2, maxSide);
    final rows = (height * scale).round().clamp(2, maxSide);
    final offsets = [
      for (var column = 0; column < columns; column++)
        (column * width ~/ columns) * pixelStride,
    ];
    final sampled = Uint8List(columns * rows);
    for (var row = 0; row < rows; row++) {
      final sourceRow = (row * height ~/ rows) * rowStride;
      final targetRow = row * columns;
      for (var column = 0; column < columns; column++) {
        sampled[targetRow + column] = bytes[sourceRow + offsets[column]];
      }
    }
    return LumaFrame(sampled, columns, rows);
  }
}

int analysisRotation(
  int sensorOrientation,
  DeviceOrientation deviceOrientation, {
  required bool mirrored,
}) {
  final degrees = switch (deviceOrientation) {
    DeviceOrientation.portraitUp => 0,
    DeviceOrientation.landscapeLeft => 90,
    DeviceOrientation.portraitDown => 180,
    DeviceOrientation.landscapeRight => 270,
  };
  return (sensorOrientation + (mirrored ? degrees : -degrees)) % 360;
}

Size orientedCameraSize(Size size, DeviceOrientation orientation) =>
    orientation == DeviceOrientation.portraitUp ||
        orientation == DeviceOrientation.portraitDown
    ? Size(size.shortestSide, size.longestSide)
    : Size(size.longestSide, size.shortestSide);

List<Offset>? projectScanCorners(
  ScanAnalysis result,
  Size preview,
  Size viewport,
) {
  final corners = result.corners;
  if (corners == null ||
      result.width < 2 ||
      result.height < 2 ||
      preview.isEmpty ||
      viewport.isEmpty) {
    return null;
  }
  final source = Size(result.width.toDouble(), result.height.toDouble());
  final toPreview = math.max(
    preview.width / source.width,
    preview.height / source.height,
  );
  final toViewport = math.max(
    viewport.width / preview.width,
    viewport.height / preview.height,
  );
  final scale = toPreview * toViewport;
  final fitted = source * scale;
  final offset = Offset(
    (viewport.width - fitted.width) / 2,
    (viewport.height - fitted.height) / 2,
  );
  return [
    for (final point in corners.values)
      offset + Offset(point.dx * fitted.width, point.dy * fitted.height),
  ];
}

enum LiveCaptureHint {
  findPage,
  includeCorners,
  moveCloser,
  tooDark,
  blurry,
  glare,
  holdSteady,
  ready,
  moveToNextPage,
}

class LiveCaptureTracker {
  Duration? _stableSince;
  Duration? _lastFrameAt;
  List<Offset>? _anchor;
  int _stableFrames = 0;
  int _emptyFrames = 0;
  bool _needsNewPage = false;

  void resetStability() {
    _stableSince = null;
    _lastFrameAt = null;
    _anchor = null;
    _stableFrames = 0;
  }

  void arm() {
    resetStability();
    _needsNewPage = false;
    _emptyFrames = 0;
  }

  void capturedPage() {
    resetStability();
    _needsNewPage = true;
    _emptyFrames = 0;
  }

  LiveCaptureHint update(
    ScanAnalysis analysis,
    List<Offset>? corners,
    Size viewport,
    Duration now,
  ) {
    if (_needsNewPage) {
      _emptyFrames = corners == null ? _emptyFrames + 1 : 0;
      if (_emptyFrames < 2) return LiveCaptureHint.moveToNextPage;
      arm();
    }
    final quality = switch (analysis.issue) {
      ScanQualityIssue.tooDark => LiveCaptureHint.tooDark,
      ScanQualityIssue.blurry => LiveCaptureHint.blurry,
      ScanQualityIssue.glare => LiveCaptureHint.glare,
      null => null,
    };
    if (quality != null) return _interrupt(quality);
    if (corners == null || viewport.isEmpty) {
      return _interrupt(LiveCaptureHint.findPage);
    }

    final inset = (Offset.zero & viewport).deflate(
      viewport.shortestSide * 0.025,
    );
    if (corners.any((point) => !inset.contains(point))) {
      return _interrupt(LiveCaptureHint.includeCorners);
    }

    final area =
        List.generate(4, (index) {
          final a = corners[index];
          final b = corners[(index + 1) % 4];
          return a.dx * b.dy - a.dy * b.dx;
        }).reduce((a, b) => a + b).abs() /
        2;
    if (area < viewport.width * viewport.height * 0.13) {
      return _interrupt(LiveCaptureHint.moveCloser);
    }
    if (analysis.confidence != ScanConfidence.strong) {
      return _interrupt(LiveCaptureHint.findPage);
    }

    final anchor = _anchor;
    final lastFrameAt = _lastFrameAt;
    final moved =
        anchor == null ||
        List.generate(
          4,
          (i) => (corners[i] - anchor[i]).distance,
        ).any((distance) => distance > viewport.shortestSide * 0.022);
    if (moved ||
        lastFrameAt == null ||
        now - lastFrameAt > const Duration(milliseconds: 720)) {
      _anchor = corners;
      _stableSince = now;
      _stableFrames = 0;
    }
    _lastFrameAt = now;
    _stableFrames++;
    return _stableFrames >= 3 &&
            now - _stableSince! >= const Duration(milliseconds: 500)
        ? LiveCaptureHint.ready
        : LiveCaptureHint.holdSteady;
  }

  LiveCaptureHint _interrupt(LiveCaptureHint hint) {
    resetStability();
    return hint;
  }
}
