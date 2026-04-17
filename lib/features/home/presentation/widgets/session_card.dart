import 'dart:io';

import 'package:docscan/core/utils/date_utils.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SessionCard extends ConsumerWidget {
  const SessionCard({
    super.key,
    required this.session,
    required this.onOpen,
  });

  final ScannerSession session;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(24),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _Thumbnail(path: session.firstThumbnailPath),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppDateUtils.formatCardDate(session.createdAt),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${session.pages.length} pages',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_MenuAction>(
                onSelected: (action) async {
                  switch (action) {
                    case _MenuAction.rename:
                      await _renameSession(context, ref);
                    case _MenuAction.delete:
                      await _deleteSession(context, ref);
                    case _MenuAction.sharePdf:
                      final file = await ref
                          .read(pdfExportServiceProvider)
                          .buildPdf(session);
                      await ref.read(imageShareServiceProvider).sharePdf(file);
                    case _MenuAction.shareImages:
                      await ref.read(imageShareServiceProvider).shareImages(session);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _MenuAction.rename,
                    child: Text('Rename'),
                  ),
                  PopupMenuItem(
                    value: _MenuAction.sharePdf,
                    child: Text('Share as PDF'),
                  ),
                  PopupMenuItem(
                    value: _MenuAction.shareImages,
                    child: Text('Share as images'),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: _MenuAction.delete,
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _renameSession(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController(text: session.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename group'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Enter group name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty) {
      await ref.read(sessionsProvider.notifier).renameSession(session, newName);
    }
  }

  Future<void> _deleteSession(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete scan group?'),
            content: const Text(
              'This removes all pages in the session from local storage.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;

    if (confirmed) {
      await ref.read(sessionsProvider.notifier).deleteSession(session);
    }
  }
}

enum _MenuAction {
  rename,
  delete,
  sharePdf,
  shareImages,
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 84,
        height: 112,
        color: theme.colorScheme.surfaceContainerHighest,
        child: path == null
            ? Icon(Icons.description_outlined, color: theme.colorScheme.primary)
            : Image.file(
                File(path!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.broken_image_outlined,
                  color: theme.colorScheme.error,
                ),
              ),
      ),
    );
  }
}
