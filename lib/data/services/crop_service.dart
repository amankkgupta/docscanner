import 'dart:io';
import 'dart:math' as math;

import 'package:docscan/core/constants/channel_constants.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/services/edge_detection_service.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

class CropResult {
  CropResult({
    required this.bytes,
    required this.filter,
  });

  final List<int> bytes;
  final ScanFilter filter;
}

class CropService {
  CropService() : _channel = const MethodChannel(ChannelConstants.edgeDetection);

  final MethodChannel _channel;

  Future<CropResult> cropAndEnhance({
    required String sourcePath,
    required DocumentCorners corners,
    required ScanFilter filter,
  }) async {
    final warpedBytes = await _warpDocument(
      sourcePath: sourcePath,
      corners: corners,
    );
    final decoded = img.decodeImage(warpedBytes);
    if (decoded == null) {
      throw Exception('Unable to decode captured image.');
    }
    img.Image output = decoded;

    switch (filter) {
      case ScanFilter.original:
        return CropResult(bytes: warpedBytes, filter: filter);
      case ScanFilter.grayscale:
        output = img.grayscale(output);
        output = img.adjustColor(output, contrast: 1.15, brightness: 0.05);
      case ScanFilter.blackWhite:
        output = img.grayscale(output);
        output = img.adjustColor(output, contrast: 1.45, brightness: 0.08);
        output = img.quantize(output, numberOfColors: 2);
    }

    return CropResult(bytes: img.encodeJpg(output, quality: 96), filter: filter);
  }

  Future<Uint8List> _warpDocument({
    required String sourcePath,
    required DocumentCorners corners,
  }) async {
    if (Platform.isAndroid) {
      try {
        final bytes = await _channel.invokeMethod<Uint8List>(
          'warpDocument',
          {
            'imagePath': sourcePath,
            'corners': corners.toJson(),
          },
        );
        if (bytes != null && bytes.isNotEmpty) {
          return bytes;
        }
      } on PlatformException {
        // Fall back to a simple crop if native warping fails.
      }
    }

    return Uint8List.fromList(
      await _fallbackBoundingCrop(sourcePath: sourcePath, corners: corners),
    );
  }

  Future<List<int>> _fallbackBoundingCrop({
    required String sourcePath,
    required DocumentCorners corners,
  }) async {
    final sourceFile = File(sourcePath);
    final rawBytes = await sourceFile.readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw Exception('Unable to decode captured image.');
    }

    final left = corners.values.map((point) => point.dx).reduce(math.min);
    final top = corners.values.map((point) => point.dy).reduce(math.min);
    final right = corners.values.map((point) => point.dx).reduce(math.max);
    final bottom = corners.values.map((point) => point.dy).reduce(math.max);

    final x = (left * decoded.width).clamp(0, decoded.width - 1).round();
    final y = (top * decoded.height).clamp(0, decoded.height - 1).round();
    final width =
        ((right - left) * decoded.width).clamp(1, decoded.width - x).round();
    final height =
        ((bottom - top) * decoded.height).clamp(1, decoded.height - y).round();

    final output = img.copyCrop(
      decoded,
      x: x,
      y: y,
      width: width,
      height: height,
    );
    return img.encodeJpg(output, quality: 96);
  }

  Future<List<int>> rotate({
    required String imagePath,
    required int quarterTurns,
  }) async {
    final rawBytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw Exception('Unable to rotate image.');
    }

    final normalizedTurns = quarterTurns % 4;
    if (normalizedTurns == 0) {
      return rawBytes;
    }

    final rotated = img.copyRotate(decoded, angle: normalizedTurns * 90);
    return img.encodeJpg(rotated, quality: 96);
  }
}
