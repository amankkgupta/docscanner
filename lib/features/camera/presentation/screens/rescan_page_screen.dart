import 'package:camera/camera.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RescanPageScreen extends ConsumerStatefulWidget {
  const RescanPageScreen({
    super.key,
    required this.sessionId,
    required this.page,
  });

  final String sessionId;
  final ScannedPage page;

  @override
  ConsumerState<RescanPageScreen> createState() => _RescanPageScreenState();
}

class _RescanPageScreenState extends ConsumerState<RescanPageScreen> {
  CameraController? _controller;
  bool _loading = true;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_initCamera);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    final cameras = await ref.read(availableCamerasProvider.future);
    if (cameras.isEmpty || !mounted) {
      setState(() => _loading = false);
      return;
    }

    final controller = CameraController(
      cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      ),
      ResolutionPreset.high,
      enableAudio: false,
    );
    await controller.initialize();
    await controller.setFlashMode(FlashMode.off);
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _loading = false;
    });
  }

  Future<void> _captureReplacement() async {
    final controller = _controller;
    if (_capturing || controller == null || !controller.value.isInitialized) {
      return;
    }

    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      final corners = await ref
          .read(edgeDetectionServiceProvider)
          .detectEdges(file.path);
      if (!mounted) {
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => CaptureReviewScreen(
            args: CaptureReviewArgs(
              imagePath: file.path,
              corners: corners,
              sessionId: widget.sessionId,
              replacePage: widget.page,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Rescan page'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: _loading || _controller == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(_controller!),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: FilledButton.icon(
                        onPressed: _captureReplacement,
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Capture replacement'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_capturing)
                  ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
    );
  }
}
