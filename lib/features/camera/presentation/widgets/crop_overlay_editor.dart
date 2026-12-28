import 'package:flutter/semantics.dart';
import 'package:docscan/data/models/document_corners.dart';
import 'package:material_ui/material_ui.dart';

class CropOverlayEditor extends StatelessWidget {
  const CropOverlayEditor({
    super.key,
    required this.photoRect,
    required this.corners,
    required this.onChanged,
  });

  final Rect photoRect;
  final DocumentCorners corners;
  final ValueChanged<DocumentCorners> onChanged;

  Offset _position(PointRatio point) => Offset(
    photoRect.left + point.dx * photoRect.width,
    photoRect.top + point.dy * photoRect.height,
  );

  PointRatio _move(PointRatio point, Offset delta) => PointRatio(
    (point.dx + delta.dx / photoRect.width).clamp(0.0, 1.0),
    (point.dy + delta.dy / photoRect.height).clamp(0.0, 1.0),
  );

  void _change(DocumentCorners next) {
    if (next.isValid) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    const topLeft = 'Top left';
    const topRight = 'Top right';
    const bottomRight = 'Bottom right';
    const bottomLeft = 'Bottom left';
    final cornerHandles = [
      (
        topLeft,
        corners.topLeft,
        (PointRatio point) => corners.copyWith(topLeft: point),
      ),
      (
        topRight,
        corners.topRight,
        (PointRatio point) => corners.copyWith(topRight: point),
      ),
      (
        bottomRight,
        corners.bottomRight,
        (PointRatio point) => corners.copyWith(bottomRight: point),
      ),
      (
        bottomLeft,
        corners.bottomLeft,
        (PointRatio point) => corners.copyWith(bottomLeft: point),
      ),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: CustomPaint(
            painter: _CropOutline(corners.values.map(_position).toList()),
          ),
        ),
        _handle(context, 'Top edge', corners.midpointTop(), const Size(26, 8), (
          delta,
        ) {
          final step = Offset(0, delta.dy);
          _change(
            corners.copyWith(
              topLeft: _move(corners.topLeft, step),
              topRight: _move(corners.topRight, step),
            ),
          );
        }),
        _handle(
          context,
          'Right edge',
          corners.midpointRight(),
          const Size(8, 26),
          (delta) {
            final step = Offset(delta.dx, 0);
            _change(
              corners.copyWith(
                topRight: _move(corners.topRight, step),
                bottomRight: _move(corners.bottomRight, step),
              ),
            );
          },
        ),
        _handle(
          context,
          'Bottom edge',
          corners.midpointBottom(),
          const Size(26, 8),
          (delta) {
            final step = Offset(0, delta.dy);
            _change(
              corners.copyWith(
                bottomLeft: _move(corners.bottomLeft, step),
                bottomRight: _move(corners.bottomRight, step),
              ),
            );
          },
        ),
        _handle(
          context,
          'Left edge',
          corners.midpointLeft(),
          const Size(8, 26),
          (delta) {
            final step = Offset(delta.dx, 0);
            _change(
              corners.copyWith(
                topLeft: _move(corners.topLeft, step),
                bottomLeft: _move(corners.bottomLeft, step),
              ),
            );
          },
        ),
        for (final (label, point, update) in cornerHandles)
          _handle(context, '$label corner', point, const Size.square(18), (
            delta,
          ) {
            _change(update(_move(point, delta)));
          }),
      ],
    );
  }

  Widget _handle(
    BuildContext context,
    String label,
    PointRatio point,
    Size visualSize,
    ValueChanged<Offset> adjust,
  ) {
    const touchSize = 48.0;
    final center = _position(point);
    return Positioned(
      left: center.dx - touchSize / 2,
      top: center.dy - touchSize / 2,
      child: Semantics(
        label: label,
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Move left'): () =>
              adjust(const Offset(-8, 0)),
          const CustomSemanticsAction(label: 'Move right'): () =>
              adjust(const Offset(8, 0)),
          const CustomSemanticsAction(label: 'Move up'): () =>
              adjust(const Offset(0, -8)),
          const CustomSemanticsAction(label: 'Move down'): () =>
              adjust(const Offset(0, 8)),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => adjust(details.delta),
          child: SizedBox.square(
            dimension: touchSize,
            child: Center(
              child: Container(
                width: visualSize.width,
                height: visualSize.height,
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [
                    BoxShadow(color: Colors.black45, blurRadius: 3),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CropOutline extends CustomPainter {
  const _CropOutline(this.corners);

  final List<Offset> corners;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()..addPolygon(corners, true);
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(outline, Offset.zero);
    canvas.drawPath(mask, Paint()..color = Colors.black26);
    canvas.drawPath(
      outline,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _CropOutline oldDelegate) =>
      oldDelegate.corners != corners;
}
