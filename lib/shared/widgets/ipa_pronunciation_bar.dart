import 'package:flutter/material.dart';

import '../../core/database/app_database.dart';
import '../../core/tts/tts_service.dart';
import 'speak_button.dart';

/// Displays IPA phonetic transcriptions (UK / US) paired with matching
/// accent [SpeakButton]s so learners can compare spoken audio directly
/// against the IPA symbols.
class IpaPronunciationBar extends StatelessWidget {
  final String text;
  final List<Pronunciation> pronunciations;
  final WrapAlignment alignment;
  final double fontSize;
  final double iconSize;

  const IpaPronunciationBar({
    super.key,
    required this.text,
    required this.pronunciations,
    this.alignment = WrapAlignment.center,
    this.fontSize = 14,
    this.iconSize = 18,
  });

  List<Pronunciation> _validUniquePronunciations() {
    final seen = <String>{};
    final result = <Pronunciation>[];
    for (final p in pronunciations) {
      final ipa = p.ipa?.trim() ?? '';
      if (ipa.isEmpty) continue;
      final accentKey = p.accent.trim().toLowerCase();
      if (seen.add('$accentKey|$ipa')) {
        result.add(p);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final items = _validUniquePronunciations();
    if (items.isEmpty) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;

    return Wrap(
      alignment: alignment,
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: items.map((p) {
        final accentLower = p.accent.trim().toLowerCase();
        final isUk = accentLower == 'uk' || accentLower == 'gb';
        final accent = isUk ? TtsAccent.uk : TtsAccent.us;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                p.accent.trim().toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              p.ipa!.trim(),
              style: TextStyle(
                fontSize: fontSize,
                fontStyle: FontStyle.italic,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 2),
            SpeakButton(
              text: text,
              accent: accent,
              iconSize: iconSize,
              padding: const EdgeInsets.all(2),
              tooltip: 'Nghe giọng ${accent.label}',
            ),
          ],
        );
      }).toList(),
    );
  }
}
