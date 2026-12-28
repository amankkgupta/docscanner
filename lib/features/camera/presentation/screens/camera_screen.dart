import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:docscan/app/scanner_route_observer.dart';
import 'package:docscan/core/utils/file_utils.dart';
import 'package:docscan/data/models/document_corners.dart';
import 'package:docscan/data/models/scan_analysis.dart';
import 'package:docscan/data/models/scanned_page.dart';
import 'package:docscan/data/models/scanner_session.dart';
import 'package:docscan/features/camera/presentation/models/capture_review_args.dart';
import 'package:docscan/features/camera/presentation/models/live_document_capture.dart';
import 'package:docscan/features/camera/presentation/screens/capture_review_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/features/session_detail/presentation/screens/session_detail_screen.dart';
import 'package:docscan/shared/widgets/empty_state_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({
    super.key,
    this.isActive = true,
    this.standalone = false,
    this.sessionId,
    this.replacePage,
  });

  final bool isActive;
  final bool standalone;
  final String? sessionId;
  final ScannedPage? replacePage;

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen> with RouteAware {
  // Camera routes may overlap during transitions. Sequence opening and closing.
  static Future<void> _cameraOperations = Future.value();

  CameraController? _controller;
  ModalRoute<dynamic>? _route;
  late final AppLifecycleListener _appLifecycle;
  bool _isResumed = true;
  bool _initializing = true;
  bool _askedForPermission = false;
  bool _requestingPermission = false;
  bool _busy = false;
  bool _leaving = false;
  PermissionStatus? _permission;
  String? _cameraError;
  final _tracker = LiveCaptureTracker();
  final _clock = Stopwatch()..start();
  Size _viewport = Size.zero;
  Duration _lastAnalysis = const Duration(seconds: -1);
  List<Offset>? _guide;
  LiveCaptureHint _hint = LiveCaptureHint.findPage;
  ScannerSession? _scanSession;
  bool _processingFrame = false;
  bool _liveEnabled = Platform.isAndroid;
  bool _autoCapture = false;
  bool _torch = false;

  bool get _shouldRun =>
      mounted &&
      !_leaving &&
      widget.isActive &&
      _isResumed &&
      (_route?.isCurrent ?? false);

  @override
  void initState() {
    super.initState();
    final initialState = WidgetsBinding.instance.lifecycleState;
    _isResumed =
        initialState == null || initialState == AppLifecycleState.resumed;
    _appLifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _isResumed = state == AppLifecycleState.resumed;
        if (!_requestingPermission) _scheduleCamera();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route == route) return;
    scannerRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) scannerRouteObserver.subscribe(this, route);
  }

  @override
  void didUpdateWidget(covariant CameraScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) _scheduleCamera();
  }

  @override
  void didPush() => _scheduleCamera();

  @override
  void didPushNext() => _scheduleCamera();

  @override
  void didPopNext() => _scheduleCamera();

  @override
  void didPop() => _scheduleCamera();

  @override
  void dispose() {
    _leaving = true;
    scannerRouteObserver.unsubscribe(this);
    _appLifecycle.dispose();
    _scheduleCamera();
    super.dispose();
  }

  Future<void> _scheduleCamera({bool requestPermission = false}) {
    _cameraOperations = _cameraOperations.then((_) async {
      try {
        await _syncCamera(requestPermission: requestPermission);
      } catch (error, stack) {
        debugPrint('Camera setup failed: $error\n$stack');
        if (mounted) {
          setState(() {
            _initializing = false;
            _cameraError = 'The camera could not open. Try again.';
          });
        }
      }
    });
    return _cameraOperations;
  }

  Future<void> _syncCamera({required bool requestPermission}) async {
    if (!_shouldRun) {
      final controller = _controller;
      _controller = null;
      _guide = null;
      _hint = LiveCaptureHint.findPage;
      _torch = false;
      _tracker.resetStability();
      if (mounted && controller != null) setState(() => _initializing = true);
      if (controller != null) {
        await _stopAnalysis(controller);
        await controller.dispose();
      }
      return;
    }
    if (_controller != null) return;

    setState(() {
      _initializing = true;
      _cameraError = null;
    });
    CameraController? controller;
    try {
      var permission = await Permission.camera.status;
      if (!_shouldRun) return;
      if (!permission.isGranted &&
          !permission.isPermanentlyDenied &&
          (!_askedForPermission || requestPermission)) {
        _askedForPermission = true;
        _requestingPermission = true;
        try {
          permission = await Permission.camera.request();
        } finally {
          _requestingPermission = false;
        }
      }
      if (!mounted) return;
      _permission = permission;
      if (!_shouldRun || !permission.isGranted) return;
      final cameras = await availableCameras();
      if (!_shouldRun) return;
      if (cameras.isEmpty) {
        _cameraError = 'No camera was found on this device.';
        return;
      }
      final back = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = await _openCamera(back);
      if (controller == null || !_shouldRun) return;
      try {
        await controller.setFlashMode(FlashMode.off);
      } on CameraException catch (error) {
        debugPrint('Camera flash unavailable: ${error.code}');
      }
      if (!_shouldRun) return;
      _controller = controller;
      controller = null;
      await _startAnalysis(_controller!);
    } finally {
      try {
        await controller?.dispose();
      } finally {
        if (mounted) setState(() => _initializing = false);
      }
    }
  }

  Future<CameraController?> _openCamera(CameraDescription camera) async {
    const presets = [
      ResolutionPreset.max,
      ResolutionPreset.ultraHigh,
      ResolutionPreset.veryHigh,
      ResolutionPreset.high,
    ];
    for (final preset in presets) {
      if (!_shouldRun) return null;
      final controller = CameraController(
        camera,
        preset,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      try {
        await controller.initialize();
        return controller;
      } on CameraException catch (error) {
        await controller.dispose();
        if (preset == presets.last || error.code.startsWith('CameraAccess')) {
          rethrow;
        }
        debugPrint('Camera preset ${preset.name} unavailable: ${error.code}');
      }
    }
    return null;
  }

  Future<void> _startAnalysis(CameraController controller) async {
    if (!_liveEnabled ||
        !_shouldRun ||
        _controller != controller ||
        controller.value.isStreamingImages) {
      return;
    }
    try {
      await controller.startImageStream(
        (frame) => _analyzeFrame(controller, frame),
      );
    } on CameraException catch (error) {
      debugPrint('Live scan unavailable: ${error.code}');
      if (mounted && _controller == controller) {
        setState(() => _liveEnabled = false);
      }
    }
  }

  Future<void> _stopAnalysis(CameraController controller) async {
    if (!controller.value.isStreamingImages) return;
    try {
      await controller.stopImageStream();
    } on CameraException catch (error) {
      debugPrint('Could not pause the scan preview: ${error.code}');
    }
  }

  Future<void> _analyzeFrame(
    CameraController controller,
    CameraImage image,
  ) async {
    final now = _clock.elapsed;
    if (!_liveEnabled ||
        _busy ||
        !_shouldRun ||
        _controller != controller ||
        _processingFrame ||
        now - _lastAnalysis < const Duration(milliseconds: 225) ||
        _viewport.isEmpty ||
        image.planes.isEmpty ||
        image.format.group != ImageFormatGroup.yuv420) {
      return;
    }

    final plane = image.planes.first;
    final frame = LumaFrame.sample(
      bytes: plane.bytes,
      width: image.width,
      height: image.height,
      rowStride: plane.bytesPerRow,
      pixelStride: plane.bytesPerPixel ?? 1,
    );
    final preview = controller.value.previewSize;
    if (frame == null || preview == null) return;

    _processingFrame = true;
    _lastAnalysis = now;
    final viewport = _viewport;
    final orientation = controller.value.deviceOrientation;
    final camera = controller.description;
    final mirrored = camera.lensDirection == CameraLensDirection.front;
    try {
      final result = await ref
          .read(edgeDetectionServiceProvider)
          .analyzeFrame(
            luma: frame.bytes,
            width: frame.width,
            height: frame.height,
            rotation: analysisRotation(
              camera.sensorOrientation,
              orientation,
              mirrored: mirrored,
            ),
            mirrored: mirrored,
          );
      if (!_shouldRun ||
          _controller != controller ||
          _busy ||
          orientation != controller.value.deviceOrientation ||
          viewport != _viewport) {
        return;
      }
      if (result.width == 0) {
        setState(() => _liveEnabled = false);
        unawaited(_stopAnalysis(controller));
        return;
      }
      final guide = projectScanCorners(
        result,
        orientedCameraSize(preview, orientation),
        viewport,
      );
      final hint = _tracker.update(result, guide, viewport, now);
      setState(() {
        _guide = guide;
        _hint = hint;
      });
      if (_autoCapture &&
          hint == LiveCaptureHint.ready &&
          !ref.read(sessionsProvider).hasError) {
        unawaited(_capture(_scanSession));
      }
    } finally {
      _processingFrame = false;
    }
  }

  Future<void> _toggleTorch(CameraController controller) async {
    try {
      final enabled = !_torch;
      await controller.setFlashMode(enabled ? FlashMode.torch : FlashMode.off);
      if (mounted && _controller == controller) {
        setState(() => _torch = enabled);
      }
    } on CameraException {
      _showMessage('The light is unavailable on this camera.');
    }
  }

  Future<void> _focusAt(
    CameraController controller,
    Offset tap,
    Size viewport,
  ) async {
    final preview = controller.value.previewSize;
    if (preview == null) return;
    final size = orientedCameraSize(
      preview,
      controller.value.deviceOrientation,
    );
    final scale = math.max(
      viewport.width / size.width,
      viewport.height / size.height,
    );
    final fitted = size * scale;
    final point = Offset(
      ((tap.dx + (fitted.width - viewport.width) / 2) / fitted.width).clamp(
        0.0,
        1.0,
      ),
      ((tap.dy + (fitted.height - viewport.height) / 2) / fitted.height).clamp(
        0.0,
        1.0,
      ),
    );
    try {
      if (controller.value.focusPointSupported) {
        await controller.setFocusPoint(point);
      }
      if (_controller == controller &&
          controller.value.exposurePointSupported) {
        await controller.setExposurePoint(point);
      }
    } on CameraException catch (error) {
      debugPrint('Could not focus on the page: ${error.code}');
    }
  }

  Future<void> _capture(ScannerSession? session) async {
    final controller = _controller;
    if (_busy || !_shouldRun || controller == null) return;

    if (_autoCapture) _tracker.capturedPage();
    setState(() {
      _busy = true;
      _guide = null;
    });
    XFile? capture;
    try {
      await ref.read(sessionsProvider.future);
      if (!_shouldRun || _controller != controller) return;
      await _stopAnalysis(controller);
      if (!_shouldRun || _controller != controller) return;
      capture = await controller.takePicture();
      if (!_shouldRun) return;
      final analysis = await ref
          .read(edgeDetectionServiceProvider)
          .analyzePhoto(capture.path);
      if (!mounted || !_shouldRun) return;

      final imagePath = capture.path;
      final result = await Navigator.of(context).push<ScannerSession>(
        MaterialPageRoute(
          builder: (_) => CaptureReviewScreen(
            args: CaptureReviewArgs(
              imagePath: imagePath,
              corners: analysis.corners ?? DocumentCorners.fullFrame(),
              qualityIssue: analysis.issue,
              cropNeedsReview: analysis.confidence != ScanConfidence.strong,
              sessionId: widget.sessionId ?? session?.id,
              replacePage: widget.replacePage,
              replaceOriginal: widget.replacePage != null,
            ),
          ),
        ),
      );
      if (!mounted || result == null) return;
      if (widget.replacePage != null) {
        _leaving = true;
        await _scheduleCamera();
        if (mounted) Navigator.of(context).pop(result);
      }
    } catch (error, stack) {
      debugPrint('Capture failed: $error\n$stack');
      _showMessage('Could not capture the page. Try again.');
    } finally {
      if (capture != null) {
        try {
          await FileUtils.safeDelete(capture.path);
        } on FileSystemException catch (error) {
          debugPrint('Capture cleanup failed: ${error.message}');
        }
      }
      if (mounted) {
        setState(() => _busy = false);
        if (_shouldRun && _controller == controller) {
          unawaited(_startAnalysis(controller));
        }
      }
    }
  }

  Future<void> _finish(ScannerSession session) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final saved = session.isDraft
          ? await ref
                .read(sessionsProvider.notifier)
                .completeSession(session.id)
          : session;
      if (!mounted) return;
      if (widget.standalone) {
        _leaving = true;
        await _scheduleCamera();
        if (!mounted) return;
        if (session.isDraft) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => SessionDetailScreen(sessionId: saved.id),
            ),
          );
        } else {
          Navigator.of(context).pop(saved);
        }
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SessionDetailScreen(sessionId: saved.id),
          ),
        );
      }
    } catch (error, stack) {
      debugPrint('Finish scan failed: $error\n$stack');
      _showMessage(
        'Could not finish the scan. Your added pages are still in the draft.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(sessionsProvider);
    final id = widget.sessionId;
    final session = id != null
        ? ref.watch(sessionProvider(id))
        : sessions.valueOrNull?.where((item) => item.isDraft).firstOrNull;
    _scanSession = session;
    final controller = _controller;
    return Scaffold(
      appBar: widget.standalone
          ? AppBar(
              title: Text(
                widget.replacePage != null ? 'Rescan page' : 'Scan pages',
              ),
            )
          : null,
      backgroundColor: controller != null ? Colors.black : null,
      body: controller == null
          ? _buildStatus()
          : _buildCamera(context, controller, session, sessions.hasError),
    );
  }

  Widget _buildStatus() {
    if (_initializing) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Opening camera'),
      );
    }
    if (_cameraError != null) {
      return EmptyStateView(
        title: 'Camera unavailable',
        subtitle: _cameraError!,
        icon: Icons.camera_alt_outlined,
        action: FilledButton(
          onPressed: _scheduleCamera,
          child: const Text('Try again'),
        ),
      );
    }
    final openSettings = _permission?.isPermanentlyDenied ?? false;
    return EmptyStateView(
      title: 'Camera access needed',
      subtitle: openSettings
          ? 'Allow camera access in Settings to capture pages.'
          : 'Allow camera access to capture pages.',
      icon: Icons.camera_alt_outlined,
      action: FilledButton(
        onPressed: openSettings
            ? openAppSettings
            : () => _scheduleCamera(requestPermission: true),
        child: Text(openSettings ? 'Open Settings' : 'Allow camera'),
      ),
    );
  }

  Widget _buildCamera(
    BuildContext context,
    CameraController controller,
    ScannerSession? session,
    bool storageError,
  ) {
    final pageCount = session?.pages.length ?? 0;
    final isRescan = widget.replacePage != null;
    final label = isRescan ? 'Capture replacement' : 'Capture page';
    final canFinish = !isRescan && session != null && pageCount > 0 && !_busy;
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewport = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTapDown: _busy
                  ? null
                  : (details) =>
                        _focusAt(controller, details.localPosition, _viewport),
              child: _CameraPreviewSurface(controller: controller),
            ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x99000000),
                      Colors.transparent,
                      Color(0xB8000000),
                    ],
                  ),
                ),
              ),
            ),
            if (_guide case final guide? when _liveEnabled)
              IgnorePointer(
                child: CustomPaint(
                  painter: _LiveGuide(guide, _hint == LiveCaptureHint.ready),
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
                      isRescan
                          ? 'Capture the replacement page'
                          : session?.name ?? 'Ready to scan',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    if (storageError)
                      const Text(
                        'Scan storage is unavailable.',
                        style: TextStyle(color: Colors.white),
                      ),
                    Row(
                      children: [
                        if (_liveEnabled)
                          FilterChip(
                            label: const Text('Auto capture'),
                            selected: _autoCapture,
                            onSelected: _busy
                                ? null
                                : (enabled) => setState(() {
                                    _autoCapture = enabled;
                                    _tracker.arm();
                                  }),
                          ),
                        const Spacer(),
                        IconButton.filledTonal(
                          tooltip: _torch ? 'Turn light off' : 'Turn light on',
                          onPressed: _busy
                              ? null
                              : () => _toggleTorch(controller),
                          icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (_liveEnabled && !_busy)
                      Align(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black87,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                child: Text(
                                  _hintText(_hint),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              isRescan
                                  ? ''
                                  : '$pageCount ${pageCount == 1 ? 'page' : 'pages'}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton.filled(
                          tooltip: label,
                          onPressed: _busy || storageError
                              ? null
                              : () => _capture(session),
                          icon: const Icon(Icons.camera_alt_outlined),
                          iconSize: 34,
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(76),
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Visibility(
                            visible: !isRescan,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            child: OutlinedButton(
                              onPressed: canFinish
                                  ? () => _finish(session)
                                  : null,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white54,
                                side: const BorderSide(color: Colors.white54),
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('Done'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_busy) ...[
              const ModalBarrier(dismissible: false, color: Color(0x66000000)),
              const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Working on scan',
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  String _hintText(LiveCaptureHint hint) => switch (hint) {
    LiveCaptureHint.findPage => 'Frame the whole page',
    LiveCaptureHint.includeCorners => 'Move back to include all corners',
    LiveCaptureHint.moveCloser => 'Move closer to the page',
    LiveCaptureHint.tooDark => 'Add light or turn on the light',
    LiveCaptureHint.blurry => 'Hold steady and let the page focus',
    LiveCaptureHint.glare => 'Tilt slightly to reduce glare',
    LiveCaptureHint.holdSteady => 'Hold steady',
    LiveCaptureHint.ready => 'Page ready',
    LiveCaptureHint.moveToNextPage => 'Move the scanned page out of view',
  };
}

class _CameraPreviewSurface extends StatelessWidget {
  const _CameraPreviewSurface({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final preview = controller.value.previewSize;
    if (preview == null) return CameraPreview(controller);
    final size = orientedCameraSize(
      preview,
      controller.value.deviceOrientation,
    );
    return ClipRect(
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox.fromSize(
            size: size,
            child: CameraPreview(controller),
          ),
        ),
      ),
    );
  }
}

class _LiveGuide extends CustomPainter {
  const _LiveGuide(this.corners, this.ready);

  final List<Offset> corners;
  final bool ready;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final outline = Path()..addPolygon(corners, true);
    if (ready) {
      canvas.drawPath(outline, Paint()..color = const Color(0x224FFFC4));
    }
    canvas.drawPath(
      outline,
      Paint()
        ..color = ready ? const Color(0xFF4FFFC4) : Colors.white
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _LiveGuide oldDelegate) =>
      oldDelegate.corners != corners || oldDelegate.ready != ready;
}
