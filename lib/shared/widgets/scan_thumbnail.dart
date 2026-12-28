import 'dart:io';

import 'package:material_ui/material_ui.dart';

class ScanThumbnail extends StatelessWidget {
  const ScanThumbnail({
    super.key,
    this.path,
    required this.width,
    required this.height,
  });

  final String? path;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final path = this.path;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: colors.surfaceContainerHighest,
        child: SizedBox(
          width: width,
          height: height,
          child: path == null
              ? Icon(Icons.description_outlined, color: colors.primary)
              : Image.file(
                  File(path),
                  cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                      .ceil(),
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.broken_image_outlined, color: colors.error),
                ),
        ),
      ),
    );
  }
}
