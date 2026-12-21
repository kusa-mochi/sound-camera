import 'dart:async';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import 'src/tempo_pixel_sampler.dart';

typedef CameraLoader = Future<List<CameraDescription>> Function();

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.cameraLoader = availableCameras});

  final CameraLoader cameraLoader;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sound Camera',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: CameraScreen(cameraLoader: cameraLoader),
    );
  }
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, required this.cameraLoader});

  final CameraLoader cameraLoader;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  static const int _minimumTempo = 10;
  static const int _maximumTempo = 250;

  CameraController? _controller;
  Object? _error;
  bool _isLoading = true;
  bool _isDisposed = false;
  int _tempo = 100;
  final Stopwatch _pixelSamplingClock = Stopwatch();
  late final TempoPixelSampler _pixelSampler = TempoPixelSampler(
    () => _pixelSamplingClock.elapsedMicroseconds,
  );
  Future<void> _cameraOperations = Future<void>.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enqueueCameraOperation(_initializeCamera);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _enqueueCameraOperation(_releaseCamera);
    } else if (state == AppLifecycleState.resumed) {
      _enqueueCameraOperation(_initializeCamera);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cameraOperations.then((_) => _releaseCamera()));
    super.dispose();
  }

  void _enqueueCameraOperation(Future<void> Function() operation) {
    _cameraOperations = _cameraOperations.then((_) async {
      if (_isDisposed) {
        return;
      }
      await operation();
    });
  }

  Future<void> _initializeCamera() async {
    if (_controller?.value.isInitialized ?? false) {
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    CameraController? controller;

    try {
      final cameras = await widget.cameraLoader();
      if (!mounted || _isDisposed) {
        return;
      }
      if (cameras.isEmpty) {
        throw CameraException(
          'NoCameraAvailable',
          'No camera is available on this device.',
        );
      }

      final camera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();

      if (!mounted || _isDisposed) {
        await _disposeController(controller);
        return;
      }

      if (!controller.supportsImageStreaming()) {
        throw CameraException(
          'ImageStreamingNotSupported',
          'The camera does not support image streaming.',
        );
      }

      final initializedController = controller;
      _controller = initializedController;
      _pixelSamplingClock
        ..reset()
        ..start();
      _pixelSampler.reset();
      await initializedController.startImageStream(
        (image) => _storePixelValues(initializedController, image),
      );

      if (!mounted || _isDisposed) {
        _controller = null;
        await _disposeController(initializedController);
        return;
      }

      controller = null;
      setState(() {
        _isLoading = false;
      });
    } catch (error) {
      if (identical(_controller, controller)) {
        _controller = null;
      }
      await _disposeController(controller);
      if (!mounted || _isDisposed) {
        return;
      }
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _releaseCamera() async {
    final controller = _controller;
    _controller = null;
    await _disposeController(controller);
  }

  Future<void> _disposeController(CameraController? controller) async {
    if (controller == null) {
      return;
    }

    _pixelSamplingClock.stop();
    _pixelSampler.reset();

    if (controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'sound_camera',
            context: ErrorDescription('while stopping the camera image stream'),
          ),
        );
      }
    }

    try {
      await controller.dispose();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'sound_camera',
          context: ErrorDescription('while disposing the camera controller'),
        ),
      );
    }
  }

  void _storePixelValues(CameraController controller, CameraImage image) {
    if (!mounted || _isDisposed || !identical(_controller, controller)) {
      return;
    }

    _pixelSampler.captureIfDue(
      image.planes.map((plane) => plane.bytes),
      _tempo,
    );
  }

  String _cameraErrorMessage(Object error) {
    if (error is! CameraException) {
      return 'カメラを開始できませんでした。';
    }

    return switch (error.code) {
      'NoCameraAvailable' => '利用可能なカメラがありません。',
      'CameraAccessDeniedWithoutPrompt' =>
        'カメラへのアクセスが許可されていません。端末の設定から許可してください。',
      'CameraAccessDenied' => 'カメラへのアクセスが拒否されました。',
      'CameraAccessRestricted' => 'カメラへのアクセスが制限されています。',
      'ImageStreamingNotSupported' => 'この端末ではカメラ映像の画素取得に対応していません。',
      _ => 'カメラを開始できませんでした。',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ColoredBox(
                key: const Key('camera-preview-region'),
                color: Colors.black,
                child: _buildCameraRegion(),
              ),
            ),
            Expanded(
              child: ColoredBox(
                key: const Key('under-construction-region'),
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Padding(
                  key: const Key('tempo-control-region'),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'テンポ',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$_tempo',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      Slider(
                        key: const Key('tempo-slider'),
                        value: _tempo.toDouble(),
                        min: _minimumTempo.toDouble(),
                        max: _maximumTempo.toDouble(),
                        divisions: _maximumTempo - _minimumTempo,
                        label: '$_tempo',
                        onChanged: (value) {
                          setState(() {
                            _tempo = value.round();
                          });
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('$_minimumTempo'),
                          Text('$_maximumTempo'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraRegion() {
    final controller = _controller;
    if (controller?.value.isInitialized ?? false) {
      final isLandscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      final previewAspectRatio = isLandscape
          ? controller!.value.aspectRatio
          : 1 / controller!.value.aspectRatio;

      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: previewAspectRatio,
          height: 1,
          child: CameraPreview(controller),
        ),
      );
    }

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _cameraErrorMessage(_error ?? 'Unknown camera error'),
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                _enqueueCameraOperation(_initializeCamera);
              },
              child: const Text('再試行'),
            ),
          ],
        ),
      ),
    );
  }
}
