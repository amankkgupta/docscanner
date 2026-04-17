import 'dart:io';

import 'package:docscan/core/constants/channel_constants.dart';
import 'package:flutter/services.dart';

class DocumentCorners {
  const DocumentCorners({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  final PointRatio topLeft;
  final PointRatio topRight;
  final PointRatio bottomRight;
  final PointRatio bottomLeft;

  List<PointRatio> get values => [topLeft, topRight, bottomRight, bottomLeft];

  PointRatio midpointTop() => PointRatio(
        (topLeft.dx + topRight.dx) / 2,
        (topLeft.dy + topRight.dy) / 2,
      );

  PointRatio midpointRight() => PointRatio(
        (topRight.dx + bottomRight.dx) / 2,
        (topRight.dy + bottomRight.dy) / 2,
      );

  PointRatio midpointBottom() => PointRatio(
        (bottomLeft.dx + bottomRight.dx) / 2,
        (bottomLeft.dy + bottomRight.dy) / 2,
      );

  PointRatio midpointLeft() => PointRatio(
        (topLeft.dx + bottomLeft.dx) / 2,
        (topLeft.dy + bottomLeft.dy) / 2,
      );

  DocumentCorners copyWith({
    PointRatio? topLeft,
    PointRatio? topRight,
    PointRatio? bottomRight,
    PointRatio? bottomLeft,
  }) {
    return DocumentCorners(
      topLeft: topLeft ?? this.topLeft,
      topRight: topRight ?? this.topRight,
      bottomRight: bottomRight ?? this.bottomRight,
      bottomLeft: bottomLeft ?? this.bottomLeft,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'topLeft': topLeft.toJson(),
      'topRight': topRight.toJson(),
      'bottomRight': bottomRight.toJson(),
      'bottomLeft': bottomLeft.toJson(),
    };
  }

  factory DocumentCorners.fromJson(Map<dynamic, dynamic> json) {
    return DocumentCorners(
      topLeft: PointRatio.fromJson(json['topLeft'] as Map<dynamic, dynamic>),
      topRight: PointRatio.fromJson(json['topRight'] as Map<dynamic, dynamic>),
      bottomRight:
          PointRatio.fromJson(json['bottomRight'] as Map<dynamic, dynamic>),
      bottomLeft:
          PointRatio.fromJson(json['bottomLeft'] as Map<dynamic, dynamic>),
    );
  }

  factory DocumentCorners.fullFrame() {
    return const DocumentCorners(
      topLeft: PointRatio(0.08, 0.08),
      topRight: PointRatio(0.92, 0.08),
      bottomRight: PointRatio(0.92, 0.92),
      bottomLeft: PointRatio(0.08, 0.92),
    );
  }
}

class PointRatio {
  const PointRatio(this.dx, this.dy);

  final double dx;
  final double dy;

  Map<String, dynamic> toJson() => {'x': dx, 'y': dy};

  factory PointRatio.fromJson(Map<dynamic, dynamic> json) {
    return PointRatio(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
    );
  }
}

class EdgeDetectionService {
  EdgeDetectionService()
      : _channel = const MethodChannel(ChannelConstants.edgeDetection);

  final MethodChannel _channel;

  Future<DocumentCorners> detectEdges(String imagePath) async {
    if (!Platform.isAndroid) {
      return DocumentCorners.fullFrame();
    }

    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'detectEdges',
        {'imagePath': imagePath},
      );
      if (result == null) {
        return DocumentCorners.fullFrame();
      }
      return DocumentCorners.fromJson(result);
    } on PlatformException {
      return DocumentCorners.fullFrame();
    }
  }
}
