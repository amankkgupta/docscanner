import 'dart:io';

import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scan_analysis.dart';
import 'package:docscan/data/services/crop_service.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/features/camera/presentation/widgets/crop_overlay_editor.dart';
import 'package:docscan/shared/widgets/empty_state_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CaptureReviewScreen extends ConsumerStatefulWidget {
  const CaptureReviewScreen({super.key, required this.args});

  final CaptureReviewArgs args;

  @override
  ConsumerState<CaptureReviewScreen> createState() =>
      _CaptureReviewScreenState();
}

class _CaptureReviewScreenState extends ConsumerState<CaptureReviewScreen> {
  late ScanFilter _selectedFilter;
  late DocumentCorners _corners;
  late Future<CropPreview> _preview;
  bool _isSaving = false;
  bool _viewOutput = false;

  @override
  void initState() {
    super.initState();
    _selectedFilter =
        widget.args.replacePage?.appliedFilter ?? ScanFilter.autoEnhance;
    _corners = widget.args.corners;
    _preview = _loadPreview(_selectedFilter);
  }

  Future<CropPreview> _loadPreview(ScanFilter filter) {
    final cropService = ref.read(cropServiceProvider);
    final path = widget.args.imagePath;
    return _viewOutput
        ? cropService.loadOutputPreview(path, filter, _corners)
        : cropService.loadEditorPreview(path, filter);
  }

  void _selectFilter(ScanFilter filter) {
    setState(() {
      _selectedFilter = filter;
      _preview = _loadPreview(filter);
    });
  }

  Future<void> _confirm() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final args = widget.args;
      final bytes = await ref
          .read(cropServiceProvider)
          .cropAndEnhance(
            sourcePath: args.imagePath,
            corners: _corners,
            filter: _selectedFilter,
          );
      if (!mounted) return;
      final notifier = ref.read(sessionsProvider.notifier);
      final source = File(args.imagePath);
      final replacement = args.replacePage;
      final session = replacement != null
          ? await notifier.replacePage(
              sessionId: args.sessionId!,
              pageId: replacement.id,
              croppedBytes: bytes,
              corners: _corners,
              filter: _selectedFilter,
              replacementOriginal: args.replaceOriginal ? source : null,
            )
          : await notifier.addPage(
              sessionId: args.sessionId,
              originalFile: source,
              croppedBytes: bytes,
              corners: _corners,
              filter: _selectedFilter,
            );
      if (mounted) Navigator.of(context).pop(session);
    } catch (error, stack) {
      debugPrint('Save scan page failed: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save this page. Check available storage and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Adjust scan')),
        body: FutureBuilder<CropPreview>(
          future: _preview,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return EmptyStateView(
                title: 'Image preview unavailable',
                subtitle: 'Try opening the captured image again.',
                icon: Icons.broken_image_outlined,
                action: FilledButton(
                  onPressed: () => _selectFilter(_selectedFilter),
                  child: const Text('Retry'),
                ),
              );
            }
            final preview = snapshot.data;
            if (preview == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return Stack(
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final viewport = Offset.zero & constraints.biggest;
                            final inset = viewport.deflate(24);
                            if (inset.isEmpty) return const SizedBox.shrink();
                            final fitted = applyBoxFit(
                              BoxFit.contain,
                              Size(
                                preview.width.toDouble(),
                                preview.height.toDouble(),
                              ),
                              inset.size,
                            );
                            final rect = Alignment.center.inscribe(
                              fitted.destination,
                              inset,
                            );
                            return Stack(
                              children: [
                                Positioned.fromRect(
                                  rect: rect,
                                  child: Image.memory(
                                    preview.bytes,
                                    gaplessPlayback: true,
                                    fit: BoxFit.fill,
                                    semanticLabel: _viewOutput
                                        ? 'Cropped output preview'
                                        : 'Captured page preview',
                                  ),
                                ),
                                if (!_viewOutput &&
                                    snapshot.connectionState ==
                                        ConnectionState.done)
                                  Positioned.fill(
                                    child: CropOverlayEditor(
                                      photoRect: rect,
                                      corners: _corners,
                                      onChanged: (corners) =>
                                          setState(() => _corners = corners),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Updating filter preview',
                      ),
                    if (_reviewHint case final hint?)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(hint, textAlign: TextAlign.center),
                      ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Column(
                          children: [
                            Wrap(
                              spacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final filter in ScanFilter.values)
                                  ChoiceChip(
                                    label: Text(_filterLabel(filter)),
                                    selected: filter == _selectedFilter,
                                    onSelected: (selected) {
                                      if (selected &&
                                          filter != _selectedFilter) {
                                        _selectFilter(filter);
                                      }
                                    },
                                  ),
                              ],
                            ),
                            Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                if (!_viewOutput) ...[
                                  TextButton(
                                    onPressed: () => setState(
                                      () => _corners =
                                          DocumentCorners.fullFrame(),
                                    ),
                                    child: const Text('Full image'),
                                  ),
                                  TextButton(
                                    onPressed: () => setState(
                                      () => _corners = widget.args.corners,
                                    ),
                                    child: const Text('Reset crop'),
                                  ),
                                ],
                                TextButton(
                                  onPressed: () => setState(() {
                                    _viewOutput = !_viewOutput;
                                    _preview = _loadPreview(_selectedFilter);
                                  }),
                                  child: Text(
                                    _viewOutput
                                        ? 'Adjust crop'
                                        : 'Preview output',
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    child: const Text('Cancel'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: _confirm,
                                    icon: const Icon(Icons.check),
                                    label: Text(
                                      widget.args.replacePage == null
                                          ? 'Add page'
                                          : 'Save page',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (_isSaving) ...[
                  const Positioned.fill(
                    child: ModalBarrier(
                      dismissible: false,
                      color: Color(0x55000000),
                    ),
                  ),
                  const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Saving page',
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  String? get _reviewHint => switch (widget.args.qualityIssue) {
    ScanQualityIssue.tooDark =>
      'This scan is dark. Retake with more light if text is hard to read.',
    ScanQualityIssue.blurry =>
      'This scan may be blurry. Check the text before saving.',
    ScanQualityIssue.glare =>
      'This scan may have glare. Retake at a slight angle if it covers text.',
    null =>
      widget.args.cropNeedsReview ? 'Check the crop before saving.' : null,
  };

  String _filterLabel(ScanFilter filter) => switch (filter) {
    ScanFilter.autoEnhance => 'Auto enhance',
    ScanFilter.original => 'Original',
    ScanFilter.grayscale => 'Grayscale',
    ScanFilter.blackWhite => 'Black & white',
  };
}
