import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/services/edge_detection_service.dart';

class CaptureReviewArgs {
  CaptureReviewArgs({
    required this.imagePath,
    required this.corners,
    this.sessionId,
    this.replacePage,
  });

  final String imagePath;
  final DocumentCorners corners;
  final String? sessionId;
  final ScannedPage? replacePage;
}
