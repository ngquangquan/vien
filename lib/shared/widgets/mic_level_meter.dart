import 'package:flutter/material.dart';

/// Compact live 7-bar audio level meter driven by normalized `0.0..1.0` mic
/// amplitude / STT RMS readings from native audio hardware.
class MicLevelMeter extends StatelessWidget {
  final bool isActive;
  final double level;
  final Color color;
  final String? label;

  const MicLevelMeter({
    super.key,
    required this.isActive,
    required this.level,
    required this.color,
    this.label,
  });

  static const List<double> _barWeights = [0.42, 0.72, 0.94, 1.0, 0.88, 0.65, 0.38];

  @override
  Widget build(BuildContext context) {
    if (!isActive) return const SizedBox.shrink();
    final clamped = level.clamp(0.08, 1.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.graphic_eq_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (final weight in _barWeights)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 90),
                  width: 4,
                  height: (6 + 18 * clamped * weight).clamp(5.0, 24.0),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
          if (label != null) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
