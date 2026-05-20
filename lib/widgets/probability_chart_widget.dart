import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../inference_engine.dart';

class ProbabilityChartWidget extends StatelessWidget {
  final HybridInferenceEngine engine;
  const ProbabilityChartWidget({super.key, required this.engine});

  @override
  Widget build(BuildContext context) {
    final history = engine.probabilityHistory;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BAYESIAN SHIFT — P(DIRT) OVER TIME',
            style: GoogleFonts.spaceMono(
              color: const Color(0xFF00FF88),
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Rolling window — last 30 observations',
            style: GoogleFonts.spaceMono(
              color: const Color(0xFF666680),
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: history.isEmpty
                ? Center(
                    child: Text(
                      'Awaiting observations...',
                      style: GoogleFonts.spaceMono(
                          color: const Color(0xFF444460), fontSize: 11),
                    ),
                  )
                : _buildChart(history),
          ),
          const SizedBox(height: 16),
          _buildLegend(),
          const SizedBox(height: 12),
          _buildStats(history),
        ],
      ),
    );
  }

  Widget _buildChart(List<double> history) {
    final spots = List.generate(
      history.length,
      (i) => FlSpot(i.toDouble(), history[i]),
    );

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (history.length - 1).toDouble().clamp(1, 29),
        minY: 0,
        maxY: 1,
        backgroundColor: const Color(0xFF0D0D18),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: 0.25,
          getDrawingHorizontalLine: (v) => FlLine(
            color: const Color(0xFF1E1E2E),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: const Color(0xFF1E1E2E)),
        ),
        // Threshold lines
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: 0.5378,
              color: const Color(0xFFF39C12),
              strokeWidth: 1.5,
              dashArray: [6, 4],
              label: HorizontalLineLabel(
                show: true,
                alignment: Alignment.topRight,
                labelResolver: (_) => 'threshold',
                style: GoogleFonts.spaceMono(
                    color: const Color(0xFFF39C12), fontSize: 8),
              ),
            ),
            HorizontalLine(
              y: 0.85,
              color: const Color(0xFFFF4444),
              strokeWidth: 1.5,
              dashArray: [6, 4],
              label: HorizontalLineLabel(
                show: true,
                alignment: Alignment.topRight,
                labelResolver: (_) => 'high-conf',
                style: GoogleFonts.spaceMono(
                    color: const Color(0xFFFF4444), fontSize: 8),
              ),
            ),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.3,
            color: const Color(0xFF00FF88),
            barWidth: 2,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                radius: 3,
                color: spot.y > 0.5378
                    ? const Color(0xFFFF4444)
                    : const Color(0xFF00FF88),
                strokeWidth: 0,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF00FF88).withOpacity(0.2),
                  const Color(0xFF00FF88).withOpacity(0.0),
                ],
              ),
            ),
          ),
        ],
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 0.25,
              reservedSize: 36,
              getTitlesWidget: (v, _) => Text(
                v.toStringAsFixed(2),
                style: GoogleFonts.spaceMono(
                    color: const Color(0xFF666680), fontSize: 8),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 5,
              getTitlesWidget: (v, _) => Text(
                v.toInt().toString(),
                style: GoogleFonts.spaceMono(
                    color: const Color(0xFF666680), fontSize: 8),
              ),
            ),
          ),
          topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
        ),
      ),
    );
  }

  Widget _buildLegend() {
    return Wrap(
      spacing: 16,
      children: [
        _legendItem(const Color(0xFF00FF88), 'P(DIRT) trace'),
        _legendItem(const Color(0xFFF39C12), 'Decision threshold (0.54)'),
        _legendItem(const Color(0xFFFF4444), 'High-confidence (0.85)'),
      ],
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 16, height: 2, color: color),
        const SizedBox(width: 6),
        Text(label,
            style: GoogleFonts.spaceMono(
                color: const Color(0xFF888899), fontSize: 9)),
      ],
    );
  }

  Widget _buildStats(List<double> history) {
    if (history.isEmpty) return const SizedBox();
    final mean = history.reduce((a, b) => a + b) / history.length;
    final dirtCount = history.where((v) => v > 0.5378).length;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _statChip('MEAN', mean.toStringAsFixed(3),
            const Color(0xFF888899)),
        _statChip('DIRT OBS', '$dirtCount/${history.length}',
            const Color(0xFFFF4444)),
        _statChip('CLEAN OBS',
            '${history.length - dirtCount}/${history.length}',
            const Color(0xFF00FF88)),
      ],
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Column(
      children: [
        Text(label,
            style: GoogleFonts.spaceMono(
                color: const Color(0xFF666680), fontSize: 8,
                letterSpacing: 1)),
        Text(value,
            style: GoogleFonts.spaceMono(
                color: color, fontSize: 11,
                fontWeight: FontWeight.bold)),
      ],
    );
  }
}