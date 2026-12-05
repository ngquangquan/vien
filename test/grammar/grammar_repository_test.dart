import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/grammar/data/grammar_repository.dart';
import 'package:vien/features/grammar/domain/grammar_models.dart';
import 'package:vien/features/grammar/presentation/grammar_practice_screen.dart';
import 'package:vien/features/review/domain/cloze_helper.dart';

void main() {
  late AppDatabase db;
  late String rawLessonsJson;
  late GrammarRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    rawLessonsJson = await File('assets/seed/grammar/lessons.json').readAsString();
    repo = GrammarRepository(db, rawLessonsJson: rawLessonsJson);
  });

  tearDown(() async {
    await db.close();
  });

  group('Grammar lessons asset & repository', () {
    test('assets/seed/grammar/lessons.json contains 40 valid lessons and 320 exercises across A1-C1', () async {
      final lessons = await repo.getLessons();
      expect(lessons.length, 40);

      final totalExercises = lessons.fold<int>(
        0,
        (sum, l) => sum + l.exercises.length,
      );
      expect(totalExercises, 320);

      final levels = lessons.map((l) => l.cefrLevel).toSet();
      expect(levels, {'A1', 'A2', 'B1', 'B2', 'C1'});

      const legacyIds = [
        'gram-a1-present-simple',
        'gram-a1-present-continuous',
        'gram-a1-articles',
        'gram-a1-prepositions',
        'gram-a2-past-simple',
        'gram-a2-future',
        'gram-a2-comparatives',
        'gram-a2-modals',
        'gram-b1-present-perfect',
        'gram-b1-passive-voice',
        'gram-b1-conditionals-1-2',
        'gram-b1-relative-clauses',
        'gram-b2-conditionals-3-mixed',
        'gram-b2-reported-speech',
        'gram-b2-past-perfect',
        'gram-b2-participle-clauses',
        'gram-c1-inversion',
        'gram-c1-cleft-sentences',
      ];
      final actualIds = lessons.map((l) => l.id).toSet();
      expect(actualIds, hasLength(40));
      expect(actualIds.containsAll(legacyIds), isTrue);

      for (final lesson in lessons) {
        expect(lesson.title, isNotEmpty);
        expect(lesson.formulas, isNotEmpty);
        expect(lesson.examples, isNotEmpty);
        expect(lesson.exercises.length, greaterThanOrEqualTo(8));
        expect(
          lesson.exercises.map((e) => e.type).toSet(),
          {
            GrammarExerciseType.wordOrder,
            GrammarExerciseType.fillBlank,
            GrammarExerciseType.errorSpot,
          },
          reason: 'Lesson ${lesson.id} should cover all 3 exercise types',
        );

        for (final ex in lesson.exercises) {
          switch (ex.type) {
            case GrammarExerciseType.wordOrder:
              expect(ex.words, isNotEmpty);
              expect(ex.correctSentence, isNotNull);
              expect(
                isTypedAnswerCorrect(ex.words.join(' '), ex.correctSentence!),
                isTrue,
                reason: 'wordOrder words mismatch in ${ex.id}',
              );
            case GrammarExerciseType.fillBlank:
              expect(ex.sentence, contains('_____'));
              expect(ex.options, contains(ex.correctAnswer));
            case GrammarExerciseType.errorSpot:
              expect(ex.segments, isNotEmpty);
              expect(ex.errorIndex, isNotNull);
              expect(ex.errorIndex!, inInclusiveRange(0, ex.segments.length - 1));
              expect(ex.correction, isNotEmpty);
          }
        }
      }
    });

    test('filters lessons by CEFR level', () async {
      expect(await repo.getLessons(cefrLevel: 'A1'), hasLength(8));
      expect(await repo.getLessons(cefrLevel: 'A2'), hasLength(8));
      expect(await repo.getLessons(cefrLevel: 'B1'), hasLength(9));
      expect(await repo.getLessons(cefrLevel: 'B2'), hasLength(9));
      expect(await repo.getLessons(cefrLevel: 'C1'), hasLength(6));
    });

    test('pickSessionExercises picks 5 exercises including all 3 types', () async {
      final lessons = await repo.getLessons();
      final picked = pickSessionExercises(
        lessons.first.exercises,
        sessionSize: 5,
        random: Random(42),
      );
      expect(picked, hasLength(5));
      expect(picked.map((e) => e.id).toSet(), hasLength(5));
      expect(
        picked.map((e) => e.type).toSet(),
        {
          GrammarExerciseType.wordOrder,
          GrammarExerciseType.fillBlank,
          GrammarExerciseType.errorSpot,
        },
      );
    });

    test('submitPracticeResult persists FSRS progress and computes due lessons', () async {
      final t0 = DateTime(2026, 12, 1, 8, 0);
      final prog = await repo.submitPracticeResult(
        lessonId: 'gram-a1-present-simple',
        correctCount: 5,
        totalCount: 5,
        now: t0,
      );

      expect(prog.status, 'review');
      expect(prog.intervalDays, greaterThanOrEqualTo(1.0));
      expect(prog.fsrsStability, greaterThan(0.0));
      expect(prog.fsrsDifficulty, inInclusiveRange(1.0, 10.0));
      expect(prog.bestAccuracy, 1.0);

      expect(await repo.getDueLessons(now: t0), isEmpty);

      final dueLater = await repo.getDueLessons(
        now: t0.add(Duration(days: prog.intervalDays.ceil() + 1)),
      );
      expect(dueLater.map((l) => l.id), ['gram-a1-present-simple']);
    });
  });
}
