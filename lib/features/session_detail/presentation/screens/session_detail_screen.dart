import 'dart:io';

import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/screens/rescan_page_screen.dart';
import 'package:docscan/features/camera/presentation/screens/session_export_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Session'),
        actions: session == null
            ? null
            : [
                IconButton(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SessionExportScreen(sessionId: session.id),
                      ),
                    );
                    await _load();
                  },
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                ),
                IconButton(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SessionExportScreen(sessionId: session.id),
                      ),
                    );
                    await _load();
                  },
                  icon: const Icon(Icons.share_outlined),
                ),
              ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : session == null
              ? const EmptyStateView(
                  title: 'Session not found',
                  subtitle: 'This scan group may have been deleted.',
                  icon: Icons.folder_delete_outlined,
                )
              : ReorderableListView.builder(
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
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(16),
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
                                borderRadius: BorderRadius.circular(16),
                                child: Image.file(
                                  File(page.croppedImagePath),
                                  key: ValueKey(
                                    '${page.croppedImagePath}_${page.rotationQuarterTurns}',
                                  ),
                                  width: 88,
                                  height: 120,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Page ${index + 1}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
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
                      ),
                    );
                  },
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
    );
  }
}
