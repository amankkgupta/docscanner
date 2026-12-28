import 'dart:io';

import 'package:material_ui/material_ui.dart';

class PagePreviewScreen extends StatelessWidget {
  const PagePreviewScreen({
    super.key,
    required this.imagePath,
    required this.title,
  });

  final String imagePath;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Center(
            child: Image.file(
              File(imagePath),
              fit: BoxFit.contain,
              semanticLabel: title,
              errorBuilder: (_, _, _) =>
                  const Text('This scan image is unavailable.'),
            ),
          ),
        ),
      ),
    );
  }
}
