import 'dart:async';
import 'dart:io';
import 'package:clean_sight/belief_heatmap_widget.dart';
import 'package:clean_sight/domain_shift_banner_widget.dart';
import 'package:clean_sight/probability_chart_widget.dart';
import 'package:clean_sight/result_panel_widget.dart';
import 'package:flutter/material.dart' hide debugPrint;
import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:google_fonts/google_fonts.dart';
import '../inference_engine.dart';
import '../main.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // ── Camera ──────────────────────────────────────────────────────────────────
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isProcessing = false;

  // ── Engine ───────────────────────────────────────────────────────────────────
  final HybridInferenceEngine _engine = HybridInferenceEngine();
  InferenceResult? _lastResult;
  bool _modelLoaded = false;
  bool _domainShiftAlert = false;

  // ── UI ───────────────────────────────────────────────────────────────────────
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  int _selectedTab = 0;  // 0=Camera, 1=Heatmap, 2=Chart

  // ── Live inference timer ─────────────────────────────────────────────────────
  Timer? _inferenceTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initPulseAnimation();
    _initEngine();
    _initCamera();
  }

  void _initPulseAnimation() {
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  Future<void> _initEngine() async {
    await _engine.loadModel();
    if (mounted) setState(() => _modelLoaded = _engine.isLoaded);
  }

  Future<void> _initCamera() async {
    if (cameras.isEmpty) return;

    final cam = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    _cameraController = CameraController(
      cam,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await _cameraController!.initialize();
      if (mounted) {
        setState(() => _cameraReady = true);
        // Start live inference every 500ms
        _inferenceTimer = Timer.periodic(
          const Duration(milliseconds: 500),
          (_) => _captureAndInfer(),
        );
      }
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  Future<void> _captureAndInfer() async {
    if (!_modelLoaded || !_cameraReady || _isProcessing) return;
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;

    _isProcessing = true;
    try {
      // Capture frame
      final xFile = await _cameraController!.takePicture();
      final bytes = await File(xFile.path).readAsBytes();
      final image = img.decodeImage(bytes);
      if (image == null) return;

      // Resize to 64×64 for speed
      final resized = img.copyResize(image, width: 64, height: 64);

      // Run hybrid inference
      final result = await _engine.runInference(resized);

      if (mounted && result != null) {
        // Check domain shift
        final shiftNow = _engine.domainShift.shiftDetected;
        setState(() {
          _lastResult = result;
          _domainShiftAlert = shiftNow;
        });
      }
    } catch (e) {
      debugPrint('Capture error: $e');
    } finally {
      _isProcessing = false;
    }
  }

  void _dismissDomainShift() {
    _engine.domainShift.acknowledge();
    setState(() => _domainShiftAlert = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _inferenceTimer?.cancel();
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inferenceTimer?.cancel();
    _cameraController?.dispose();
    _pulseController.dispose();
    _engine.dispose();
    super.dispose();
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            if (_domainShiftAlert)
              DomainShiftBanner(onDismiss: _dismissDomainShift),
            Expanded(child: _buildBody()),
            _buildTabBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFF1E1E2E), width: 1),
        ),
      ),
      child: Row(
        children: [
          // Status indicator
          AnimatedBuilder(
            animation: _pulseAnim,
            builder: (_, __) => Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _modelLoaded
                    ? const Color(0xFF00FF88)
                    : const Color(0xFFFF4444),
                boxShadow: [
                  BoxShadow(
                    color: (_modelLoaded
                            ? const Color(0xFF00FF88)
                            : const Color(0xFFFF4444))
                        .withOpacity(0.6 * _pulseAnim.value),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'HYBRID AI AGENT',
            style: GoogleFonts.spaceMono(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF00FF88),
              letterSpacing: 2,
            ),
          ),
          const Spacer(),
          Text(
            _modelLoaded ? 'MODEL READY' : 'LOADING...',
            style: GoogleFonts.spaceMono(
              fontSize: 10,
              color: const Color(0xFF666680),
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_selectedTab) {
      case 0:
        return _buildCameraView();
      case 1:
        return BeliefHeatmapWidget(engine: _engine);
      case 2:
        return ProbabilityChartWidget(engine: _engine);
      default:
        return _buildCameraView();
    }
  }

  Widget _buildCameraView() {
    return Column(
      children: [
        // Camera preview
        Expanded(
          flex: 3,
          child: _buildCameraPreview(),
        ),
        // Result panel
        ResultPanelWidget(result: _lastResult),
      ],
    );
  }

  Widget _buildCameraPreview() {
    if (!_cameraReady || _cameraController == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.camera_alt_outlined,
                color: Color(0xFF333350), size: 48),
            const SizedBox(height: 12),
            Text(
              cameras.isEmpty ? 'NO CAMERA FOUND' : 'INITIALIZING...',
              style: GoogleFonts.spaceMono(
                color: const Color(0xFF666680),
                fontSize: 12,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Camera feed
        ClipRect(
          child: OverflowBox(
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _cameraController!.value.previewSize!.height,
                height: _cameraController!.value.previewSize!.width,
                child: CameraPreview(_cameraController!),
              ),
            ),
          ),
        ),

        // Scan overlay
        _buildScanOverlay(),

        // Top-left: perception label
        if (_lastResult != null)
          Positioned(
            top: 12,
            left: 12,
            child: _buildPerceptionBadge(),
          ),

        // Top-right: probability
        if (_lastResult != null)
          Positioned(
            top: 12,
            right: 12,
            child: _buildProbabilityBadge(),
          ),
      ],
    );
  }

  Widget _buildScanOverlay() {
    final isDirt = _lastResult?.isDirt ?? false;
    final color = isDirt ? const Color(0xFFFF4444) : const Color(0xFF00FF88);

    return CustomPaint(
      painter: ScanOverlayPainter(color: color),
    );
  }

  Widget _buildPerceptionBadge() {
    final isDirt = _lastResult!.isDirt;
    final label = isDirt ? 'DIRT' : 'SHADOW / CLEAR';
    final color = isDirt ? const Color(0xFFFF4444) : const Color(0xFF00FF88);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.75),
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'Perception: $label',
        style: GoogleFonts.spaceMono(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildProbabilityBadge() {
    final prob = (_lastResult!.dirtProbability * 100).toStringAsFixed(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.75),
        border: Border.all(color: const Color(0xFF444460), width: 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'P(DIRT): $prob%',
        style: GoogleFonts.spaceMono(
          color: const Color(0xFFCCCCEE),
          fontSize: 11,
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    const tabs = [
      (Icons.camera_alt_outlined, 'CAMERA'),
      (Icons.grid_4x4_outlined, 'HEATMAP'),
      (Icons.show_chart, 'CHART'),
    ];

    return Container(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0xFF1E1E2E), width: 1),
        ),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final selected = _selectedTab == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                color: selected
                    ? const Color(0xFF12121A)
                    : Colors.transparent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tabs[i].$1,
                      color: selected
                          ? const Color(0xFF00FF88)
                          : const Color(0xFF444460),
                      size: 20,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tabs[i].$2,
                      style: GoogleFonts.spaceMono(
                        fontSize: 9,
                        color: selected
                            ? const Color(0xFF00FF88)
                            : const Color(0xFF444460),
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Scan overlay painter ──────────────────────────────────────────────────────
class ScanOverlayPainter extends CustomPainter {
  final Color color;
  ScanOverlayPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(0.6)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    const cornerLen = 24.0;
    const margin = 40.0;

    final rect = Rect.fromLTRB(margin, margin,
        size.width - margin, size.height - margin);

    // Four corner brackets
    // Top-left
    canvas.drawLine(rect.topLeft, rect.topLeft.translate(cornerLen, 0), paint);
    canvas.drawLine(rect.topLeft, rect.topLeft.translate(0, cornerLen), paint);
    // Top-right
    canvas.drawLine(rect.topRight, rect.topRight.translate(-cornerLen, 0), paint);
    canvas.drawLine(rect.topRight, rect.topRight.translate(0, cornerLen), paint);
    // Bottom-left
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft.translate(cornerLen, 0), paint);
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft.translate(0, -cornerLen), paint);
    // Bottom-right
    canvas.drawLine(rect.bottomRight, rect.bottomRight.translate(-cornerLen, 0), paint);
    canvas.drawLine(rect.bottomRight, rect.bottomRight.translate(0, -cornerLen), paint);
  }

  @override
  bool shouldRepaint(ScanOverlayPainter old) => old.color != color;
}