import 'dart:io';

import 'package:docscan/core/constants/channel_constants.dart';
import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scan_analysis.dart';
import 'package:flutter/services.dart';

class EdgeDetectionService {
  const EdgeDetectionService();

  static const _channel = MethodChannel(ChannelConstants.edgeDetection);

  Future<DocumentCorners> detectEdges(String imagePath) async =>
      (await analyzePhoto(imagePath)).corners ?? DocumentCorners.fullFrame();

  Future<ScanAnalysis> analyzePhoto(String imagePath) =>
      _analyze('analyzePhoto', {'imagePath': imagePath});

  Future<ScanAnalysis> analyzeFrame({
    required Uint8List luma,
    required int width,
    required int height,
    required int rotation,
    required bool mirrored,
  }) => _analyze('analyzeFrame', {
    'luma': luma,
    'width': width,
    'height': height,
    'rotation': rotation,
    'mirrored': mirrored,
  });

  Future<ScanAnalysis> _analyze(
    String method,
    Map<String, Object> arguments,
  ) async {
    if (!Platform.isAndroid) return const ScanAnalysis();

    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        method,
        arguments,
      );
      return result == null
          ? const ScanAnalysis()
          : ScanAnalysis.fromMessage(result);
    } on MissingPluginException {
      return const ScanAnalysis();
    } on PlatformException {
      return const ScanAnalysis();
    }
  }
}
