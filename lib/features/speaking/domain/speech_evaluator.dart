class WordMatchToken {
  final String displayWord;
  final bool matched;

  const WordMatchToken({required this.displayWord, required this.matched});
}

class SpeechEvaluation {
  final List<WordMatchToken> tokens;
  final double accuracy;
  final int matchedCount;
  final int totalCount;

  const SpeechEvaluation({
    required this.tokens,
    required this.accuracy,
    required this.matchedCount,
    required this.totalCount,
  });

  List<String> get missedWords => [
    for (final t in tokens)
      if (!t.matched) t.displayWord,
  ];
}

const Map<String, List<String>> _contractionExpansions = {
  "don't": ['do', 'not'],
  "doesn't": ['does', 'not'],
  "didn't": ['did', 'not'],
  "can't": ['cannot'],
  "won't": ['will', 'not'],
  "isn't": ['is', 'not'],
  "aren't": ['are', 'not'],
  "wasn't": ['was', 'not'],
  "weren't": ['were', 'not'],
  "haven't": ['have', 'not'],
  "hasn't": ['has', 'not'],
  "hadn't": ['had', 'not'],
  "wouldn't": ['would', 'not'],
  "couldn't": ['could', 'not'],
  "shouldn't": ['should', 'not'],
  "mustn't": ['must', 'not'],
  "i'm": ['i', 'am'],
  "you're": ['you', 'are'],
  "they're": ['they', 'are'],
  "we're": ['we', 'are'],
  "it's": ['it', 'is'],
  "that's": ['that', 'is'],
  "there's": ['there', 'is'],
  "i've": ['i', 'have'],
  "you've": ['you', 'have'],
  "we've": ['we', 'have'],
  "they've": ['they', 'have'],
  "i'll": ['i', 'will'],
  "you'll": ['you', 'will'],
  "he'll": ['he', 'will'],
  "she'll": ['she', 'will'],
  "we'll": ['we', 'will'],
  "they'll": ['they', 'will'],
  "let's": ['let', 'us'],
};

const Map<String, String> _numberWordMap = {
  '0': 'zero',
  '1': 'one',
  '2': 'two',
  '3': 'three',
  '4': 'four',
  '5': 'five',
  '6': 'six',
  '7': 'seven',
  '8': 'eight',
  '9': 'nine',
  '10': 'ten',
  '11': 'eleven',
  '12': 'twelve',
  '13': 'thirteen',
  '14': 'fourteen',
  '15': 'fifteen',
  '16': 'sixteen',
  '17': 'seventeen',
  '18': 'eighteen',
  '19': 'nineteen',
  '20': 'twenty',
  '30': 'thirty',
  '40': 'forty',
  '50': 'fifty',
  '100': 'hundred',
};

List<String> _expandToNormalizedWords(String text) {
  final cleaned = text
      .toLowerCase()
      .replaceAll('\u2019', "'")
      .replaceAll('\u2018', "'")
      .replaceAll('p.m.', 'pm')
      .replaceAll('a.m.', 'am')
      .replaceAll('p.m', 'pm')
      .replaceAll('a.m', 'am')
      .replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ')
      .trim();
  if (cleaned.isEmpty) return const [];

  final rawWords = cleaned.split(RegExp(r'\s+'));
  final expanded = <String>[];
  for (final w in rawWords) {
    final normalized = w.replaceAll(RegExp(r"^'+|'+$"), '');
    if (normalized.isEmpty) continue;
    final expansion = _contractionExpansions[normalized];
    if (expansion != null) {
      expanded.addAll(expansion);
    } else if (normalized == 'cannot') {
      expanded.add('cannot');
    } else {
      final clean = normalized.replaceAll("'", '');
      expanded.add(_numberWordMap[clean] ?? clean);
    }
  }
  return expanded;
}

List<String> _normalizeDisplayToken(String token) {
  final words = _expandToNormalizedWords(token);
  // Treat "cannot" and "can not" equivalently by allowing single-token check.
  if (words.length == 2 && words[0] == 'can' && words[1] == 'not') {
    return const ['cannot'];
  }
  return words;
}

SpeechEvaluation evaluateSpeech({
  required String expectedSentence,
  required String spokenText,
}) {
  final rawExpectedTokens = expectedSentence
      .trim()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();

  if (rawExpectedTokens.isEmpty) {
    return const SpeechEvaluation(
      tokens: [],
      accuracy: 0.0,
      matchedCount: 0,
      totalCount: 0,
    );
  }

  final rawSpoken = _expandToNormalizedWords(spokenText);
  // Normalize "can not" -> "cannot" in spoken stream too
  final spokenWords = <String>[];
  for (var i = 0; i < rawSpoken.length; i++) {
    if (i + 1 < rawSpoken.length &&
        rawSpoken[i] == 'can' &&
        rawSpoken[i + 1] == 'not') {
      spokenWords.add('cannot');
      i++;
    } else {
      spokenWords.add(rawSpoken[i]);
    }
  }

  var spokenCursor = 0;
  var matchedCount = 0;
  final tokens = <WordMatchToken>[];

  for (final displayToken in rawExpectedTokens) {
    final targetParts = _normalizeDisplayToken(displayToken);
    if (targetParts.isEmpty) {
      tokens.add(WordMatchToken(displayWord: displayToken, matched: true));
      matchedCount++;
      continue;
    }

    var matched = false;
    final searchEnd = (spokenCursor + 4 + targetParts.length).clamp(
      0,
      spokenWords.length,
    );

    for (
      var start = spokenCursor;
      start <= searchEnd - targetParts.length;
      start++
    ) {
      var allMatch = true;
      for (var k = 0; k < targetParts.length; k++) {
        if (spokenWords[start + k] != targetParts[k]) {
          allMatch = false;
          break;
        }
      }
      if (allMatch) {
        matched = true;
        spokenCursor = start + targetParts.length;
        break;
      }
    }

    if (matched) matchedCount++;
    tokens.add(WordMatchToken(displayWord: displayToken, matched: matched));
  }

  final total = rawExpectedTokens.length;
  return SpeechEvaluation(
    tokens: tokens,
    accuracy: total == 0 ? 0.0 : matchedCount / total,
    matchedCount: matchedCount,
    totalCount: total,
  );
}
