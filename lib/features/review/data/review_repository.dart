import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/sm2_scheduler.dart';

class ReviewItemCandidate {
  final StudyItem studyItem;
  final LearningProgressData progress;
  final String title; // Spelling or phrase
  final String posOrType;
  final String definitionEn;
  final String? meaningVi;
  final String? cefrLevel;
  final List<String> exampleTexts;
  final List<String> exampleTranslations;
  final double priorityScore;

  const ReviewItemCandidate({
    required this.studyItem,
    required this.progress,
    required this.title,
    required this.posOrType,
    required this.definitionEn,
    this.meaningVi,
    this.cefrLevel,
    this.exampleTexts = const [],
    this.exampleTranslations = const [],
    required this.priorityScore,
  });
}

class DailyStudyProgress {
  final int reviewedToday;
  final int learnedNewToday;
  final int streakDays;

  const DailyStudyProgress({
    required this.reviewedToday,
    required this.learnedNewToday,
    required this.streakDays,
  });
}

class ReviewRepository {
  final AppDatabase db;
  final _uuid = const Uuid();

  ReviewRepository(this.db);

  Expression<bool> _isDue(int nowMs) =>
      db.learningProgress.dueAtMs.isNull() |
      db.learningProgress.dueAtMs.isSmallerOrEqualValue(nowMs);

  Expression<bool> _isStartedDue(int nowMs) =>
      db.learningProgress.status.isNotValue('new') &
      db.learningProgress.dueAtMs.isNotNull() &
      db.learningProgress.dueAtMs.isSmallerOrEqualValue(nowMs);

  Stream<int> watchDueCount() {
    final count = db.learningProgress.studyItemId.count();
    final query = db.selectOnly(db.learningProgress)
      ..addColumns([count])
      ..where(_isDue(DateTime.now().millisecondsSinceEpoch));
    return query.watchSingle().map((row) => row.read(count) ?? 0);
  }

  /// Watches only items that the user has already started learning and are due.
  Stream<int> watchStartedDueCount() {
    final count = db.learningProgress.studyItemId.count();
    final query = db.selectOnly(db.learningProgress)
      ..addColumns([count])
      ..where(_isStartedDue(DateTime.now().millisecondsSinceEpoch));
    return query.watchSingle().map((row) => row.read(count) ?? 0);
  }

  /// Due (or never-reviewed) items of non-archived words and phrases, highest
  /// priority first. A fixed handful of queries regardless of dictionary size.
  Future<List<ReviewItemCandidate>> getDueReviewItems({
    int limit = 20,
    List<String> preferredCefr = const [],
    List<String> preferredTags = const [],
  }) {
    return _fetchDueReviewItems(
      limit: limit,
      preferredCefr: preferredCefr,
      preferredTags: preferredTags,
      startedOnly: false,
    );
  }

  /// Strictly items already started (`status != 'new'`) whose SM-2 `dueAtMs`
  /// has arrived.
  Future<List<ReviewItemCandidate>> getStartedDueReviewItems({
    int limit = 20,
    List<String> preferredCefr = const [],
    List<String> preferredTags = const [],
  }) {
    return _fetchDueReviewItems(
      limit: limit,
      preferredCefr: preferredCefr,
      preferredTags: preferredTags,
      startedOnly: true,
    );
  }

  Future<List<ReviewItemCandidate>> _fetchDueReviewItems({
    required int limit,
    required List<String> preferredCefr,
    required List<String> preferredTags,
    required bool startedOnly,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final lp = db.learningProgress;
    final duePredicate = startedOnly ? _isStartedDue(now) : _isDue(now);

    final preferredTagItems = preferredTags.isEmpty
        ? const <String>{}
        : (await (db.select(
            db.itemTags,
          )..where((t) => t.tagId.isIn(preferredTags))).get())
              .map((t) => t.studyItemId)
              .toSet();

    final List<ReviewItemCandidate> candidates = [];

    void add(
      TypedResult row, {
      required String title,
      required String posOrType,
      required String definitionEn,
      String? meaningVi,
      String? cefr,
    }) {
      final prog = row.readTable(lp);
      candidates.add(
        ReviewItemCandidate(
          studyItem: row.readTable(db.studyItems),
          progress: prog,
          title: title,
          posOrType: posOrType,
          definitionEn: definitionEn,
          meaningVi: meaningVi,
          cefrLevel: cefr,
          exampleTexts: [],
          exampleTranslations: [],
          priorityScore: Sm2Scheduler.calculatePriorityScore(
            dueAtMs: prog.dueAtMs,
            totalCorrect: prog.totalCorrect,
            totalIncorrect: prog.totalIncorrect,
            lapses: prog.lapses,
            nowMs: now,
            isUserPreference:
                (cefr != null && preferredCefr.contains(cefr)) ||
                preferredTagItems.contains(prog.studyItemId),
          ),
        ),
      );
    }

    final senseRows =
        await (db.select(lp).join([
              innerJoin(db.studyItems, db.studyItems.id.equalsExp(lp.studyItemId)),
              innerJoin(db.senses, db.senses.id.equalsExp(lp.studyItemId)),
              innerJoin(
                db.headwords,
                db.headwords.id.equalsExp(db.senses.headwordId),
              ),
            ])..where(duePredicate & db.headwords.isArchived.equals(0)))
            .get();
    for (final row in senseRows) {
      final sense = row.readTable(db.senses);
      final hw = row.readTable(db.headwords);
      add(
        row,
        title: hw.spelling,
        posOrType: sense.partOfSpeech,
        definitionEn: sense.definitionEn,
        meaningVi: sense.meaningVi,
        cefr: sense.cefrLevel ?? hw.cefrLevel,
      );
    }

    final phraseRows =
        await (db.select(lp).join([
              innerJoin(db.studyItems, db.studyItems.id.equalsExp(lp.studyItemId)),
              innerJoin(
                db.phraseSenses,
                db.phraseSenses.id.equalsExp(lp.studyItemId),
              ),
              innerJoin(
                db.phrases,
                db.phrases.id.equalsExp(db.phraseSenses.phraseId),
              ),
            ])..where(duePredicate & db.phrases.isArchived.equals(0)))
            .get();
    for (final row in phraseRows) {
      final ps = row.readTable(db.phraseSenses);
      final phrase = row.readTable(db.phrases);
      add(
        row,
        title: phrase.phrase,
        posOrType: phrase.phraseType,
        definitionEn: ps.definitionEn,
        meaningVi: ps.meaningVi,
        cefr: ps.cefrLevel ?? phrase.cefrLevel,
      );
    }

    candidates.sort((a, b) => b.priorityScore.compareTo(a.priorityScore));
    final top = candidates.take(limit).toList();
    await _hydrateExamples(top);
    return top;
  }

  /// Picks random never-studied (`status == 'new'`) words respecting
  /// [preferredCefr] and deduplicating by headwordId. Falls back to all levels
  /// if [preferredCefr] yields no matches.
  Future<List<ReviewItemCandidate>> getNewWordsToLearn({
    int limit = 10,
    List<String> preferredCefr = const [],
    List<String> preferredTags = const [],
  }) async {
    if (limit <= 0) return const [];
    final normalizedCefr = preferredCefr
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    Future<List<ReviewItemCandidate>> queryNew(List<String> cefrFilter) async {
      final lp = db.learningProgress;
      Expression<bool> whereExpr =
          lp.status.equals('new') &
          db.senses.isActive.equals(1) &
          db.headwords.isArchived.equals(0);
      if (cefrFilter.isNotEmpty) {
        whereExpr =
            whereExpr &
            (db.senses.cefrLevel.isIn(cefrFilter) |
                (db.senses.cefrLevel.isNull() &
                    db.headwords.cefrLevel.isIn(cefrFilter)));
      }

      final rows =
          await (db.select(lp).join([
                innerJoin(
                  db.studyItems,
                  db.studyItems.id.equalsExp(lp.studyItemId),
                ),
                innerJoin(db.senses, db.senses.id.equalsExp(lp.studyItemId)),
                innerJoin(
                  db.headwords,
                  db.headwords.id.equalsExp(db.senses.headwordId),
                ),
              ])
                ..where(whereExpr)
                ..orderBy([OrderingTerm.random()])
                ..limit(limit * 3))
              .get();

      final seenHeadwords = <String>{};
      final picked = <ReviewItemCandidate>[];
      for (final row in rows) {
        if (picked.length >= limit) break;
        final sense = row.readTable(db.senses);
        final hw = row.readTable(db.headwords);
        if (!seenHeadwords.add(hw.id)) continue;
        final prog = row.readTable(lp);
        picked.add(
          ReviewItemCandidate(
            studyItem: row.readTable(db.studyItems),
            progress: prog,
            title: hw.spelling,
            posOrType: sense.partOfSpeech,
            definitionEn: sense.definitionEn,
            meaningVi: sense.meaningVi,
            cefrLevel: sense.cefrLevel ?? hw.cefrLevel,
            exampleTexts: [],
            exampleTranslations: [],
            priorityScore: 0,
          ),
        );
      }
      return picked;
    }

    var results = await queryNew(normalizedCefr);
    if (results.isEmpty && normalizedCefr.isNotEmpty) {
      results = await queryNew(const []);
    }

    await _hydrateExamples(results);
    return results;
  }

  Future<void> _hydrateExamples(List<ReviewItemCandidate> items) async {
    if (items.isEmpty) return;
    final byId = {for (final c in items) c.studyItem.id: c};
    final examples =
        await (db.select(db.examples)
              ..where((e) => e.studyItemId.isIn(byId.keys))
              ..orderBy([(e) => OrderingTerm(expression: e.sortOrder)]))
            .get();
    for (final e in examples) {
      final candidate = byId[e.studyItemId]!;
      if (candidate.exampleTexts.length < 2) {
        candidate.exampleTexts.add(e.englishText);
        candidate.exampleTranslations.add(e.vietnameseText ?? '');
      }
    }
  }

  Future<void> markAsMastered(String studyItemId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    const masteredIntervalDays = 180.0;
    final dueAt = now + (masteredIntervalDays * 86400 * 1000).round();

    await db.transaction(() async {
      final currentProg = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

      await db
          .into(db.learningProgress)
          .insertOnConflictUpdate(
            LearningProgressCompanion.insert(
              studyItemId: studyItemId,
              status: 'mastered',
              repetitionCount: const Value(5),
              intervalDays: const Value(masteredIntervalDays),
              easeFactor: const Value(2.5),
              lapses: Value(currentProg?.lapses ?? 0),
              dueAtMs: Value(dueAt),
              lastReviewedAtMs: Value(now),
              totalCorrect: Value((currentProg?.totalCorrect ?? 0) + 1),
              totalIncorrect: Value(currentProg?.totalIncorrect ?? 0),
              isFavorite: Value(currentProg?.isFavorite ?? 0),
              updatedAtMs: now,
            ),
          );

      await db
          .into(db.reviewEvents)
          .insert(
            ReviewEventsCompanion.insert(
              id: _uuid.v4(),
              studyItemId: studyItemId,
              isCorrect: const Value(1),
              quality: const Value(5),
              studyMode: 'mastered_skip',
              answeredAtMs: now,
            ),
          );
    });
  }

  Future<DailyStudyProgress> getDailyStudyProgress({DateTime? now}) async {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);

    final rows = await (db.selectOnly(db.reviewEvents)
          ..addColumns([
            db.reviewEvents.answeredAtMs,
            db.reviewEvents.studyMode,
          ]))
        .get();

    int reviewedToday = 0;
    int learnedNewToday = 0;
    final activeDates = <DateTime>{};

    for (final row in rows) {
      final ts = row.read(db.reviewEvents.answeredAtMs);
      if (ts == null) continue;
      final dt = DateTime.fromMillisecondsSinceEpoch(ts);
      final day = DateTime(dt.year, dt.month, dt.day);
      activeDates.add(day);
      if (day == today) {
        reviewedToday++;
        if (row.read(db.reviewEvents.studyMode) == 'learn_new') {
          learnedNewToday++;
        }
      }
    }

    var streakDays = 0;
    var cursor = activeDates.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    while (activeDates.contains(cursor)) {
      streakDays++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return DailyStudyProgress(
      reviewedToday: reviewedToday,
      learnedNewToday: learnedNewToday,
      streakDays: streakDays,
    );
  }

  Future<void> submitReviewResult({
    required String studyItemId,
    required int quality, // 0 to 5
    required String studyMode, // review, quiz, notification, self_rating
    int? elapsedMs,
    String? questionId,
    String? selectedOptionId,
    int? isCorrect,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction(() async {
      final currentProg = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

      final schedResult = Sm2Scheduler.calculateNextSchedule(
        quality: quality,
        currentRepetition: currentProg?.repetitionCount ?? 0,
        currentIntervalDays: currentProg?.intervalDays ?? 0.0,
        currentEaseFactor: currentProg?.easeFactor ?? 2.5,
        currentLapses: currentProg?.lapses ?? 0,
        currentTotalCorrect: currentProg?.totalCorrect ?? 0,
        currentTotalIncorrect: currentProg?.totalIncorrect ?? 0,
        nowMs: now,
      );

      await db
          .into(db.learningProgress)
          .insertOnConflictUpdate(
            LearningProgressCompanion.insert(
              studyItemId: studyItemId,
              status: schedResult.status,
              repetitionCount: Value(schedResult.repetitionCount),
              intervalDays: Value(schedResult.intervalDays),
              easeFactor: Value(schedResult.easeFactor),
              lapses: Value(schedResult.lapses),
              dueAtMs: Value(schedResult.dueAtMs),
              lastReviewedAtMs: Value(now),
              totalCorrect: Value(schedResult.totalCorrect),
              totalIncorrect: Value(schedResult.totalIncorrect),
              isFavorite: Value(currentProg?.isFavorite ?? 0),
              updatedAtMs: now,
            ),
          );

      await db
          .into(db.reviewEvents)
          .insert(
            ReviewEventsCompanion.insert(
              id: _uuid.v4(),
              studyItemId: studyItemId,
              questionId: Value(questionId),
              selectedOptionId: Value(selectedOptionId),
              isCorrect: Value(isCorrect ?? (quality >= 3 ? 1 : 0)),
              quality: Value(quality),
              elapsedMs: Value(elapsedMs),
              studyMode: studyMode,
              answeredAtMs: now,
            ),
          );
    });
  }

  Future<Map<String, int>> getLearningStats() async {
    final lp = db.learningProgress;
    final count = lp.studyItemId.count();
    final rows =
        await (db.selectOnly(lp)
              ..addColumns([lp.status, count])
              ..groupBy([lp.status]))
            .get();
    final byStatus = {
      for (final r in rows) r.read(lp.status)!: r.read(count) ?? 0,
    };

    return {
      'total': byStatus.values.fold(0, (a, b) => a + b),
      for (final s in const ['new', 'learning', 'review', 'mastered'])
        s: byStatus[s] ?? 0,
    };
  }
}
