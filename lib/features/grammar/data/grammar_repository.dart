import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../../core/database/app_database.dart';
import '../../review/domain/fsrs_scheduler.dart';
import '../domain/grammar_models.dart';

class GrammarRepository {
  static const String _lessonsAssetPath = 'assets/seed/grammar/lessons.json';
  static const String _progressSettingKey = 'grammar_progress_v1';

  final AppDatabase db;
  final String? _rawLessonsJson;
  List<GrammarLesson>? _cachedLessons;

  GrammarRepository(this.db, {this._rawLessonsJson});

  Future<List<GrammarLesson>> getLessons({String? cefrLevel}) async {
    if (_cachedLessons == null) {
      final raw =
          _rawLessonsJson ?? await rootBundle.loadString(_lessonsAssetPath);
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = (decoded['lessons'] as List<dynamic>? ?? const []);
      _cachedLessons = list
          .map((e) => GrammarLesson.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    if (cefrLevel == null || cefrLevel.trim().isEmpty) {
      return _cachedLessons!;
    }
    final target = cefrLevel.trim().toUpperCase();
    return _cachedLessons!
        .where((l) => l.cefrLevel.toUpperCase() == target)
        .toList();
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

  Future<List<GrammarLesson>> getDueLessons({DateTime? now}) async {
    final lessons = await getLessons();
    final progressMap = await getProgressMap();
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return lessons.where((lesson) {
      final p = progressMap[lesson.id];
      return p != null && p.isDueAt(nowMs);
    }).toList();
  }

  Future<GrammarLessonProgress> submitPracticeResult({
    required String lessonId,
    required int correctCount,
    required int totalCount,
    DateTime? now,
  }) async {
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final accuracy = totalCount <= 0
        ? 0.0
        : (correctCount / totalCount).clamp(0.0, 1.0);

    final int quality;
    if (accuracy >= 0.9) {
      quality = 5;
    } else if (accuracy >= 0.75) {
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

    final updated = GrammarLessonProgress(
      lessonId: lessonId,
      status: fsrs.status,
      repetitionCount: fsrs.repetitionCount,
      intervalDays: fsrs.intervalDays,
      easeFactor: fsrs.easeFactor,
      fsrsStability: fsrs.stability,
      fsrsDifficulty: fsrs.difficulty,
      lapses: fsrs.lapses,
      dueAtMs: fsrs.dueAtMs,
      lastPracticedAtMs: nowMs,
      lastAccuracy: accuracy,
      bestAccuracy: accuracy > (prev?.bestAccuracy ?? 0.0)
          ? accuracy
          : (prev?.bestAccuracy ?? accuracy),
    );

    map[lessonId] = updated;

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

    return updated;
  }
}
