import 'dart:io';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/services/edge_detection_service.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CaptureReviewScreen extends ConsumerStatefulWidget {
  const CaptureReviewScreen({
    super.key,
    required this.args,
  });

  final CaptureReviewArgs args;

  @override
  ConsumerState<CaptureReviewScreen> createState() => _CaptureReviewScreenState();
}

class _CaptureReviewScreenState extends ConsumerState<CaptureReviewScreen> {
  late ScanFilter _selectedFilter;
  late DocumentCorners _corners;
  bool _isSaving = false;
  String? _previewPath;

  @override
  void initState() {
    super.initState();
    _selectedFilter =
        widget.args.replacePage?.appliedFilter ?? ScanFilter.original;
    _corners = widget.args.corners;
  }

  Future<void> _confirm() async {
    setState(() => _isSaving = true);
    try {
      final cropResult = await ref.read(cropServiceProvider).cropAndEnhance(
            sourcePath: widget.args.imagePath,
            corners: _corners,
            filter: _selectedFilter,
          );

      final sourceFile = File(widget.args.imagePath);
      final replacement = widget.args.replacePage;
      if (replacement != null && widget.args.sessionId != null) {
        final session = await ref
            .read(sessionRepositoryProvider)
            .getSession(widget.args.sessionId!);
        if (session != null) {
          await ref.read(activeScanProvider.notifier).replacePage(
                session: session,
                page: replacement,
                croppedBytes: cropResult.bytes,
                filter: cropResult.filter,
              );
        }
      } else {
        await ref.read(activeScanProvider.notifier).addPage(
              originalFile: sourceFile,
              croppedBytes: cropResult.bytes,
              filter: cropResult.filter,
            );
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Adjust scan')),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                // color: Colors.black,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: Image.file(
                                  File(_previewPath ?? widget.args.imagePath),
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: CropOverlayEditor(
                              corners: _corners,
                              onChanged: (corners) => setState(() {
                                _corners = corners;
                              }),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemBuilder: (_, index) {
                    final filter = ScanFilter.values[index];
                    final selected = filter == _selectedFilter;
                    return ChoiceChip(
                      label: Text(_labelFor(filter)),
                      selected: selected,
                      onSelected: (_) => setState(() => _selectedFilter = filter),
                    );
                  },
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemCount: ScanFilter.values.length,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _confirm,
                        icon: const Icon(Icons.check),
                        label: Text(widget.args.replacePage == null
                            ? 'Add page'
                            : 'Save page'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isSaving)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.35),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  String _labelFor(ScanFilter filter) {
    switch (filter) {
      case ScanFilter.original:
        return 'Original';
      case ScanFilter.grayscale:
        return 'Grayscale';
      case ScanFilter.blackWhite:
        return 'Black & White';
    }
  }
}

class CropOverlayEditor extends StatelessWidget {
  const CropOverlayEditor({
    super.key,
    required this.corners,
    required this.onChanged,
  });

  static const double _handleVisualSize = 20;
  static const double _handleTouchSize = 38;
  static const double _midHandleWidth = 30;
  static const double _midHandleHeight = 12;
  static const double _midTouchSize = 40;
  static const double _dragSensitivity = 1.45;

  final DocumentCorners corners;
  final ValueChanged<DocumentCorners> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        Offset toOffset(PointRatio point) => Offset(
              point.dx * constraints.maxWidth,
              point.dy * constraints.maxHeight,
            );

        PointRatio toPointRatio(Offset offset) {
          final dx = (offset.dx / constraints.maxWidth).clamp(0.0, 1.0);
          final dy = (offset.dy / constraints.maxHeight).clamp(0.0, 1.0);
          return PointRatio(dx, dy);
        }

        return Stack(
          children: [
            CustomPaint(
              size: Size.infinite,
              painter: _CropOverlayPainter(corners: corners),
            ),
            ...[
              ('top', corners.midpointTop()),
              ('right', corners.midpointRight()),
              ('bottom', corners.midpointBottom()),
              ('left', corners.midpointLeft()),
            ].map((entry) {
              final key = entry.$1;
              final point = entry.$2;
              final offset = toOffset(point);
              final isHorizontal = key == 'top' || key == 'bottom';
              return Positioned(
                left: offset.dx - (_midTouchSize / 2),
                top: offset.dy - (_midTouchSize / 2),
                child: GestureDetector(
                  onPanUpdate: (details) {
                    onChanged(
                      _updateEdge(
                        key,
                        dxRatio: (details.delta.dx * _dragSensitivity) /
                            constraints.maxWidth,
                        dyRatio: (details.delta.dy * _dragSensitivity) /
                            constraints.maxHeight,
                      ),
                    );
                  },
                  child: Container(
                    width: _midTouchSize,
                    height: _midTouchSize,
                    alignment: Alignment.center,
                    color: Colors.transparent,
                    child: Container(
                      width: isHorizontal ? _midHandleWidth : _midHandleHeight,
                      height: isHorizontal ? _midHandleHeight : _midHandleWidth,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
            ...[
              ('topLeft', corners.topLeft),
              ('topRight', corners.topRight),
              ('bottomRight', corners.bottomRight),
              ('bottomLeft', corners.bottomLeft),
            ].map((entry) {
              final key = entry.$1;
              final point = entry.$2;
              final offset = toOffset(point);
              return Positioned(
                left: offset.dx - (_handleTouchSize / 2),
                top: offset.dy - (_handleTouchSize / 2),
                child: GestureDetector(
                  onPanUpdate: (details) {
                    final nextOffset = offset +
                        (details.delta * _dragSensitivity);
                    final nextPoint = toPointRatio(nextOffset);
                    onChanged(_updateCorner(key, nextPoint));
                  },
                  child: Container(
                    width: _handleTouchSize,
                    height: _handleTouchSize,
                    alignment: Alignment.center,
                    color: Colors.transparent,
                    child: Container(
                      width: _handleVisualSize,
                      height: _handleVisualSize,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2.4,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  DocumentCorners _updateCorner(String key, PointRatio point) {
    switch (key) {
      case 'topLeft':
        return DocumentCorners(
          topLeft: point,
          topRight: corners.topRight,
          bottomRight: corners.bottomRight,
          bottomLeft: corners.bottomLeft,
        );
      case 'topRight':
        return DocumentCorners(
          topLeft: corners.topLeft,
          topRight: point,
          bottomRight: corners.bottomRight,
          bottomLeft: corners.bottomLeft,
        );
      case 'bottomRight':
        return DocumentCorners(
          topLeft: corners.topLeft,
          topRight: corners.topRight,
          bottomRight: point,
          bottomLeft: corners.bottomLeft,
        );
      case 'bottomLeft':
        return DocumentCorners(
          topLeft: corners.topLeft,
          topRight: corners.topRight,
          bottomRight: corners.bottomRight,
          bottomLeft: point,
        );
      default:
        return corners;
    }
  }

  DocumentCorners _updateEdge(String key, {
    required double dxRatio,
    required double dyRatio,
  }) {
    PointRatio clamp(PointRatio point) => PointRatio(
          point.dx.clamp(0.0, 1.0),
          point.dy.clamp(0.0, 1.0),
        );

    switch (key) {
      case 'top':
        return corners.copyWith(
          topLeft: clamp(PointRatio(corners.topLeft.dx, corners.topLeft.dy + dyRatio)),
          topRight: clamp(PointRatio(corners.topRight.dx, corners.topRight.dy + dyRatio)),
        );
      case 'bottom':
        return corners.copyWith(
          bottomLeft: clamp(PointRatio(corners.bottomLeft.dx, corners.bottomLeft.dy + dyRatio)),
          bottomRight: clamp(PointRatio(corners.bottomRight.dx, corners.bottomRight.dy + dyRatio)),
        );
      case 'left':
        return corners.copyWith(
          topLeft: clamp(PointRatio(corners.topLeft.dx + dxRatio, corners.topLeft.dy)),
          bottomLeft: clamp(PointRatio(corners.bottomLeft.dx + dxRatio, corners.bottomLeft.dy)),
        );
      case 'right':
        return corners.copyWith(
          topRight: clamp(PointRatio(corners.topRight.dx + dxRatio, corners.topRight.dy)),
          bottomRight: clamp(PointRatio(corners.bottomRight.dx + dxRatio, corners.bottomRight.dy)),
        );
      default:
        return corners;
    }
  }
}

class _CropOverlayPainter extends CustomPainter {
  const _CropOverlayPainter({required this.corners});

  final DocumentCorners corners;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      Offset(corners.topLeft.dx * size.width, corners.topLeft.dy * size.height),
      Offset(corners.topRight.dx * size.width, corners.topRight.dy * size.height),
      Offset(corners.bottomRight.dx * size.width, corners.bottomRight.dy * size.height),
      Offset(corners.bottomLeft.dx * size.width, corners.bottomLeft.dy * size.height),
    ];

    final path = Path()
      ..moveTo(points.first.dx, points.first.dy)
      ..lineTo(points[1].dx, points[1].dy)
      ..lineTo(points[2].dx, points[2].dy)
      ..lineTo(points[3].dx, points[3].dy)
      ..close();

    final mask = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final overlayPaint = Paint()..color = Colors.black.withValues(alpha: 0.42);
    canvas.drawPath(Path.combine(PathOperation.difference, mask, path), overlayPaint);

    final borderPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) {
    return oldDelegate.corners != corners;
  }
}
