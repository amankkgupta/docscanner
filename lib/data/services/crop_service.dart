import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:docscan/core/constants/channel_constants.dart';
import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

typedef CropPreview = ({Uint8List bytes, int width, int height});

class CropService {
  static const _channel = MethodChannel(ChannelConstants.edgeDetection);

  Future<Uint8List> cropAndEnhance({
    required String sourcePath,
    required DocumentCorners corners,
    required ScanFilter filter,
  }) async => (await _render(sourcePath, filter, corners: corners)).bytes;

  Future<CropPreview> loadEditorPreview(String imagePath, ScanFilter filter) =>
      _render(imagePath, filter, preview: true);

  Future<CropPreview> loadOutputPreview(
    String imagePath,
    ScanFilter filter,
    DocumentCorners corners,
  ) => _render(imagePath, filter, corners: corners, preview: true);

  Future<CropPreview> _render(
    String imagePath,
    ScanFilter filter, {
    DocumentCorners? corners,
    bool preview = false,
  }) async {
    if (corners != null && !corners.isValid) {
      throw ArgumentError(
        'Move the crop handles to form a rectangle or trapezoid.',
      );
    }
    if (Platform.isAndroid) {
      try {
        final result = await _channel.invokeMapMethod<String, Object?>(
          'renderDocument',
          {
            'imagePath': imagePath,
            'corners': ?corners?.toJson(),
            'filter': filter.name,
            'preview': preview,
          },
        );
        if (result case {
          'bytes': final Uint8List bytes,
          'width': final int width,
          'height': final int height,
        }) {
          return (bytes: bytes, width: width, height: height);
        }
      } on MissingPluginException {
        // Use the portable image processor when the Android channel is absent.
      } on PlatformException {
        // Keep the scan usable if native processing fails on this device.
      }
    }
    return Isolate.run(
      () => _renderLocally(imagePath, filter, corners, preview),
    );
  }

  Future<Uint8List> rotate({
    required String imagePath,
    required int quarterTurns,
  }) => Isolate.run(() {
    final bytes = File(imagePath).readAsBytesSync();
    final turns = quarterTurns % 4;
    if (turns == 0) return bytes;
    return img.encodeJpg(
      img.copyRotate(_decode(bytes), angle: turns * 90),
      quality: 96,
    );
  });

  static CropPreview _renderLocally(
    String path,
    ScanFilter filter,
    DocumentCorners? corners,
    bool preview,
  ) {
    var image = img.bakeOrientation(_decode(File(path).readAsBytesSync()));
    if (corners != null) {
      final left = corners.values.map((point) => point.dx).reduce(math.min);
      final top = corners.values.map((point) => point.dy).reduce(math.min);
      final right = corners.values.map((point) => point.dx).reduce(math.max);
      final bottom = corners.values.map((point) => point.dy).reduce(math.max);
      final x = (left * image.width).floor().clamp(0, image.width - 1);
      final y = (top * image.height).floor().clamp(0, image.height - 1);
      final width = ((right * image.width).ceil() - x).clamp(
        1,
        image.width - x,
      );
      final height = ((bottom * image.height).ceil() - y).clamp(
        1,
        image.height - y,
      );
      image = img.copyCrop(image, x: x, y: y, width: width, height: height);
    }
    if (preview && math.max(image.width, image.height) > 1400) {
      image = img.copyResize(
        image,
        width: image.width >= image.height ? 1400 : null,
        height: image.height > image.width ? 1400 : null,
        interpolation: img.Interpolation.average,
      );
    }
    if (filter != ScanFilter.original) _filterLocally(image, filter);
    return (
      bytes: img.encodeJpg(image, quality: preview ? 90 : 96),
      width: image.width,
      height: image.height,
    );
  }

  static void _filterLocally(img.Image image, ScanFilter filter) {
    final scale = math.min(1.0, 90 / math.max(image.width, image.height));
    final width = math.max(1, (image.width * scale).round());
    final height = math.max(1, (image.height * scale).round());
    final field = img.gaussianBlur(
      img.copyResize(
        image,
        width: width,
        height: height,
        interpolation: img.Interpolation.average,
      ),
      radius: 3,
    );
    for (final pixel in image) {
      final sample = field.getPixel(
        pixel.x * width ~/ image.width,
        pixel.y * height ~/ image.height,
      );
      final gain = 0.16 + 0.84 * 245 / sample.luminance.clamp(125, 245);
      if (filter == ScanFilter.autoEnhance) {
        pixel.setRgb(
          (pixel.r * gain).clamp(0, 255),
          (pixel.g * gain).clamp(0, 255),
          (pixel.b * gain).clamp(0, 255),
        );
      } else {
        final luminance = (pixel.luminance * gain).clamp(0, 255);
        final value = filter == ScanFilter.blackWhite
            ? (pixel.luminance < sample.luminance - 12 ? 0 : 255)
            : luminance;
        pixel.setRgb(value, value, value);
      }
    }
  }

  static img.Image _decode(Uint8List bytes) =>
      img.decodeImage(bytes) ??
      (throw const FormatException('Unable to read the captured image.'));
}
