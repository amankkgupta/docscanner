import 'dart:io';

import 'package:docscan/core/utils/date_utils.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SessionExportScreen extends ConsumerStatefulWidget {
  const SessionExportScreen({
    super.key,
    required this.sessionId,
  });

  final String sessionId;

  @override
  ConsumerState<SessionExportScreen> createState() =>
      _SessionExportScreenState();
}

class _SessionExportScreenState extends ConsumerState<SessionExportScreen> {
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

  Future<void> _sharePdf() async {
    final session = _session;
    if (session == null) {
      return;
    }
    await _runAction(() async {
      final pdf = await ref.read(pdfExportServiceProvider).buildPdf(session);
      await ref.read(imageShareServiceProvider).sharePdf(pdf);
    });
  }

  Future<void> _shareJpg() async {
    final session = _session;
    if (session == null) {
      return;
    }
    await _runAction(() async {
      await ref.read(imageShareServiceProvider).shareImages(session);
    });
  }

  Future<void> _savePdf() async {
    final session = _session;
    if (session == null) {
      return;
    }
    await _runAction(() async {
      final pdf = await ref.read(pdfExportServiceProvider).buildPdf(session);
      final saved = await ref
          .read(exportSaveServiceProvider)
          .savePdf(session: session, pdfFile: pdf);
      _showMessage('PDF saved to ${saved.path}');
    });
  }

  Future<void> _saveJpg() async {
    final session = _session;
    if (session == null) {
      return;
    }
    await _runAction(() async {
      final saved = await ref.read(exportSaveServiceProvider).saveImages(session);
      _showMessage('${saved.length} JPG files saved');
    });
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
      appBar: AppBar(title: const Text('Review & Export')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : session == null
              ? const Center(child: Text('Session not found'))
              : Stack(
                  children: [
                    CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  session.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${session.pages.length} pages • ${AppDateUtils.formatCardDate(session.createdAt)}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 18),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 12,
                                    crossAxisSpacing: 12,
                                    childAspectRatio: 0.72,
                                  ),
                                  itemCount: session.pages.length,
                                  itemBuilder: (context, index) {
                                    final page = session.pages[index];
                                    return ClipRRect(
                                      borderRadius: BorderRadius.circular(20),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Image.file(
                                            File(page.croppedImagePath),
                                            fit: BoxFit.cover,
                                          ),
                                          Align(
                                            alignment: Alignment.bottomLeft,
                                            child: Container(
                                              margin: const EdgeInsets.all(10),
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.55,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                'Page ${index + 1}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: _sharePdf,
                                          icon: const Icon(Icons.share),
                                          label: const Text('Share PDF'),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: _shareJpg,
                                          icon:
                                              const Icon(Icons.image_outlined),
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
                                          onPressed: _savePdf,
                                          icon: const Icon(
                                            Icons.download_outlined,
                                          ),
                                          label: const Text('Save PDF'),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: _saveJpg,
                                          icon: const Icon(
                                            Icons.photo_library_outlined,
                                          ),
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
                      ],
                    ),
                    if (_busy)
                      ColoredBox(
                        color: Colors.black.withValues(alpha: 0.28),
                        child: const Center(child: CircularProgressIndicator()),
                      ),
                  ],
                ),
    );
  }
}
