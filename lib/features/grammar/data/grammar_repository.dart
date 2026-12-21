import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

import '../../../core/database/app_database.dart';
import '../../review/domain/fsrs_scheduler.dart';
import '../domain/grammar_models.dart';

class GrammarRepository {
  static const String _lessonsAssetPath = 'assets/seed/grammar/lessons.json';
  static const String _passagesAssetPath = 'assets/seed/grammar/passages.json';
  static const String _progressSettingKey = 'grammar_progress_v1';
  static const String _metaSettingKey = 'grammar_meta_v1';
  static const int _remediationDelayMs = 6 * 60 * 60 * 1000; // 6 hours

  final AppDatabase db;
  final String? rawLessonsJson;
  final String? rawPassagesJson;
  List<GrammarLesson>? _cachedLessons;
  List<GrammarPassage>? _cachedPassages;

  GrammarRepository(this.db, {this.rawLessonsJson, this.rawPassagesJson});

  Future<List<GrammarLesson>> getLessons({
    String? cefrLevel,
    String? category,
  }) async {
    if (_cachedLessons == null) {
      final raw =
          rawLessonsJson ?? await rootBundle.loadString(_lessonsAssetPath);
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = (decoded['lessons'] as List<dynamic>? ?? const []);
      final parsed = list
          .map((e) => GrammarLesson.fromJson(e as Map<String, dynamic>))
          .toList();
      // Preserve explicit easy-to-hard curriculum ordering when `order` is set.
      final indexed = parsed.asMap().entries.toList()
        ..sort((a, b) {
          final aOrder = a.value.order > 0 ? a.value.order : 10000 + a.key;
          final bOrder = b.value.order > 0 ? b.value.order : 10000 + b.key;
          return aOrder.compareTo(bOrder);
        });
      _cachedLessons = indexed.map((e) => e.value).toList();
    }

    Iterable<GrammarLesson> filtered = _cachedLessons!;
    if (cefrLevel != null && cefrLevel.trim().isNotEmpty) {
      final target = cefrLevel.trim().toUpperCase();
      filtered = filtered.where((l) => l.cefrLevel.toUpperCase() == target);
    }
    if (category != null && category.trim().isNotEmpty) {
      final targetCat = category.trim().toLowerCase();
      filtered = filtered.where((l) => l.category.toLowerCase() == targetCat);
    }
    return filtered.toList();
  }

  Future<GrammarLesson?> getLessonById(String lessonId) async {
    final lessons = await getLessons();
    for (final lesson in lessons) {
      if (lesson.id == lessonId) return lesson;
    }
    return null;
  }

  Future<Map<String, GrammarLessonProgress>> getProgressMap() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_progressSettingKey))).getSingleOrNull();
    if (row == null) return {};

    try {
      final decoded = json.decode(row.valueJson) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          entry.key: GrammarLessonProgress.fromJson(
            entry.value as Map<String, dynamic>,
          ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveProgressMap(
    Map<String, GrammarLessonProgress> map,
    int nowMs,
  ) async {
    final encoded = json.encode({
      for (final entry in map.entries) entry.key: entry.value.toJson(),
    });

    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _progressSettingKey,
            valueJson: encoded,
            updatedAtMs: nowMs,
          ),
        );
  }

  Future<List<GrammarLesson>> getDueLessons({DateTime? now}) async {
    final lessons = await getLessons();
    final progressMap = await getProgressMap();
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final due = lessons.where((lesson) {
      final p = progressMap[lesson.id];
      return p != null && p.isDueAt(nowMs);
    }).toList();
    due.sort((a, b) {
      final pa = progressMap[a.id]!;
      final pb = progressMap[b.id]!;
      final mistakeCmp = pb.missedExerciseIds.length.compareTo(
        pa.missedExerciseIds.length,
      );
      if (mistakeCmp != 0) return mistakeCmp;
      return (pa.dueAtMs ?? 0).compareTo(pb.dueAtMs ?? 0);
    });
    return due;
  }

  /// Builds a balanced, shuffled mixed-drill set across all lessons in [pack],
  /// prioritizing previously missed exercises and deep-thinking items (fill_blank,
  /// conjugation, error_spot, sentence_transform, vi_to_en).
  Future<List<GrammarMistakeEntry>> getContrastiveEntries(
    GrammarContrastivePack pack, {
    int limit = 8,
    Random? random,
  }) async {
    final rng = random ?? Random();
    final lessons = await getLessons();
    final progressMap = await getProgressMap();
    final byId = {for (final l in lessons) l.id: l};

    final packLessons = [
      for (final id in pack.lessonIds)
        if (byId.containsKey(id)) byId[id]!,
    ];
    if (packLessons.isEmpty) return const [];

    final perLessonQuota = max(2, (limit / packLessons.length).ceil());
    final picked = <GrammarMistakeEntry>[];
    final seenExIds = <String>{};

    for (final lesson in packLessons) {
      final missedSet =
          progressMap[lesson.id]?.missedExerciseIds.toSet() ?? const <String>{};
      final candidates = List<GrammarExercise>.from(lesson.exercises)
        ..shuffle(rng);
      // Prioritize missed exercises first, then fill_blank / conjugation / deep production
      candidates.sort((a, b) {
        final aMissed = missedSet.contains(a.id) ? 0 : 1;
        final bMissed = missedSet.contains(b.id) ? 0 : 1;
        if (aMissed != bMissed) return aMissed.compareTo(bMissed);
        final aScore = a.type == GrammarExerciseType.wordOrder ? 1 : 0;
        final bScore = b.type == GrammarExerciseType.wordOrder ? 1 : 0;
        return aScore.compareTo(bScore);
      });
      var taken = 0;
      for (final ex in candidates) {
        if (taken >= perLessonQuota) break;
        if (seenExIds.add(ex.id)) {
          picked.add(GrammarMistakeEntry(lesson: lesson, exercise: ex));
          taken++;
        }
      }
    }

    picked.shuffle(rng);
    return picked.take(limit).toList();
  }

  /// Counts grammar lessons currently needing remediation (has missed exercises,
  /// due for FSRS review, or last practice accuracy < 75%).
  Future<int> getWeakLessonCount({DateTime? now}) async {
    final progressMap = await getProgressMap();
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    var count = 0;
    for (final prog in progressMap.values) {
      if (prog.needsRemediation || prog.isDueAt(nowMs)) {
        count++;
      }
    }
    return count;
  }

  /// Returns all individual exercises the user answered incorrectly and has not
  /// yet cleared cleanly on a subsequent attempt.
  Future<List<GrammarMistakeEntry>> getMistakeEntries() async {
    final lessons = await getLessons();
    final progressMap = await getProgressMap();
    final entries = <GrammarMistakeEntry>[];
    for (final lesson in lessons) {
      final prog = progressMap[lesson.id];
      if (prog == null || prog.missedExerciseIds.isEmpty) continue;
      final missedSet = prog.missedExerciseIds.toSet();
      for (final ex in lesson.exercises) {
        if (missedSet.contains(ex.id)) {
          entries.add(GrammarMistakeEntry(lesson: lesson, exercise: ex));
        }
      }
    }
    return entries;
  }

  /// Picks the single best next lesson in the easy-to-hard roadmap:
  /// 1) Due lesson (mistakes prioritized), 2) Lesson with uncleared mistakes,
  /// 3) Next unlearned lesson in curriculum order (respecting preferredCefr).
  Future<GrammarLesson?> getRecommendedNextLesson({
    List<String>? preferredCefr,
    DateTime? now,
  }) async {
    final due = await getDueLessons(now: now);
    if (due.isNotEmpty) return due.first;

    final lessons = await getLessons();
    if (lessons.isEmpty) return null;
    final progressMap = await getProgressMap();

    for (final lesson in lessons) {
      final prog = progressMap[lesson.id];
      if (prog != null && prog.needsRemediation) {
        return lesson;
      }
    }

    final cefrSet = (preferredCefr ?? const [])
        .map((e) => e.trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toSet();

    final unstarted = lessons.where((l) {
      final prog = progressMap[l.id];
      return prog == null ||
          (prog.lastPracticedAtMs == null && !prog.lessonCompleted);
    }).toList();

    if (cefrSet.isNotEmpty) {
      for (final lesson in unstarted) {
        if (cefrSet.contains(lesson.cefrLevel.toUpperCase())) {
          return lesson;
        }
      }
    }
    if (unstarted.isNotEmpty) return unstarted.first;

    // Next: learned theory but not yet practiced
    for (final lesson in lessons) {
      final prog = progressMap[lesson.id];
      if (prog != null && prog.lastPracticedAtMs == null) {
        return lesson;
      }
    }

    // Fallback: lowest accuracy lesson
    lessons.sort((a, b) {
      final accA = progressMap[a.id]?.lastAccuracy ?? 0.0;
      final accB = progressMap[b.id]?.lastAccuracy ?? 0.0;
      return accA.compareTo(accB);
    });
    return lessons.first;
  }

  /// Immediately records a missed exercise ID into the persistent mistake bank
  /// without advancing FSRS counters (safe to call mid-session so mistakes are
  /// never lost if the learner exits early).
  Future<void> addMistakeExercise({
    required String lessonId,
    required String exerciseId,
    DateTime? now,
  }) async {
    if (exerciseId.isEmpty) return;
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final map = await getProgressMap();
    final prev = map[lessonId];
    final existing = List<String>.from(
      prev?.missedExerciseIds ?? const <String>[],
    );
    if (existing.contains(exerciseId)) return;
    existing.add(exerciseId);

    map[lessonId] = prev != null
        ? prev.copyWith(missedExerciseIds: existing)
        : GrammarLessonProgress(
            lessonId: lessonId,
            status: 'learning',
            repetitionCount: 0,
            intervalDays: 0.25,
            easeFactor: 2.5,
            lapses: 1,
            dueAtMs: nowMs + _remediationDelayMs,
            missedExerciseIds: existing,
          );
    await _saveProgressMap(map, nowMs);
  }

  /// Marks that the learner completed the interactive guided teaching walkthrough.
  Future<GrammarLessonProgress> markLessonCompleted(
    String lessonId, {
    DateTime? now,
  }) async {
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final map = await getProgressMap();
    final prev = map[lessonId];

    final updated = prev != null
        ? prev.copyWith(lessonCompleted: true)
        : GrammarLessonProgress(
            lessonId: lessonId,
            status: 'learning',
            repetitionCount: 0,
            intervalDays: 0.0,
            easeFactor: 2.5,
            lapses: 0,
            dueAtMs: nowMs,
            lessonCompleted: true,
          );

    map[lessonId] = updated;
    await _saveProgressMap(map, nowMs);
    return updated;
  }

  /// Persists a full practice session result with strict mastery & FSRS consequences
  /// and updates the persistent mistake bank for missed exercises.
  Future<GrammarLessonProgress> submitPracticeResult({
    required String lessonId,
    required int correctCount,
    required int totalCount,
    List<String> wrongExerciseIds = const [],
    List<String> clearedExerciseIds = const [],
    int hintsUsed = 0,
    bool completedDeepDrill = false,
    DateTime? now,
  }) async {
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final accuracy = totalCount <= 0
        ? 0.0
        : (correctCount / totalCount).clamp(0.0, 1.0);

    final int quality;
    if (accuracy >= 0.9 && hintsUsed == 0) {
      quality = 5;
    } else if (accuracy >= 0.8) {
      quality = 4;
    } else if (accuracy >= 0.6) {
      quality = 3;
    } else {
      quality = 1;
    }

    final map = await getProgressMap();
    final prev = map[lessonId];

    final fsrs = FsrsScheduler.calculateNextSchedule(
      quality: quality,
      currentRepetition: prev?.repetitionCount ?? 0,
      currentIntervalDays: prev?.intervalDays ?? 0.0,
      currentEaseFactor: prev?.easeFactor ?? 2.5,
      currentLapses: prev?.lapses ?? 0,
      currentTotalCorrect: 0,
      currentTotalIncorrect: 0,
      nowMs: nowMs,
      lastReviewedAtMs: prev?.lastPracticedAtMs,
      currentStability: prev?.fsrsStability,
      currentDifficulty: prev?.fsrsDifficulty,
    );

    // Update persistent missed exercises list: clear mastered first-try ones,
    // add newly wrong ones so weak points return in future drills.
    final wrongSet = wrongExerciseIds.where((id) => id.isNotEmpty).toSet();
    final clearedSet = clearedExerciseIds
        .where((id) => id.isNotEmpty && !wrongSet.contains(id))
        .toSet();
    final mergedMissed = <String>[
      for (final id in prev?.missedExerciseIds ?? const <String>[])
        if (!clearedSet.contains(id) && !wrongSet.contains(id)) id,
      ...wrongSet,
    ];

    // Real consequence for failing (<60%): demote to learning and schedule
    // remediation in 6 hours rather than waiting a full day or longer.
    var effectiveStatus = fsrs.status;
    var effectiveIntervalDays = fsrs.intervalDays;
    var effectiveDueAtMs = fsrs.dueAtMs;

    if (accuracy < 0.6) {
      effectiveStatus = 'learning';
      effectiveIntervalDays = 0.25;
      effectiveDueAtMs = nowMs + _remediationDelayMs;
    } else if (accuracy < 0.8) {
      if (effectiveStatus == 'mastered') {
        effectiveStatus = 'review';
      }
      if (effectiveIntervalDays > 1.0) {
        effectiveIntervalDays = 1.0;
        effectiveDueAtMs = nowMs + FsrsScheduler.msPerDay;
      }
    }

    final updated = GrammarLessonProgress(
      lessonId: lessonId,
      status: effectiveStatus,
      repetitionCount: fsrs.repetitionCount,
      intervalDays: effectiveIntervalDays,
      easeFactor: fsrs.easeFactor,
      fsrsStability: fsrs.stability,
      fsrsDifficulty: fsrs.difficulty,
      lapses: fsrs.lapses,
      dueAtMs: effectiveDueAtMs,
      lastPracticedAtMs: nowMs,
      lastAccuracy: accuracy,
      bestAccuracy: accuracy > (prev?.bestAccuracy ?? 0.0)
          ? accuracy
          : (prev?.bestAccuracy ?? accuracy),
      lessonCompleted: prev?.lessonCompleted ?? false,
      missedExerciseIds: mergedMissed,
      totalAttempts: (prev?.totalAttempts ?? 0) + 1,
      completedDeepDrills:
          (prev?.completedDeepDrills ?? false) || completedDeepDrill,
    );

    map[lessonId] = updated;
    await _saveProgressMap(map, nowMs);
    return updated;
  }

  /// Records a single exercise outcome (used by notification quizzes, mistake
  /// drills, and inline review cards) so wrong answers immediately enter the
  /// mistake bank and bring the lesson back for review.
  Future<GrammarLessonProgress> recordSingleExerciseOutcome({
    required String lessonId,
    required String exerciseId,
    required bool isCorrect,
    DateTime? now,
  }) async {
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final map = await getProgressMap();
    final prev = map[lessonId];

    final existingMissed = List<String>.from(
      prev?.missedExerciseIds ?? const <String>[],
    );
    if (isCorrect) {
      existingMissed.remove(exerciseId);
    } else if (exerciseId.isNotEmpty && !existingMissed.contains(exerciseId)) {
      existingMissed.add(exerciseId);
    }

    final quality = isCorrect ? 4 : 1;
    final fsrs = FsrsScheduler.calculateNextSchedule(
      quality: quality,
      currentRepetition: prev?.repetitionCount ?? 0,
      currentIntervalDays: prev?.intervalDays ?? 0.0,
      currentEaseFactor: prev?.easeFactor ?? 2.5,
      currentLapses: prev?.lapses ?? 0,
      currentTotalCorrect: 0,
      currentTotalIncorrect: 0,
      nowMs: nowMs,
      lastReviewedAtMs: prev?.lastPracticedAtMs,
      currentStability: prev?.fsrsStability,
      currentDifficulty: prev?.fsrsDifficulty,
    );

    final updated = GrammarLessonProgress(
      lessonId: lessonId,
      status: isCorrect ? fsrs.status : 'learning',
      repetitionCount: fsrs.repetitionCount,
      intervalDays: isCorrect ? fsrs.intervalDays : 0.25,
      easeFactor: fsrs.easeFactor,
      fsrsStability: fsrs.stability,
      fsrsDifficulty: fsrs.difficulty,
      lapses: fsrs.lapses,
      dueAtMs: isCorrect ? fsrs.dueAtMs : nowMs + _remediationDelayMs,
      lastPracticedAtMs: nowMs,
      lastAccuracy: prev != null
          ? ((prev.lastAccuracy * 0.7) + (isCorrect ? 0.3 : 0.0))
          : (isCorrect ? 1.0 : 0.0),
      bestAccuracy: prev?.bestAccuracy ?? (isCorrect ? 1.0 : 0.0),
      lessonCompleted: prev?.lessonCompleted ?? false,
      missedExerciseIds: existingMissed,
      totalAttempts: (prev?.totalAttempts ?? 0) + 1,
      completedDeepDrills: prev?.completedDeepDrills ?? false,
    );

    map[lessonId] = updated;
    await _saveProgressMap(map, nowMs);
    return updated;
  }

  /// Computes per-category mastery stats across all 6 grammar tracks so the UI
  /// can display a 6-track Skill Mastery Map highlighting the weakest area.
  Future<List<GrammarCategoryStats>> getCategoryMasteryStats() async {
    final lessons = await getLessons();
    final progressMap = await getProgressMap();
    final stats = <GrammarCategoryStats>[];

    for (final cat in GrammarCategoryInfo.all) {
      final catLessons = lessons.where((l) => l.category == cat.id).toList();
      var started = 0;
      var stars = 0;
      var mistakes = 0;
      GrammarLesson? weakest;
      var weakestScore = 999.0;

      for (final l in catLessons) {
        final p = progressMap[l.id];
        if (p != null) {
          if (p.lessonCompleted || p.lastPracticedAtMs != null) started++;
          stars += p.masteryStars;
          mistakes += p.missedExerciseIds.length;
          final score = p.lastAccuracy - (p.missedExerciseIds.length * 0.2);
          if (score < weakestScore) {
            weakestScore = score;
            weakest = l;
          }
        } else {
          weakest ??= l;
        }
      }

      stats.add(
        GrammarCategoryStats(
          category: cat,
          totalLessons: catLessons.length,
          startedLessons: started,
          earnedStars: stars,
          maxStars: catLessons.length * 3,
          mistakeCount: mistakes,
          weakestLesson: weakest,
        ),
      );
    }
    return stats;
  }

  /// Builds a 15-question Placement Test (3 questions per CEFR level A1–C1)
  /// prioritizing fillBlank, conjugation, and errorSpot items for quick diagnosis.
  Future<List<GrammarMistakeEntry>> buildPlacementTest({
    int perLevel = 3,
    Random? random,
  }) async {
    final rng = random ?? Random();
    final lessons = await getLessons();
    final results = <GrammarMistakeEntry>[];
    const levels = ['A1', 'A2', 'B1', 'B2', 'C1'];

    for (final level in levels) {
      final pool = lessons.where((l) => l.cefrLevel == level).toList()
        ..shuffle(rng);
      var pickedForLevel = 0;
      for (final lesson in pool) {
        if (pickedForLevel >= perLevel) break;
        final candidates = lesson.exercises
            .where(
              (e) =>
                  e.type == GrammarExerciseType.fillBlank ||
                  e.type == GrammarExerciseType.conjugation ||
                  e.type == GrammarExerciseType.errorSpot,
            )
            .toList();
        if (candidates.isEmpty) continue;
        final chosen = candidates[rng.nextInt(candidates.length)];
        results.add(GrammarMistakeEntry(lesson: lesson, exercise: chosen));
        pickedForLevel++;
      }
    }
    return results;
  }

  /// Builds a comprehensive Level-Up Gate Exam (12 questions mixed across all
  /// lessons of [cefrLevel], including deep production drills).
  Future<List<GrammarMistakeEntry>> buildLevelExam(
    String cefrLevel, {
    int totalQuestions = 12,
    Random? random,
  }) async {
    final rng = random ?? Random();
    final levelLessons = await getLessons(cefrLevel: cefrLevel);
    if (levelLessons.isEmpty) return const [];
    final shuffledLessons = List<GrammarLesson>.from(levelLessons)
      ..shuffle(rng);

    final picked = <GrammarMistakeEntry>[];
    final seenIds = <String>{};

    // Pass 1: pick 1 exercise from each lesson in the level
    for (final lesson in shuffledLessons) {
      if (picked.length >= totalQuestions) break;
      final candidates = List<GrammarExercise>.from(lesson.exercises)
        ..shuffle(rng);
      for (final ex in candidates) {
        if (seenIds.add(ex.id)) {
          picked.add(GrammarMistakeEntry(lesson: lesson, exercise: ex));
          break;
        }
      }
    }

    // Pass 2: fill up to totalQuestions, preferring deep production / conjugation
    final allRemaining = <GrammarMistakeEntry>[
      for (final l in shuffledLessons)
        for (final ex in l.exercises)
          if (!seenIds.contains(ex.id))
            GrammarMistakeEntry(lesson: l, exercise: ex),
    ]..shuffle(rng);
    allRemaining.sort((a, b) {
      final aDeep = a.exercise.isDeepProduction ||
              a.exercise.type == GrammarExerciseType.conjugation
          ? 0
          : 1;
      final bDeep = b.exercise.isDeepProduction ||
              b.exercise.type == GrammarExerciseType.conjugation
          ? 0
          : 1;
      return aDeep.compareTo(bDeep);
    });
    for (final item in allRemaining) {
      if (picked.length >= totalQuestions) break;
      if (seenIds.add(item.exercise.id)) {
        picked.add(item);
      }
    }

    picked.shuffle(rng);
    return picked;
  }

  Future<Map<String, dynamic>> _loadMetaMap() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_metaSettingKey))).getSingleOrNull();
    if (row == null) return {};
    try {
      final decoded = json.decode(row.valueJson);
      return decoded is Map<String, dynamic>
          ? Map<String, dynamic>.from(decoded)
          : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveMetaMap(Map<String, dynamic> meta) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _metaSettingKey,
            valueJson: json.encode(meta),
            updatedAtMs: nowMs,
          ),
        );
  }

  Future<Set<String>> getPassedLevels() async {
    final meta = await _loadMetaMap();
    final raw = meta['passedLevels'];
    if (raw is List) {
      return raw.whereType<String>().map((e) => e.toUpperCase()).toSet();
    }
    return {};
  }

  Future<void> markLevelPassed(String cefrLevel) async {
    final meta = await _loadMetaMap();
    final existing = (meta['passedLevels'] is List)
        ? (meta['passedLevels'] as List).whereType<String>().toSet()
        : <String>{};
    existing.add(cefrLevel.trim().toUpperCase());
    meta['passedLevels'] = existing.toList();
    await _saveMetaMap(meta);
  }

  /// Loads Context Cloze Passages (connected stories/dialogues with 4–6 blanks).
  Future<List<GrammarPassage>> getPassages({String? cefrLevel}) async {
    if (_cachedPassages == null) {
      final raw =
          rawPassagesJson ?? await rootBundle.loadString(_passagesAssetPath);
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = (decoded['passages'] as List<dynamic>? ?? const []);
      _cachedPassages = list
          .map((e) => GrammarPassage.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    if (cefrLevel == null || cefrLevel.trim().isEmpty) {
      return _cachedPassages!;
    }
    final target = cefrLevel.trim().toUpperCase();
    return _cachedPassages!
        .where((p) => p.cefrLevel.toUpperCase() == target)
        .toList();
  }

  Future<Map<String, double>> getPassageBestScores() async {
    final meta = await _loadMetaMap();
    final raw = meta['passageScores'];
    if (raw is Map) {
      return {
        for (final entry in raw.entries)
          entry.key.toString(): (entry.value as num?)?.toDouble() ?? 0.0,
      };
    }
    return {};
  }

  Future<void> savePassageScore(String passageId, double accuracy) async {
    final meta = await _loadMetaMap();
    final scores = (meta['passageScores'] is Map)
        ? Map<String, dynamic>.from(meta['passageScores'] as Map)
        : <String, dynamic>{};
    final prev = (scores[passageId] as num?)?.toDouble() ?? 0.0;
    if (accuracy >= prev) {
      scores[passageId] = accuracy;
    }
    meta['passageScores'] = scores;
    await _saveMetaMap(meta);
  }
}
