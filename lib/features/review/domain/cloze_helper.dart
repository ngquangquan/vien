/// Result of masking a target word (or one of its inflections) inside a sentence.
class ClozeMaskResult {
  final String maskedSentence;

  /// Exact substring matched and replaced in the sentence (e.g. `"runs"` or
  /// `"went"`), so Cloze grading can accept both the base word and the
  /// grammatically inflected form that actually fits the blank.
  final String matchedForm;

  const ClozeMaskResult({
    required this.maskedSentence,
    required this.matchedForm,
  });
}

/// Masks [targetWord] or any of its [inflections] (including irregular forms
/// from the `inflections` table as well as regular suffixes) inside [sentence].
ClozeMaskResult? maskTargetWordDetail(
  String sentence,
  String targetWord, {
  List<String> inflections = const [],
}) {
  final cleanTarget = targetWord.trim();
  if (sentence.trim().isEmpty || cleanTarget.isEmpty) return null;

  // Try explicit irregular/stored inflections + base form (longest first so
  // e.g. "running" matches before "run").
  final explicitForms = <String>{
    cleanTarget,
    for (final form in inflections)
      if (form.trim().isNotEmpty) form.trim(),
  }.toList()..sort((a, b) => b.length.compareTo(a.length));

  final escapedExplicit = explicitForms.map(RegExp.escape).join('|');
  final escapedBase = RegExp.escape(cleanTarget);
  final pattern = RegExp(
    '\\b(?:$escapedExplicit|$escapedBase(?:s|es|ed|ing|d)?)\\b',
    caseSensitive: false,
  );
  final match = pattern.firstMatch(sentence);
  if (match == null) return null;

  return ClozeMaskResult(
    maskedSentence: sentence.replaceRange(match.start, match.end, '_____'),
    matchedForm: match.group(0)!,
  );
}

/// Convenience wrapper returning only the masked sentence string.
String? maskTargetWordInSentence(
  String sentence,
  String targetWord, {
  List<String> inflections = const [],
}) {
  return maskTargetWordDetail(
    sentence,
    targetWord,
    inflections: inflections,
  )?.maskedSentence;
}

String _normalizeTypedAnswer(String raw) {
  return raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'^[\.,!?;:"\x27()\[\]]+|[\.,!?;:"\x27()\[\]]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
}

bool isTypedAnswerCorrect(String userInput, String expected) {
  final actual = _normalizeTypedAnswer(userInput);
  final target = _normalizeTypedAnswer(expected);
  if (actual.isEmpty || target.isEmpty) return false;
  return actual == target;
}

enum TypedAnswerVerdict { exact, nearMiss, wrong }

/// Judges a typed answer against [expected] and any extra [acceptedForms]
/// (such as the inflected form masked in a Cloze sentence).
///
/// Tolerates a single Damerau–Levenshtein edit (1 insertion, deletion,
/// substitution, or adjacent-letter transposition like `recieve` vs `receive`)
/// on targets of 5+ characters, reporting [TypedAnswerVerdict.nearMiss].
TypedAnswerVerdict judgeTypedAnswer(
  String userInput,
  String expected, {
  List<String> acceptedForms = const [],
}) {
  final actual = _normalizeTypedAnswer(userInput);
  if (actual.isEmpty) return TypedAnswerVerdict.wrong;

  final targets = <String>[
    _normalizeTypedAnswer(expected),
    for (final form in acceptedForms) _normalizeTypedAnswer(form),
  ].where((t) => t.isNotEmpty).toSet();

  if (targets.isEmpty) return TypedAnswerVerdict.wrong;
  if (targets.contains(actual)) return TypedAnswerVerdict.exact;

  for (final target in targets) {
    if (target.length >= 5 && _damerauDistanceAtMostOne(actual, target)) {
      return TypedAnswerVerdict.nearMiss;
    }
  }
  return TypedAnswerVerdict.wrong;
}

/// True when [a] and [b] differ by at most 1 insertion, deletion, substitution,
/// or adjacent character transposition (OSA / restricted Damerau-Levenshtein <= 1).
bool _damerauDistanceAtMostOne(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;

  // Adjacent transposition check when lengths are equal: e.g. "recieve" vs "receive".
  if (a.length == b.length) {
    var firstDiff = -1;
    for (var k = 0; k < a.length; k++) {
      if (a[k] != b[k]) {
        firstDiff = k;
        break;
      }
    }
    if (firstDiff == -1) return true;
    // Check single substitution
    var restMatch = true;
    for (var k = firstDiff + 1; k < a.length; k++) {
      if (a[k] != b[k]) {
        restMatch = false;
        break;
      }
    }
    if (restMatch) return true;

    // Check single adjacent transposition at firstDiff & firstDiff + 1
    if (firstDiff + 1 < a.length &&
        a[firstDiff] == b[firstDiff + 1] &&
        a[firstDiff + 1] == b[firstDiff]) {
      for (var k = firstDiff + 2; k < a.length; k++) {
        if (a[k] != b[k]) return false;
      }
      return true;
    }
    return false;
  }

  // Insertion / deletion check (lengths differ by exactly 1).
  final shorter = a.length < b.length ? a : b;
  final longer = a.length < b.length ? b : a;
  var i = 0;
  var j = 0;
  var skipped = false;
  while (i < shorter.length && j < longer.length) {
    if (shorter[i] == longer[j]) {
      i++;
      j++;
    } else {
      if (skipped) return false;
      skipped = true;
      j++;
    }
  }
  return true;
}

/// Masked version of [expected] revealing its first [revealed] letters, e.g.
/// `r e _ _ _` for ("reach", 2). Spaces between words are kept.
String buildTypingHint(String expected, int revealed) {
  final words = expected.trim().split(RegExp(r'\s+'));
  var shown = 0;
  final parts = <String>[];
  for (final word in words) {
    final chars = <String>[];
    for (final ch in word.split('')) {
      chars.add(shown < revealed ? ch : '_');
      shown++;
    }
    parts.add(chars.join(' '));
  }
  return parts.join('   ');
}
