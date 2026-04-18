import 'dart:io';

import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/screens/rescan_page_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/features/session_detail/presentation/screens/page_preview_screen.dart';
import 'package:docscan/shared/widgets/empty_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({
    super.key,
    required this.sessionId,
  });

  final String sessionId;

  @override
  ConsumerState<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  ScannerSession? _session;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final session =
        await ref.read(sessionRepositoryProvider).getSession(widget.sessionId);
    if (!mounted) {
      return;
    }
    setState(() {
      _session = session;
      _loading = false;
    });
  }

  Future<void> _persistSession(ScannerSession session) async {
    await ref.read(sessionsProvider.notifier).saveSession(session);
    if (mounted) {
      setState(() => _session = session);
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Session'),
      ),
      bottomNavigationBar: _loading || session == null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 18,
                        offset: Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _runAction(() async {
                                  final pdf = await ref
                                      .read(pdfExportServiceProvider)
                                      .buildPdf(session);
                                  await ref
                                      .read(imageShareServiceProvider)
                                      .sharePdf(pdf);
                                }),
                                icon: const Icon(Icons.share),
                                label: const Text('Share PDF'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _runAction(() async {
                                  await ref
                                      .read(imageShareServiceProvider)
                                      .shareImages(session);
                                }),
                                icon: const Icon(Icons.image_outlined),
                                label: const Text('Share JPG'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _runAction(() async {
                                  final pdf = await ref
                                      .read(pdfExportServiceProvider)
                                      .buildPdf(session);
                                  final message = await ref
                                      .read(exportSaveServiceProvider)
                                      .savePdf(session: session, pdfFile: pdf);
                                  _showMessage(message);
                                }),
                                icon: const Icon(Icons.download_outlined),
                                label: const Text('Save PDF'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _runAction(() async {
                                  final message = await ref
                                      .read(exportSaveServiceProvider)
                                      .saveImages(session);
                                  _showMessage(message);
                                }),
                                icon: const Icon(Icons.photo_library_outlined),
                                label: const Text('Save JPG'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      body: Stack(
        children: [
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (session == null)
            const EmptyStateView(
              title: 'Session not found',
              subtitle: 'This scan group may have been deleted.',
              icon: Icons.folder_delete_outlined,
            )
          else
            Column(
              children: [
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                    itemCount: session.pages.length,
                    onReorder: (oldIndex, newIndex) async {
                      final updated = [...session.pages];
                      if (newIndex > oldIndex) {
                        newIndex -= 1;
                      }
                      final moved = updated.removeAt(oldIndex);
                      updated.insert(newIndex, moved);
                      final normalized = [
                        for (int i = 0; i < updated.length; i++)
                          updated[i].copyWith(pageIndex: i),
                      ];
                      await _persistSession(session.copyWith(pages: normalized));
                    },
                    itemBuilder: (context, index) {
                      final page = session.pages[index];
                      return Card(
                        key: ValueKey(page.id),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => PagePreviewScreen(
                                            imagePath: page.croppedImagePath,
                                            title: 'Page ${index + 1}',
                                          ),
                                        ),
                                      );
                                    },
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.file(
                                        File(page.croppedImagePath),
                                        key: ValueKey(
                                          '${page.croppedImagePath}_${page.rotationQuarterTurns}',
                                        ),
                                        width: 72,
                                        height: 96,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Page ${index + 1}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            _ActionChip(
                                              label: 'Recrop',
                                              onTap: () => _openRecrop(session, page),
                                            ),
                                            _ActionChip(
                                              label: 'Rotate',
                                              onTap: () => _rotatePage(session, page),
                                            ),
                                            _ActionChip(
                                              label: 'Rescan',
                                              onTap: () => _rescanPage(session, page),
                                            ),
                                            _ActionChip(
                                              label: 'Delete',
                                              onTap: () => _deletePage(session, page),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.drag_handle),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _FooterActionButton(
                                      label: 'Share',
                                      icon: Icons.share_outlined,
                                      backgroundColor: Theme.of(
                                        context,
                                      ).colorScheme.secondaryContainer,
                                      foregroundColor: Theme.of(
                                        context,
                                      ).colorScheme.onSecondaryContainer,
                                      onTap: () => _sharePage(page),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _FooterActionButton(
                                      label: 'Save',
                                      icon: Icons.download_outlined,
                                      backgroundColor: Theme.of(
                                        context,
                                      ).colorScheme.primaryContainer,
                                      foregroundColor: Theme.of(
                                        context,
                                      ).colorScheme.onPrimaryContainer,
                                      onTap: () => _savePage(session, page),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          if (_busy)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.2),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Future<void> _deletePage(ScannerSession session, ScannedPage page) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete page?'),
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
    if (!confirmed) {
      return;
    }

    final updatedPages = session.pages
        .where((item) => item.id != page.id)
        .toList(growable: false);
    final normalized = [
      for (int i = 0; i < updatedPages.length; i++)
        updatedPages[i].copyWith(pageIndex: i),
    ];
    await _persistSession(session.copyWith(pages: normalized));
  }

  Future<void> _rotatePage(ScannerSession session, ScannedPage page) async {
    final nextTurns = (page.rotationQuarterTurns + 1) % 4;
    final bytes = await ref.read(cropServiceProvider).rotate(
          imagePath: page.croppedImagePath,
          quarterTurns: nextTurns,
        );
    await FileImage(File(page.croppedImagePath)).evict();
    final updatedPage = await ref.read(sessionManagementServiceProvider).overwritePage(
          page: page,
          croppedBytes: bytes,
          filter: page.appliedFilter,
          rotationQuarterTurns: nextTurns,
        );
    await FileImage(File(updatedPage.croppedImagePath)).evict();
    final updatedPages = session.pages
        .map((item) => item.id == page.id ? updatedPage : item)
        .toList();
    await _persistSession(session.copyWith(pages: updatedPages));
  }

  Future<void> _openRecrop(ScannerSession session, ScannedPage page) async {
    final corners = await ref
        .read(edgeDetectionServiceProvider)
        .detectEdges(page.originalImagePath);
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CaptureReviewScreen(
          args: CaptureReviewArgs(
            imagePath: page.originalImagePath,
            corners: corners,
            sessionId: session.id,
            replacePage: page,
          ),
        ),
      ),
    );
    await _load();
  }

  Future<void> _rescanPage(ScannerSession session, ScannedPage page) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RescanPageScreen(sessionId: session.id, page: page),
      ),
    );
    await _load();
  }

  Future<void> _sharePage(ScannedPage page) async {
    await _runAction(() async {
      await ref.read(imageShareServiceProvider).shareImage(page);
    });
  }

  Future<void> _savePage(ScannerSession session, ScannedPage page) async {
    await _runAction(() async {
      final message = await ref
          .read(exportSaveServiceProvider)
          .saveImage(session: session, page: page);
      _showMessage(message);
    });
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      labelStyle: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

class _FooterActionButton extends StatelessWidget {
  const _FooterActionButton({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label, textAlign: TextAlign.center),
      style: FilledButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        minimumSize: const Size.fromHeight(38),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        alignment: Alignment.center,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
