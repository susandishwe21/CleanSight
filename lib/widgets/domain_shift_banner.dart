import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class DomainShiftBanner extends StatelessWidget {
  final VoidCallback onDismiss;
  const DomainShiftBanner({super.key, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: const Color(0xFF2D1A00),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Color(0xFFF39C12), size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '⚠  DOMAIN SHIFT DETECTED',
                  style: GoogleFonts.spaceMono(
                    color: const Color(0xFFF39C12),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  'Model confidence dropped below threshold.\nInductive update recommended.',
                  style: GoogleFonts.spaceMono(
                    color: const Color(0xFFBB8800),
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onDismiss,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFF39C12)),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                'ADAPT',
                style: GoogleFonts.spaceMono(
                  color: const Color(0xFFF39C12),
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}