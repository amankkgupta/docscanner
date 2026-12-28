import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

class _FakePreviewService extends CropService {
  final filters = <ScanFilter>[];
  final outputFilters = <ScanFilter>[];

  @override
  Future<CropPreview> loadEditorPreview(
    String imagePath,
    ScanFilter filter,
  ) async {
    filters.add(filter);
    final jpeg = img.encodeJpg(img.Image(width: 40, height: 80));
    return (bytes: jpeg, width: 40, height: 80);
  }

  @override
  Future<CropPreview> loadOutputPreview(
    String path,
    ScanFilter filter,
    DocumentCorners corners,
  ) async {
    outputFilters.add(filter);
    final jpeg = img.encodeJpg(img.Image(width: 36, height: 54));
    return (bytes: jpeg, width: 36, height: 54);
  }
}

void main() {
  test('the whole image is valid and crossed crop handles are rejected', () {
    final corners = DocumentCorners.fullFrame();
    expect(corners.isValid, isTrue);
    expect(corners.topLeft.dx, 0);
    expect(corners.bottomRight.dy, 1);
    expect(corners.copyWith(topLeft: const PointRatio(1, 1)).isValid, isFalse);
  });

  testWidgets(
    'handles follow a letterboxed photo and filter changes refresh the preview',
    (tester) async {
      final service = _FakePreviewService();
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [cropServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            home: CaptureReviewScreen(
              args: CaptureReviewArgs(
                imagePath: 'test.jpg',
                corners: DocumentCorners.fullFrame(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final photo = tester.getRect(
        find.bySemanticsLabel('Captured page preview'),
      );
      final topLeft = tester.getCenter(
        find.bySemanticsLabel('Top left corner'),
      );
      final bottomRight = tester.getCenter(
        find.bySemanticsLabel('Bottom right corner'),
      );
      expect(photo.width, lessThan(400));
      expect(topLeft, photo.topLeft);
      expect(bottomRight, photo.bottomRight);

      await tester.tap(find.text('Black & white'));
      await tester.pumpAndSettle();
      expect(service.filters, [ScanFilter.autoEnhance, ScanFilter.blackWhite]);

      await tester.tap(find.text('Preview output'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Cropped output preview'), findsOneWidget);
      expect(find.bySemanticsLabel('Top left corner'), findsNothing);
      expect(service.outputFilters, [ScanFilter.blackWhite]);
      await tester.tap(find.text('Adjust crop'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Top left corner'), findsOneWidget);
      semantics.dispose();
    },
  );
}
