/// Cleans dictionary-style example strings so TTS and Speech-to-Text only
/// process natural, complete English sentences.
String? cleanSentenceForSpeaking(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return null;

  // Strip dictionary frame prefixes like:
  // "admire somebody/something, I really admire your enthusiasm."
  // "in somebody's absence, The decision was made in my absence."
  final prefixMatch = RegExp(
    r'''^([^.!?\n]{2,80}),\s+(?=[A-Z"'])''',
  ).firstMatch(text);
  if (prefixMatch != null) {
    final prefix = prefixMatch.group(1)!;
    final startsLikeFrame = RegExp(r'^[a-z(]').hasMatch(prefix);
    final hasPlaceholder = RegExp(
      r'\b(somebody|something|someone|oneself|doing|sb|sth|yourself|itself)\b|/',
    ).hasMatch(prefix);
    if (startsLikeFrame && hasPlaceholder) {
      text = text.substring(prefixMatch.end);
    }
  }

  // Strip parenthetical glosses (= ...) and bracket notes [...]
  text = text
      .replaceAll(RegExp(r'\s*\(=[^)]*\)'), '')
      .replaceAll(RegExp(r'\s*\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\s+([.,!?])'), r'$1')
      .trim();

  if (text.isEmpty) return null;
  if (text.contains('/') || text.contains('=') || text.contains('_')) {
    return null;
  }
  if (!RegExp(r'''^[A-Z"']''').hasMatch(text)) return null;
  if (!RegExp(r'''[.!?]["']?$''').hasMatch(text)) return null;
  if (text.split(RegExp(r'\s+')).length < 4) return null;

  return text;
}
