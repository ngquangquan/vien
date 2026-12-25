import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_service.dart';
import '../../settings/data/settings_repository.dart';
import '../domain/fsrs_scheduler.dart';
import '../domain/learning_session_engine.dart';

/// Where the words of a study session come from.
enum ReviewSessionMode {
  /// Working set of new words + due reviews + spot-checks (recommended).
  smartMix,

  /// Short ~2–5 minute session capped at 8 items.
  quickReview,

  /// Only due reviews (plus words being relearned and spot-checks).
  dueReview,

  /// Only new words & phrases through the working set.
  learnNew,

  /// Only words flagged as hard (many lapses).
  leeches,
}

class ReviewItemCandidate {
  final StudyItem studyItem;
  final LearningProgressData progress;
  final String? headwordId;
  final String title; // Spelling or phrase
  final String posOrType;
  final String definitionEn;
  final String? meaningVi;
  final String? cefrLevel;
  final List<String> exampleTexts;
  final List<String> exampleTranslations;
  final List<String> inflections;
  final List<Pronunciation> pronunciations;
  final double priorityScore;
  final bool fromNotification;

  ReviewItemCandidate({
    required this.studyItem,
    required this.progress,
    this.headwordId,
    required this.title,
    required this.posOrType,
    required this.definitionEn,
    this.meaningVi,
    this.cefrLevel,
    List<String>? exampleTexts,
    List<String>? exampleTranslations,
    List<String>? inflections,
    List<Pronunciation>? pronunciations,
    required this.priorityScore,
    this.fromNotification = false,
  }) : exampleTexts = exampleTexts ?? [],
       exampleTranslations = exampleTranslations ?? [],
       inflections = inflections ?? [],
       pronunciations = pronunciations ?? [];

  String? get mnemonic => progress.mnemonic;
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

/// 7-day workload forecast + actual retention rate over the last 30 days.
class StudyAnalytics {
  /// Number of items due on each day starting today (`[0]` includes overdue).
  final List<int> next7DaysDue;

  /// Completed review/quiz events over the past 7 days (`[0]` = 6 days ago,
  /// `[6]` = today).
  final List<int> past7DaysReviews;

  /// Empirical recall accuracy in `[0.0, 1.0]` over the past 30 days, or
  /// `null` if no review events exist yet.
  final double? retentionRate30d;
  final int totalReviews30d;

  const StudyAnalytics({
    required this.next7DaysDue,
    this.past7DaysReviews = const [0, 0, 0, 0, 0, 0, 0],
    required this.retentionRate30d,
    required this.totalReviews30d,
  });

  static const empty = StudyAnalytics(
    next7DaysDue: [0, 0, 0, 0, 0, 0, 0],
    past7DaysReviews: [0, 0, 0, 0, 0, 0, 0],
    retentionRate30d: null,
    totalReviews30d: 0,
  );
}

/// Everything a [LearningSessionEngine] needs to run one session.
class SessionPlan {
  /// Items left mid-way in the working set by a previous session.
  final List<ReviewItemCandidate> resumeLearning;
  final List<ReviewItemCandidate> newWords;
  final List<ReviewItemCandidate> reviews;
  final List<ReviewItemCandidate> spotChecks;
  final List<DistractorEntry> distractors;
  final String? focusStudyItemId;

  /// Adaptive load-balancing telemetry for transparent UI messaging.
  final int weakVocabCount;
  final int weakGrammarCount;
  final bool newWordsThrottled;
  final bool newWordsPaused;
  final StudyFocusMode focusMode;

  const SessionPlan({
    this.resumeLearning = const [],
    this.newWords = const [],
    this.reviews = const [],
    this.spotChecks = const [],
    this.distractors = const [],
    this.focusStudyItemId,
    this.weakVocabCount = 0,
    this.weakGrammarCount = 0,
    this.newWordsThrottled = false,
    this.newWordsPaused = false,
    this.focusMode = StudyFocusMode.balanced,
  });

  bool get isEmpty =>
      resumeLearning.isEmpty &&
      newWords.isEmpty &&
      reviews.isEmpty &&
      spotChecks.isEmpty;

  LearningSessionEngine toEngine({
    Random? random,
    bool allowListening = true,
  }) => LearningSessionEngine(
    resumeLearning: resumeLearning,
    newWords: newWords,
    reviews: reviews,
    spotChecks: spotChecks,
    distractors: distractors,
    focusStudyItemId: focusStudyItemId,
    random: random,
    allowListening: allowListening,
  );
}

class ReviewRepository {
  final AppDatabase db;
  final _uuid = const Uuid();

  /// Lapses after which an item is flagged as a hard word (leech).
  static const int leechLapseThreshold = 4;

  /// Study modes of intermediate working-set answers. They are logged for
  /// statistics but don't count toward the daily goal (one word produces
  /// several of them).
  static const Set<String> intermediateStudyModes = {
    'learning_step',
    'relearn',
  };

  ReviewRepository(this.db);

  Expression<bool> _isStartedDue(int nowMs) =>
      db.learningProgress.status.isNotValue('new') &
      db.learningProgress.learningStep.isNull() &
      db.learningProgress.dueAtMs.isNotNull() &
      db.learningProgress.dueAtMs.isSmallerOrEqualValue(nowMs);

  /// Watches only items that the user has already started learning and are due.
  /// Evaluates current time on every stream emission so the cutoff never goes stale.
  Stream<int> watchStartedDueCount() {
    final query = db.selectOnly(db.learningProgress)
      ..addColumns([db.learningProgress.dueAtMs])
      ..where(
        db.learningProgress.status.isNotValue('new') &
            db.learningProgress.learningStep.isNull() &
            db.learningProgress.dueAtMs.isNotNull(),
      );
    return query.watch().map((rows) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      var due = 0;
      for (final row in rows) {
        final dueAt = row.read(db.learningProgress.dueAtMs);
        if (dueAt != null && dueAt <= nowMs) due++;
      }
      return due;
    });
  }

  Future<int> _countStartedDue(int nowMs) async {
    final count = db.learningProgress.studyItemId.count();
    final row =
        await (db.selectOnly(db.learningProgress)
              ..addColumns([count])
              ..where(_isStartedDue(nowMs)))
            .getSingle();
    return row.read(count) ?? 0;
  }

  /// Counts started vocabulary/phrase items that are not yet solidly learned:
  /// currently `learning`, due for FSRS review, flagged as leeches, or having
  /// repeated lapses (>= 2).
  Future<int> _countWeakVocabLoad(int nowMs) async {
    final lp = db.learningProgress;
    final count = lp.studyItemId.count();
    final whereExpr =
        lp.status.isNotValue('new') &
        (lp.status.equals('learning') |
            lp.isLeech.equals(1) |
            lp.lapses.isBiggerOrEqualValue(2) |
            (lp.dueAtMs.isNotNull() & lp.dueAtMs.isSmallerOrEqualValue(nowMs)));
    final row =
        await (db.selectOnly(lp)
              ..addColumns([count])
              ..where(whereExpr))
            .getSingle();
    return row.read(count) ?? 0;
  }

  /// Loads extra weak items (leeches / learning / high lapses) not yet due so
  /// consolidation-heavy sessions reinforce shaky vocabulary instead of dumping
  /// more new words.
  Future<List<ReviewItemCandidate>> _getWeakReinforcementItems({
    required int limit,
    required int nowMs,
    List<String> preferredCefr = const [],
    Set<String> preferredTagItems = const {},
  }) async {
    if (limit <= 0) return const [];
    final lp = db.learningProgress;
    final candidates = await _loadCandidates(
      progressFilter:
          lp.status.isNotValue('new') &
          lp.learningStep.isNull() &
          (lp.status.equals('learning') |
              lp.isLeech.equals(1) |
              lp.lapses.isBiggerOrEqualValue(2)),
      nowMs: nowMs,
      preferredCefr: preferredCefr,
      preferredTagItems: preferredTagItems,
    );
    candidates.sort((a, b) {
      final leechCmp = b.progress.isLeech.compareTo(a.progress.isLeech);
      if (leechCmp != 0) return leechCmp;
      final lapseCmp = b.progress.lapses.compareTo(a.progress.lapses);
      if (lapseCmp != 0) return lapseCmp;
      return b.priorityScore.compareTo(a.priorityScore);
    });
    final top = candidates.take(limit).toList();
    await _hydrateDetails(top);
    return top;
  }

  /// Loads words and phrases whose progress matches [progressFilter].
  /// Archived entries are always skipped; inactive senses when [activeOnly].
  Future<List<ReviewItemCandidate>> _loadCandidates({
    required Expression<bool> progressFilter,
    required int nowMs,
    bool activeOnly = false,
    int? randomLimit,
    List<String> preferredCefr = const [],
    Set<String> preferredTagItems = const {},
  }) async {
    final lp = db.learningProgress;
    final candidates = <ReviewItemCandidate>[];

    void add(
      TypedResult row, {
      String? headwordId,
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
          headwordId: headwordId,
          title: title,
          posOrType: posOrType,
          definitionEn: definitionEn,
          meaningVi: meaningVi,
          cefrLevel: cefr,
          priorityScore: FsrsScheduler.calculatePriorityScore(
            dueAtMs: prog.dueAtMs,
            lastReviewedAtMs: prog.lastReviewedAtMs,
            stability: prog.fsrsStability,
            intervalDays: prog.intervalDays,
            totalCorrect: prog.totalCorrect,
            totalIncorrect: prog.totalIncorrect,
            lapses: prog.lapses,
            nowMs: nowMs,
            isUserPreference:
                (cefr != null && preferredCefr.contains(cefr)) ||
                preferredTagItems.contains(prog.studyItemId),
          ),
        ),
      );
    }

    Expression<bool> senseWhere =
        progressFilter & db.headwords.isArchived.equals(0);
    if (activeOnly) senseWhere = senseWhere & db.senses.isActive.equals(1);
    final senseQuery = db.select(lp).join([
      innerJoin(db.studyItems, db.studyItems.id.equalsExp(lp.studyItemId)),
      innerJoin(db.senses, db.senses.id.equalsExp(lp.studyItemId)),
      innerJoin(db.headwords, db.headwords.id.equalsExp(db.senses.headwordId)),
    ])..where(senseWhere);
    if (randomLimit != null) {
      senseQuery
        ..orderBy([OrderingTerm.random()])
        ..limit(randomLimit);
    }
    for (final row in await senseQuery.get()) {
      final sense = row.readTable(db.senses);
      final hw = row.readTable(db.headwords);
      add(
        row,
        headwordId: hw.id,
        title: hw.spelling,
        posOrType: sense.partOfSpeech,
        definitionEn: sense.definitionEn,
        meaningVi: sense.meaningVi,
        cefr: sense.cefrLevel ?? hw.cefrLevel,
      );
    }

    Expression<bool> phraseWhere =
        progressFilter & db.phrases.isArchived.equals(0);
    if (activeOnly) {
      phraseWhere = phraseWhere & db.phraseSenses.isActive.equals(1);
    }
    final phraseQuery = db.select(lp).join([
      innerJoin(db.studyItems, db.studyItems.id.equalsExp(lp.studyItemId)),
      innerJoin(db.phraseSenses, db.phraseSenses.id.equalsExp(lp.studyItemId)),
      innerJoin(db.phrases, db.phrases.id.equalsExp(db.phraseSenses.phraseId)),
    ])..where(phraseWhere);
    if (randomLimit != null) {
      phraseQuery
        ..orderBy([OrderingTerm.random()])
        ..limit(randomLimit);
    }
    for (final row in await phraseQuery.get()) {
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

    return candidates;
  }

  Future<Set<String>> _preferredTagItems(List<String> preferredTags) async {
    if (preferredTags.isEmpty) return const {};
    final rows = await (db.select(
      db.itemTags,
    )..where((t) => t.tagId.isIn(preferredTags))).get();
    return rows.map((t) => t.studyItemId).toSet();
  }

  /// Loads a single study item candidate (sense or phrase) by its [studyItemId].
  Future<ReviewItemCandidate?> getCandidateByStudyItemId(
    String studyItemId,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = await _loadCandidates(
      progressFilter: db.learningProgress.studyItemId.equals(studyItemId),
      nowMs: now,
    );
    if (items.isEmpty) return null;
    await _hydrateDetails(items);
    return items.first;
  }

  /// Strictly items already started (`status != 'new'`), not currently in the
  /// working set, whose FSRS `dueAtMs` has arrived.
  Future<List<ReviewItemCandidate>> getStartedDueReviewItems({
    int limit = 20,
    List<String> preferredCefr = const [],
    List<String> preferredTags = const [],
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final candidates = await _loadCandidates(
      progressFilter: _isStartedDue(now),
      nowMs: now,
      preferredCefr: preferredCefr,
      preferredTagItems: await _preferredTagItems(preferredTags),
    );
    candidates.sort((a, b) => b.priorityScore.compareTo(a.priorityScore));
    final top = candidates.take(limit).toList();
    await _hydrateDetails(top);
    return top;
  }

  /// Items left mid-way in the working set (new words being learned or
  /// forgotten words being relearned), most advanced first.
  Future<List<ReviewItemCandidate>> getLearningInProgress({
    int limit = 20,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = await _loadCandidates(
      progressFilter: db.learningProgress.learningStep.isNotNull(),
      nowMs: now,
    );
    items.sort(
      (a, b) => (b.progress.learningStep ?? 0).compareTo(
        a.progress.learningStep ?? 0,
      ),
    );
    final top = items.take(limit).toList();
    await _hydrateDetails(top);
    return top;
  }

  /// Picks well-known items that are NOT due yet for a random confirmation.
  /// Items not checked for a long time, or forgotten often, are more likely.
  Future<List<ReviewItemCandidate>> getSpotCheckCandidates({
    int limit = 2,
    DateTime? now,
    Random? random,
  }) async {
    if (limit <= 0) return const [];
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final recentCutoff = nowMs - 3 * FsrsScheduler.msPerDay;
    final lp = db.learningProgress;

    final pool = await _loadCandidates(
      progressFilter:
          lp.learningStep.isNull() &
          lp.dueAtMs.isBiggerThanValue(nowMs) &
          (lp.status.equals('mastered') |
              lp.intervalDays.isBiggerOrEqualValue(
                FsrsScheduler.masteredIntervalDays,
              )) &
          (lp.lastSpotCheckAtMs.isNull() |
              lp.lastSpotCheckAtMs.isSmallerThanValue(recentCutoff)),
      nowMs: nowMs,
      activeOnly: true,
      randomLimit: max(30, limit * 15),
    );
    if (pool.isEmpty) return const [];

    final rng = random ?? Random();
    double weightOf(ReviewItemCandidate c) {
      final lastSeen = max(
        c.progress.lastReviewedAtMs ?? 0,
        c.progress.lastSpotCheckAtMs ?? 0,
      );
      final daysSince = lastSeen == 0
          ? 30.0
          : (nowMs - lastSeen) / FsrsScheduler.msPerDay;
      return 1.0 + daysSince / 7.0 + c.progress.lapses;
    }

    final picked = <ReviewItemCandidate>[];
    final remaining = [...pool];
    while (picked.length < limit && remaining.isNotEmpty) {
      final weights = remaining.map(weightOf).toList();
      final total = weights.fold<double>(0, (a, b) => a + b);
      var roll = rng.nextDouble() * total;
      var index = 0;
      while (index < remaining.length - 1 && roll > weights[index]) {
        roll -= weights[index];
        index++;
      }
      picked.add(remaining.removeAt(index));
    }

    await _hydrateDetails(picked);
    return picked;
  }

  /// Words flagged as hard (forgotten many times), most lapses first.
  Future<List<ReviewItemCandidate>> getLeechItems({int limit = 20}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = await _loadCandidates(
      progressFilter:
          db.learningProgress.isLeech.equals(1) &
          db.learningProgress.learningStep.isNull(),
      nowMs: now,
    );
    items.sort((a, b) => b.progress.lapses.compareTo(a.progress.lapses));
    final top = items.take(limit).toList();
    await _hydrateDetails(top);
    return top;
  }

  Stream<int> watchLeechCount() {
    final count = db.learningProgress.studyItemId.count();
    final query = db.selectOnly(db.learningProgress)
      ..addColumns([count])
      ..where(db.learningProgress.isLeech.equals(1));
    return query.watchSingle().map((row) => row.read(count) ?? 0);
  }

  /// Saves (or clears when empty) a user memory tip (mnemonic) for an item.
  Future<void> saveMnemonic(String studyItemId, String? mnemonic) async {
    final cleaned = mnemonic?.trim();
    final value = (cleaned == null || cleaned.isEmpty) ? null : cleaned;
    final now = DateTime.now().millisecondsSinceEpoch;
    await (db.update(db.learningProgress)
          ..where((p) => p.studyItemId.equals(studyItemId)))
        .write(
          LearningProgressCompanion(
            mnemonic: Value(value),
            updatedAtMs: Value(now),
          ),
        );
  }

  /// Random words and phrases used as wrong options in multiple-choice cards,
  /// prioritizing items in [preferredCefr] so distractors match the learner's level.
  Future<List<DistractorEntry>> getDistractorPool({
    int limit = 60,
    List<String> preferredCefr = const [],
  }) async {
    final normalizedCefr = preferredCefr
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    Future<List<DistractorEntry>> fetchSenses(
      int take,
      List<String> cefrFilter,
    ) async {
      if (take <= 0) return const [];
      Expression<bool> whereExpr =
          db.senses.isActive.equals(1) & db.headwords.isArchived.equals(0);
      if (cefrFilter.isNotEmpty) {
        whereExpr =
            whereExpr &
            (db.senses.cefrLevel.isIn(cefrFilter) |
                (db.senses.cefrLevel.isNull() &
                    db.headwords.cefrLevel.isIn(cefrFilter)));
      }
      final rows =
          await (db.select(db.senses).join([
                  innerJoin(
                    db.headwords,
                    db.headwords.id.equalsExp(db.senses.headwordId),
                  ),
                ])
                ..where(whereExpr)
                ..orderBy([OrderingTerm.random()])
                ..limit(take))
              .get();
      return [
        for (final row in rows)
          DistractorEntry(
            id: row.readTable(db.senses).id,
            title: row.readTable(db.headwords).spelling,
            partOfSpeech: row.readTable(db.senses).partOfSpeech,
            definitionEn: row.readTable(db.senses).definitionEn,
            meaningVi: row.readTable(db.senses).meaningVi,
            cefrLevel:
                row.readTable(db.senses).cefrLevel ??
                row.readTable(db.headwords).cefrLevel,
          ),
      ];
    }

    final results = <DistractorEntry>[];
    final seenIds = <String>{};

    if (normalizedCefr.isNotEmpty) {
      for (final d in await fetchSenses(limit, normalizedCefr)) {
        if (seenIds.add(d.id)) results.add(d);
      }
    }
    if (results.length < limit) {
      for (final d in await fetchSenses(limit - results.length, const [])) {
        if (seenIds.add(d.id)) results.add(d);
      }
    }

    final phraseRows =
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
              ..orderBy([OrderingTerm.random()])
              ..limit(max(4, limit ~/ 4)))
            .get();

    for (final row in phraseRows) {
      final ps = row.readTable(db.phraseSenses);
      final phrase = row.readTable(db.phrases);
      if (seenIds.add(ps.id)) {
        results.add(
          DistractorEntry(
            id: ps.id,
            title: phrase.phrase,
            partOfSpeech: phrase.phraseType,
            definitionEn: ps.definitionEn,
            meaningVi: ps.meaningVi,
            cefrLevel: ps.cefrLevel ?? phrase.cefrLevel,
          ),
        );
      }
    }

    return results;
  }

  /// Picks random never-studied (`status == 'new'`) words respecting
  /// [preferredCefr] and [preferredTags], deduplicating by headwordId.
  /// Gracefully relaxes tag/CEFR filters when a combination has fewer matches.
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
    final taggedItemIds = await _preferredTagItems(preferredTags);

    Future<List<ReviewItemCandidate>> queryNew({
      required List<String> cefrFilter,
      required Set<String> tagItemIds,
      required Set<String> excludeHeadwordIds,
      required int take,
    }) async {
      if (take <= 0) return const [];
      final lp = db.learningProgress;
      Expression<bool> whereExpr =
          lp.status.equals('new') &
          lp.learningStep.isNull() &
          db.senses.isActive.equals(1) &
          db.headwords.isArchived.equals(0);
      if (cefrFilter.isNotEmpty) {
        whereExpr =
            whereExpr &
            (db.senses.cefrLevel.isIn(cefrFilter) |
                (db.senses.cefrLevel.isNull() &
                    db.headwords.cefrLevel.isIn(cefrFilter)));
      }
      if (tagItemIds.isNotEmpty) {
        whereExpr = whereExpr & lp.studyItemId.isIn(tagItemIds);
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
                ..limit((take + excludeHeadwordIds.length) * 3))
              .get();

      final picked = <ReviewItemCandidate>[];
      for (final row in rows) {
        if (picked.length >= take) break;
        final sense = row.readTable(db.senses);
        final hw = row.readTable(db.headwords);
        if (!excludeHeadwordIds.add(hw.id)) continue;
        final prog = row.readTable(lp);
        picked.add(
          ReviewItemCandidate(
            studyItem: row.readTable(db.studyItems),
            progress: prog,
            headwordId: hw.id,
            title: hw.spelling,
            posOrType: sense.partOfSpeech,
            definitionEn: sense.definitionEn,
            meaningVi: sense.meaningVi,
            cefrLevel: sense.cefrLevel ?? hw.cefrLevel,
            priorityScore: 0,
          ),
        );
      }
      return picked;
    }

    final seenHeadwords = <String>{};
    final results = <ReviewItemCandidate>[];

    // 1. Both CEFR and preferredTags
    if (taggedItemIds.isNotEmpty) {
      results.addAll(
        await queryNew(
          cefrFilter: normalizedCefr,
          tagItemIds: taggedItemIds,
          excludeHeadwordIds: seenHeadwords,
          take: limit,
        ),
      );
    }
    // 2. CEFR only (or all if no CEFR preference)
    if (results.length < limit) {
      results.addAll(
        await queryNew(
          cefrFilter: normalizedCefr,
          tagItemIds: const {},
          excludeHeadwordIds: seenHeadwords,
          take: limit - results.length,
        ),
      );
    }
    // 3. Fallback to any level if CEFR yielded nothing
    if (results.isEmpty && normalizedCefr.isNotEmpty) {
      results.addAll(
        await queryNew(
          cefrFilter: const [],
          tagItemIds: const {},
          excludeHeadwordIds: seenHeadwords,
          take: limit,
        ),
      );
    }

    await _hydrateDetails(results);
    return results;
  }

  /// The next CEFR level to unlock once every word at [preferredCefr] has been
  /// started: the first higher level that still has new words. Null when there
  /// is no preference, words are still left, or nothing higher has any.
  Future<String?> nextCefrIfExhausted(List<String> preferredCefr) async {
    const order = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
    final chosen = preferredCefr.map((c) => c.trim().toUpperCase()).toSet();

    // getNewWordsToLearn falls back to any level when the filter is empty, so
    // only a result at the requested level counts.
    Future<bool> hasNew(Set<String> levels) async {
      final found = await getNewWordsToLearn(
        limit: 1,
        preferredCefr: levels.toList(),
      );
      return found.any((c) => levels.contains(c.cefrLevel?.toUpperCase()));
    }

    final highest = order.lastIndexWhere(chosen.contains);
    if (highest < 0 || await hasNew(chosen)) return null;
    for (final level in order.skip(highest + 1)) {
      if (await hasNew({level})) return level;
    }
    return null;
  }

  /// Picks random never-studied (`status == 'new'`) phrases (phrasal verbs,
  /// collocations, idioms) respecting [preferredCefr] and [preferredTags],
  /// deduplicating by phraseId.
  Future<List<ReviewItemCandidate>> getNewPhrasesToLearn({
    int limit = 4,
    List<String> preferredCefr = const [],
    List<String> preferredTags = const [],
  }) async {
    if (limit <= 0) return const [];
    final normalizedCefr = preferredCefr
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
    final taggedItemIds = await _preferredTagItems(preferredTags);

    Future<List<ReviewItemCandidate>> queryNewPhrases({
      required List<String> cefrFilter,
      required Set<String> tagItemIds,
      required Set<String> excludePhraseIds,
      required int take,
    }) async {
      if (take <= 0) return const [];
      final lp = db.learningProgress;
      Expression<bool> whereExpr =
          lp.status.equals('new') &
          lp.learningStep.isNull() &
          db.phraseSenses.isActive.equals(1) &
          db.phrases.isArchived.equals(0);
      if (cefrFilter.isNotEmpty) {
        whereExpr =
            whereExpr &
            (db.phraseSenses.cefrLevel.isIn(cefrFilter) |
                (db.phraseSenses.cefrLevel.isNull() &
                    db.phrases.cefrLevel.isIn(cefrFilter)));
      }
      if (tagItemIds.isNotEmpty) {
        whereExpr = whereExpr & lp.studyItemId.isIn(tagItemIds);
      }

      final rows =
          await (db.select(lp).join([
                  innerJoin(
                    db.studyItems,
                    db.studyItems.id.equalsExp(lp.studyItemId),
                  ),
                  innerJoin(
                    db.phraseSenses,
                    db.phraseSenses.id.equalsExp(lp.studyItemId),
                  ),
                  innerJoin(
                    db.phrases,
                    db.phrases.id.equalsExp(db.phraseSenses.phraseId),
                  ),
                ])
                ..where(whereExpr)
                ..orderBy([OrderingTerm.random()])
                ..limit((take + excludePhraseIds.length) * 3))
              .get();

      final picked = <ReviewItemCandidate>[];
      for (final row in rows) {
        if (picked.length >= take) break;
        final ps = row.readTable(db.phraseSenses);
        final phrase = row.readTable(db.phrases);
        if (!excludePhraseIds.add(phrase.id)) continue;
        final prog = row.readTable(lp);
        picked.add(
          ReviewItemCandidate(
            studyItem: row.readTable(db.studyItems),
            progress: prog,
            title: phrase.phrase,
            posOrType: phrase.phraseType,
            definitionEn: ps.definitionEn,
            meaningVi: ps.meaningVi,
            cefrLevel: ps.cefrLevel ?? phrase.cefrLevel,
            priorityScore: 0,
          ),
        );
      }
      return picked;
    }

    final seenPhrases = <String>{};
    final results = <ReviewItemCandidate>[];

    if (taggedItemIds.isNotEmpty) {
      results.addAll(
        await queryNewPhrases(
          cefrFilter: normalizedCefr,
          tagItemIds: taggedItemIds,
          excludePhraseIds: seenPhrases,
          take: limit,
        ),
      );
    }
    if (results.length < limit) {
      results.addAll(
        await queryNewPhrases(
          cefrFilter: normalizedCefr,
          tagItemIds: const {},
          excludePhraseIds: seenPhrases,
          take: limit - results.length,
        ),
      );
    }
    if (results.isEmpty && normalizedCefr.isNotEmpty) {
      results.addAll(
        await queryNewPhrases(
          cefrFilter: const [],
          tagItemIds: const {},
          excludePhraseIds: seenPhrases,
          take: limit,
        ),
      );
    }

    await _hydrateDetails(results);
    return results;
  }

  /// Returns recently delivered notification items (`scheduledAtMs <= now`
  /// within [lookback]) mapped from `studyItemId` to their latest timestamp.
  Future<Map<String, int>> getRecentlyNotifiedStudyItems({
    DateTime? now,
    Duration lookback = const Duration(days: 7),
  }) async {
    final reference = now ?? DateTime.now();
    final nowMs = reference.millisecondsSinceEpoch;
    final cutoffMs = nowMs - lookback.inMilliseconds;

    final row =
        await (db.select(db.userSettings)..where(
              (s) => s.key.equals(NotificationService.notificationLogSettingKey),
            ))
            .getSingleOrNull();
    if (row == null) return const {};

    try {
      final decoded = json.decode(row.valueJson);
      if (decoded is! List) return const {};
      final latestById = <String, int>{};
      for (final raw in decoded) {
        if (raw is! Map) continue;
        final id = raw['id'];
        final at = raw['at'];
        if (id is! String || at is! int) continue;
        if (at < cutoffMs || at > nowMs) continue;
        final existing = latestById[id];
        if (existing == null || at > existing) {
          latestById[id] = at;
        }
      }
      return latestById;
    } catch (_) {
      return const {};
    }
  }

  /// Loads words and phrases whose scheduled notifications have already arrived
  /// recently and have not yet been reviewed since that notification.
  Future<List<ReviewItemCandidate>> getRecentlyNotifiedCandidates({
    int limit = 10,
    DateTime? now,
    Duration lookback = const Duration(days: 7),
  }) async {
    if (limit <= 0) return const [];
    final notifiedMap = await getRecentlyNotifiedStudyItems(
      now: now,
      lookback: lookback,
    );
    if (notifiedMap.isEmpty) return const [];

    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final lp = db.learningProgress;
    final loaded = await _loadCandidates(
      progressFilter:
          lp.studyItemId.isIn(notifiedMap.keys) &
          lp.status.isNotValue('mastered'),
      nowMs: nowMs,
      activeOnly: true,
    );

    final items = <({ReviewItemCandidate candidate, int notifiedAtMs})>[];
    for (final c in loaded) {
      final notifiedAtMs = notifiedMap[c.studyItem.id];
      if (notifiedAtMs == null) continue;
      final lastReviewed = c.progress.lastReviewedAtMs;
      if (lastReviewed != null && lastReviewed >= notifiedAtMs) continue;
      items.add((
        notifiedAtMs: notifiedAtMs,
        candidate: ReviewItemCandidate(
          studyItem: c.studyItem,
          progress: c.progress,
          headwordId: c.headwordId,
          title: c.title,
          posOrType: c.posOrType,
          definitionEn: c.definitionEn,
          meaningVi: c.meaningVi,
          cefrLevel: c.cefrLevel,
          priorityScore: FsrsScheduler.calculatePriorityScore(
            dueAtMs: c.progress.dueAtMs,
            lastReviewedAtMs: c.progress.lastReviewedAtMs,
            stability: c.progress.fsrsStability,
            intervalDays: c.progress.intervalDays,
            totalCorrect: c.progress.totalCorrect,
            totalIncorrect: c.progress.totalIncorrect,
            lapses: c.progress.lapses,
            nowMs: nowMs,
            isUserPreference: true,
          ),
          fromNotification: true,
        ),
      ));
    }

    items.sort((a, b) => b.notifiedAtMs.compareTo(a.notifiedAtMs));
    final top = items.take(limit).map((e) => e.candidate).toList();
    await _hydrateDetails(top);
    return top;
  }

  /// Builds a study session:
  /// * if [focusStudyItemId] is given (e.g. from tapping an active-recall
  ///   notification), that item is placed right at the front;
  /// * words left mid-way in the working set are resumed first;
  /// * recently notified and due reviews are interleaved;
  /// * about 10% extra cards are random spot-checks of well-known words;
  /// * new words fill the working set, fewer when reviews pile up.
  Future<SessionPlan> planSession({
    ReviewSessionMode mode = ReviewSessionMode.smartMix,
    int dailyGoal = 10,
    List<String> preferredCefr = const [],
    List<String> preferredTags = const [],
    String? focusStudyItemId,
    StudyFocusMode focusMode = StudyFocusMode.balanced,
    int weakGrammarCount = 0,
    DateTime? now,
    Random? random,
  }) async {
    final goal = dailyGoal > 0 ? dailyGoal : 10;
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final weakVocabCount = await _countWeakVocabLoad(nowMs);
    final dueCount = await _countStartedDue(nowMs);

    if (mode == ReviewSessionMode.leeches) {
      final leeches = await getLeechItems(limit: 20);
      return SessionPlan(
        reviews: leeches,
        distractors: await getDistractorPool(preferredCefr: preferredCefr),
        weakVocabCount: weakVocabCount,
        weakGrammarCount: weakGrammarCount,
        focusMode: focusMode,
      );
    }

    final isQuick = mode == ReviewSessionMode.quickReview;
    final resume = await getLearningInProgress(limit: isQuick ? 3 : 20);
    final resumeIds = resume.map((c) => c.studyItem.id).toSet();
    final resumeNewCount = resume
        .where((c) => c.progress.dueAtMs == null)
        .length;

    final reviews = <ReviewItemCandidate>[];
    final spotChecks = <ReviewItemCandidate>[];
    final notifiedNew = <ReviewItemCandidate>[];
    final seen = <String>{...resumeIds};

    // Place notification-focused item at the front of its appropriate bucket.
    if (focusStudyItemId != null && focusStudyItemId.isNotEmpty) {
      final focused = await getCandidateByStudyItemId(focusStudyItemId);
      if (focused != null) {
        if (resumeIds.contains(focused.studyItem.id)) {
          resume.removeWhere((c) => c.studyItem.id == focused.studyItem.id);
          resume.insert(0, focused);
        } else if (seen.add(focused.studyItem.id)) {
          if (focused.progress.status == 'mastered' &&
              (focused.progress.dueAtMs ?? 0) > nowMs) {
            spotChecks.add(focused);
          } else if (focused.progress.status == 'new') {
            notifiedNew.add(focused);
          } else {
            reviews.add(focused);
          }
        }
      }
    }

    if (mode != ReviewSessionMode.learnNew) {
      if (mode == ReviewSessionMode.smartMix || isQuick) {
        final notified = await getRecentlyNotifiedCandidates(
          limit: isQuick ? 2 : max(1, goal ~/ 2),
          now: now,
        );
        for (final c in notified) {
          if (c.progress.learningStep != null || !seen.add(c.studyItem.id)) {
            continue;
          }
          if (c.progress.status == 'new') {
            notifiedNew.add(c);
          } else {
            reviews.add(c);
          }
        }
      }

      final reviewLimit = isQuick
          ? 5
          : (mode == ReviewSessionMode.dueReview
                ? 30
                : (focusMode == StudyFocusMode.consolidate
                      ? (goal + 4).clamp(12, 30)
                      : goal.clamp(10, 30)));
      final due = await getStartedDueReviewItems(
        limit: reviewLimit,
        preferredCefr: preferredCefr,
        preferredTags: preferredTags,
      );
      for (final c in due) {
        if (reviews.length >= reviewLimit) break;
        if (seen.add(c.studyItem.id)) reviews.add(c);
      }

      // In consolidation mode or when weak vocabulary has piled up, reinforce
      // additional shaky/leech items even if their exact due time hasn't passed.
      if (mode == ReviewSessionMode.smartMix &&
          reviews.length < reviewLimit &&
          (focusMode == StudyFocusMode.consolidate || weakVocabCount >= 12)) {
        final extraWeak = await _getWeakReinforcementItems(
          limit: (reviewLimit - reviews.length).clamp(0, 6),
          nowMs: nowMs,
          preferredCefr: preferredCefr,
          preferredTagItems: await _preferredTagItems(preferredTags),
        );
        for (final c in extraWeak) {
          if (reviews.length >= reviewLimit) break;
          if (seen.add(c.studyItem.id)) reviews.add(c);
        }
      }
    }

    if (mode != ReviewSessionMode.learnNew) {
      final spotCount = isQuick
          ? 1
          : ((mode == ReviewSessionMode.dueReview && reviews.isEmpty)
                ? 0
                : (reviews.length / 10).round().clamp(1, 2));
      final extraNeeded = max(0, spotCount - spotChecks.length);
      if (extraNeeded > 0) {
        spotChecks.addAll(
          (await getSpotCheckCandidates(
            limit: extraNeeded,
            now: now,
            random: random,
          )).where((c) => seen.add(c.studyItem.id)),
        );
      }
    }

    final newWords = <ReviewItemCandidate>[];
    var newWordsThrottled = false;
    var newWordsPaused = false;
    if (mode != ReviewSessionMode.dueReview) {
      int baseQuota;
      if (isQuick) {
        baseQuota = max(
          0,
          8 - resume.length - reviews.length - spotChecks.length,
        ).clamp(0, focusMode == StudyFocusMode.consolidate ? 1 : 3);
      } else if (mode == ReviewSessionMode.learnNew) {
        baseQuota = goal.clamp(3, 20);
      } else {
        baseQuota = switch (focusMode) {
          StudyFocusMode.consolidate => (goal * 0.25).round().clamp(1, 3),
          StudyFocusMode.balanced => (goal * 0.45).round().clamp(3, 6),
          StudyFocusMode.expand => (goal * 0.65).round().clamp(4, 10),
        };
      }

      var quota = baseQuota;
      if (mode == ReviewSessionMode.smartMix) {
        // Adaptively throttle new words based on weak vocab + weak grammar load
        // and the learner's chosen focus mode.
        switch (focusMode) {
          case StudyFocusMode.consolidate:
            if (weakVocabCount >= 12 || weakGrammarCount >= 3) {
              quota = 0;
            } else if (weakVocabCount >= 6 || weakGrammarCount >= 2) {
              quota = quota ~/ 2;
            }
          case StudyFocusMode.balanced:
            if (weakVocabCount >= max(25, goal * 3) || dueCount > goal * 4) {
              quota = 0;
            } else if (weakVocabCount >= 12 ||
                dueCount > (goal * 1.5).round() ||
                weakGrammarCount >= 3) {
              quota = quota ~/ 2;
            }
          case StudyFocusMode.expand:
            if (dueCount > goal * 5) {
              quota = 0;
            } else if (dueCount > (goal * 2.5).round()) {
              quota = quota ~/ 2;
            }
        }
        if (quota < baseQuota) {
          newWordsThrottled = true;
          newWordsPaused = quota == 0;
        }
      }
      quota = max(0, quota - resumeNewCount);

      for (final c in notifiedNew) {
        if (newWords.length >= max(quota, focusStudyItemId != null ? 1 : 0)) {
          break;
        }
        newWords.add(c);
      }

      final remainingNew = quota - newWords.length;
      if (remainingNew > 0) {
        // Mix ~25% phrasal verbs / collocations / idioms alongside single words
        final phraseQuota = remainingNew >= 3
            ? (remainingNew * 0.25).round().clamp(1, remainingNew ~/ 2)
            : 0;
        if (phraseQuota > 0) {
          final beforePhrases = newWords.length;
          final freshPhrases = await getNewPhrasesToLearn(
            limit: phraseQuota + seen.length,
            preferredCefr: preferredCefr,
            preferredTags: preferredTags,
          );
          for (final c in freshPhrases) {
            if (newWords.length >= quota) break;
            if (newWords.length - beforePhrases >= phraseQuota) break;
            if (seen.add(c.studyItem.id)) newWords.add(c);
          }
        }
      }

      if (newWords.length < quota) {
        final fresh = await getNewWordsToLearn(
          limit: quota - newWords.length + seen.length,
          preferredCefr: preferredCefr,
          preferredTags: preferredTags,
        );
        for (final c in fresh) {
          if (newWords.length >= quota) break;
          if (seen.add(c.studyItem.id)) newWords.add(c);
        }
      }

      if (newWords.length < quota) {
        final morePhrases = await getNewPhrasesToLearn(
          limit: quota - newWords.length + seen.length,
          preferredCefr: preferredCefr,
          preferredTags: preferredTags,
        );
        for (final c in morePhrases) {
          if (newWords.length >= quota) break;
          if (seen.add(c.studyItem.id)) newWords.add(c);
        }
      }
    }

    final plan = SessionPlan(
      resumeLearning: resume,
      newWords: newWords,
      reviews: reviews,
      spotChecks: spotChecks,
      focusStudyItemId: focusStudyItemId,
      weakVocabCount: weakVocabCount,
      weakGrammarCount: weakGrammarCount,
      newWordsThrottled: newWordsThrottled,
      newWordsPaused: newWordsPaused,
      focusMode: focusMode,
    );
    if (plan.isEmpty) return plan;
    return SessionPlan(
      resumeLearning: resume,
      newWords: newWords,
      reviews: reviews,
      spotChecks: spotChecks,
      distractors: await getDistractorPool(preferredCefr: preferredCefr),
      focusStudyItemId: focusStudyItemId,
      weakVocabCount: weakVocabCount,
      weakGrammarCount: weakGrammarCount,
      newWordsThrottled: newWordsThrottled,
      newWordsPaused: newWordsPaused,
      focusMode: focusMode,
    );
  }

  Future<void> _hydrateDetails(List<ReviewItemCandidate> items) async {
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

    final headwordIds = items
        .map((c) => c.headwordId)
        .whereType<String>()
        .toSet();
    if (headwordIds.isNotEmpty) {
      final infRows = await (db.select(
        db.inflections,
      )..where((inf) => inf.headwordId.isIn(headwordIds))).get();
      final byHw = <String, List<String>>{};
      for (final inf in infRows) {
        byHw.putIfAbsent(inf.headwordId, () => []).add(inf.form);
      }
      for (final item in items) {
        final forms = item.headwordId == null ? null : byHw[item.headwordId!];
        if (forms != null) item.inflections.addAll(forms);
      }
    }

    final studyItemIds = byId.keys.toSet();
    final pronQuery = db.select(db.pronunciations)
      ..where((p) {
        Expression<bool> expr = p.senseId.isIn(studyItemIds);
        if (headwordIds.isNotEmpty) {
          expr = expr | p.headwordId.isIn(headwordIds);
        }
        return expr;
      });
    final pronRows = await pronQuery.get();
    final pronBySense = <String, List<Pronunciation>>{};
    final pronByHw = <String, List<Pronunciation>>{};
    for (final p in pronRows) {
      if (p.ipa == null || p.ipa!.trim().isEmpty) continue;
      if (p.senseId != null) {
        pronBySense.putIfAbsent(p.senseId!, () => []).add(p);
      }
      if (p.headwordId != null) {
        pronByHw.putIfAbsent(p.headwordId!, () => []).add(p);
      }
    }
    for (final item in items) {
      final senseProns = pronBySense[item.studyItem.id];
      final hwProns = item.headwordId == null
          ? null
          : pronByHw[item.headwordId!];
      final resolved = (senseProns != null && senseProns.isNotEmpty)
          ? senseProns
          : hwProns;
      if (resolved != null) {
        item.pronunciations.addAll(resolved);
      }
    }
  }

  /// Persists the effect of one answer produced by [LearningSessionEngine].
  Future<void> recordStudyAnswer(StudyAnswerRecord record) async {
    final id = record.studyItemId;
    switch (record.type) {
      case StudyRecordType.introSeen:
        await _setLearningStep(id, record.nextLearningStep);
      case StudyRecordType.learningStep:
      case StudyRecordType.knownFailed:
        await db.transaction(() async {
          await _setLearningStep(id, record.nextLearningStep);
          await _logEvent(id, record, studyMode: 'learning_step');
        });
      case StudyRecordType.graduateNew:
        await submitReviewResult(
          studyItemId: id,
          quality: record.quality,
          studyMode: 'learn_new',
          elapsedMs: record.elapsedMs,
          isCorrect: 1,
          learningStep: const Value(null),
        );
      case StudyRecordType.graduateRelearn:
        // The item was already rescheduled when it lapsed.
        await db.transaction(() async {
          await _setLearningStep(id, null);
          await _logEvent(id, record, studyMode: 'relearn');
        });
      case StudyRecordType.review:
        await submitReviewResult(
          studyItemId: id,
          quality: record.quality,
          studyMode: 'review',
          elapsedMs: record.elapsedMs,
          isCorrect: record.isCorrect == true ? 1 : 0,
          learningStep: Value(record.nextLearningStep),
        );
      case StudyRecordType.spotCheck:
        final now = DateTime.now().millisecondsSinceEpoch;
        if (record.isCorrect == true) {
          await db.transaction(() async {
            await (db.update(db.learningProgress)
                  ..where((p) => p.studyItemId.equals(id)))
                .write(
                  LearningProgressCompanion(
                    lastSpotCheckAtMs: Value(now),
                    updatedAtMs: Value(now),
                  ),
                );
            await _logEvent(id, record, studyMode: 'spot_check');
          });
        } else {
          await submitReviewResult(
            studyItemId: id,
            quality: record.quality,
            studyMode: 'spot_check',
            elapsedMs: record.elapsedMs,
            isCorrect: 0,
            learningStep: Value(record.nextLearningStep),
            spotCheckAtMs: now,
          );
        }
      case StudyRecordType.knownVerified:
        await markAsMastered(id);
    }
  }

  /// Updates the working-set step; items leaving `new` become `learning`.
  Future<void> _setLearningStep(String studyItemId, int? step) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (db.update(db.learningProgress)
          ..where((p) => p.studyItemId.equals(studyItemId)))
        .write(
          LearningProgressCompanion(
            learningStep: Value(step),
            updatedAtMs: Value(now),
          ),
        );
    if (step != null) {
      await (db.update(db.learningProgress)..where(
            (p) => p.studyItemId.equals(studyItemId) & p.status.equals('new'),
          ))
          .write(const LearningProgressCompanion(status: Value('learning')));
    }
  }

  Future<void> _logEvent(
    String studyItemId,
    StudyAnswerRecord record, {
    required String studyMode,
  }) async {
    await db
        .into(db.reviewEvents)
        .insert(
          ReviewEventsCompanion.insert(
            id: _uuid.v4(),
            studyItemId: studyItemId,
            isCorrect: Value(
              record.isCorrect == null ? null : (record.isCorrect! ? 1 : 0),
            ),
            quality: Value(record.quality),
            elapsedMs: Value(record.elapsedMs),
            studyMode: studyMode,
            answeredAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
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
              learningStep: const Value(null),
              isLeech: const Value(0),
              mnemonic: Value(currentProg?.mnemonic),
              fsrsStability: const Value(masteredIntervalDays),
              fsrsDifficulty: const Value(3.0),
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
      final mode = row.read(db.reviewEvents.studyMode);
      if (day == today && !intermediateStudyModes.contains(mode)) {
        reviewedToday++;
        if (mode == 'learn_new') {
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

  /// Computes a 7-day due workload forecast and 30-day empirical retention rate.
  Future<StudyAnalytics> getStudyAnalytics({DateTime? now}) async {
    final reference = now ?? DateTime.now();
    final startOfToday = DateTime(
      reference.year,
      reference.month,
      reference.day,
    );
    final endOfWindowMs = startOfToday
        .add(const Duration(days: 7))
        .millisecondsSinceEpoch;

    final lp = db.learningProgress;
    final dueRows =
        await (db.selectOnly(lp)
              ..addColumns([lp.dueAtMs])
              ..where(
                lp.status.isNotValue('new') &
                    lp.learningStep.isNull() &
                    lp.dueAtMs.isNotNull() &
                    lp.dueAtMs.isSmallerThanValue(endOfWindowMs),
              ))
            .get();

    final buckets = List<int>.filled(7, 0);
    for (final row in dueRows) {
      final dueMs = row.read(lp.dueAtMs);
      if (dueMs == null) continue;
      final dueDt = DateTime.fromMillisecondsSinceEpoch(dueMs);
      final dueDay = DateTime(dueDt.year, dueDt.month, dueDt.day);
      final diff = dueDay.difference(startOfToday).inDays;
      final idx = diff <= 0 ? 0 : diff;
      if (idx >= 0 && idx < 7) {
        buckets[idx]++;
      }
    }

    final cutoff30dMs = reference
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    final ev = db.reviewEvents;
    final eventRows =
        await (db.selectOnly(ev)
              ..addColumns([ev.isCorrect, ev.studyMode, ev.answeredAtMs])
              ..where(
                ev.answeredAtMs.isBiggerOrEqualValue(cutoff30dMs) &
                    ev.isCorrect.isNotNull(),
              ))
            .get();

    final past7Start = startOfToday.subtract(const Duration(days: 6));
    final past7Buckets = List<int>.filled(7, 0);

    var total = 0;
    var correct = 0;
    for (final row in eventRows) {
      final mode = row.read(ev.studyMode);
      if (mode == null ||
          intermediateStudyModes.contains(mode) ||
          mode == 'mastered_skip') {
        continue;
      }
      total++;
      if (row.read(ev.isCorrect) == 1) correct++;

      final answeredMs = row.read(ev.answeredAtMs);
      if (answeredMs != null) {
        final dt = DateTime.fromMillisecondsSinceEpoch(answeredMs);
        final day = DateTime(dt.year, dt.month, dt.day);
        final diff = day.difference(past7Start).inDays;
        if (diff >= 0 && diff < 7) {
          past7Buckets[diff]++;
        }
      }
    }

    return StudyAnalytics(
      next7DaysDue: buckets,
      past7DaysReviews: past7Buckets,
      retentionRate30d: total == 0 ? null : correct / total,
      totalReviews30d: total,
    );
  }

  Future<void> submitReviewResult({
    required String studyItemId,
    required int quality, // 0 to 5
    required String studyMode, // review, quiz, notification, learn_new, spot_check
    int? elapsedMs,
    String? questionId,
    String? selectedOptionId,
    int? isCorrect,
    Value<int?> learningStep = const Value.absent(),
    int? spotCheckAtMs,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.transaction(() async {
      final currentProg = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

      final schedResult = FsrsScheduler.calculateNextSchedule(
        quality: quality,
        currentRepetition: currentProg?.repetitionCount ?? 0,
        currentIntervalDays: currentProg?.intervalDays ?? 0.0,
        currentEaseFactor: currentProg?.easeFactor ?? 2.5,
        currentLapses: currentProg?.lapses ?? 0,
        currentTotalCorrect: currentProg?.totalCorrect ?? 0,
        currentTotalIncorrect: currentProg?.totalIncorrect ?? 0,
        nowMs: now,
        lastReviewedAtMs: currentProg?.lastReviewedAtMs,
        currentStability: currentProg?.fsrsStability,
        currentDifficulty: currentProg?.fsrsDifficulty,
      );

      final isLeech =
          schedResult.lapses >= leechLapseThreshold &&
          schedResult.status != 'mastered';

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
              learningStep: learningStep,
              isLeech: Value(isLeech ? 1 : 0),
              mnemonic: Value(currentProg?.mnemonic),
              fsrsStability: Value(schedResult.stability),
              fsrsDifficulty: Value(schedResult.difficulty),
              lastSpotCheckAtMs: spotCheckAtMs == null
                  ? const Value.absent()
                  : Value(spotCheckAtMs),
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
