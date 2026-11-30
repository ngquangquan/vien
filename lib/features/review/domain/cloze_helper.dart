/// Helpers for active-recall exercises (cloze masking and typed-answer checks).
String? maskTargetWordInSentence(String sentence, String targetWord) {
  final cleanTarget = targetWord.trim();
  if (sentence.trim().isEmpty || cleanTarget.isEmpty) return null;

  final escaped = RegExp.escape(cleanTarget);
  final pattern = RegExp(
    '\\b$escaped(?:s|es|ed|ing|d)?\\b',
    caseSensitive: false,
  );
  final match = pattern.firstMatch(sentence);
  if (match == null) return null;

  return sentence.replaceRange(match.start, match.end, '_____');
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
