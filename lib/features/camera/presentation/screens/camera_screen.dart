import 'package:camera/camera.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/features/session_detail/presentation/screens/session_detail_screen.dart';
import 'package:docscan/shared/widgets/empty_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({
    super.key,
    required this.isActive,
  });

  final bool isActive;

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen>
    with AutomaticKeepAliveClientMixin {
  CameraController? _controller;
  bool _isCapturing = false;
  bool _initializing = false;
  bool _hasPermission = false;
  bool _permissionChecked = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_syncCameraLifecycle);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CameraScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      Future.microtask(_syncCameraLifecycle);
    }
  }

  Future<void> _syncCameraLifecycle() async {
    if (!widget.isActive) {
      await _disposeCamera();
      return;
    }
    await _setupCamera();
  }

  Future<void> _disposeCamera() async {
    final controller = _controller;
    _controller = null;
    if (mounted) {
      setState(() {
        _initializing = false;
      });
    }
    await controller?.dispose();
  }

  Future<void> _setupCamera() async {
    if (!widget.isActive || _initializing) {
      return;
    }
    if (_controller != null && _controller!.value.isInitialized) {
      return;
    }
    _initializing = true;
    if (mounted) {
      setState(() {});
    }

    final permissionStatus = await Permission.camera.request();
    final granted = permissionStatus.isGranted;
    if (!mounted) {
      _initializing = false;
      return;
    }

    setState(() {
      _hasPermission = granted;
      _permissionChecked = true;
    });

    if (!granted) {
      _initializing = false;
      if (mounted) {
        setState(() {});
      }
      return;
    }

    final cameras = await ref.read(availableCamerasProvider.future);
    if (!mounted) {
      _initializing = false;
      return;
    }
    if (cameras.isEmpty) {
      setState(() => _initializing = false);
      return;
    }

    final description = cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    await controller.initialize();
    await controller.setFocusMode(FocusMode.auto);
    await controller.setExposureMode(ExposureMode.auto);
    await controller.setZoomLevel(1.0);
    await controller.setFlashMode(FlashMode.off);

    if (!mounted) {
      await controller.dispose();
      return;
    }

    setState(() {
      _controller?.dispose();
      _controller = controller;
      _initializing = false;
    });
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final xFile = await controller.takePicture();
      final corners = await ref
          .read(edgeDetectionServiceProvider)
          .detectEdges(xFile.path);

      if (!mounted) {
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CaptureReviewScreen(
            args: CaptureReviewArgs(
              imagePath: xFile.path,
              corners: corners,
            ),
          ),
        ),
      );

      if (mounted) {
        final state = ref.read(activeScanProvider);
        if (state.lastMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.lastMessage!)),
          );
          ref.read(activeScanProvider.notifier).clearMessage();
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final activeScan = ref.watch(activeScanProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: !_permissionChecked && widget.isActive
          ? const Center(child: CircularProgressIndicator())
          : !_hasPermission
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const EmptyStateView(
                          title: 'Camera permission needed',
                          subtitle:
                              'Open the Camera tab and allow camera access to scan documents.',
                          icon: Icons.camera_alt_outlined,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _setupCamera,
                          child: const Text('Allow camera'),
                        ),
                      ],
                    ),
                  ),
                )
              : _controller == null || !_controller!.value.isInitialized
                  ? const EmptyStateView(
                      title: 'Camera unavailable',
                      subtitle:
                          'Grant camera access on Android to start scanning documents.',
                      icon: Icons.camera_alt_outlined,
                    )
          : Stack(
              fit: StackFit.expand,
              children: [
                _CameraPreviewSurface(controller: _controller!),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.58),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeScan.activeSession?.name ?? 'Ready to scan',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          activeScan.activeSession == null
                              ? 'Capture your first page to start a new group.'
                              : '${activeScan.activeSession!.pages.length} pages in current session',
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: Colors.white70,
                              ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 54,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  activeScan.activeSession == null
                                      ? '0 pages'
                                      : '${activeScan.activeSession!.pages.length} pages',
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),
                            InkWell(
                              onTap: _capture,
                              borderRadius: BorderRadius.circular(44),
                              child: Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(44),
                                  border: Border.all(
                                    color: Colors.white54,
                                    width: 6,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: activeScan.activeSession == null ||
                                        activeScan.activeSession!.pages.isEmpty
                                    ? null
                                    : () async {
                                        final navigator = Navigator.of(context);
                                        final finished = await ref
                                            .read(activeScanProvider.notifier)
                                            .completeSession();
                                        if (!mounted || finished == null) {
                                          return;
                                        }
                                        await navigator.push(
                                          MaterialPageRoute(
                                            builder: (_) => SessionDetailScreen(
                                              sessionId: finished.id,
                                            ),
                                          ),
                                        );
                                      },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white54),
                                  minimumSize: const Size.fromHeight(54),
                                ),
                                child: const Text('Done'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (_isCapturing || activeScan.isProcessing)
                  const ColoredBox(
                    color: Color(0x66000000),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
    );
  }
}

class _CameraPreviewSurface extends StatelessWidget {
  const _CameraPreviewSurface({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: previewSize.height,
          height: previewSize.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}
