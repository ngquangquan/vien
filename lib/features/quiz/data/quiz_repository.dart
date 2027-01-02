import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../review/data/review_repository.dart';

enum QuizMode {
  allVocab,
  learningWeak,
  listening,
  clozeOnly,
  phrases,
}

class QuizQuestionDetail {
  final Question question;
  final List<QuestionOption> options;
  final String? targetItemTitle;
  final List<Pronunciation> targetPronunciations;

  /// Non-null for listening questions (spoken via TTS while hiding the text).
  final String? audioText;

  /// True for dynamically generated questions (e.g. Phrase / Idiom quiz) that
  /// are not stored as rows in the `questions` table.
  final bool isSynthetic;

  /// Human-friendly Vietnamese tag shown on the question card.
  final String? badgeLabel;

  const QuizQuestionDetail({
    required this.question,
    required this.options,
    this.targetItemTitle,
    this.targetPronunciations = const [],
    this.audioText,
    this.isSynthetic = false,
    this.badgeLabel,
  });

  QuestionOption? get correctOption => options
      .cast<QuestionOption?>()
      .firstWhere((o) => o?.isCorrect == 1, orElse: () => null);
}

class QuizAnswerResult {
  final bool isCorrect;
  final String explanation;
  final String correctOptionId;

  const QuizAnswerResult({
    required this.isCorrect,
    required this.explanation,
    required this.correctOptionId,
  });
}

class QuizRepository {
  final AppDatabase db;
  final ReviewRepository reviewRepo;

  QuizRepository(this.db, this.reviewRepo);

  Future<List<QuizQuestionDetail>> getQuizSession({
    String? cefrLevel,
    QuizMode mode = QuizMode.allVocab,
    int limit = 10,
    Random? random,
  }) async {
    if (mode == QuizMode.learningWeak) {
      return _buildLearningWeakQuizSession(
        cefrLevel: cefrLevel,
        limit: limit,
        random: random,
      );
    }

    if (mode == QuizMode.phrases) {
      return _buildPhrasesQuizSession(
        cefrLevel: cefrLevel,
        limit: limit,
        random: random,
      );
    }

    if (mode == QuizMode.listening) {
      return _buildListeningQuizSession(
        cefrLevel: cefrLevel,
        limit: limit,
        random: random,
      );
    }

    final query = db.select(db.questions)..where((q) => q.isActive.equals(1));

    if (cefrLevel != null && cefrLevel.isNotEmpty) {
      query.where((q) => q.cefrLevel.equals(cefrLevel));
    }
    if (mode == QuizMode.clozeOnly) {
      query.where((q) => q.questionType.equals('cloze_choice'));
    }

    // Random sample instead of loading the whole question bank; 2x headroom
    // for questions skipped by the validity check below.
    query
      ..orderBy([(q) => OrderingTerm.random()])
      ..limit(limit * 2);

    final questions = await query.get();
    final List<QuizQuestionDetail> session = [];

    for (final q in questions) {
      final hydrated = await _hydrateStoredQuestion(q);
      if (hydrated == null) continue;
      session.add(hydrated);
      if (session.length >= limit) break;
    }

    return session;
  }

  Future<QuizQuestionDetail?> _hydrateStoredQuestion(Question q) async {
    final options =
        await (db.select(db.questionOptions)
              ..where((o) => o.questionId.equals(q.id))
              ..orderBy([(o) => OrderingTerm(expression: o.sortOrder)]))
            .get();

    // Validate exactly one correct option exists
    final correctCount = options.where((o) => o.isCorrect == 1).length;
    if (correctCount != 1 || options.length < 2) {
      return null;
    }

    String? targetTitle;
    List<Pronunciation> targetPronunciations = const [];

    if (q.targetItemId != null) {
      final sense = await (db.select(
        db.senses,
      )..where((s) => s.id.equals(q.targetItemId!))).getSingleOrNull();
      if (sense != null) {
        final hw = await (db.select(
          db.headwords,
        )..where((h) => h.id.equals(sense.headwordId))).getSingleOrNull();
        targetTitle = hw?.spelling;
        targetPronunciations =
            await (db.select(db.pronunciations)..where(
                  (p) =>
                      p.senseId.equals(sense.id) |
                      p.headwordId.equals(sense.headwordId),
                ))
                .get();
      } else {
        final ps = await (db.select(
          db.phraseSenses,
        )..where((s) => s.id.equals(q.targetItemId!))).getSingleOrNull();
        if (ps != null) {
          final phr = await (db.select(
            db.phrases,
          )..where((p) => p.id.equals(ps.phraseId))).getSingleOrNull();
          targetTitle = phr?.phrase;
          targetPronunciations = await (db.select(
            db.pronunciations,
          )..where((p) => p.senseId.equals(ps.id))).get();
        }
      }
    }

    final badge = switch (q.questionType) {
      'cloze_choice' => 'ĐIỀN VÀO CÂU',
      'definition_choice' => 'ĐỊNH NGHĨA',
      _ => 'NGHĨA TỪ',
    };

    return QuizQuestionDetail(
      question: q,
      options: options,
      targetItemTitle: targetTitle,
      targetPronunciations: targetPronunciations,
      badgeLabel: badge,
    );
  }

  Future<List<QuizQuestionDetail>> _buildListeningQuizSession({
    String? cefrLevel,
    int limit = 10,
    Random? random,
  }) async {
    final query = db.select(db.questions)
      ..where(
        (q) =>
            q.isActive.equals(1) &
            q.questionType.isIn(const ['meaning_choice', 'definition_choice']),
      );

    if (cefrLevel != null && cefrLevel.isNotEmpty) {
      query.where((q) => q.cefrLevel.equals(cefrLevel));
    }
    query
      ..orderBy([(q) => OrderingTerm.random()])
      ..limit(limit * 3);

    final questions = await query.get();
    final session = <QuizQuestionDetail>[];

    for (final q in questions) {
      final hydrated = await _hydrateStoredQuestion(q);
      if (hydrated == null) continue;
      final spoken = hydrated.targetItemTitle?.trim();
      if (spoken == null || spoken.isEmpty) continue;

      final maskedQuestion = Question(
        id: q.id,
        targetItemId: q.targetItemId,
        questionType: q.questionType,
        prompt: 'Nghe phát âm và chọn đúng nghĩa của từ vừa đọc:',
        explanation: q.explanation,
        cefrLevel: q.cefrLevel,
        contentOrigin: q.contentOrigin,
        isActive: q.isActive,
        createdAtMs: q.createdAtMs,
      );

      session.add(
        QuizQuestionDetail(
          question: maskedQuestion,
          options: hydrated.options,
          targetItemTitle: spoken,
          targetPronunciations: hydrated.targetPronunciations,
          audioText: spoken,
          isSynthetic: false,
          badgeLabel: 'NGHE CHỌN',
        ),
      );
      if (session.length >= limit) break;
    }

    if (session.isNotEmpty) return session;

    // Fallback when DB has senses/headwords but no meaning_choice questions
    return _synthesizeListeningFromSenses(
      cefrLevel: cefrLevel,
      limit: limit,
      random: random,
    );
  }

  /// Builds a targeted quiz exclusively from words the learner is actively
  /// studying or struggling with (prioritizing leeches & missed items first).
  Future<List<QuizQuestionDetail>> _buildLearningWeakQuizSession({
    String? cefrLevel,
    int limit = 10,
    Random? random,
  }) async {
    final rng = random ?? Random();
    final lp = db.learningProgress;

    final progressRows =
        await (db.select(lp)
              ..where(
                (p) =>
                    p.status.isNotValue('new') |
                    p.isLeech.equals(1) |
                    p.totalIncorrect.isBiggerThanValue(0),
              )
              ..orderBy([
                (p) => OrderingTerm.desc(p.isLeech),
                (p) => OrderingTerm.desc(p.totalIncorrect),
                (p) => OrderingTerm.desc(p.lapses),
                (p) => OrderingTerm.desc(p.updatedAtMs),
              ])
              ..limit(max(40, limit * 4)))
            .get();

    if (progressRows.isEmpty) return const [];

    final progByItemId = {
      for (final p in progressRows) p.studyItemId: p,
    };
    final itemIds = progByItemId.keys.toList();

    final session = <QuizQuestionDetail>[];
    final usedTargetIds = <String>{};

    // 1. Prefer stored questions targeting these active/weak study items
    final storedQuery = db.select(db.questions)
      ..where(
        (q) => q.isActive.equals(1) & q.targetItemId.isIn(itemIds),
      );
    if (cefrLevel != null && cefrLevel.isNotEmpty) {
      storedQuery.where((q) => q.cefrLevel.equals(cefrLevel));
    }
    final storedQuestions = await storedQuery.get();
    storedQuestions.sort((a, b) {
      final pa = progByItemId[a.targetItemId];
      final pb = progByItemId[b.targetItemId];
      final leechCmp = (pb?.isLeech ?? 0).compareTo(pa?.isLeech ?? 0);
      if (leechCmp != 0) return leechCmp;
      return (pb?.totalIncorrect ?? 0).compareTo(pa?.totalIncorrect ?? 0);
    });

    for (final q in storedQuestions) {
      if (q.targetItemId != null && usedTargetIds.contains(q.targetItemId)) {
        continue;
      }
      final hydrated = await _hydrateStoredQuestion(q);
      if (hydrated == null) continue;
      final prog = progByItemId[q.targetItemId];
      final badge = (prog?.isLeech == 1 || (prog?.totalIncorrect ?? 0) > 0)
          ? 'TỪ HAY SAI'
          : 'ĐANG HỌC';
      session.add(
        QuizQuestionDetail(
          question: hydrated.question,
          options: hydrated.options,
          targetItemTitle: hydrated.targetItemTitle,
          targetPronunciations: hydrated.targetPronunciations,
          badgeLabel: badge,
        ),
      );
      if (q.targetItemId != null) usedTargetIds.add(q.targetItemId!);
      if (session.length >= limit) return session;
    }

    // 2. Synthesize meaning-choice questions for remaining active/weak senses
    final remainingIds = itemIds
        .where((id) => !usedTargetIds.contains(id))
        .toList();
    if (remainingIds.isEmpty) return session;

    final targetSenses =
        await (db.select(db.senses).join([
                innerJoin(
                  db.headwords,
                  db.headwords.id.equalsExp(db.senses.headwordId),
                ),
              ])
              ..where(
                db.senses.id.isIn(remainingIds) &
                    db.headwords.isArchived.equals(0) &
                    db.senses.meaningVi.isNotNull() &
                    db.senses.meaningVi.isNotIn(const ['']),
              ))
            .get();

    final filteredTargets = targetSenses.where((row) {
      if (cefrLevel == null || cefrLevel.isEmpty) return true;
      final s = row.readTable(db.senses);
      final hw = row.readTable(db.headwords);
      return (s.cefrLevel ?? hw.cefrLevel)?.toUpperCase() ==
          cefrLevel.toUpperCase();
    }).toList();

    if (filteredTargets.isNotEmpty) {
      // Fetch distractor meanings pool
      final distractorSenses =
          await (db.select(db.senses)
                ..where(
                  (s) => s.meaningVi.isNotNull() & s.meaningVi.isNotIn(const ['']),
                )
                ..orderBy([(s) => OrderingTerm.random()])
                ..limit(40))
              .get();
      final meaningPool = distractorSenses
          .map((s) => (s.meaningVi ?? '').trim())
          .where((m) => m.isNotEmpty)
          .toSet()
          .toList();

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      for (final row in filteredTargets) {
        if (session.length >= limit) break;
        final s = row.readTable(db.senses);
        final hw = row.readTable(db.headwords);
        final correctMeaning = (s.meaningVi ?? '').trim();
        final distractors = meaningPool
            .where((m) => m != correctMeaning)
            .toList()
          ..shuffle(rng);
        if (distractors.length < 3) continue;

        final qId = 'syn-weak-${s.id}';
        final rawOpts = [correctMeaning, ...distractors.take(3)]..shuffle(rng);
        final opts = <QuestionOption>[
          for (var i = 0; i < rawOpts.length; i++)
            QuestionOption(
              id: '$qId-opt-$i',
              questionId: qId,
              optionText: rawOpts[i],
              sortOrder: i,
              isCorrect: rawOpts[i] == correctMeaning ? 1 : 0,
            ),
        ];
        final prons = await (db.select(
          db.pronunciations,
        )..where((p) => p.senseId.equals(s.id) | p.headwordId.equals(hw.id))).get();
        final prog = progByItemId[s.id];
        final badge = (prog?.isLeech == 1 || (prog?.totalIncorrect ?? 0) > 0)
            ? 'TỪ HAY SAI'
            : 'ĐANG HỌC';

        session.add(
          QuizQuestionDetail(
            question: Question(
              id: qId,
              targetItemId: s.id,
              questionType: 'meaning_choice',
              prompt: 'Chọn nghĩa tiếng Việt đúng của từ "${hw.spelling}":',
              explanation: '"${hw.spelling}" (${s.partOfSpeech}): $correctMeaning.',
              cefrLevel: s.cefrLevel ?? hw.cefrLevel,
              contentOrigin: 'app_generated',
              isActive: 1,
              createdAtMs: nowMs,
            ),
            options: opts,
            targetItemTitle: hw.spelling,
            targetPronunciations: prons,
            isSynthetic: true,
            badgeLabel: badge,
          ),
        );
        usedTargetIds.add(s.id);
      }
    }

    if (session.length >= limit) return session;

    // 3. Also synthesize questions for active/weak phrases & saved spoken expressions
    final remainingPhraseIds = itemIds
        .where((id) => !usedTargetIds.contains(id))
        .toList();
    if (remainingPhraseIds.isEmpty) return session;

    final phraseTargets =
        await (db.select(db.phraseSenses).join([
                innerJoin(
                  db.phrases,
                  db.phrases.id.equalsExp(db.phraseSenses.phraseId),
                ),
              ])
              ..where(
                db.phraseSenses.id.isIn(remainingPhraseIds) &
                    db.phrases.isArchived.equals(0),
              ))
            .get();

    final filteredPhraseTargets = phraseTargets.where((row) {
      if (cefrLevel == null || cefrLevel.isEmpty) return true;
      final ps = row.readTable(db.phraseSenses);
      final phr = row.readTable(db.phrases);
      return (ps.cefrLevel ?? phr.cefrLevel)?.toUpperCase() ==
          cefrLevel.toUpperCase();
    }).toList();

    if (filteredPhraseTargets.isEmpty) return session;

    final distractorPool = <String>{};
    final otherPhraseSenses =
        await (db.select(db.phraseSenses)
              ..orderBy([(s) => OrderingTerm.random()])
              ..limit(40))
            .get();
    for (final ps in otherPhraseSenses) {
      final m = (ps.meaningVi?.trim().isNotEmpty == true)
          ? ps.meaningVi!.trim()
          : ps.definitionEn.trim();
      if (m.isNotEmpty) distractorPool.add(m);
    }
    if (distractorPool.length < 4) {
      final wordSenses =
          await (db.select(db.senses)
                ..where(
                  (s) => s.meaningVi.isNotNull() & s.meaningVi.isNotIn(const ['']),
                )
                ..limit(20))
              .get();
      for (final s in wordSenses) {
        final m = (s.meaningVi ?? '').trim();
        if (m.isNotEmpty) distractorPool.add(m);
      }
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final row in filteredPhraseTargets) {
      if (session.length >= limit) break;
      final ps = row.readTable(db.phraseSenses);
      final phr = row.readTable(db.phrases);
      final correctMeaning = (ps.meaningVi?.trim().isNotEmpty == true)
          ? ps.meaningVi!.trim()
          : ps.definitionEn.trim();
      if (correctMeaning.isEmpty) continue;

      final distractors = distractorPool
          .where((m) => m != correctMeaning)
          .toList()
        ..shuffle(rng);
      if (distractors.length < 3) continue;

      final qId = 'syn-weak-phr-${ps.id}';
      final rawOpts = [correctMeaning, ...distractors.take(3)]..shuffle(rng);
      final opts = <QuestionOption>[
        for (var i = 0; i < rawOpts.length; i++)
          QuestionOption(
            id: '$qId-opt-$i',
            questionId: qId,
            optionText: rawOpts[i],
            sortOrder: i,
            isCorrect: rawOpts[i] == correctMeaning ? 1 : 0,
          ),
      ];
      final prog = progByItemId[ps.id];
      final badge = (prog?.isLeech == 1 || (prog?.totalIncorrect ?? 0) > 0)
          ? 'CỤM HAY SAI'
          : 'CỤM ĐANG HỌC';

      session.add(
        QuizQuestionDetail(
          question: Question(
            id: qId,
            targetItemId: ps.id,
            questionType: 'meaning_choice',
            prompt: 'Cụm từ "${phr.phrase}" có nghĩa là gì?',
            explanation: '"${phr.phrase}": $correctMeaning.',
            cefrLevel: ps.cefrLevel ?? phr.cefrLevel,
            contentOrigin: 'app_generated',
            isActive: 1,
            createdAtMs: nowMs,
          ),
          options: opts,
          targetItemTitle: phr.phrase,
          isSynthetic: true,
          badgeLabel: badge,
        ),
      );
    }

    return session;
  }

  Future<List<QuizQuestionDetail>> _synthesizeListeningFromSenses({
    String? cefrLevel,
    int limit = 10,
    Random? random,
  }) async {
    final rng = random ?? Random();
    final sensesQuery = db.select(db.senses)
      ..where((s) => s.meaningVi.isNotNull() & s.meaningVi.isNotIn(const ['']));
    if (cefrLevel != null && cefrLevel.isNotEmpty) {
      sensesQuery.where((s) => s.cefrLevel.equals(cefrLevel));
    }
    sensesQuery
      ..orderBy([(s) => OrderingTerm.random()])
      ..limit(max(30, limit * 4));

    final senses = await sensesQuery.get();
    if (senses.length < 4) return const [];

    final allMeanings = senses
        .map((s) => (s.meaningVi ?? '').trim())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();
    if (allMeanings.length < 4) return const [];

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final session = <QuizQuestionDetail>[];

    for (final s in senses) {
      final hw = await (db.select(
        db.headwords,
      )..where((h) => h.id.equals(s.headwordId))).getSingleOrNull();
      if (hw == null || hw.isArchived == 1) continue;
      final correctMeaning = (s.meaningVi ?? '').trim();
      if (correctMeaning.isEmpty) continue;

      final distractors = allMeanings
          .where((m) => m != correctMeaning)
          .toList()
        ..shuffle(rng);
      if (distractors.length < 3) continue;

      final qId = 'syn-listen-${s.id}';
      final rawOpts = [correctMeaning, ...distractors.take(3)]..shuffle(rng);
      final opts = <QuestionOption>[
        for (var i = 0; i < rawOpts.length; i++)
          QuestionOption(
            id: '$qId-opt-$i',
            questionId: qId,
            optionText: rawOpts[i],
            sortOrder: i,
            isCorrect: rawOpts[i] == correctMeaning ? 1 : 0,
          ),
      ];

      final prons = await (db.select(
        db.pronunciations,
      )..where((p) => p.senseId.equals(s.id) | p.headwordId.equals(hw.id))).get();

      session.add(
        QuizQuestionDetail(
          question: Question(
            id: qId,
            targetItemId: s.id,
            questionType: 'meaning_choice',
            prompt: 'Nghe phát âm và chọn đúng nghĩa của từ vừa đọc:',
            explanation: '"${hw.spelling}" (${s.partOfSpeech}): $correctMeaning.',
            cefrLevel: s.cefrLevel ?? hw.cefrLevel,
            contentOrigin: 'app_generated',
            isActive: 1,
            createdAtMs: nowMs,
          ),
          options: opts,
          targetItemTitle: hw.spelling,
          targetPronunciations: prons,
          audioText: hw.spelling,
          isSynthetic: true,
          badgeLabel: 'NGHE CHỌN',
        ),
      );
      if (session.length >= limit) break;
    }

    return session;
  }

  Future<List<QuizQuestionDetail>> _buildPhrasesQuizSession({
    String? cefrLevel,
    int limit = 10,
    Random? random,
  }) async {
    final rng = random ?? Random();

    final join = db.select(db.phraseSenses).join([
      innerJoin(db.phrases, db.phrases.id.equalsExp(db.phraseSenses.phraseId)),
    ])..where(
      db.phraseSenses.isActive.equals(1) & db.phrases.isArchived.equals(0),
    );

    if (cefrLevel != null && cefrLevel.isNotEmpty) {
      join.where(
        db.phraseSenses.cefrLevel.equals(cefrLevel) |
            db.phrases.cefrLevel.equals(cefrLevel),
      );
    }

    final targetRows = await join.get();
    if (targetRows.isEmpty) return const [];

    // Distractor pool from all active phrase senses so filtered CEFR still gets 4 options
    final distractorRows =
        await (db.select(db.phraseSenses).join([
                innerJoin(
                  db.phrases,
                  db.phrases.id.equalsExp(db.phraseSenses.phraseId),
                ),
              ])
              ..where(
                db.phraseSenses.isActive.equals(1) &
                    db.phrases.isArchived.equals(0),
              )
              ..limit(150))
            .get();

    final pool = <({Phrase phrase, PhraseSense sense})>[
      for (final r in distractorRows)
        (
          phrase: r.readTable(db.phrases),
          sense: r.readTable(db.phraseSenses),
        ),
    ];
    if (pool.length < 4) return const [];

    final candidates = <({Phrase phrase, PhraseSense sense})>[
      for (final r in targetRows)
        (
          phrase: r.readTable(db.phrases),
          sense: r.readTable(db.phraseSenses),
        ),
    ]..shuffle(rng);

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final session = <QuizQuestionDetail>[];
    final seenPhraseIds = <String>{};

    for (final item in candidates) {
      if (session.length >= limit) break;
      if (!seenPhraseIds.add(item.phrase.id)) continue;

      final meaningText = (item.sense.meaningVi?.trim().isNotEmpty == true)
          ? item.sense.meaningVi!.trim()
          : item.sense.definitionEn.trim();
      if (meaningText.isEmpty) continue;

      final typeLabel = switch (item.phrase.phraseType) {
        'phrasal_verb' => 'PHRASAL VERB',
        'idiom' => 'IDIOM',
        'collocation' => 'COLLOCATION',
        'expression' => 'EXPRESSION',
        _ => 'CỤM TỪ',
      };

      final examples =
          await (db.select(db.examples)
                ..where((e) => e.studyItemId.equals(item.sense.id))
                ..limit(1))
              .get();
      final example = examples.isNotEmpty ? examples.first : null;

      // Alternate between Cloze-in-sentence (when example contains the phrase)
      // and Meaning choice for rich variety.
      String? clozeSentence;
      if (example != null && session.length.isOdd) {
        final escaped = RegExp.escape(item.phrase.phrase.trim());
        final pattern = RegExp('\\b$escaped\\b', caseSensitive: false);
        if (pattern.hasMatch(example.englishText)) {
          clozeSentence = example.englishText.replaceFirst(pattern, '_____');
        }
      }

      final qId = 'syn-phrase-${item.sense.id}-${session.length}';
      final cefr = item.sense.cefrLevel ?? item.phrase.cefrLevel;

      if (clozeSentence != null) {
        // Cloze choice: choose the right English phrase for the sentence
        final sameTypePhrases = pool
            .where(
              (p) =>
                  p.phrase.id != item.phrase.id &&
                  p.phrase.phraseType == item.phrase.phraseType,
            )
            .map((p) => p.phrase.phrase)
            .toSet()
            .toList()
          ..shuffle(rng);
        final fallbackPhrases = pool
            .where((p) => p.phrase.id != item.phrase.id)
            .map((p) => p.phrase.phrase)
            .toSet()
            .toList()
          ..shuffle(rng);

        final distractors = <String>[
          ...sameTypePhrases.take(3),
          for (final f in fallbackPhrases)
            if (f != item.phrase.phrase && !sameTypePhrases.take(3).contains(f))
              f,
        ].take(3).toList();
        if (distractors.length < 3) continue;

        final rawOpts = [item.phrase.phrase, ...distractors]..shuffle(rng);
        final opts = <QuestionOption>[
          for (var i = 0; i < rawOpts.length; i++)
            QuestionOption(
              id: '$qId-opt-$i',
              questionId: qId,
              optionText: rawOpts[i],
              sortOrder: i,
              isCorrect: rawOpts[i] == item.phrase.phrase ? 1 : 0,
            ),
        ];

        final viNote = (example?.vietnameseText?.trim().isNotEmpty == true)
            ? '\nDịch câu: ${example!.vietnameseText}'
            : '';

        session.add(
          QuizQuestionDetail(
            question: Question(
              id: qId,
              targetItemId: item.sense.id,
              questionType: 'cloze_choice',
              prompt:
                  'Chọn cụm từ thích hợp điền vào chỗ trống:\n"$clozeSentence"',
              explanation: '"${item.phrase.phrase}" = $meaningText.$viNote',
              cefrLevel: cefr,
              contentOrigin: 'app_generated',
              isActive: 1,
              createdAtMs: nowMs,
            ),
            options: opts,
            targetItemTitle: item.phrase.phrase,
            isSynthetic: true,
            badgeLabel: typeLabel,
          ),
        );
      } else {
        // Meaning choice: choose the right Vietnamese meaning for the phrase
        final distractorMeanings = pool
            .where((p) => p.phrase.id != item.phrase.id)
            .map(
              (p) => (p.sense.meaningVi?.trim().isNotEmpty == true)
                  ? p.sense.meaningVi!.trim()
                  : p.sense.definitionEn.trim(),
            )
            .where((m) => m.isNotEmpty && m != meaningText)
            .toSet()
            .toList()
          ..shuffle(rng);
        if (distractorMeanings.length < 3) continue;

        final rawOpts = [meaningText, ...distractorMeanings.take(3)]
          ..shuffle(rng);
        final opts = <QuestionOption>[
          for (var i = 0; i < rawOpts.length; i++)
            QuestionOption(
              id: '$qId-opt-$i',
              questionId: qId,
              optionText: rawOpts[i],
              sortOrder: i,
              isCorrect: rawOpts[i] == meaningText ? 1 : 0,
            ),
        ];

        final exSnippet = example != null ? '\nVí dụ: "${example.englishText}"' : '';

        session.add(
          QuizQuestionDetail(
            question: Question(
              id: qId,
              targetItemId: item.sense.id,
              questionType: 'meaning_choice',
              prompt:
                  'Cụm từ "${item.phrase.phrase}" có nghĩa là gì?$exSnippet',
              explanation:
                  '"${item.phrase.phrase}" ($typeLabel): $meaningText.',
              cefrLevel: cefr,
              contentOrigin: 'app_generated',
              isActive: 1,
              createdAtMs: nowMs,
            ),
            options: opts,
            targetItemTitle: item.phrase.phrase,
            isSynthetic: true,
            badgeLabel: typeLabel,
          ),
        );
      }
    }

    return session;
  }

  /// Submits either a DB-stored question or a synthetic (Phrases / Listening)
  /// question while recording FSRS learning progress cleanly.
  Future<QuizAnswerResult> submitQuizDetailAnswer({
    required QuizQuestionDetail detail,
    required String selectedOptionId,
    required int elapsedMs,
  }) async {
    if (!detail.isSynthetic) {
      return submitQuizAnswer(
        questionId: detail.question.id,
        selectedOptionId: selectedOptionId,
        elapsedMs: elapsedMs,
      );
    }

    final correctOpt = detail.correctOption;
    if (correctOpt == null) {
      throw StateError('Question ${detail.question.id} has no correct option!');
    }
    final isCorrect = selectedOptionId == correctOpt.id;
    final quality = isCorrect ? 4 : 1;

    if (detail.question.targetItemId != null) {
      await reviewRepo.submitReviewResult(
        studyItemId: detail.question.targetItemId!,
        quality: quality,
        studyMode: 'quiz',
        elapsedMs: elapsedMs,
        isCorrect: isCorrect ? 1 : 0,
      );
    }

    return QuizAnswerResult(
      isCorrect: isCorrect,
      explanation:
          detail.question.explanation ??
          (isCorrect
              ? 'Chính xác!'
              : 'Đáp án đúng là: ${correctOpt.optionText}'),
      correctOptionId: correctOpt.id,
    );
  }

  Future<QuizAnswerResult> submitQuizAnswer({
    required String questionId,
    required String selectedOptionId,
    required int elapsedMs,
  }) async {
    final q = await (db.select(
      db.questions,
    )..where((tbl) => tbl.id.equals(questionId))).getSingle();
    final options = await (db.select(
      db.questionOptions,
    )..where((tbl) => tbl.questionId.equals(questionId))).get();

    final correctOpt = options.firstWhere(
      (o) => o.isCorrect == 1,
      orElse: () =>
          throw StateError('Question $questionId has no correct option!'),
    );

    final isCorrect = (selectedOptionId == correctOpt.id);
    final quality = isCorrect ? 4 : 1;

    if (q.targetItemId != null) {
      await reviewRepo.submitReviewResult(
        studyItemId: q.targetItemId!,
        quality: quality,
        studyMode: 'quiz',
        elapsedMs: elapsedMs,
        questionId: questionId,
        selectedOptionId: selectedOptionId,
        isCorrect: isCorrect ? 1 : 0,
      );
    }

    return QuizAnswerResult(
      isCorrect: isCorrect,
      explanation:
          q.explanation ??
          (isCorrect
              ? 'Chính xác!'
              : 'Đáp án đúng là: ${correctOpt.optionText}'),
      correctOptionId: correctOpt.id,
    );
  }

  /// Builds a 15-question CEFR Vocabulary Placement Test (3 questions per level
  /// A1–C1) to diagnose vocabulary level and recommend `preferredCefr`.
  Future<List<QuizQuestionDetail>> buildVocabPlacementTest({
    int perLevel = 3,
    Random? random,
  }) async {
    const levels = ['A1', 'A2', 'B1', 'B2', 'C1'];
    final results = <QuizQuestionDetail>[];
    final seenIds = <String>{};

    for (final level in levels) {
      final rows =
          await (db.select(db.questions)
                ..where(
                  (q) => q.isActive.equals(1) & q.cefrLevel.equals(level),
                )
                ..orderBy([(q) => OrderingTerm.random()])
                ..limit(perLevel * 3))
              .get();

      var pickedForLevel = 0;
      for (final q in rows) {
        if (pickedForLevel >= perLevel) break;
        if (seenIds.contains(q.id)) continue;
        final hydrated = await _hydrateStoredQuestion(q);
        if (hydrated == null) continue;
        seenIds.add(q.id);
        results.add(hydrated);
        pickedForLevel++;
      }

      // Fallback: synthesize from senses of that CEFR level if question table is sparse
      if (pickedForLevel < perLevel) {
        final synth = await _synthesizeListeningFromSenses(
          cefrLevel: level,
          limit: perLevel - pickedForLevel,
          random: random,
        );
        for (final item in synth) {
          if (seenIds.add(item.question.id)) {
            results.add(
              QuizQuestionDetail(
                question: Question(
                  id: item.question.id,
                  targetItemId: item.question.targetItemId,
                  questionType: 'meaning_choice',
                  prompt:
                      'Từ "${item.targetItemTitle ?? ''}" có nghĩa là gì?',
                  explanation: item.question.explanation,
                  cefrLevel: level,
                  contentOrigin: 'app_generated',
                  isActive: 1,
                  createdAtMs: item.question.createdAtMs,
                ),
                options: item.options,
                targetItemTitle: item.targetItemTitle,
                targetPronunciations: item.targetPronunciations,
                isSynthetic: true,
                badgeLabel: 'XẾP LOẠI $level',
              ),
            );
          }
        }
      }
    }

    return results;
  }
}
