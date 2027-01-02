/// Pure-Dart offline prosody helper that annotates English sentences with:
/// - **Sentence stress** (content words carrying primary communicative meaning)
/// - **Thought-group chunking pauses (`|`)** for natural breathing and rhythm.
class RhythmToken {
  final String text;
  final bool isStressed;
  final bool pauseAfter;

  const RhythmToken({
    required this.text,
    required this.isStressed,
    this.pauseAfter = false,
  });
}

const Set<String> _unstressedWords = {
  'a',
  'an',
  'the',
  'am',
  'is',
  'are',
  'was',
  'were',
  'be',
  'been',
  'being',
  'i',
  'you',
  'he',
  'she',
  'it',
  'we',
  'they',
  'me',
  'him',
  'her',
  'us',
  'them',
  'my',
  'your',
  'his',
  'its',
  'our',
  'their',
  'to',
  'of',
  'in',
  'on',
  'at',
  'for',
  'from',
  'with',
  'by',
  'as',
  'into',
  'about',
  'and',
  'or',
  'but',
  'so',
  'if',
  'that',
  'than',
  'there',
  'do',
  'does',
  'did',
  'have',
  'has',
  'had',
  'will',
  'would',
  'shall',
  'should',
  'can',
  'could',
  'may',
  'might',
  'must',
  "i'm",
  "you're",
  "he's",
  "she's",
  "it's",
  "we're",
  "they're",
  "i've",
  "you've",
  "we've",
  "they've",
  "i'll",
  "you'll",
  "he'll",
  "she'll",
  "we'll",
  "they'll",
  "i'd",
  "you'd",
  "he'd",
  "she'd",
  "we'd",
  "they'd",
};

const Set<String> _pauseBeforeConjunctions = {
  'and',
  'but',
  'or',
  'so',
  'because',
  'although',
  'though',
  'while',
  'when',
  'where',
  'if',
  'unless',
  'before',
  'after',
  'until',
  'which',
  'that',
};

/// Annotates [sentence] into stressed/unstressed tokens with natural `|` pause
/// markers between thought groups.
List<RhythmToken> analyzeSentenceRhythm(String sentence) {
  final words = sentence
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return const [];

  String cleanLower(String w) => w
      .toLowerCase()
      .replaceAll('\u2019', "'")
      .replaceAll('\u2018', "'")
      .replaceAll(RegExp(r"[^a-z0-9']"), '')
      .replaceAll(RegExp(r"^'+|'+$"), '');

  final stressedFlags = <bool>[];
  for (final w in words) {
    final cleaned = cleanLower(w);
    // Keep negative contractions ("don't", "can't", "won't") stressed!
    final lowerRaw = w.toLowerCase().replaceAll('\u2019', "'");
    final isNegative =
        lowerRaw.contains("n't") || cleaned == 'not' || cleaned == 'never' || cleaned == 'no';
    final isStressed =
        isNegative || (cleaned.isNotEmpty && !_unstressedWords.contains(cleaned));
    stressedFlags.add(isStressed);
  }

  final pauseAfterFlags = List<bool>.filled(words.length, false);
  var wordsSincePause = 0;

  for (var i = 0; i < words.length - 1; i++) {
    wordsSincePause++;
    final current = words[i];
    final nextClean = cleanLower(words[i + 1]);
    final remaining = words.length - 1 - i;

    if (RegExp(r'[,;:—–]$').hasMatch(current)) {
      pauseAfterFlags[i] = true;
      wordsSincePause = 0;
    } else if (wordsSincePause >= 3 &&
        remaining >= 2 &&
        _pauseBeforeConjunctions.contains(nextClean)) {
      pauseAfterFlags[i] = true;
      wordsSincePause = 0;
    } else if (wordsSincePause >= 6 && remaining >= 3 && stressedFlags[i]) {
      pauseAfterFlags[i] = true;
      wordsSincePause = 0;
    }
  }

  return [
    for (var i = 0; i < words.length; i++)
      RhythmToken(
        text: words[i],
        isStressed: stressedFlags[i],
        pauseAfter: pauseAfterFlags[i],
      ),
  ];
}

/// Formats an annotated rhythm string for quick plain-text / test inspection,
/// e.g. `"Could you **TELL** me | how to **GET** to the **STATION**?"`.
String formatRhythmPreview(String sentence) {
  final tokens = analyzeSentenceRhythm(sentence);
  final buf = StringBuffer();
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (i > 0) buf.write(' ');
    buf.write(t.isStressed ? t.text.toUpperCase() : t.text);
    if (t.pauseAfter) buf.write(' |');
  }
  return buf.toString();
}
