import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../features/speaking/domain/sentence_rhythm_helper.dart';

/// Renders an English sentence with visual sentence stress (bold content words,
/// softer function words) and colored `|` thought-group chunking pauses.
class RhythmSentenceText extends StatelessWidget {
  final String sentence;
  final String? highlightWord;
  final double fontSize;
  final TextAlign textAlign;

  const RhythmSentenceText({
    super.key,
    required this.sentence,
    this.highlightWord,
    this.fontSize = 18,
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = analyzeSentenceRhythm(sentence);
    final targetLower = highlightWord?.trim().toLowerCase();

    final spans = <InlineSpan>[];
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (i > 0) spans.add(const TextSpan(text: ' '));

      final cleanWord = t.text
          .toLowerCase()
          .replaceAll(RegExp(r"[^a-z0-9']"), '');
      final isTarget =
          targetLower != null &&
          targetLower.isNotEmpty &&
          (cleanWord == targetLower || cleanWord.startsWith(targetLower));

      spans.add(
        TextSpan(
          text: t.text,
          style: TextStyle(
            fontSize: t.isStressed ? fontSize : fontSize * 0.92,
            fontWeight: t.isStressed ? FontWeight.w800 : FontWeight.w400,
            color: isTarget
                ? AppTheme.primaryColor
                : (t.isStressed ? cs.onSurface : cs.onSurfaceVariant),
            decoration: isTarget ? TextDecoration.underline : null,
          ),
        ),
      );

      if (t.pauseAfter) {
        spans.add(
          TextSpan(
            text: '  | ',
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              color: AppTheme.amberColor,
            ),
          ),
        );
      }
    }

    return Text.rich(
      TextSpan(style: const TextStyle(height: 1.5), children: spans),
      textAlign: textAlign,
    );
  }
}
