import 'dart:math';

import '../../reading/domain/reading_models.dart';

class ListeningClozeBlank {
  final int index; // 1-based display index
  final String answer; // exact clean word from passage
  final String firstLetterHint;

  const ListeningClozeBlank({
    required this.index,
    required this.answer,
    required this.firstLetterHint,
  });
}

class ListeningClozeSegment {
  final String text;
  final int? blankIndex; // non-null if this segment represents blank #index

  const ListeningClozeSegment.literal(this.text) : blankIndex = null;
  const ListeningClozeSegment.blank(int index)
    : text = '',
      blankIndex = index;

  bool get isBlank => blankIndex != null;
}

class ListeningClozeExercise {
  final String passageId;
  final String title;
  final String cefrLevel;
  final String topic;
  final int paragraphIndex;
  final int totalParagraphs;
  final String fullTextEn;
  final String translationVi;
  final List<ListeningClozeSegment> segments;
  final List<ListeningClozeBlank> blanks;
  final List<String> wordBank;

  const ListeningClozeExercise({
    required this.passageId,
    required this.title,
    required this.cefrLevel,
    required this.topic,
    required this.paragraphIndex,
    required this.totalParagraphs,
    required this.fullTextEn,
    required this.translationVi,
    required this.segments,
    required this.blanks,
    required this.wordBank,
  });
}

class ListeningClozeResult {
  final List<bool> perBlankCorrect;
  final int correctCount;
  final int totalCount;

  const ListeningClozeResult({
    required this.perBlankCorrect,
    required this.correctCount,
    required this.totalCount,
  });

  double get accuracy =>
      totalCount <= 0 ? 0.0 : (correctCount / totalCount).clamp(0.0, 1.0);
}

const Set<String> _clozeStopwords = {
  'the',
  'and',
  'for',
  'that',
  'this',
  'with',
  'from',
  'they',
  'them',
  'their',
  'there',
  'these',
  'those',
  'have',
  'has',
  'had',
  'been',
  'were',
  'was',
  'are',
  'will',
  'would',
  'could',
  'should',
  'about',
  'into',
  'over',
  'after',
  'before',
  'under',
  'between',
  'through',
  'during',
  'while',
  'where',
  'when',
  'what',
  'which',
  'who',
  'whom',
  'whose',
  'your',
  'yours',
  'ours',
  'hers',
  'also',
  'very',
  'just',
  'only',
  'more',
  'most',
  'some',
  'many',
  'much',
  'each',
  'every',
  'other',
  'than',
  'then',
  'here',
  'such',
  'even',
  'still',
  'well',
  'make',
  'made',
  'take',
  'took',
  'give',
  'gave',
  'come',
  'came',
  'because',
  'however',
  'although',
};

String _normalizeClozeToken(String raw) {
  return raw
      .trim()
      .replaceAll('\u2019', "'")
      .toLowerCase()
      .replaceAll(RegExp(r"^[^a-z0-9]+|[^a-z0-9]+$"), '');
}

String _maskWordHint(String word) {
  if (word.length <= 2) return word;
  return '${word[0]}${'_' * (word.length - 1)}';
}

/// Builds a 100% offline Listening Cloze exercise from a [ReadingPassage]
/// paragraph by selecting 4–6 well-spaced content words (prioritizing the
/// passage's `keyWords`), masking them into numbered inline blanks, and
/// constructing a shuffled optional word bank with 2 distractor words.
ListeningClozeExercise? buildListeningClozeExercise({
  required ReadingPassage passage,
  int paragraphIndex = 0,
  int targetBlankCount = 5,
  int? seed,
}) {
  final validParagraphs = passage.paragraphs
      .where((p) => p.en.trim().isNotEmpty)
      .toList();
  if (validParagraphs.isEmpty) return null;

  final safeIdx = paragraphIndex.clamp(0, validParagraphs.length - 1);
  final para = validParagraphs[safeIdx];
  final text = para.en.trim();

  final wordMatches = RegExp(r"[A-Za-z]+(?:'[A-Za-z]+)?").allMatches(text).toList();
  if (wordMatches.length < 6) return null;

  final keyWordLower = passage.keyWords
      .map((k) => _normalizeClozeToken(k))
      .where((k) => k.isNotEmpty)
      .toSet();

  // Score candidate word positions: prefer passage keyWords and meaningful content words >= 4 chars
  final candidates = <({int matchIdx, RegExpMatch match, int score})>[];
  for (var i = 0; i < wordMatches.length; i++) {
    final m = wordMatches[i];
    final word = m.group(0)!;
    final lower = word.toLowerCase();
    if (lower.length < 4) continue;
    if (word.contains("'")) continue;
    if (_clozeStopwords.contains(lower)) continue;
    // Skip likely proper nouns mid-sentence (capitalized when not at sentence start)
    final isSentenceStart =
        m.start == 0 ||
        RegExp(r'[.!?]\s+$').hasMatch(text.substring(0, m.start));
    if (!isSentenceStart && word[0] == word[0].toUpperCase()) continue;

    var score = lower.length.clamp(4, 10);
    if (keyWordLower.contains(lower)) score += 20;
    candidates.add((matchIdx: i, match: m, score: score));
  }

  // Fallback: if very short A1 paragraph had few candidates, relax length to >= 3
  if (candidates.length < 3) {
    for (var i = 0; i < wordMatches.length; i++) {
      if (candidates.any((c) => c.matchIdx == i)) continue;
      final m = wordMatches[i];
      final lower = m.group(0)!.toLowerCase();
      if (lower.length < 3 || _clozeStopwords.contains(lower)) continue;
      candidates.add((matchIdx: i, match: m, score: lower.length));
    }
  }
  if (candidates.isEmpty) return null;

  final desiredCount = targetBlankCount.clamp(2, min(6, candidates.length));

  // Deterministic seed per passage + paragraph so blanks don't jump on rebuild
  final rng = Random(seed ?? (passage.id.hashCode ^ (safeIdx * 31)));

  // Sort by score descending with mild deterministic tie-breaking, then pick spaced positions
  candidates.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return rng.nextBool() ? -1 : 1;
  });

  final chosen = <({int matchIdx, RegExpMatch match})>[];
  final chosenLower = <String>{};

  void pickWithMinGap(int minGap) {
    for (final c in candidates) {
      if (chosen.length >= desiredCount) break;
      final lower = c.match.group(0)!.toLowerCase();
      if (chosenLower.contains(lower)) continue;
      final tooClose = chosen.any((p) => (p.matchIdx - c.matchIdx).abs() < minGap);
      if (tooClose) continue;
      chosen.add((matchIdx: c.matchIdx, match: c.match));
      chosenLower.add(lower);
    }
  }

  pickWithMinGap(4);
  if (chosen.length < desiredCount) pickWithMinGap(2);
  if (chosen.length < desiredCount) pickWithMinGap(1);
  if (chosen.isEmpty) return null;

  chosen.sort((a, b) => a.match.start.compareTo(b.match.start));

  final segments = <ListeningClozeSegment>[];
  final blanks = <ListeningClozeBlank>[];
  var cursor = 0;
  for (var i = 0; i < chosen.length; i++) {
    final m = chosen[i].match;
    if (m.start > cursor) {
      segments.add(ListeningClozeSegment.literal(text.substring(cursor, m.start)));
    }
    final blankIdx = i + 1;
    final answer = m.group(0)!;
    segments.add(ListeningClozeSegment.blank(blankIdx));
    blanks.add(
      ListeningClozeBlank(
        index: blankIdx,
        answer: answer,
        firstLetterHint: _maskWordHint(answer),
      ),
    );
    cursor = m.end;
  }
  if (cursor < text.length) {
    segments.add(ListeningClozeSegment.literal(text.substring(cursor)));
  }

  // Build optional word bank: exact blank answers + up to 2 distractors from passage
  final distractors = <String>[];
  final usedBankLower = <String>{for (final b in blanks) b.answer.toLowerCase()};

  // Prefer words from other paragraphs in the same passage or unchosen candidates
  final distractorPool = <String>[
    for (final k in passage.keyWords) k.trim(),
    for (final p in validParagraphs)
      for (final m in RegExp(r'\b[a-z]{4,12}\b').allMatches(p.en)) m.group(0)!,
  ]..shuffle(rng);

  for (final w in distractorPool) {
    if (distractors.length >= 2) break;
    final lower = _normalizeClozeToken(w);
    if (lower.length < 4 ||
        _clozeStopwords.contains(lower) ||
        usedBankLower.contains(lower)) {
      continue;
    }
    usedBankLower.add(lower);
    distractors.add(lower);
  }

  final wordBank = <String>[
    for (final b in blanks) b.answer.toLowerCase(),
    ...distractors,
  ]..shuffle(rng);

  return ListeningClozeExercise(
    passageId: passage.id,
    title: passage.title,
    cefrLevel: passage.cefrLevel,
    topic: passage.topic,
    paragraphIndex: safeIdx,
    totalParagraphs: validParagraphs.length,
    fullTextEn: text,
    translationVi: para.vi.trim(),
    segments: segments,
    blanks: blanks,
    wordBank: wordBank,
  );
}

/// Grades [userAnswers] (indexed 0..blanks.length-1) against [exercise].
ListeningClozeResult gradeListeningCloze({
  required ListeningClozeExercise exercise,
  required List<String> userAnswers,
}) {
  final results = <bool>[];
  var correct = 0;
  for (var i = 0; i < exercise.blanks.length; i++) {
    final expected = _normalizeClozeToken(exercise.blanks[i].answer);
    final actual = i < userAnswers.length
        ? _normalizeClozeToken(userAnswers[i])
        : '';
    final ok = expected.isNotEmpty && actual == expected;
    if (ok) correct++;
    results.add(ok);
  }
  return ListeningClozeResult(
    perBlankCorrect: results,
    correctCount: correct,
    totalCount: exercise.blanks.length,
  );
}
