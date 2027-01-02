import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../grammar/data/grammar_repository.dart';
import '../domain/writing_linter.dart';

class WritingTargetWord {
  final String spelling;
  final String meaningVi;
  final String partOfSpeech;
  final String? cefrLevel;

  /// Accepted lowercase word forms (base spelling + inflections + simple suffixes).
  final Set<String> acceptedForms;

  const WritingTargetWord({
    required this.spelling,
    required this.meaningVi,
    required this.partOfSpeech,
    this.cefrLevel,
    required this.acceptedForms,
  });

  bool isUsedIn(Set<String> textTokens, {String? normalizedFullText}) {
    for (final form in acceptedForms) {
      if (form.contains(' ')) {
        if (normalizedFullText != null &&
            RegExp('\\b${RegExp.escape(form)}\\b').hasMatch(normalizedFullText)) {
          return true;
        }
      } else if (textTokens.contains(form)) {
        return true;
      }
    }
    return false;
  }
}

class WritingPrompt {
  final List<WritingTargetWord> targets;
  final String? grammarTitle;
  final String? grammarFormula;

  const WritingPrompt({
    required this.targets,
    this.grammarTitle,
    this.grammarFormula,
  });
}

class WritingDraftEvaluation {
  final int wordCount;
  final int sentenceCount;
  final List<String> matchedSpellings;
  final List<String> missingSpellings;
  final bool hasCapitalStart;
  final bool hasEndingPunctuation;
  final List<WritingLintIssue> issues;
  final String feedbackVi;

  const WritingDraftEvaluation({
    required this.wordCount,
    this.sentenceCount = 1,
    required this.matchedSpellings,
    required this.missingSpellings,
    required this.hasCapitalStart,
    required this.hasEndingPunctuation,
    this.issues = const [],
    required this.feedbackVi,
  });

  bool get allTargetsUsed => missingSpellings.isEmpty;
  int get errorCount =>
      issues.where((i) => i.severity == WritingLintSeverity.error).length;
}

class WritingJournalEntry {
  final String id;
  final List<String> targetWords;
  final List<String> matchedWords;
  final String? grammarHint;
  final String? templateTitle;
  final String text;
  final int wordCount;
  final int createdAtMs;

  const WritingJournalEntry({
    required this.id,
    required this.targetWords,
    required this.matchedWords,
    this.grammarHint,
    this.templateTitle,
    required this.text,
    required this.wordCount,
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'targetWords': targetWords,
    'matchedWords': matchedWords,
    'grammarHint': grammarHint,
    if (templateTitle != null) 'templateTitle': templateTitle,
    'text': text,
    'wordCount': wordCount,
    'createdAtMs': createdAtMs,
  };

  factory WritingJournalEntry.fromJson(Map<String, dynamic> json) {
    return WritingJournalEntry(
      id: json['id'] as String? ?? '',
      targetWords:
          (json['targetWords'] as List<dynamic>?)?.cast<String>() ?? const [],
      matchedWords:
          (json['matchedWords'] as List<dynamic>?)?.cast<String>() ?? const [],
      grammarHint: json['grammarHint'] as String?,
      templateTitle: json['templateTitle'] as String?,
      text: json['text'] as String? ?? '',
      wordCount: json['wordCount'] as int? ?? 0,
      createdAtMs: json['createdAtMs'] as int? ?? 0,
    );
  }
}

class WritingRepository {
  static const String _journalSettingKey = 'writing_journal_v1';

  final AppDatabase db;
  final GrammarRepository? grammarRepo;

  WritingRepository(this.db, {this.grammarRepo});

  static String normalizeFullText(String text) {
    return text
        .replaceAll('\u2019', "'")
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Set<String> extractWordTokens(String text) {
    final matches = RegExp(r"[A-Za-z]+(?:'[A-Za-z]+)?").allMatches(
      text.replaceAll('\u2019', "'").toLowerCase(),
    );
    return {for (final m in matches) m.group(0)!};
  }

  static Set<String> buildAcceptedForms(
    String spelling, [
    Iterable<String> inflections = const [],
  ]) {
    final base = spelling.trim().toLowerCase();
    final forms = <String>{base};
    for (final inf in inflections) {
      final cleaned = inf.trim().toLowerCase();
      if (cleaned.isNotEmpty) forms.add(cleaned);
    }
    if (!base.contains(' ') && base.length >= 3) {
      forms.add('${base}s');
      forms.add('${base}es');
      forms.add('${base}ed');
      forms.add('${base}ing');
      if (base.endsWith('e')) {
        forms.add('${base}d');
        forms.add('${base.substring(0, base.length - 1)}ing');
      }
      if (base.endsWith('y')) {
        final stem = base.substring(0, base.length - 1);
        forms.add('${stem}ies');
        forms.add('${stem}ied');
      }
    }
    return forms;
  }

  /// Generates an active writing prompt using 2–3 recently studied words
  /// (falling back to preferred CEFR vocabulary) paired with a grammar goal.
  Future<WritingPrompt> generatePrompt({
    int wordCount = 3,
    List<String> preferredCefr = const [],
    List<String> preferredGrammarCefr = const [],
    Random? random,
  }) async {
    final rng = random ?? Random();

    // 1) Prefer words the learner has already started/reviewed so writing reinforces FSRS
    final studiedRows =
        await (db.select(db.learningProgress).join([
                innerJoin(
                  db.senses,
                  db.senses.id.equalsExp(db.learningProgress.studyItemId),
                ),
                innerJoin(
                  db.headwords,
                  db.headwords.id.equalsExp(db.senses.headwordId),
                ),
              ])
              ..where(
                db.learningProgress.status.isNotValue('new') &
                    db.headwords.isArchived.equals(0) &
                    db.senses.isActive.equals(1),
              )
              ..orderBy([OrderingTerm.random()])
              ..limit(wordCount * 4))
            .get();

    final pickedHeadwords = <String, ({Headword hw, Sense sense})>{};
    for (final r in studiedRows) {
      if (pickedHeadwords.length >= wordCount) break;
      final hw = r.readTable(db.headwords);
      final sense = r.readTable(db.senses);
      pickedHeadwords.putIfAbsent(hw.id, () => (hw: hw, sense: sense));
    }

    // 2) Top up from general vocabulary (respecting preferredCefr when available)
    if (pickedHeadwords.length < wordCount) {
      final normCefr = preferredCefr
          .map((e) => e.trim().toUpperCase())
          .where((e) => e.isNotEmpty)
          .toList();
      final q = db.select(db.senses).join([
        innerJoin(db.headwords, db.headwords.id.equalsExp(db.senses.headwordId)),
      ])..where(db.headwords.isArchived.equals(0) & db.senses.isActive.equals(1));
      if (normCefr.isNotEmpty) {
        q.where(
          db.senses.cefrLevel.isIn(normCefr) |
              db.headwords.cefrLevel.isIn(normCefr),
        );
      }
      q
        ..orderBy([OrderingTerm.random()])
        ..limit(wordCount * 5);

      var rows = await q.get();
      if (rows.isEmpty && normCefr.isNotEmpty) {
        rows =
            await (db.select(db.senses).join([
                    innerJoin(
                      db.headwords,
                      db.headwords.id.equalsExp(db.senses.headwordId),
                    ),
                  ])
                  ..where(
                    db.headwords.isArchived.equals(0) &
                        db.senses.isActive.equals(1),
                  )
                  ..orderBy([OrderingTerm.random()])
                  ..limit(wordCount * 4))
                .get();
      }
      for (final r in rows) {
        if (pickedHeadwords.length >= wordCount) break;
        final hw = r.readTable(db.headwords);
        final sense = r.readTable(db.senses);
        pickedHeadwords.putIfAbsent(hw.id, () => (hw: hw, sense: sense));
      }
    }

    final hwIds = pickedHeadwords.keys.toList();
    final infMap = <String, List<String>>{};
    if (hwIds.isNotEmpty) {
      final infs = await (db.select(
        db.inflections,
      )..where((i) => i.headwordId.isIn(hwIds))).get();
      for (final inf in infs) {
        infMap.putIfAbsent(inf.headwordId, () => []).add(inf.form);
      }
    }

    final targets = <WritingTargetWord>[
      for (final entry in pickedHeadwords.values)
        WritingTargetWord(
          spelling: entry.hw.spelling,
          meaningVi: (entry.sense.meaningVi?.trim().isNotEmpty == true)
              ? entry.sense.meaningVi!.trim()
              : entry.sense.definitionEn.trim(),
          partOfSpeech: entry.sense.partOfSpeech,
          cefrLevel: entry.sense.cefrLevel ?? entry.hw.cefrLevel,
          acceptedForms: buildAcceptedForms(
            entry.hw.spelling,
            infMap[entry.hw.id] ?? const [],
          ),
        ),
    ]..shuffle(rng);

    String? grammarTitle;
    String? grammarFormula;
    if (grammarRepo != null) {
      try {
        final lesson = await grammarRepo!.getRecommendedNextLesson(
          preferredCefr: preferredGrammarCefr,
        );
        if (lesson != null) {
          grammarTitle = '${lesson.title} (${lesson.cefrLevel})';
          if (lesson.formulas.isNotEmpty) {
            grammarFormula = lesson.formulas.first;
          }
        }
      } catch (_) {}
    }

    return WritingPrompt(
      targets: targets,
      grammarTitle: grammarTitle,
      grammarFormula: grammarFormula,
    );
  }

  /// Offline evaluation of a learner's written paragraph against target words
  /// (supporting inflections) and basic English sentence mechanics.
  WritingDraftEvaluation evaluateDraft({
    required String text,
    required List<WritingTargetWord> targets,
  }) {
    final trimmed = text.trim();
    final words = trimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final tokens = extractWordTokens(trimmed);
    final normalizedFull = normalizeFullText(trimmed);

    final matched = <String>[];
    final missing = <String>[];
    for (final t in targets) {
      if (t.isUsedIn(tokens, normalizedFullText: normalizedFull)) {
        matched.add(t.spelling);
      } else {
        missing.add(t.spelling);
      }
    }

    final hasCap =
        trimmed.isNotEmpty && RegExp(r'^[A-Z]').hasMatch(trimmed);
    final hasPunct =
        trimmed.isNotEmpty && RegExp(r'[.!?]$').hasMatch(trimmed);
    final sentenceCount = trimmed.isEmpty
        ? 0
        : trimmed
              .split(RegExp(r'[.!?]+'))
              .where((s) => s.trim().isNotEmpty)
              .length;
    final lintIssues = lintEnglishWriting(trimmed);

    final notes = <String>[];
    if (missing.isEmpty && targets.isNotEmpty) {
      notes.add('Tuyệt vời! Bạn đã lồng ghép đủ cả ${targets.length} từ mục tiêu.');
    } else if (missing.isNotEmpty) {
      notes.add('Còn thiếu từ mục tiêu: ${missing.join(', ')}.');
    }
    if (lintIssues.isNotEmpty) {
      notes.add(
        'Phát hiện ${lintIssues.length} điểm cần chỉnh ngữ pháp/chính tả bên dưới.',
      );
    }
    if (words.length < 8) {
      notes.add('Thử mở rộng thêm chi tiết để đoạn viết dài hơn (~10–30 từ).');
    }
    if (!hasCap) {
      notes.add('Nhớ viết hoa chữ cái đầu câu.');
    }
    if (!hasPunct) {
      notes.add('Thêm dấu chấm (.), chấm hỏi (?) hoặc chấm than (!) cuối câu.');
    }

    return WritingDraftEvaluation(
      wordCount: words.length,
      sentenceCount: sentenceCount,
      matchedSpellings: matched,
      missingSpellings: missing,
      hasCapitalStart: hasCap,
      hasEndingPunctuation: hasPunct,
      issues: lintIssues,
      feedbackVi: notes.join(' '),
    );
  }

  Future<List<WritingJournalEntry>> getEntries() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_journalSettingKey))).getSingleOrNull();
    if (row == null) return const [];
    try {
      final decoded = json.decode(row.valueJson);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map(
              (m) => WritingJournalEntry.fromJson(Map<String, dynamic>.from(m)),
            )
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveEntries(List<WritingJournalEntry> entries) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _journalSettingKey,
            valueJson: json.encode([for (final e in entries) e.toJson()]),
            updatedAtMs: nowMs,
          ),
        );
  }

  Future<WritingJournalEntry> saveEntry({
    required WritingPrompt prompt,
    required String text,
    String? templateTitle,
  }) async {
    final eval = evaluateDraft(text: text, targets: prompt.targets);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final entry = WritingJournalEntry(
      id: 'journal-$nowMs',
      targetWords: [for (final t in prompt.targets) t.spelling],
      matchedWords: eval.matchedSpellings,
      grammarHint: prompt.grammarTitle,
      templateTitle: templateTitle,
      text: text.trim(),
      wordCount: eval.wordCount,
      createdAtMs: nowMs,
    );
    final existing = await getEntries();
    await _saveEntries([entry, ...existing]);
    return entry;
  }

  Future<WritingJournalEntry?> updateEntry({
    required String id,
    required String text,
    List<WritingTargetWord>? targets,
  }) async {
    final existing = await getEntries();
    final idx = existing.indexWhere((e) => e.id == id);
    if (idx < 0) return null;
    final old = existing[idx];
    final effectiveTargets =
        targets ??
        [
          for (final w in old.targetWords)
            WritingTargetWord(
              spelling: w,
              meaningVi: '',
              partOfSpeech: '',
              acceptedForms: buildAcceptedForms(w),
            ),
        ];
    final eval = evaluateDraft(text: text, targets: effectiveTargets);
    final updated = WritingJournalEntry(
      id: old.id,
      targetWords: old.targetWords,
      matchedWords: eval.matchedSpellings,
      grammarHint: old.grammarHint,
      templateTitle: old.templateTitle,
      text: text.trim(),
      wordCount: eval.wordCount,
      createdAtMs: old.createdAtMs,
    );
    final nextList = List<WritingJournalEntry>.from(existing);
    nextList[idx] = updated;
    await _saveEntries(nextList);
    return updated;
  }

  Future<void> deleteEntry(String id) async {
    final existing = await getEntries();
    await _saveEntries(existing.where((e) => e.id != id).toList());
  }
}
