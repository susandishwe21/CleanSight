import 'dart:math';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

// ─────────────────────────────────────────────────────────────────────────────
// DATA CLASSES
// ─────────────────────────────────────────────────────────────────────────────

class AgentFeatures {
  final double brightness;
  final double texture;
  AgentFeatures(this.brightness, this.texture);
}

enum Perception { dirt, shadowOrClear }

class InferenceResult {
  final double dirtProbability;       // Bayesian P(DIRT)
  final Perception perception;        // FOL: Dirty(x) or Clean(x)
  final bool needsAction;             // FOL: NeedsAction(x)
  final String forwardChainAction;    // Forward chaining result
  final String backwardChainGoal;     // Backward chaining result
  final double brightness;
  final double texture;
  final DateTime timestamp;

  InferenceResult({
    required this.dirtProbability,
    required this.perception,
    required this.needsAction,
    required this.forwardChainAction,
    required this.backwardChainGoal,
    required this.brightness,
    required this.texture,
  }) : timestamp = DateTime.now();

  bool get isDirt => perception == Perception.dirt;
}

// ─────────────────────────────────────────────────────────────────────────────
// FEATURE EXTRACTOR
// Same pipeline as Python training code:
//   brightness = mean(grayscale_patch) / 255.0
//   texture    = clip(mean(|pixel_diff|) / 50.0, 0, 1)
// ─────────────────────────────────────────────────────────────────────────────

class FeatureExtractor {
  static AgentFeatures extract(img.Image image) {
    // Convert to grayscale
    final gray = img.grayscale(image);
    final pixels = <int>[];

    for (int y = 0; y < gray.height; y++) {
      for (int x = 0; x < gray.width; x++) {
        final pixel = gray.getPixel(x, y);
        pixels.add(pixel.r.toInt());
      }
    }

    // Brightness: mean / 255
    final brightness = pixels.reduce((a, b) => a + b) / pixels.length / 255.0;

    // Texture: mean of absolute pixel differences
    double diffSum = 0;
    for (int i = 0; i < pixels.length - 1; i++) {
      diffSum += (pixels[i + 1] - pixels[i]).abs();
    }
    final meanDiff = diffSum / (pixels.length - 1);
    final texture = (meanDiff / 50.0).clamp(0.0, 1.0);

    return AgentFeatures(brightness, texture);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FOL REASONING ENGINE
// Predicates:
//   Dirty(x)       ← P(DIRT|x) > threshold
//   HighConf(x)    ← P(DIRT|x) > 0.85
//   NeedsAction(x) ← Dirty(x) ∧ HighConf(x)
//   GoalSatisfied  ← ∀x ¬Dirty(x)
// ─────────────────────────────────────────────────────────────────────────────

class FOLReasoningEngine {
  final double threshold;
  final double highConfThreshold;
  final List<bool> roomDirtyFlags = [];

  FOLReasoningEngine({
    this.threshold = 0.5378,        // GA-optimised threshold
    this.highConfThreshold = 0.85,
  });

  bool predicateDirty(double p) => p > threshold;
  bool predicateHighConf(double p) => p > highConfThreshold;
  bool predicateNeedsAction(double p) =>
      predicateDirty(p) && predicateHighConf(p);

  String forwardChain(double p) {
    if (predicateNeedsAction(p)) return 'TRIGGER: CLEAN';
    if (predicateDirty(p)) return 'TRIGGER: INSPECT';
    return 'TRIGGER: MOVE FWD';
  }

  String backwardChain() {
    if (roomDirtyFlags.any((f) => f)) return 'GOAL ONGOING: SEARCH';
    return 'GOAL SATISFIED: CLEAN';
  }

  void recordObservation(bool isDirty) {
    roomDirtyFlags.add(isDirty);
    if (roomDirtyFlags.length > 20) roomDirtyFlags.removeAt(0); // rolling window
  }

  void reset() => roomDirtyFlags.clear();
}

// ─────────────────────────────────────────────────────────────────────────────
// BAYESIAN BELIEF SYSTEM
// Per-cell posterior: P(D|e) updated with each observation
// ─────────────────────────────────────────────────────────────────────────────

class BayesianBeliefCell {
  double belief;
  BayesianBeliefCell({this.belief = 0.35});

  void update(double likelihoodDirty) {
    final likelihoodClean = 1.0 - likelihoodDirty;
    final numerator = likelihoodDirty * belief;
    final denominator = numerator + likelihoodClean * (1.0 - belief);
    belief = (numerator / (denominator + 1e-10)).clamp(0.01, 0.99);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DOMAIN SHIFT DETECTOR
// ─────────────────────────────────────────────────────────────────────────────

class DomainShiftDetector {
  static const double shiftThreshold = 0.62;
  static const int patience = 3;

  final List<double> confidenceLog = [];
  int _lowConfStreak = 0;
  bool shiftDetected = false;
  int updateCount = 0;

  /// Returns true when domain shift is declared
  bool observe(double confidence) {
    confidenceLog.add(confidence);
    if (confidence < shiftThreshold) {
      _lowConfStreak++;
    } else {
      _lowConfStreak = 0;
    }
    if (_lowConfStreak >= patience && !shiftDetected) {
      shiftDetected = true;
      return true;
    }
    return false;
  }

  void acknowledge() {
    shiftDetected = false;
    _lowConfStreak = 0;
    updateCount++;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN INFERENCE ENGINE
// Loads TFLite model, runs full hybrid pipeline
// ─────────────────────────────────────────────────────────────────────────────

class HybridInferenceEngine {
  Interpreter? _interpreter;
  bool _isLoaded = false;

  // GA-optimised feature weights from Python training
  static const double wBrightness = 0.8882;
  static const double wTexture = 1.0795;

  final FOLReasoningEngine fol = FOLReasoningEngine();
  final DomainShiftDetector domainShift = DomainShiftDetector();

  // 6×8 Bayesian belief grid
  final List<List<BayesianBeliefCell>> beliefGrid = List.generate(
    6, (_) => List.generate(8, (_) => BayesianBeliefCell()),
  );

  // History for probability chart
  final List<double> probabilityHistory = [];
  static const int maxHistory = 30;

  bool get isLoaded => _isLoaded;

  Future<void> loadModel() async {
    try {
      _interpreter = await Interpreter.fromAsset('assets/model.tflite');
      _isLoaded = true;
    } catch (e) {
      debugPrint('Failed to load TFLite model: $e');
      _isLoaded = false;
    }
  }

  Future<InferenceResult?> runInference(img.Image image) async {
    if (!_isLoaded || _interpreter == null) return null;

    try {
      // 1. Extract features
      final features = FeatureExtractor.extract(image);

      // 2. Apply GA-optimised weights
      final weightedBrightness = features.brightness * wBrightness;
      final weightedTexture = features.texture * wTexture;

      // 3. TFLite inference
      final input = [
        [weightedBrightness.toDouble(), weightedTexture.toDouble()]
      ];
      final output = List.generate(1, (_) => List.filled(2, 0.0));
      _interpreter!.run(input, output);

      // 4. Bayesian probability
      final dirtProb = output[0][0]; // P(DIRT)
      final maxConf = output[0].reduce(max);

      // 5. FOL reasoning
      final isDirty = fol.predicateDirty(dirtProb);
      final needsAction = fol.predicateNeedsAction(dirtProb);
      final fc = fol.forwardChain(dirtProb);
      fol.recordObservation(isDirty);
      final bc = fol.backwardChain();

      // 6. Update Bayesian belief grid (current cell = center)
      beliefGrid[2][3].update(dirtProb);

      // 7. Domain shift detection
      domainShift.observe(maxConf);

      // 8. Record history
      probabilityHistory.add(dirtProb);
      if (probabilityHistory.length > maxHistory) {
        probabilityHistory.removeAt(0);
      }

      return InferenceResult(
        dirtProbability: dirtProb,
        perception: isDirty ? Perception.dirt : Perception.shadowOrClear,
        needsAction: needsAction,
        forwardChainAction: fc,
        backwardChainGoal: bc,
        brightness: features.brightness,
        texture: features.texture,
      );
    } catch (e) {
      debugPrint('Inference error: $e');
      return null;
    }
  }

  void dispose() {
    _interpreter?.close();
  }
}

// ignore: avoid_print
void debugPrint(String message) {
  // ignore_for_file: avoid_print
  print(message);
}