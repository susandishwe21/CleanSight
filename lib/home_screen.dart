import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart'; // compute()
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:google_fonts/google_fonts.dart';
import '../inference_engine.dart';
import '../main.dart';
import '../widgets/belief_heatmap_widget.dart';
import '../widgets/probability_chart_widget.dart';
import '../widgets/result_panel_widget.dart';
import '../widgets/domain_shift_banner.dart';

/// Runs in a background isolate — decodes + resizes heavy image bytes.
/// Returns a tiny 32×32 Uint8List (raw RGB) ready for feature extraction.
img.Image _decodeAndResizeInIsolate(Uint8List bytes) {
  final decoded = img.decodeImage(bytes)!;
  return img.copyResize(decoded, width: 32, height: 32);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {

  // ── Camera ───────────────────────────────────────────────────────────────
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _liveMode = false;

  // ── Image state ──────────────────────────────────────────────────────────
  final ImagePicker _picker = ImagePicker();
  Uint8List? _pickedImageBytes;
  bool _isProcessing = false;

  // ── Engine ───────────────────────────────────────────────────────────────
  final HybridInferenceEngine _engine = HybridInferenceEngine();
  InferenceResult? _lastResult;
  bool _modelLoaded = false;
  bool _domainShiftAlert = false;

  // ── UI ───────────────────────────────────────────────────────────────────
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1200), vsync: this)
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.6, end: 1.0).animate(
        CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));
    _initEngine();
  }

  Future<void> _initEngine() async {
    await _engine.loadModel();
    if (mounted) setState(() => _modelLoaded = _engine.isLoaded);
  }

  // ── Live camera ───────────────────────────────────────────────────────────
  Future<void> _startCamera() async {
    if (cameras.isEmpty) return;
    final cam = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    _cameraController = CameraController(
      cam, ResolutionPreset.low,   // low = ~240×320, fast decode
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await _cameraController!.initialize();
      if (mounted) setState(() { _cameraReady = true; _liveMode = true; });
    } catch (e) {
      debugPrint('Camera error: $e');
    }
  }

  void _stopCamera() {
    _cameraController?.dispose();
    _cameraController = null;
    setState(() { _cameraReady = false; _liveMode = false; });
  }

  // ── Capture from live camera and run inference ────────────────────────────
  Future<void> _captureAndAnalyse() async {
    if (!_cameraReady || _isProcessing || _cameraController == null) return;
    setState(() => _isProcessing = true);
    try {
      final xFile = await _cameraController!.takePicture();
      final bytes = await File(xFile.path).readAsBytes();
      setState(() => _pickedImageBytes = bytes);
      await _runInference(bytes);
    } catch (e) {
      debugPrint('Capture error: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  // ── Pick from gallery ─────────────────────────────────────────────────────
  Future<void> _pickFromGallery() async {
    final xFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 40,     // compress heavily — we only need 32×32 features
        maxWidth: 320,        // cap at 320px wide before even reading bytes
        maxHeight: 320);
    if (xFile == null) return;
    final bytes = await xFile.readAsBytes();
    setState(() => _pickedImageBytes = bytes);
    await _runInference(bytes);
  }

  // ── Core inference — heavy decode runs in background isolate ─────────────
  Future<void> _runInference(Uint8List bytes) async {
    if (!_modelLoaded) return;
    setState(() => _isProcessing = true);
    try {
      // Decode + resize in background isolate so UI stays responsive
      final resized = await compute(_decodeAndResizeInIsolate, bytes);
      final result = await _engine.runInference(resized);
      if (mounted && result != null) {
        setState(() {
          _lastResult = result;
          _domainShiftAlert = _engine.domainShift.shiftDetected;
        });
      }
    } catch (e) {
      debugPrint('Inference error: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _dismissDomainShift() {
    _engine.domainShift.acknowledge();
    setState(() => _domainShiftAlert = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _cameraController;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _stopCamera();
    } else if (state == AppLifecycleState.resumed && _liveMode) {
      _startCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    _pulseController.dispose();
    _engine.dispose();
    super.dispose();
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: SafeArea(
        child: Column(children: [
          _buildHeader(),
          if (_domainShiftAlert)
            DomainShiftBanner(onDismiss: _dismissDomainShift),
          Expanded(child: _buildBody()),
          _buildTabBar(),
        ]),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFF1E1E2E)))),
      child: Row(children: [
        AnimatedBuilder(
          animation: _pulseAnim,
          builder: (_, __) => Container(
            width: 9, height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _modelLoaded
                  ? const Color(0xFF00FF88)
                  : const Color(0xFFFF4444),
              boxShadow: [BoxShadow(
                color: (_modelLoaded
                    ? const Color(0xFF00FF88)
                    : const Color(0xFFFF4444))
                    .withOpacity(0.5 * _pulseAnim.value),
                blurRadius: 6, spreadRadius: 2,
              )],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('CLEANSIGHT', style: GoogleFonts.spaceMono(
            fontSize: 13, fontWeight: FontWeight.bold,
            color: const Color(0xFF00FF88), letterSpacing: 2)),
        const Spacer(),
        Text(
          _modelLoaded ? 'MODEL READY' : 'LOADING...',
          style: GoogleFonts.spaceMono(
              fontSize: 10, color: const Color(0xFF666680), letterSpacing: 1),
        ),
      ]),
    );
  }

  Widget _buildBody() {
    switch (_selectedTab) {
      case 0: return _buildDetectView();
      case 1: return BeliefHeatmapWidget(engine: _engine);
      case 2: return ProbabilityChartWidget(engine: _engine);
      default: return _buildDetectView();
    }
  }

  // ── Main detect view ──────────────────────────────────────────────────────
  Widget _buildDetectView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

        // ── Preview area ───────────────────────────────────────────────────
        _buildPreview(),
        const SizedBox(height: 12),

        // ── CAPTURE & ANALYSE — always visible when camera is live ─────────
        if (_liveMode && _cameraReady) ...[
          _bigCaptureButton(),
          const SizedBox(height: 10),
          _smallBtn(
            icon: Icons.videocam_off_outlined,
            label: 'STOP CAMERA',
            color: const Color(0xFF666680),
            onTap: _stopCamera,
          ),
        ]

        // ── Idle buttons — shown when camera is NOT live ───────────────────
        else ...[
          _bigCameraButton(),
          const SizedBox(height: 10),
          _smallBtn(
            icon: Icons.photo_library_outlined,
            label: 'SELECT FROM GALLERY',
            color: const Color(0xFF3498DB),
            onTap: _pickFromGallery,
          ),
        ],

        const SizedBox(height: 12),

        // ── Processing indicator or result panel ───────────────────────────
        if (_isProcessing)
          _processingIndicator()
        else
          ResultPanelWidget(result: _lastResult),
      ]),
    );
  }

  // ── Preview ───────────────────────────────────────────────────────────────
  Widget _buildPreview() {
    return Container(
      height: 240,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D18),
        border: Border.all(color: const Color(0xFF1E1E2E)),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.hardEdge,
      child: _buildPreviewContent(),
    );
  }

  Widget _buildPreviewContent() {
    // Live camera feed
    if (_liveMode && _cameraReady && _cameraController != null) {
      return Stack(fit: StackFit.expand, children: [
        CameraPreview(_cameraController!),
        _scanOverlay(),
        if (_lastResult != null) _overlayBadges(),
      ]);
    }
    // Last captured / picked image
    if (_pickedImageBytes != null) {
      return Stack(fit: StackFit.expand, children: [
        Image.memory(_pickedImageBytes!, fit: BoxFit.cover),
        _scanOverlay(),
        if (_lastResult != null) _overlayBadges(),
      ]);
    }
    // Placeholder
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.camera_alt_outlined, color: const Color(0xFF333350), size: 48),
      const SizedBox(height: 12),
      Text('Press OPEN CAMERA to start',
          style: GoogleFonts.spaceMono(
              color: const Color(0xFF444460), fontSize: 11)),
      const SizedBox(height: 4),
      Text('or pick an image from gallery',
          style: GoogleFonts.spaceMono(
              color: const Color(0xFF333350), fontSize: 9)),
    ]);
  }

  Widget _scanOverlay() {
    final color = _lastResult == null
        ? const Color(0xFF333350)
        : (_lastResult!.isDirt
            ? const Color(0xFFFF4444)
            : const Color(0xFF00FF88));
    return CustomPaint(painter: _ScanPainter(color: color));
  }

  Widget _overlayBadges() {
    final isDirt = _lastResult!.isDirt;
    final color = isDirt ? const Color(0xFFFF4444) : const Color(0xFF00FF88);
    final label = isDirt ? 'DIRT' : 'SHADOW / CLEAR';
    final prob = (_lastResult!.dirtProbability * 100).toStringAsFixed(1);
    return Stack(children: [
      Positioned(
        top: 10, left: 10,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.75),
            border: Border.all(color: color, width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text('Perception: $label',
              style: GoogleFonts.spaceMono(
                  color: color, fontSize: 10, fontWeight: FontWeight.bold)),
        ),
      ),
      Positioned(
        top: 10, right: 10,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.75),
            border: Border.all(color: const Color(0xFF444460)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text('P(DIRT): $prob%',
              style: GoogleFonts.spaceMono(
                  color: const Color(0xFFCCCCEE), fontSize: 10)),
        ),
      ),
    ]);
  }

  // ── Buttons ───────────────────────────────────────────────────────────────

  /// Big green CAPTURE & ANALYSE button — shown only when camera is live
  Widget _bigCaptureButton() {
    return GestureDetector(
      onTap: _isProcessing ? null : _captureAndAnalyse,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF00FF88).withOpacity(0.12),
          border: Border.all(color: const Color(0xFF00FF88), width: 1.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.camera, color: Color(0xFF00FF88), size: 22),
          const SizedBox(width: 10),
          Text(
            _isProcessing ? 'ANALYSING...' : 'CAPTURE & ANALYSE',
            style: GoogleFonts.spaceMono(
              color: const Color(0xFF00FF88),
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
        ]),
      ),
    );
  }

  /// Big orange OPEN CAMERA button — shown when camera is NOT live
  Widget _bigCameraButton() {
    return GestureDetector(
      onTap: _startCamera,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFE67E22).withOpacity(0.12),
          border: Border.all(color: const Color(0xFFE67E22), width: 1.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.videocam_outlined, color: Color(0xFFE67E22), size: 22),
          const SizedBox(width: 10),
          Text(
            'OPEN CAMERA',
            style: GoogleFonts.spaceMono(
              color: const Color(0xFFE67E22),
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _smallBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          border: Border.all(color: color.withOpacity(0.4)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Text(label,
              style: GoogleFonts.spaceMono(
                  color: color, fontSize: 10,
                  fontWeight: FontWeight.bold, letterSpacing: 1)),
        ]),
      ),
    );
  }

  Widget _processingIndicator() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D18),
        border: Border.all(color: const Color(0xFF1E1E2E)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const SizedBox(
          width: 16, height: 16,
          child: CircularProgressIndicator(
              strokeWidth: 1.5, color: Color(0xFF00FF88)),
        ),
        const SizedBox(width: 12),
        Text('RUNNING HYBRID INFERENCE...',
            style: GoogleFonts.spaceMono(
                color: const Color(0xFF666680), fontSize: 10, letterSpacing: 1)),
      ]),
    );
  }

  // ── Tab bar ───────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    const tabs = [
      (Icons.image_search_outlined, 'DETECT'),
      (Icons.grid_4x4_outlined, 'HEATMAP'),
      (Icons.show_chart, 'CHART'),
    ];
    return Container(
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFF1E1E2E)))),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final sel = _selectedTab == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                color: sel ? const Color(0xFF12121A) : Colors.transparent,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(tabs[i].$1,
                      color: sel
                          ? const Color(0xFF00FF88)
                          : const Color(0xFF444460),
                      size: 19),
                  const SizedBox(height: 3),
                  Text(tabs[i].$2,
                      style: GoogleFonts.spaceMono(
                          fontSize: 9, letterSpacing: 1,
                          color: sel
                              ? const Color(0xFF00FF88)
                              : const Color(0xFF444460))),
                ]),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Scan frame painter ─────────────────────────────────────────────────────
class _ScanPainter extends CustomPainter {
  final Color color;
  _ScanPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withOpacity(0.7)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const cl = 22.0;
    const m = 30.0;
    final r = Rect.fromLTRB(m, m, size.width - m, size.height - m);
    canvas.drawLine(r.topLeft, r.topLeft.translate(cl, 0), p);
    canvas.drawLine(r.topLeft, r.topLeft.translate(0, cl), p);
    canvas.drawLine(r.topRight, r.topRight.translate(-cl, 0), p);
    canvas.drawLine(r.topRight, r.topRight.translate(0, cl), p);
    canvas.drawLine(r.bottomLeft, r.bottomLeft.translate(cl, 0), p);
    canvas.drawLine(r.bottomLeft, r.bottomLeft.translate(0, -cl), p);
    canvas.drawLine(r.bottomRight, r.bottomRight.translate(-cl, 0), p);
    canvas.drawLine(r.bottomRight, r.bottomRight.translate(0, -cl), p);
  }

  @override
  bool shouldRepaint(_ScanPainter o) => o.color != color;
}