import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/grammar/data/grammar_repository.dart';
import 'package:vien/features/grammar/domain/grammar_models.dart';
import 'package:vien/features/grammar/presentation/grammar_practice_screen.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/review/domain/cloze_helper.dart';
import 'package:vien/features/settings/data/settings_repository.dart';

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
    test('assets/seed/grammar/lessons.json contains 46 ordered lessons across A1-C1 and all 4 exercise types', () async {
      final lessons = await repo.getLessons();
      expect(lessons.length, 46);

      // Easy-to-hard sequential curriculum ordering
      for (var i = 0; i < lessons.length; i++) {
        expect(lessons[i].order, i + 1);
      }
      expect(lessons.first.id, 'gram-a1-be-sentence-basics');

      final totalExercises = lessons.fold<int>(
        0,
        (sum, l) => sum + l.exercises.length,
      );
      expect(totalExercises, greaterThanOrEqualTo(380));

      final levels = lessons.map((l) => l.cefrLevel).toSet();
      expect(levels, {'A1', 'A2', 'B1', 'B2', 'C1'});

      final categories = lessons.map((l) => l.category).toSet();
      expect(
        categories,
        containsAll({
          'sentence_basics',
          'verb_conjugation',
          'tenses',
          'nouns_modifiers',
          'clauses_structures',
          'advanced',
        }),
      );

      const requiredIds = [
        'gram-a1-be-sentence-basics',
        'gram-a1-verb-conjugation-rules',
        'gram-a1-present-simple',
        'gram-a1-present-continuous',
        'gram-a1-articles',
        'gram-a1-prepositions',
        'gram-a2-past-simple',
        'gram-a2-irregular-verbs',
        'gram-a2-subject-verb-agreement',
        'gram-a2-future',
        'gram-a2-comparatives',
        'gram-a2-modals',
        'gram-b1-present-perfect',
        'gram-b1-passive-voice',
        'gram-b1-conditionals-1-2',
        'gram-b1-relative-clauses',
        'gram-b2-past-perfect',
        'gram-b2-past-perfect-continuous',
        'gram-b2-future-continuous-perfect',
        'gram-b2-conditionals-3-mixed',
        'gram-b2-reported-speech',
        'gram-b2-participle-clauses',
        'gram-c1-inversion',
        'gram-c1-cleft-sentences',
      ];
      final actualIds = lessons.map((l) => l.id).toSet();
      expect(actualIds, hasLength(46));
      expect(actualIds.containsAll(requiredIds), isTrue);

      var conjugationCount = 0;
      for (final lesson in lessons) {
        expect(lesson.title, isNotEmpty);
        expect(lesson.formulas, isNotEmpty);
        expect(lesson.examples, isNotEmpty);
        expect(lesson.effectiveTeachingSteps, isNotEmpty);
        expect(lesson.exercises.length, greaterThanOrEqualTo(8));

        final types = lesson.exercises.map((e) => e.type).toSet();
        expect(
          types,
          containsAll({
            GrammarExerciseType.wordOrder,
            GrammarExerciseType.fillBlank,
            GrammarExerciseType.errorSpot,
          }),
          reason: 'Lesson ${lesson.id} should cover core exercise types',
        );

        for (final ex in lesson.exercises) {
          expect(ex.buildRuleHint(lesson), isNotEmpty);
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
            case GrammarExerciseType.conjugation:
              conjugationCount++;
              expect(ex.sentence, contains('_____'));
              expect(ex.baseVerb, isNotEmpty);
              expect(ex.correctAnswer, isNotEmpty);
              expect(ex.isConjugationAnswerCorrect(ex.correctAnswer!), isTrue);
          }
        }
      }
      expect(conjugationCount, greaterThanOrEqualTo(25));
    });

    test('filters lessons by CEFR level and category', () async {
      expect(await repo.getLessons(cefrLevel: 'A1'), hasLength(10));
      expect(await repo.getLessons(cefrLevel: 'A2'), hasLength(10));
      expect(await repo.getLessons(cefrLevel: 'B1'), hasLength(9));
      expect(await repo.getLessons(cefrLevel: 'B2'), hasLength(11));
      expect(await repo.getLessons(cefrLevel: 'C1'), hasLength(6));

      final tenses = await repo.getLessons(category: 'tenses');
      expect(tenses.length, greaterThanOrEqualTo(10));
      final conj = await repo.getLessons(category: 'verb_conjugation');
      expect(conj.length, greaterThanOrEqualTo(6));
    });

    test('pickSessionExercises prioritizes missed exercises and covers available types', () async {
      final lesson = (await repo.getLessonById('gram-a1-present-simple'))!;
      final targetMissed = lesson.exercises.last.id;
      final picked = pickSessionExercises(
        lesson.exercises,
        sessionSize: 5,
        random: Random(42),
        priorityIds: {targetMissed},
      );
      expect(picked, hasLength(5));
      expect(picked.map((e) => e.id).toSet(), hasLength(5));
      expect(picked.map((e) => e.id), contains(targetMissed));
      expect(
        picked.map((e) => e.type).toSet(),
        containsAll({
          GrammarExerciseType.wordOrder,
          GrammarExerciseType.fillBlank,
          GrammarExerciseType.errorSpot,
          GrammarExerciseType.conjugation,
        }),
      );
    });

    test('submitPracticeResult enforces remediation on low accuracy and persists mistake bank', () async {
      final t0 = DateTime(2026, 12, 1, 8, 0);
      final failed = await repo.submitPracticeResult(
        lessonId: 'gram-a1-present-simple',
        correctCount: 2,
        totalCount: 5,
        wrongExerciseIds: const ['ex-a1-ps-2', 'ex-a1-ps-9'],
        clearedExerciseIds: const ['ex-a1-ps-1'],
        now: t0,
      );

      expect(failed.status, 'learning');
      expect(failed.intervalDays, 0.25);
      expect(failed.missedExerciseIds, containsAll(['ex-a1-ps-2', 'ex-a1-ps-9']));

      final mistakes = await repo.getMistakeEntries();
      expect(mistakes.map((m) => m.exercise.id), containsAll(['ex-a1-ps-2', 'ex-a1-ps-9']));

      // Due after 7 hours (6h remediation consequence)
      final dueSoon = await repo.getDueLessons(now: t0.add(const Duration(hours: 7)));
      expect(dueSoon.map((l) => l.id), ['gram-a1-present-simple']);

      // Clearing mistakes on a later strong run removes them from mistake bank
      final passed = await repo.submitPracticeResult(
        lessonId: 'gram-a1-present-simple',
        correctCount: 5,
        totalCount: 5,
        clearedExerciseIds: const ['ex-a1-ps-2', 'ex-a1-ps-9'],
        now: t0.add(const Duration(hours: 8)),
      );
      expect(passed.missedExerciseIds, isEmpty);
      expect(passed.intervalDays, greaterThanOrEqualTo(1.0));
    });

    test('markLessonCompleted records guided teaching completion without losing stats', () async {
      final t0 = DateTime(2026, 12, 1, 8, 0);
      final prog = await repo.markLessonCompleted('gram-a1-be-sentence-basics', now: t0);
      expect(prog.lessonCompleted, isTrue);
      expect(prog.status, 'learning');

      final afterPractice = await repo.submitPracticeResult(
        lessonId: 'gram-a1-be-sentence-basics',
        correctCount: 5,
        totalCount: 5,
        now: t0.add(const Duration(minutes: 10)),
      );
      expect(afterPractice.lessonCompleted, isTrue);
      expect(afterPractice.bestAccuracy, 1.0);
    });

    test('grammar notifications select due/mistake quizzes and process A/B/C actions', () async {
      final notifService = NotificationService(
        db: db,
        rawGrammarLessonsJson: rawLessonsJson,
      );

      // Initially selects unlearned roadmap lesson #1 as teaching tip
      final initialItems = await notifService.selectGrammarItemsForNotification(
        limit: 2,
      );
      expect(initialItems, isNotEmpty);
      expect(initialItems.first.lesson.id, 'gram-a1-be-sentence-basics');
      expect(initialItems.first.isQuiz, isFalse);
      expect(initialItems.first.buildPayload(), 'grammar:gram-a1-be-sentence-basics|mode:teach');

      // Record a mistake so Present Simple becomes top-priority A/B/C quiz
      await repo.recordSingleExerciseOutcome(
        lessonId: 'gram-a1-present-simple',
        exerciseId: 'ex-a1-ps-2',
        isCorrect: false,
      );

      final quizItems = await notifService.selectGrammarItemsForNotification(
        limit: 2,
        activeRecall: true,
      );
      expect(quizItems.first.lesson.id, 'gram-a1-present-simple');
      expect(quizItems.first.isQuiz, isTrue);
      expect(quizItems.first.exercise!.id, 'ex-a1-ps-2');
      expect(quizItems.first.quiz!.options, hasLength(3));

      final payload = quizItems.first.buildPayload();
      final parsed = NotificationPayload.parse(payload);
      expect(parsed, isNotNull);
      expect(parsed!.isGrammar, isTrue);
      expect(parsed.targetId, 'gram-a1-present-simple');
      expect(parsed.grammarExerciseId, 'ex-a1-ps-2');

      // Answering correctly via notification action clears the mistake
      final correctActionId =
          NotificationService.choiceActionIds[parsed.correctChoiceIndex!];
      final handled = await notifService.handleNotificationAction(
        actionId: correctActionId,
        payload: payload,
        showFeedback: false,
      );
      expect(handled, isTrue);

      final updatedMap = await repo.getProgressMap();
      expect(
        updatedMap['gram-a1-present-simple']?.missedExerciseIds,
        isNot(contains('ex-a1-ps-2')),
      );
    });

    test('planSession adaptively throttles new words by StudyFocusMode and weak vocab/grammar load', () async {
      final reviewRepo = ReviewRepository(db);
      final now = DateTime(2026, 12, 10, 9, 0);
      final nowMs = now.millisecondsSinceEpoch;

      Future<void> addWord(String id, {String status = 'new', int lapses = 0, int isLeech = 0}) async {
        await db.into(db.headwords).insert(
          HeadwordsCompanion.insert(
            id: 'hw-$id',
            spelling: 'word$id',
            normalizedSpelling: 'word$id',
            cefrLevel: const Value('A2'),
            createdAtMs: nowMs,
            updatedAtMs: nowMs,
          ),
        );
        await db.into(db.studyItems).insert(
          StudyItemsCompanion.insert(
            id: 'si-$id',
            itemType: 'sense',
            createdAtMs: nowMs,
          ),
        );
        await db.into(db.senses).insert(
          SensesCompanion.insert(
            id: 'si-$id',
            headwordId: 'hw-$id',
            senseNumber: 1,
            partOfSpeech: 'noun',
            definitionEn: 'Def $id',
            meaningVi: Value('Nghĩa $id'),
            cefrLevel: const Value('A2'),
          ),
        );
        await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: 'si-$id',
            status: status,
            lapses: Value(lapses),
            isLeech: Value(isLeech),
            dueAtMs: Value(status == 'new' ? null : nowMs + 86400000),
            updatedAtMs: nowMs,
          ),
        );
      }

      // Seed 12 weak (learning / high-lapse) words NOT yet due + 10 brand-new words
      for (var i = 0; i < 12; i++) {
        await addWord('weak-$i', status: 'learning', lapses: 2, isLeech: i < 4 ? 1 : 0);
      }
      for (var i = 0; i < 10; i++) {
        await addWord('new-$i', status: 'new');
      }

      // Consolidate mode: 12 weak words -> pauses new words completely and reinforces weak items
      final consolidatePlan = await reviewRepo.planSession(
        mode: ReviewSessionMode.smartMix,
        dailyGoal: 10,
        focusMode: StudyFocusMode.consolidate,
        weakGrammarCount: 1,
        now: now,
      );
      expect(consolidatePlan.weakVocabCount, 12);
      expect(consolidatePlan.newWords, isEmpty);
      expect(consolidatePlan.newWordsThrottled, isTrue);
      expect(consolidatePlan.newWordsPaused, isTrue);
      expect(consolidatePlan.reviews, isNotEmpty);

      // Balanced mode: 12 weak words -> reduces new words by 50% (base 5 -> 2)
      final balancedPlan = await reviewRepo.planSession(
        mode: ReviewSessionMode.smartMix,
        dailyGoal: 10,
        focusMode: StudyFocusMode.balanced,
        now: now,
      );
      expect(balancedPlan.newWordsThrottled, isTrue);
      expect(balancedPlan.newWordsPaused, isFalse);
      expect(balancedPlan.newWords.length, lessThanOrEqualTo(3));

      // Expand mode: no overdue backlog -> full new word pace (base ~7)
      final expandPlan = await reviewRepo.planSession(
        mode: ReviewSessionMode.smartMix,
        dailyGoal: 10,
        focusMode: StudyFocusMode.expand,
        now: now,
      );
      expect(expandPlan.newWordsThrottled, isFalse);
      expect(expandPlan.newWords.length, greaterThan(balancedPlan.newWords.length));

      // Grammar weakness alone (>= 3 weak grammar lessons) pauses new words in consolidate mode
      await repo.recordSingleExerciseOutcome(
        lessonId: 'gram-a1-present-simple',
        exerciseId: 'ex-a1-ps-2',
        isCorrect: false,
        now: now,
      );
      await repo.recordSingleExerciseOutcome(
        lessonId: 'gram-a1-present-continuous',
        exerciseId: 'ex-a1-pc-2',
        isCorrect: false,
        now: now,
      );
      await repo.recordSingleExerciseOutcome(
        lessonId: 'gram-a2-past-simple',
        exerciseId: 'ex-a2-past-2',
        isCorrect: false,
        now: now,
      );
      expect(await repo.getWeakLessonCount(now: now), 3);
    });
  });
}
