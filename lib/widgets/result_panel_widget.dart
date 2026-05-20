import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../inference_engine.dart';

class ResultPanelWidget extends StatelessWidget {
  final InferenceResult? result;
  const ResultPanelWidget({super.key, this.result});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        color: Color(0xFF0D0D18),
        border: Border(top: BorderSide(color: Color(0xFF1E1E2E))),
      ),
      child: result == null ? _buildEmpty() : _buildResult(result!),
    );
  }

  Widget _buildEmpty() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('INFERENCE ENGINE'),
        const SizedBox(height: 8),
        Text(
          'Point camera at a surface to begin analysis...',
          style: GoogleFonts.spaceMono(
            color: const Color(0xFF444460),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildResult(InferenceResult r) {
    final isDirt = r.isDirt;
    final dirtColor = const Color(0xFFFF4444);
    final cleanColor = const Color(0xFF00FF88);
    final activeColor = isDirt ? dirtColor : cleanColor;
    final probPct = (r.dirtProbability * 100).toStringAsFixed(1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Bayesian probability bar ─────────────────────────────────────────
        Row(
          children: [
            Text(
              'Bayesian Dirt Probability:',
              style: GoogleFonts.spaceMono(
                  color: const Color(0xFF888899), fontSize: 10),
            ),
            const SizedBox(width: 8),
            Text(
              '$probPct%',
              style: GoogleFonts.spaceMono(
                color: activeColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Progress bar
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: r.dirtProbability,
            minHeight: 6,
            backgroundColor: const Color(0xFF1E1E2E),
            valueColor: AlwaysStoppedAnimation<Color>(activeColor),
          ),
        ),
        const SizedBox(height: 10),

        // ── FOL Inference rows ───────────────────────────────────────────────
        _infoRow('Forward Chaining:', r.forwardChainAction,
            _actionColor(r.forwardChainAction)),
        const SizedBox(height: 4),
        _infoRow('Backward Chaining:', r.backwardChainGoal,
            _goalColor(r.backwardChainGoal)),
        const SizedBox(height: 4),

        // ── Features ─────────────────────────────────────────────────────────
        Row(
          children: [
            Expanded(
              child: _infoRow(
                'Brightness:',
                r.brightness.toStringAsFixed(3),
                const Color(0xFF3498DB),
              ),
            ),
            Expanded(
              child: _infoRow(
                'Texture:',
                r.texture.toStringAsFixed(3),
                const Color(0xFFE67E22),
              ),
            ),
          ],
        ),

        // ── NeedsAction FOL predicate ─────────────────────────────────────────
        if (r.needsAction) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
            decoration: BoxDecoration(
              color: dirtColor.withOpacity(0.12),
              border: Border.all(color: dirtColor.withOpacity(0.5)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: dirtColor, size: 16),
                const SizedBox(width: 8),
                Text(
                  'NeedsAction(x) — HIGH CONFIDENCE DIRT',
                  style: GoogleFonts.spaceMono(
                    color: dirtColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _sectionTitle(String t) => Text(
        t,
        style: GoogleFonts.spaceMono(
          color: const Color(0xFF00FF88),
          fontSize: 10,
          letterSpacing: 2,
          fontWeight: FontWeight.bold,
        ),
      );

  Widget _infoRow(String label, String value, Color valueColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: GoogleFonts.spaceMono(
                color: const Color(0xFF666680), fontSize: 10)),
        const SizedBox(width: 6),
        Text(value,
            style: GoogleFonts.spaceMono(
                color: valueColor,
                fontSize: 10,
                fontWeight: FontWeight.bold)),
      ],
    );
  }

  Color _actionColor(String action) {
    if (action.contains('CLEAN')) return const Color(0xFFFF4444);
    if (action.contains('INSPECT')) return const Color(0xFFF39C12);
    return const Color(0xFF00FF88);
  }

  Color _goalColor(String goal) {
    if (goal.contains('SATISFIED')) return const Color(0xFF00FF88);
    return const Color(0xFFF39C12);
  }
}