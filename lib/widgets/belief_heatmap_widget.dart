// import 'package:flutter/material.dart';
// import 'package:google_fonts/google_fonts.dart';
// import '../../inference_engine.dart';

// class BeliefHeatmapWidget extends StatelessWidget {
//   final HybridInferenceEngine engine;
//   const BeliefHeatmapWidget({super.key, required this.engine});

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.all(16),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // Header
//           Text(
//             'BAYESIAN BELIEF HEATMAP',
//             style: GoogleFonts.spaceMono(
//               color: const Color(0xFF00FF88),
//               fontSize: 11,
//               fontWeight: FontWeight.bold,
//               letterSpacing: 2,
//             ),
//           ),
//           const SizedBox(height: 4),
//           Text(
//             'P(Dirty | evidence) per grid cell',
//             style: GoogleFonts.spaceMono(
//               color: const Color(0xFF666680),
//               fontSize: 10,
//             ),
//           ),
//           const SizedBox(height: 16),

//           // Grid
//           Expanded(
//             child: _buildGrid(),
//           ),

//           // Legend
//           const SizedBox(height: 16),
//           _buildLegend(),

//           const SizedBox(height: 12),
//           // Bayesian update count
//           Text(
//             'Domain Shift Updates: ${engine.domainShift.updateCount}',
//             style: GoogleFonts.spaceMono(
//               color: const Color(0xFF888899),
//               fontSize: 10,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildGrid() {
//     return LayoutBuilder(
//       builder: (context, constraints) {
//         final cellW = constraints.maxWidth / 8;
//         final cellH = constraints.maxHeight / 6;

//         return CustomPaint(
//           painter: HeatmapPainter(beliefGrid: engine.beliefGrid),
//           child: SizedBox(
//             width: constraints.maxWidth,
//             height: constraints.maxHeight,
//             child: Stack(
//               children: [
//                 for (int r = 0; r < 6; r++)
//                   for (int c = 0; c < 8; c++)
//                     Positioned(
//                       left: c * cellW,
//                       top: r * cellH,
//                       width: cellW,
//                       height: cellH,
//                       child: Center(
//                         child: Text(
//                           engine.beliefGrid[r][c].belief.toStringAsFixed(2),
//                           style: GoogleFonts.spaceMono(
//                             fontSize: 8,
//                             fontWeight: FontWeight.bold,
//                             color: engine.beliefGrid[r][c].belief > 0.5
//                                 ? Colors.white
//                                 : Colors.black,
//                           ),
//                         ),
//                       ),
//                     ),
//               ],
//             ),
//           ),
//         );
//       },
//     );
//   }

//   Widget _buildLegend() {
//     return Row(
//       children: [
//         Text('LOW P(Dirty)',
//             style: GoogleFonts.spaceMono(
//                 color: const Color(0xFF2ECC71), fontSize: 9)),
//         Expanded(
//           child: Container(
//             height: 12,
//             margin: const EdgeInsets.symmetric(horizontal: 8),
//             decoration: BoxDecoration(
//               borderRadius: BorderRadius.circular(3),
//               gradient: const LinearGradient(
//                 colors: [
//                   Color(0xFF2ECC71),
//                   Color(0xFFF1C40F),
//                   Color(0xFFE74C3C),
//                 ],
//               ),
//             ),
//           ),
//         ),
//         Text('HIGH P(Dirty)',
//             style: GoogleFonts.spaceMono(
//                 color: const Color(0xFFE74C3C), fontSize: 9)),
//       ],
//     );
//   }
// }

// class HeatmapPainter extends CustomPainter {
//   final List<List<BayesianBeliefCell>> beliefGrid;
//   HeatmapPainter({required this.beliefGrid});

//   @override
//   void paint(Canvas canvas, Size size) {
//     final rows = beliefGrid.length;
//     final cols = beliefGrid[0].length;
//     final cellW = size.width / cols;
//     final cellH = size.height / rows;

//     for (int r = 0; r < rows; r++) {
//       for (int c = 0; c < cols; c++) {
//         final belief = beliefGrid[r][c].belief;
//         final color = _beliefToColor(belief);
//         final paint = Paint()..color = color;
//         canvas.drawRect(
//           Rect.fromLTWH(c * cellW, r * cellH, cellW - 1, cellH - 1),
//           paint,
//         );
//       }
//     }
//   }

//   Color _beliefToColor(double v) {
//     // Green (0) → Yellow (0.5) → Red (1)
//     if (v < 0.5) {
//       return Color.lerp(
//         const Color(0xFF2ECC71),
//         const Color(0xFFF1C40F),
//         v * 2,
//       )!;
//     } else {
//       return Color.lerp(
//         const Color(0xFFF1C40F),
//         const Color(0xFFE74C3C),
//         (v - 0.5) * 2,
//       )!;
//     }
//   }

//   @override
//   bool shouldRepaint(HeatmapPainter old) => true;
// }