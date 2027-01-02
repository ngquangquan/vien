class WordMatchToken {
  final String displayWord;
  final bool matched;
  final bool isContentWord;

  const WordMatchToken({
    required this.displayWord,
    required this.matched,
    this.isContentWord = true,
  });
}

class SpeechEvaluation {
  final List<WordMatchToken> tokens;
  final double accuracy;
  final int matchedCount;
  final int totalCount;
  final double contentWordAccuracy;
  final int matchedContentCount;
  final int totalContentCount;
  final String matchedTarget;
  final bool keywordsSatisfied;

  const SpeechEvaluation({
    required this.tokens,
    required this.accuracy,
    required this.matchedCount,
    required this.totalCount,
    double? contentWordAccuracy,
    int? matchedContentCount,
    int? totalContentCount,
    this.matchedTarget = '',
    this.keywordsSatisfied = true,
  }) : contentWordAccuracy = contentWordAccuracy ?? accuracy,
       matchedContentCount = matchedContentCount ?? matchedCount,
       totalContentCount = totalContentCount ?? totalCount;

  List<String> get missedWords => [
    for (final t in tokens)
      if (!t.matched) t.displayWord,
  ];

  List<String> get missedContentWords => [
    for (final t in tokens)
      if (!t.matched && t.isContentWord) t.displayWord,
  ];

  /// Communicative pass: either overall word match is solid, or the learner
  /// conveyed the core content words and required keywords even if filler /
  /// function words varied.
  bool get isCommunicativePass =>
      accuracy >= 0.72 ||
      (totalContentCount > 0 &&
          contentWordAccuracy >= 0.75 &&
          keywordsSatisfied);
}

const Set<String> _functionWords = {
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
  'and',
  'or',
  'but',
  'so',
  'if',
  'that',
  'this',
  'these',
  'those',
  'there',
  'here',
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
  'just',
  'very',
  'really',
  'please',
  'oh',
  'um',
  'uh',
  'well',
  'okay',
  'ok',
};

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
  "there're": ['there', 'are'],
  "it's": ['it', 'is'],
  "he's": ['he', 'is'],
  "she's": ['she', 'is'],
  "that's": ['that', 'is'],
  "there's": ['there', 'is'],
  "what's": ['what', 'is'],
  "who's": ['who', 'is'],
  "where's": ['where', 'is'],
  "when's": ['when', 'is'],
  "how's": ['how', 'is'],
  "why's": ['why', 'is'],
  "here's": ['here', 'is'],
  "i've": ['i', 'have'],
  "you've": ['you', 'have'],
  "we've": ['we', 'have'],
  "they've": ['they', 'have'],
  "could've": ['could', 'have'],
  "would've": ['would', 'have'],
  "should've": ['should', 'have'],
  "might've": ['might', 'have'],
  "must've": ['must', 'have'],
  "i'll": ['i', 'will'],
  "you'll": ['you', 'will'],
  "he'll": ['he', 'will'],
  "she'll": ['she', 'will'],
  "it'll": ['it', 'will'],
  "we'll": ['we', 'will'],
  "they'll": ['they', 'will'],
  "that'll": ['that', 'will'],
  "i'd": ['i', 'would'],
  "you'd": ['you', 'would'],
  "he'd": ['he', 'would'],
  "she'd": ['she', 'would'],
  "we'd": ['we', 'would'],
  "they'd": ['they', 'would'],
  "let's": ['let', 'us'],
  'wanna': ['want', 'to'],
  'gonna': ['going', 'to'],
  'gotta': ['got', 'to'],
  'kinda': ['kind', 'of'],
  'sorta': ['sort', 'of'],
};

const List<String> _onesWords = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
  'seventeen',
  'eighteen',
  'nineteen',
];

const Map<int, String> _tensWords = {
  2: 'twenty',
  3: 'thirty',
  4: 'forty',
  5: 'fifty',
  6: 'sixty',
  7: 'seventy',
  8: 'eighty',
  9: 'ninety',
};

List<String>? _intToWords(int n) {
  if (n < 0 || n > 999) return null;
  if (n < 20) return [_onesWords[n]];
  if (n < 100) {
    final t = _tensWords[n ~/ 10]!;
    final rem = n % 10;
    return rem == 0 ? [t] : [t, _onesWords[rem]];
  }
  final h = n ~/ 100;
  final rem = n % 100;
  if (rem == 0) {
    return [_onesWords[h], 'hundred'];
  }
  return [_onesWords[h], 'hundred', ...?_intToWords(rem)];
}

List<String> _expandNumberOrTime(String token) {
  // Time format like "6:30" or "9:00"
  final timeMatch = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(token);
  if (timeMatch != null) {
    final hour = int.tryParse(timeMatch.group(1)!);
    final min = int.tryParse(timeMatch.group(2)!);
    if (hour != null && min != null && hour >= 0 && hour <= 23 && min < 60) {
      final out = <String>[...?_intToWords(hour)];
      if (min > 0) {
        if (min < 10) out.add('oh');
        out.addAll(_intToWords(min) ?? const []);
      }
      return out;
    }
  }

  // Plain integer 0..999
  final intVal = int.tryParse(token);
  if (intVal != null) {
    final words = _intToWords(intVal);
    if (words != null) return words;
  }

  return [token];
}

List<String> _expandToNormalizedWords(String text) {
  var pre = text
      .toLowerCase()
      .replaceAll('\u2019', "'")
      .replaceAll('\u2018', "'")
      .replaceAll('p.m.', 'pm')
      .replaceAll('a.m.', 'am')
      .replaceAll('p.m', 'pm')
      .replaceAll('a.m', 'am');

  // Currency "$6.50" -> "6 dollars 50" / "$10" -> "10 dollars"
  pre = pre.replaceAllMapped(RegExp(r'\$(\d+)(?:\.(\d{2}))?'), (m) {
    final dollars = m.group(1)!;
    final cents = m.group(2);
    if (cents != null && cents != '00') {
      return '$dollars dollars $cents';
    }
    return '$dollars dollars';
  });

  // Preserve colon inside digits (e.g. 6:30), strip other punctuation
  final cleaned = pre
      .replaceAll(RegExp(r"(?<!\d):|:(?!\d)"), ' ')
      .replaceAll(RegExp(r"[^a-z0-9':\s]"), ' ')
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
      if (clean.isEmpty) continue;
      expanded.addAll(_expandNumberOrTime(clean));
    }
  }
  return expanded;
}

List<String> _collapseCanNot(List<String> words) {
  final out = <String>[];
  for (var i = 0; i < words.length; i++) {
    if (i + 1 < words.length && words[i] == 'can' && words[i + 1] == 'not') {
      out.add('cannot');
      i++;
    } else {
      out.add(words[i]);
    }
  }
  return out;
}

List<String> _normalizeDisplayToken(String token) {
  return _collapseCanNot(_expandToNormalizedWords(token));
}

bool _isContentToken(List<String> normalizedParts) {
  if (normalizedParts.isEmpty) return false;
  return normalizedParts.any((w) => !_functionWords.contains(w));
}

SpeechEvaluation _evaluateSingle({
  required String expectedSentence,
  required List<String> spokenWords,
  required List<String> requiredKeywords,
}) {
  final rawExpectedTokens = expectedSentence
      .trim()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();

  if (rawExpectedTokens.isEmpty) {
    return SpeechEvaluation(
      tokens: const [],
      accuracy: 0.0,
      matchedCount: 0,
      totalCount: 0,
      matchedTarget: expectedSentence,
    );
  }

  // Flatten expected words while tracking which display token owns each unit.
  final expectedUnits = <String>[];
  final tokenUnitRanges = <(int start, int end, bool isContent)>[];
  for (final displayToken in rawExpectedTokens) {
    final parts = _normalizeDisplayToken(displayToken);
    final start = expectedUnits.length;
    expectedUnits.addAll(parts);
    final end = expectedUnits.length;
    tokenUnitRanges.add((start, end, _isContentToken(parts)));
  }

  // True LCS via Dynamic Programming to prevent forward-cursor drift when
  // speakers repeat words or omit multi-word spans.
  final n = expectedUnits.length;
  final m = spokenWords.length;
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (expectedUnits[i] == spokenWords[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        final down = dp[i + 1][j];
        final right = dp[i][j + 1];
        dp[i][j] = down >= right ? down : right;
      }
    }
  }

  final matchedUnits = List<bool>.filled(n, false);
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (expectedUnits[i] == spokenWords[j]) {
      matchedUnits[i] = true;
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }

  var matchedCount = 0;
  var matchedContentCount = 0;
  var totalContentCount = 0;
  final tokens = <WordMatchToken>[];

  for (var tIdx = 0; tIdx < rawExpectedTokens.length; tIdx++) {
    final displayToken = rawExpectedTokens[tIdx];
    final (start, end, isContent) = tokenUnitRanges[tIdx];
    var matched = true;
    for (var u = start; u < end; u++) {
      if (!matchedUnits[u]) {
        matched = false;
        break;
      }
    }
    if (matched) matchedCount++;
    if (isContent) {
      totalContentCount++;
      if (matched) matchedContentCount++;
    }
    tokens.add(
      WordMatchToken(
        displayWord: displayToken,
        matched: matched,
        isContentWord: isContent,
      ),
    );
  }

  var keywordsSatisfied = true;
  if (requiredKeywords.isNotEmpty) {
    final spokenSet = spokenWords.toSet();
    for (final kw in requiredKeywords) {
      final kwWords = _collapseCanNot(_expandToNormalizedWords(kw));
      if (kwWords.isEmpty) continue;
      if (!kwWords.every(spokenSet.contains)) {
        keywordsSatisfied = false;
        break;
      }
    }
  }

  final total = rawExpectedTokens.length;
  final accuracy = total == 0 ? 0.0 : matchedCount / total;
  final contentAccuracy = totalContentCount == 0
      ? accuracy
      : matchedContentCount / totalContentCount;

  return SpeechEvaluation(
    tokens: tokens,
    accuracy: accuracy,
    matchedCount: matchedCount,
    totalCount: total,
    contentWordAccuracy: contentAccuracy,
    matchedContentCount: matchedContentCount,
    totalContentCount: totalContentCount,
    matchedTarget: expectedSentence,
    keywordsSatisfied: keywordsSatisfied,
  );
}

/// Evaluates spoken or typed English text against [expectedSentence] (and
/// optional [alternatives]) using LCS alignment, contraction & number
/// normalization, and content-word scoring.
SpeechEvaluation evaluateSpeech({
  required String expectedSentence,
  required String spokenText,
  List<String> alternatives = const [],
  List<String> requiredKeywords = const [],
}) {
  final spokenWords = _collapseCanNot(_expandToNormalizedWords(spokenText));
  var best = _evaluateSingle(
    expectedSentence: expectedSentence,
    spokenWords: spokenWords,
    requiredKeywords: requiredKeywords,
  );

  if (alternatives.isEmpty) return best;

  double scoreOf(SpeechEvaluation e) =>
      e.accuracy * 0.65 + e.contentWordAccuracy * 0.35;

  var bestScore = scoreOf(best);
  for (final alt in alternatives) {
    if (alt.trim().isEmpty) continue;
    final candidate = _evaluateSingle(
      expectedSentence: alt,
      spokenWords: spokenWords,
      requiredKeywords: requiredKeywords,
    );
    final score = scoreOf(candidate);
    if (score > bestScore) {
      best = candidate;
      bestScore = score;
    }
  }

  return best;
}

/// Extracts key content words from a sentence (useful as semi-guided hints in
/// roleplay when explicit keywords aren't authored in JSON).
List<String> extractContentKeywords(String sentence, {int maxCount = 5}) {
  final raw = sentence
      .trim()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty);
  final seen = <String>{};
  final result = <String>[];
  for (final tok in raw) {
    final clean = tok.replaceAll(RegExp(r"^[^A-Za-z0-9']+|[^A-Za-z0-9']+$"), '');
    if (clean.isEmpty) continue;
    final norm = _normalizeDisplayToken(clean);
    if (!_isContentToken(norm)) continue;
    final key = clean.toLowerCase();
    if (seen.add(key)) {
      result.add(clean);
      if (result.length >= maxCount) break;
    }
  }
  return result;
}
