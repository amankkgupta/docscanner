import 'package:docscan/core/utils/date_utils.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/shared/widgets/scan_thumbnail.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _MenuAction { rename, delete, sharePdf, shareImages }

class SessionCard extends ConsumerStatefulWidget {
  const SessionCard({super.key, required this.session, required this.onOpen});

  final ScannerSession session;
  final VoidCallback onOpen;

  @override
  ConsumerState<SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends ConsumerState<SessionCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final theme = Theme.of(context);
    final count = session.pages.length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _busy ? null : widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            children: [
              ScanThumbnail(
                path: session.firstThumbnailPath,
                width: 72,
                height: 96,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(session.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(AppDateUtils.formatCardDate(session.createdAt)),
                    const SizedBox(height: 4),
                    Text(
                      '$count ${count == 1 ? 'page' : 'pages'}${session.isDraft ? ' · Draft' : ''}',
                    ),
                    if (session.isDraft && count > 0)
                      TextButton(
                        onPressed: _busy ? null : widget.onOpen,
                        child: const Text('Resume scan'),
                      ),
                  ],
                ),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                PopupMenuButton<_MenuAction>(
                  onSelected: _runAction,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: _MenuAction.rename,
                      child: Text('Rename'),
                    ),
                    if (!session.isDraft && count > 0) ...[
                      const PopupMenuItem(
                        value: _MenuAction.sharePdf,
                        child: Text('Share PDF'),
                      ),
                      const PopupMenuItem(
                        value: _MenuAction.shareImages,
                        child: Text('Share JPGs'),
                      ),
                    ],
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: _MenuAction.delete,
                      child: Text(session.isDraft ? 'Discard draft' : 'Delete'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runAction(_MenuAction action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final session = widget.session;
      switch (action) {
        case _MenuAction.rename:
          final name = await _askForName(session.name);
          if (mounted && name != null && name.isNotEmpty) {
            await ref
                .read(sessionsProvider.notifier)
                .renameSession(session.id, name);
          }
        case _MenuAction.delete:
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(
                session.isDraft ? 'Discard this draft?' : 'Delete this scan?',
              ),
              content: const Text(
                'All pages in this scan will be removed from the library.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(session.isDraft ? 'Discard' : 'Delete'),
                ),
              ],
            ),
          );
          if (mounted && confirmed == true) {
            await ref.read(sessionsProvider.notifier).deleteSession(session.id);
          }
        case _MenuAction.sharePdf:
          final share = ref.read(imageShareServiceProvider);
          await ref
              .read(pdfExportServiceProvider)
              .usePdf(session, share.sharePdf);
        case _MenuAction.shareImages:
          await ref.read(imageShareServiceProvider).shareImages(session);
      }
    } catch (error, stack) {
      debugPrint('Scan action failed: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not finish this action. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askForName(String currentName) {
    var name = currentName;
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename scan'),
        content: TextFormField(
          initialValue: currentName,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Scan name'),
          onChanged: (value) => name = value,
          onFieldSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
