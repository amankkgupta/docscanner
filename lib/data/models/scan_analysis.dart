import 'package:docscan/data/models/document_corners.dart';

enum ScanConfidence { none, tentative, strong }

enum ScanQualityIssue { tooDark, blurry, glare }

class ScanAnalysis {
  const ScanAnalysis({
    this.corners,
    this.confidence = ScanConfidence.none,
    this.issue,
    this.width = 0,
    this.height = 0,
  });

  final DocumentCorners? corners;
  final ScanConfidence confidence;
  final ScanQualityIssue? issue;
  final int width;
  final int height;

  factory ScanAnalysis.fromMessage(Map<dynamic, dynamic> message) {
    final map = message['corners'];
    final suggested = map is Map ? DocumentCorners.fromJson(map) : null;
    final corners = suggested != null && suggested.isValid ? suggested : null;
    return ScanAnalysis(
      corners: corners,
      confidence: corners == null
          ? ScanConfidence.none
          : ScanConfidence.values
                    .where((item) => item.name == message['confidence'])
                    .firstOrNull ??
                ScanConfidence.tentative,
      issue: ScanQualityIssue.values
          .where((item) => item.name == message['issue'])
          .firstOrNull,
      width: (message['width'] as num?)?.toInt() ?? 0,
      height: (message['height'] as num?)?.toInt() ?? 0,
    );
  }
}
