/// Lightweight 100% offline rule-based English writing linter tailored for
/// Vietnamese learners' most frequent writing mistakes.
enum WritingLintSeverity { error, tip }

class WritingLintIssue {
  final String ruleId;
  final WritingLintSeverity severity;
  final String snippet;
  final String suggestion;
  final String explanationVi;
  final int start;
  final int end;

  const WritingLintIssue({
    required this.ruleId,
    required this.severity,
    required this.snippet,
    required this.suggestion,
    required this.explanationVi,
    required this.start,
    required this.end,
  });

  bool get canAutoFix =>
      suggestion.isNotEmpty && start >= 0 && end > start;
}

const Set<String> _aExceptionsBeforeVowel = {
  'university',
  'uniform',
  'unit',
  'unique',
  'useful',
  'useless',
  'user',
  'usual',
  'usually',
  'union',
  'utensil',
  'ukulele',
  'european',
  'euro',
  'one',
  'once',
};

const Set<String> _anSilentHWords = {
  'hour',
  'hours',
  'honest',
  'honestly',
  'honor',
  'honour',
  'heir',
};

const Set<String> _auxBeforeSubjectHave = {
  'does',
  "doesn't",
  'did',
  "didn't",
  'will',
  "won't",
  'would',
  "wouldn't",
  'can',
  "can't",
  'cannot',
  'could',
  "couldn't",
  'should',
  "shouldn't",
  'shall',
  'may',
  'might',
  'must',
  "mustn't",
  'let',
  'make',
  'makes',
  'made',
  'help',
  'helps',
  'helped',
};

const Map<String, String> _irregularPastToBase = {
  'went': 'go',
  'saw': 'see',
  'ate': 'eat',
  'bought': 'buy',
  'came': 'come',
  'knew': 'know',
  'made': 'make',
  'took': 'take',
  'gave': 'give',
  'wrote': 'write',
  'spoke': 'speak',
  'broke': 'break',
  'drove': 'drive',
  'got': 'get',
  'had': 'have',
  'was': 'be',
  'were': 'be',
  'told': 'tell',
  'thought': 'think',
  'left': 'leave',
  'felt': 'feel',
  'met': 'meet',
  'sent': 'send',
  'spent': 'spend',
  'ran': 'run',
  'drank': 'drink',
};

const Set<String> _commonBaseVerbsAfterBeTrap = {
  'go',
  'work',
  'study',
  'live',
  'like',
  'love',
  'agree',
  'disagree',
  'want',
  'need',
  'know',
  'think',
  'feel',
  'believe',
  'eat',
  'drink',
  'sleep',
  'play',
  'watch',
  'write',
  'speak',
  'learn',
  'travel',
};

const Set<String> _commonUncountableNouns = {
  'money',
  'water',
  'information',
  'advice',
  'homework',
  'knowledge',
  'furniture',
  'luggage',
  'baggage',
  'equipment',
  'traffic',
  'weather',
  'experience',
  'progress',
  'news',
  'research',
  'music',
  'food',
};

String _matchLeadingCase(String source, String replacement) {
  if (source.isEmpty || replacement.isEmpty) return replacement;
  final first = source[0];
  if (first == first.toUpperCase() && first != first.toLowerCase()) {
    return replacement[0].toUpperCase() + replacement.substring(1);
  }
  return replacement;
}

String? _previousWordBefore(String text, int start) {
  if (start <= 0) return null;
  final prefix = text.substring(0, start);
  final match = RegExp(r"([A-Za-z]+(?:'[A-Za-z]+)?)\s+$").firstMatch(prefix);
  return match?.group(1)?.toLowerCase();
}

/// Inspects [text] offline and returns concrete grammar/mechanics issues with
/// Vietnamese explanations and one-tap fix suggestions.
List<WritingLintIssue> lintEnglishWriting(String text) {
  if (text.trim().isEmpty) return const [];
  final issues = <WritingLintIssue>[];

  void addIssue({
    required String ruleId,
    required WritingLintSeverity severity,
    required RegExpMatch match,
    required String suggestion,
    required String explanationVi,
  }) {
    issues.add(
      WritingLintIssue(
        ruleId: ruleId,
        severity: severity,
        snippet: match.group(0)!,
        suggestion: suggestion,
        explanationVi: explanationVi,
        start: match.start,
        end: match.end,
      ),
    );
  }

  // 1. Standalone lowercase "i" or "i'm / i've / i'll / i'd" (skip "i.e.")
  for (final m in RegExp(r"(?<![A-Za-z.])i(?=(?:'(?:m|ve|ll|d))?(?![A-Za-z]))(?!\.e\.)").allMatches(text)) {
    final full = m.group(0)!;
    addIssue(
      ruleId: 'lowercase_i',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: full.toUpperCase(),
      explanationVi: 'Đại từ "I" (tôi) trong tiếng Anh luôn phải viết hoa ở mọi vị trí trong câu.',
    );
  }

  // 2. Consecutive duplicated words ("the the", "is is")
  for (final m in RegExp(r'\b([A-Za-z]+)\s+\1\b', caseSensitive: false).allMatches(text)) {
    final first = m.group(1)!;
    addIssue(
      ruleId: 'repeated_word',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: first,
      explanationVi: 'Bị lặp từ "$first" hai lần liên tiếp.',
    );
  }

  // 3. Article a / an mismatches (skip all-caps acronyms like "an MBA" / "a URL")
  for (final m in RegExp(r'\b(a|an)\s+([A-Za-z]+)\b', caseSensitive: false).allMatches(text)) {
    final article = m.group(1)!;
    final artLower = article.toLowerCase();
    final nextWord = m.group(2)!;
    final nextLower = nextWord.toLowerCase();
    if (nextLower.length < 2) continue;
    if (nextWord == nextWord.toUpperCase()) continue;

    final startsVowelLetter = RegExp(r'^[aeiou]').hasMatch(nextLower);
    final needsAn =
        (_anSilentHWords.contains(nextLower)) ||
        (startsVowelLetter && !_aExceptionsBeforeVowel.contains(nextLower));

    if (artLower == 'a' && needsAn) {
      final fixedArt = article[0] == 'A' ? 'An' : 'an';
      addIssue(
        ruleId: 'article_a_an',
        severity: WritingLintSeverity.error,
        match: m,
        suggestion: '$fixedArt $nextWord',
        explanationVi: 'Trước nguyên âm ("$nextWord") nên dùng "$fixedArt" thay vì "$article".',
      );
    } else if (artLower == 'an' && !needsAn) {
      final fixedArt = article[0] == 'A' ? 'A' : 'a';
      addIssue(
        ruleId: 'article_a_an',
        severity: WritingLintSeverity.error,
        match: m,
        suggestion: '$fixedArt $nextWord',
        explanationVi: 'Trước phụ âm ("$nextWord") nên dùng "$fixedArt" thay vì "$article".',
      );
    }
  }

  // 4. Subject-verb don't / doesn't
  for (final m in RegExp(r"\b(he|she|it)\s+(don't|do not)\b", caseSensitive: false).allMatches(text)) {
    final subj = m.group(1)!;
    final aux = m.group(2)!.toLowerCase();
    final fixed = aux == "don't" ? "$subj doesn't" : '$subj does not';
    addIssue(
      ruleId: 'subject_verb_dont',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: fixed,
      explanationVi: 'Chủ ngữ ngôi 3 số ít ("$subj") đi với "doesn\'t / does not", không dùng "don\'t".',
    );
  }
  for (final m in RegExp(r"\b(I|you|we|they)\s+(doesn't|does not)\b", caseSensitive: false).allMatches(text)) {
    final subj = m.group(1)!;
    final aux = m.group(2)!.toLowerCase();
    final fixed = aux == "doesn't" ? "$subj don't" : '$subj do not';
    addIssue(
      ruleId: 'subject_verb_dont',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: fixed,
      explanationVi: 'Chủ ngữ "$subj" đi với "don\'t / do not", không dùng "doesn\'t".',
    );
  }

  // 5. Subject-verb be mismatches
  for (final m in RegExp(r'\b(he|she|it)\s+are\b', caseSensitive: false).allMatches(text)) {
    final subj = m.group(1)!;
    addIssue(
      ruleId: 'subject_verb_be',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: '$subj is',
      explanationVi: 'Chủ ngữ số ít "$subj" đi với "is" ở hiện tại.',
    );
  }
  for (final m in RegExp(r'\b(you|we|they)\s+is\b', caseSensitive: false).allMatches(text)) {
    final subj = m.group(1)!;
    addIssue(
      ruleId: 'subject_verb_be',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: '$subj are',
      explanationVi: 'Chủ ngữ "$subj" đi với "are", không dùng "is".',
    );
  }
  for (final m in RegExp(r'\b(you|we|they)\s+was\b', caseSensitive: false).allMatches(text)) {
    final subj = m.group(1)!;
    addIssue(
      ruleId: 'subject_verb_be',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: '$subj were',
      explanationVi: 'Chủ ngữ "$subj" ở quá khứ đi với "were", không dùng "was".',
    );
  }
  for (final m in RegExp(r'\bI\s+(is|are)\b').allMatches(text)) {
    addIssue(
      ruleId: 'subject_verb_be',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: 'I am',
      explanationVi: 'Chủ ngữ "I" ở hiện tại đi với "am".',
    );
  }

  // 6. he/she/it + have (outside questions/modals/causatives like "Does she have...?")
  for (final m in RegExp(r'\b(he|she|it)\s+have\b', caseSensitive: false).allMatches(text)) {
    final prev = _previousWordBefore(text, m.start);
    if (prev != null && _auxBeforeSubjectHave.contains(prev)) continue;
    final subj = m.group(1)!;
    addIssue(
      ruleId: 'subject_verb_have',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: '$subj has',
      explanationVi: 'Chủ ngữ ngôi 3 số ít "$subj" ở hiện tại dùng "has", không dùng "have".',
    );
  }

  // 7. Double past after did / didn't ("did went", "didn't saw")
  for (final m in RegExp(r"\b(did|didn't|did not)\s+([A-Za-z]+)\b", caseSensitive: false).allMatches(text)) {
    final aux = m.group(1)!;
    final verb = m.group(2)!;
    final base = _irregularPastToBase[verb.toLowerCase()];
    if (base != null) {
      addIssue(
        ruleId: 'double_past_did',
        severity: WritingLintSeverity.error,
        match: m,
        suggestion: '$aux $base',
        explanationVi: 'Sau "$aux" phải dùng động từ nguyên mẫu V1 ("$base"), không chia quá khứ ("$verb").',
      );
    }
  }

  // 8. "be + bare verb" transfer error ("I am go", "I am agree", "she is work")
  for (final m in RegExp(r"\b(I'm|I am|he is|he's|she is|she's|they are|they're|we are|we're)\s+([a-z]+)\b", caseSensitive: false).allMatches(text)) {
    final subjBe = m.group(1)!;
    final verb = m.group(2)!;
    if (_commonBaseVerbsAfterBeTrap.contains(verb.toLowerCase())) {
      addIssue(
        ruleId: 'be_plus_bare_verb',
        severity: WritingLintSeverity.error,
        match: m,
        suggestion: '',
        explanationVi:
            'Không dùng to-be ("$subjBe") trực tiếp trước động từ nguyên mẫu "$verb". Hãy bỏ to-be (hiện tại đơn) hoặc đổi sang V-ing (hiện tại tiếp diễn).',
      );
    }
  }

  // 9. Modal + "to" ("can to go", "should to try", "must to finish")
  for (final m in RegExp(r'\b(can|could|will|would|shall|should|may|might|must)\s+to\s+([A-Za-z]+)\b', caseSensitive: false).allMatches(text)) {
    final modal = m.group(1)!;
    final verb = m.group(2)!;
    addIssue(
      ruleId: 'modal_to_verb',
      severity: WritingLintSeverity.error,
      match: m,
      suggestion: '$modal $verb',
      explanationVi: 'Sau động từ khuyết thiếu "$modal" dùng thẳng động từ nguyên mẫu, không thêm "to".',
    );
  }

  // 10. Vietnamese literal translation collocation traps
  final literalTraps = <(RegExp, String, String)>[
    (
      RegExp(r'\bdiscuss\s+about\b', caseSensitive: false),
      'discuss',
      '"discuss" đã mang nghĩa "thảo luận về", không thêm "about" phía sau.',
    ),
    (
      RegExp(r'\bmarry\s+with\b', caseSensitive: false),
      'marry',
      'Dùng "marry someone" hoặc "get married to someone", không dùng "marry with".',
    ),
    (
      RegExp(r'\breturn\s+back\b', caseSensitive: false),
      'return',
      '"return" đã mang nghĩa "quay lại", không cần thêm "back".',
    ),
    (
      RegExp(r'\bexplain\s+me\b', caseSensitive: false),
      'explain to me',
      'Dùng "explain something to me", không dùng trực tiếp "explain me".',
    ),
  ];
  for (final (pattern, fix, tip) in literalTraps) {
    for (final m in pattern.allMatches(text)) {
      addIssue(
        ruleId: 'vietnamese_transfer',
        severity: WritingLintSeverity.tip,
        match: m,
        suggestion: _matchLeadingCase(m.group(0)!, fix),
        explanationVi: tip,
      );
    }
  }

  // 11. "many + uncountable noun" ("many money", "many information")
  for (final m in RegExp(r'\bmany\s+([a-z]+)\b', caseSensitive: false).allMatches(text)) {
    final noun = m.group(1)!;
    if (_commonUncountableNouns.contains(noun.toLowerCase())) {
      addIssue(
        ruleId: 'many_uncountable',
        severity: WritingLintSeverity.error,
        match: m,
        suggestion: _matchLeadingCase(m.group(0)!, 'a lot of $noun'),
        explanationVi: '"$noun" là danh từ không đếm được — nên dùng "much" hoặc "a lot of" thay vì "many".',
      );
    }
  }

  // 12. Missing capitalization at the start of a new sentence (skip "e.g." / "i.e." / "vs.")
  for (final m in RegExp(r'([.!?]\s+)([a-z])').allMatches(text)) {
    final beforeDot = text.substring(0, m.start + 1).toLowerCase();
    if (beforeDot.endsWith('e.g.') ||
        beforeDot.endsWith('i.e.') ||
        beforeDot.endsWith('vs.')) {
      continue;
    }
    final prefix = m.group(1)!;
    final letter = m.group(2)!;
    addIssue(
      ruleId: 'sentence_capitalization',
      severity: WritingLintSeverity.tip,
      match: m,
      suggestion: '$prefix${letter.toUpperCase()}',
      explanationVi: 'Nhớ viết hoa chữ cái đầu sau dấu kết thúc câu.',
    );
  }

  // 13. Missing space after comma or period between words
  for (final m in RegExp(r'([a-z]{2,})([,;])([A-Za-z])').allMatches(text)) {
    addIssue(
      ruleId: 'missing_space_punct',
      severity: WritingLintSeverity.tip,
      match: m,
      suggestion: '${m.group(1)!}${m.group(2)!} ${m.group(3)!}',
      explanationVi: 'Nên thêm một khoảng trắng sau dấu "${m.group(2)!}".',
    );
  }

  issues.sort((a, b) => a.start.compareTo(b.start));
  return issues;
}

/// Applies a single [WritingLintIssue] auto-fix cleanly to [text].
String applyLintFix(String text, WritingLintIssue issue) {
  if (!issue.canAutoFix) return text;
  if (issue.end > text.length) return text;
  if (text.substring(issue.start, issue.end) != issue.snippet) return text;
  return text.replaceRange(issue.start, issue.end, issue.suggestion);
}
