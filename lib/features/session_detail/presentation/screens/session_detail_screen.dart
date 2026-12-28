import 'package:flutter/semantics.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/screens/camera_screen.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/features/session_detail/presentation/screens/page_preview_screen.dart';
import 'package:docscan/shared/widgets/empty_state_view.dart';
import 'package:docscan/shared/widgets/scan_thumbnail.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<SessionDetailScreen> createState() =>
      _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  bool _busy = false;

  Future<void> _runAction(
    Future<void> Function() action,
    String failure,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error, stack) {
      debugPrint('Session action failed: $error\n$stack');
      _showMessage(
        error is PlatformException && error.message != null
            ? error.message!
            : failure,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String? message) {
    if (mounted && message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _capture({ScannedPage? replacePage}) {
    Navigator.of(context).push<ScannerSession>(
      MaterialPageRoute(
        builder: (_) => CameraScreen(
          standalone: true,
          sessionId: widget.sessionId,
          replacePage: replacePage,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(sessionsProvider);
    final session = ref.watch(sessionProvider(widget.sessionId));
    final hasPages = session?.pages.isNotEmpty ?? false;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            session?.name ?? 'Session',
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (hasPages)
              IconButton(
                tooltip: 'Add pages',
                onPressed: _busy ? null : _capture,
                icon: const Icon(Icons.add_a_photo_outlined),
              ),
          ],
        ),
        bottomNavigationBar: hasPages ? _exportActions(session!) : null,
        body: Stack(
          children: [
            if (session != null)
              if (hasPages)
                _pages(session)
              else
                EmptyStateView(
                  title: 'No pages yet',
                  subtitle: 'Add a page to continue working on this scan.',
                  icon: Icons.description_outlined,
                  action: FilledButton(
                    onPressed: _capture,
                    child: const Text('Add pages'),
                  ),
                )
            else if (sessions.isLoading)
              const Center(child: CircularProgressIndicator())
            else if (sessions.hasError)
              EmptyStateView(
                title: 'Could not load this scan',
                subtitle: 'Check available storage and try again.',
                icon: Icons.error_outline,
                action: FilledButton(
                  onPressed: () => ref.invalidate(sessionsProvider),
                  child: const Text('Retry'),
                ),
              )
            else
              const EmptyStateView(
                title: 'Session not found',
                subtitle: 'This scan may have been deleted.',
                icon: Icons.folder_delete_outlined,
              ),
            if (_busy) ...[
              const Positioned.fill(
                child: ModalBarrier(
                  dismissible: false,
                  color: Color(0x44000000),
                ),
              ),
              const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Working on scan',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _exportActions(ScannerSession session) {
    void sharePdf() => _runAction(() async {
      final pdf = ref.read(pdfExportServiceProvider);
      final share = ref.read(imageShareServiceProvider);
      await pdf.usePdf(session, share.sharePdf);
    }, 'Could not share the PDF. Try again.');

    void savePdf() => _runAction(() async {
      final pdf = ref.read(pdfExportServiceProvider);
      final save = ref.read(exportSaveServiceProvider);
      _showMessage(
        await pdf.usePdf(
          session,
          (file) => save.savePdf(session: session, pdfFile: file),
        ),
      );
    }, 'Could not save the PDF. Try again.');

    void saveImages() => _runAction(() async {
      _showMessage(
        await ref.read(exportSaveServiceProvider).saveImages(session),
      );
    }, 'Could not save the JPGs. Try again.');

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : sharePdf,
              icon: const Icon(Icons.share),
              label: const Text('Share PDF'),
            ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runAction(
                      () => ref
                          .read(imageShareServiceProvider)
                          .shareImages(session),
                      'Could not share the JPGs. Try again.',
                    ),
              icon: const Icon(Icons.image_outlined),
              label: const Text('Share JPG'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : savePdf,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Save PDF'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : saveImages,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Save JPG'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pages(ScannerSession session) => ReorderableListView.builder(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
    itemCount: session.pages.length,
    buildDefaultDragHandles: false,
    onReorderItem: (oldIndex, newIndex) => _runAction(() async {
      await ref
          .read(sessionsProvider.notifier)
          .reorderPage(session.id, session.pages[oldIndex].id, newIndex);
    }, 'Could not reorder the pages. Try again.'),
    itemBuilder: (context, index) {
      final page = session.pages[index];
      final title = 'Page ${index + 1}';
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
                  Semantics(
                    container: true,
                    button: true,
                    label: 'Preview $title',
                    child: InkWell(
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => PagePreviewScreen(
                            imagePath: page.croppedImagePath,
                            title: title,
                          ),
                        ),
                      ),
                      child: ScanThumbnail(
                        path: page.croppedImagePath,
                        width: 72,
                        height: 96,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    enabled: !_busy,
                    child: Semantics(
                      container: true,
                      label: 'Reorder $title',
                      customSemanticsActions: {
                        if (index > 0)
                          const CustomSemanticsAction(
                            label: 'Move page up',
                          ): () =>
                              _movePage(session, page, index - 1),
                        if (index < session.pages.length - 1)
                          const CustomSemanticsAction(
                            label: 'Move page down',
                          ): () =>
                              _movePage(session, page, index + 1),
                      },
                      child: const SizedBox.square(
                        dimension: 48,
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: const Text('Recrop'),
                    onPressed: () => _recrop(session, page),
                  ),
                  ActionChip(
                    label: const Text('Rotate'),
                    onPressed: () => _runAction(() async {
                      await ref
                          .read(sessionsProvider.notifier)
                          .rotatePage(session.id, page.id);
                    }, 'Could not rotate this page. Try again.'),
                  ),
                  ActionChip(
                    label: const Text('Rescan'),
                    onPressed: () => _capture(replacePage: page),
                  ),
                  ActionChip(
                    label: const Text('Delete'),
                    onPressed: () => _deletePage(session, page),
                  ),
                  TextButton.icon(
                    onPressed: () => _runAction(
                      () =>
                          ref.read(imageShareServiceProvider).shareImage(page),
                      'Could not share this page. Try again.',
                    ),
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Share'),
                  ),
                  TextButton.icon(
                    onPressed: () => _runAction(() async {
                      _showMessage(
                        await ref
                            .read(exportSaveServiceProvider)
                            .saveImage(session: session, page: page),
                      );
                    }, 'Could not save this page. Try again.'),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  void _movePage(ScannerSession session, ScannedPage page, int index) {
    _runAction(() async {
      await ref
          .read(sessionsProvider.notifier)
          .reorderPage(session.id, page.id, index);
    }, 'Could not reorder the pages. Try again.');
  }

  void _recrop(ScannerSession session, ScannedPage page) {
    _runAction(() async {
      final corners =
          page.corners ??
          await ref
              .read(edgeDetectionServiceProvider)
              .detectEdges(page.originalImagePath);
      if (!mounted) return;
      await Navigator.of(context).push<ScannerSession>(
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
    }, 'Could not open this page for cropping.');
  }

  Future<void> _deletePage(ScannerSession session, ScannedPage page) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete page?'),
        content: session.pages.length == 1
            ? const Text(
                'The scan will stay in your library so you can add new pages.',
              )
            : null,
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
    );
    if (confirmed != true || !mounted) return;
    await _runAction(() async {
      await ref.read(sessionsProvider.notifier).deletePage(session.id, page.id);
    }, 'Could not delete this page. Try again.');
  }
}
