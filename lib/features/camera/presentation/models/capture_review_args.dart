import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scan_analysis.dart';

class CaptureReviewArgs {
  const CaptureReviewArgs({
    required this.imagePath,
    required this.corners,
    this.sessionId,
    this.replacePage,
    this.replaceOriginal = false,
    this.qualityIssue,
    this.cropNeedsReview = false,
  });

  final String imagePath;
  final DocumentCorners corners;
  final String? sessionId;
  final ScannedPage? replacePage;
  final bool replaceOriginal;
  final ScanQualityIssue? qualityIssue;
  final bool cropNeedsReview;
}
