import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/review/domain/cloze_helper.dart';
import 'package:vien/features/review/domain/fsrs_scheduler.dart';
import 'package:vien/features/review/domain/learning_session_engine.dart';
import 'package:vien/features/review/presentation/review_screen.dart';
import 'package:vien/features/settings/data/settings_repository.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository reviewRepo;

  Future<void> seedWord({
    required String hwId,
    required String senseId,
    required String spelling,
    required String cefr,
    required String exampleEn,
    String pos = 'verb',
    String exampleVi = 'Nghĩa ví dụ',
  }) async {
    const now = 1700000000000;
    await db.into(db.headwords).insert(
          HeadwordsCompanion.insert(
            id: hwId,
            spelling: spelling,
            normalizedSpelling: spelling.toLowerCase(),
            cefrLevel: Value(cefr),
            createdAtMs: now,
            updatedAtMs: now,
          ),
        );
    await db.into(db.studyItems).insert(
          StudyItemsCompanion.insert(
            id: senseId,
            itemType: 'sense',
            createdAtMs: now,
          ),
        );
    await db.into(db.senses).insert(
          SensesCompanion.insert(
            id: senseId,
            headwordId: hwId,
            senseNumber: 1,
            partOfSpeech: pos,
            definitionEn: 'Definition of $spelling',
            meaningVi: Value('Nghĩa $spelling'),
            cefrLevel: Value(cefr),
          ),
        );
    await db.into(db.examples).insert(
          ExamplesCompanion.insert(
            id: 'ex-$senseId',
            studyItemId: senseId,
            englishText: exampleEn,
            vietnameseText: Value(exampleVi),
          ),
        );
    await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: senseId,
            status: 'new',
            updatedAtMs: now,
          ),
        );
  }

  Future<void> seedPhrase({
    required String phraseId,
    required String psId,
    required String phraseText,
    required String cefr,
    required String exampleEn,
  }) async {
    const now = 1700000000000;
    await db.into(db.phrases).insert(
          PhrasesCompanion.insert(
            id: phraseId,
            phrase: phraseText,
            normalizedPhrase: phraseText.toLowerCase(),
            phraseType: 'idiom',
            cefrLevel: Value(cefr),
            createdAtMs: now,
            updatedAtMs: now,
          ),
        );
    await db.into(db.studyItems).insert(
          StudyItemsCompanion.insert(
            id: psId,
            itemType: 'phrase_sense',
            createdAtMs: now,
          ),
        );
    await db.into(db.phraseSenses).insert(
          PhraseSensesCompanion.insert(
            id: psId,
            phraseId: phraseId,
            definitionEn: 'Definition of $phraseText',
            meaningVi: Value('Nghĩa $phraseText'),
            cefrLevel: Value(cefr),
          ),
        );
    await db.into(db.examples).insert(
          ExamplesCompanion.insert(
            id: 'ex-$psId',
            studyItemId: psId,
            englishText: exampleEn,
            vietnameseText: const Value('Ví dụ thành ngữ'),
          ),
        );
    await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: psId,
            status: 'new',
            updatedAtMs: now,
          ),
        );
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    reviewRepo = ReviewRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Cloze & typing helpers', () {
    test('masks target word including inflected forms', () {
      expect(
        maskTargetWordInSentence(
          'She runs five kilometers every morning.',
          'run',
        ),
        'She _____ five kilometers every morning.',
      );
      expect(
        maskTargetWordInSentence('We avoided the traffic jam.', 'avoid'),
        'We _____ the traffic jam.',
      );
      expect(maskTargetWordInSentence('Hello world', 'missing'), isNull);
    });

    test('isTypedAnswerCorrect ignores case, spaces, and punctuation', () {
      expect(isTypedAnswerCorrect('  Meticulous! ', 'meticulous'), isTrue);
      expect(isTypedAnswerCorrect('run   out', 'run out'), isTrue);
      expect(isTypedAnswerCorrect('apple', 'orange'), isFalse);
    });

    test('judgeTypedAnswer tolerates 1 typo or adjacent transposition and inflected forms', () {
      expect(
        judgeTypedAnswer('resilient', 'resilient'),
        TypedAnswerVerdict.exact,
      );
      expect(
        judgeTypedAnswer('resilent', 'resilient'),
        TypedAnswerVerdict.nearMiss,
      );
      expect(
        judgeTypedAnswer('resilxent', 'resilient'),
        TypedAnswerVerdict.nearMiss,
      );
      expect(
        judgeTypedAnswer('resillient', 'resilient'),
        TypedAnswerVerdict.nearMiss,
      );
      // Adjacent character transposition (Damerau-Levenshtein <= 1)
      expect(
        judgeTypedAnswer('recieve', 'receive'),
        TypedAnswerVerdict.nearMiss,
      );
      // Accepts inflected form matched in a cloze sentence as exact
      expect(
        judgeTypedAnswer('went', 'go', acceptedForms: const ['went']),
        TypedAnswerVerdict.exact,
      );
      expect(
        judgeTypedAnswer('runs', 'run', acceptedForms: const ['runs']),
        TypedAnswerVerdict.exact,
      );
      // Short words (< 5 chars) must be exact
      expect(judgeTypedAnswer('rn', 'run'), TypedAnswerVerdict.wrong);
      // 2+ typos fail
      expect(
        judgeTypedAnswer('rsilent', 'resilient'),
        TypedAnswerVerdict.wrong,
      );
    });

    test('maskTargetWordDetail uses irregular inflections and reports matchedForm', () {
      final res = maskTargetWordDetail(
        'They went to the library yesterday.',
        'go',
        inflections: const ['went', 'gone', 'going'],
      );
      expect(res, isNotNull);
      expect(res!.maskedSentence, 'They _____ to the library yesterday.');
      expect(res.matchedForm, 'went');
    });

    test('buildTypingHint reveals requested prefix letters', () {
      expect(buildTypingHint('reach', 2), 'r e _ _ _');
      expect(buildTypingHint('break out', 6), 'b r e a k   o _ _');
    });
  });

  group('FsrsScheduler', () {
    test('orders initial intervals Easy > Good > Hard > Again and decays retrievability', () {
      const now = 1700000000000;
      FsrsResult run(int quality) => FsrsScheduler.calculateNextSchedule(
        quality: quality,
        currentRepetition: 0,
        currentIntervalDays: 0,
        currentEaseFactor: 2.5,
        currentLapses: 0,
        currentTotalCorrect: 0,
        currentTotalIncorrect: 0,
        nowMs: now,
      );

      final again = run(1);
      final hard = run(3);
      final good = run(4);
      final easy = run(5);

      expect(again.status, 'learning');
      expect(again.intervalDays, 1.0);
      expect(hard.stability, lessThan(good.stability));
      expect(good.stability, lessThan(easy.stability));
      expect(easy.intervalDays, greaterThan(good.intervalDays));

      final r0 = FsrsScheduler.predictRetrievability(
        elapsedDays: 0,
        stability: 10,
      );
      final r10 = FsrsScheduler.predictRetrievability(
        elapsedDays: 10,
        stability: 10,
      );
      expect(r0, closeTo(1.0, 0.001));
      expect(r10, closeTo(0.90, 0.01));
    });

    test('bootstraps legacy SM-2 items seamlessly without resetting progress', () {
      const now = 1700000000000;
      final res = FsrsScheduler.calculateNextSchedule(
        quality: 4,
        currentRepetition: 3,
        currentIntervalDays: 15.0,
        currentEaseFactor: 2.5,
        currentLapses: 0,
        currentTotalCorrect: 3,
        currentTotalIncorrect: 0,
        nowMs: now,
        lastReviewedAtMs: now - 15 * FsrsScheduler.msPerDay,
        currentStability: null,
        currentDifficulty: null,
      );
      expect(res.stability, greaterThan(15.0));
      expect(res.intervalDays, greaterThanOrEqualTo(21.0));
      expect(res.status, 'mastered');
    });
  });

  group('AutoGrader', () {
    test('scores correctness, speed, and hints without self-rating', () {
      expect(
        AutoGrader.quality(
          correct: false,
          kind: ReviewCardKind.cloze,
          elapsedMs: 1000,
        ),
        1,
      );
      expect(
        AutoGrader.quality(
          correct: true,
          kind: ReviewCardKind.cloze,
          elapsedMs: 2000,
          usedHint: true,
        ),
        3,
      );
      expect(
        AutoGrader.quality(
          correct: true,
          kind: ReviewCardKind.choiceEnToVi,
          elapsedMs: 2500,
        ),
        5,
      );
      expect(
        AutoGrader.quality(
          correct: true,
          kind: ReviewCardKind.typeFromMeaning,
          elapsedMs: 12000,
        ),
        4,
      );
      expect(
        AutoGrader.quality(
          correct: true,
          kind: ReviewCardKind.typeFromMeaning,
          elapsedMs: 25000,
        ),
        3,
      );
    });
  });

  group('LearningSessionEngine', () {
    Future<List<ReviewItemCandidate>> seedBatch(int count, String prefix) async {
      for (var i = 0; i < count; i++) {
        await seedWord(
          hwId: 'hw-$prefix-$i',
          senseId: 'sense-$prefix-$i',
          spelling: '${prefix}word$i',
          cefr: 'B1',
          exampleEn: 'We practice ${prefix}word$i every day.',
        );
      }
      return reviewRepo.getNewWordsToLearn(limit: count);
    }

    test(
      'drills rolling working set through intro -> choices -> recall and graduates',
      () async {
        final words = await seedBatch(8, 'roll');
        final engine = LearningSessionEngine(
          newWords: words,
          workingSetSize: 5,
          random: Random(42),
        );

        expect(engine.learningCount, 5);
        expect(engine.newWordsWaiting, 3);

        final seenKindsByItem = <String, List<ReviewCardKind>>{};
        final graduated = <String>[];
        String? previousId;
        var steps = 0;

        while (!engine.isFinished && steps < 200) {
          final card = engine.nextCard()!;
          steps++;
          if (engine.learningCount > 1) {
            expect(card.studyItemId, isNot(previousId));
          }
          previousId = card.studyItemId;
          seenKindsByItem.putIfAbsent(card.studyItemId, () => []).add(card.kind);

          if (card.kind.isChoice) {
            expect(card.options.length, 4);
            expect(card.correctOptionIndex, inInclusiveRange(0, 3));
          }

          final outcome = engine.answer(card, correct: true, elapsedMs: 3000);
          if (outcome.graduated) {
            graduated.add(card.studyItemId);
            expect(outcome.record.type, StudyRecordType.graduateNew);
          }
        }

        expect(engine.isFinished, isTrue);
        expect(graduated, hasLength(8));
        expect(engine.summary.newLearned, 8);
        for (final kinds in seenKindsByItem.values) {
          expect(kinds.first, ReviewCardKind.intro);
          expect(kinds[1], ReviewCardKind.choiceEnToVi);
          expect(kinds[2], ReviewCardKind.choiceViToEn);
          expect(kinds.last.isTyped, isTrue);
        }
      },
    );

    test('mistake demotes step and brings word back until mastered', () async {
      final words = await seedBatch(4, 'err');
      final engine = LearningSessionEngine(
        newWords: words,
        workingSetSize: 4,
        random: Random(11),
      );

      var forcedFailDone = false;
      String? failedId;
      var steps = 0;

      while (!engine.isFinished && steps < 100) {
        final card = engine.nextCard()!;
        steps++;
        var correct = true;
        if (!forcedFailDone && card.learningStep == 2) {
          correct = false;
          forcedFailDone = true;
          failedId = card.studyItemId;
        }
        final outcome = engine.answer(card, correct: correct);
        if (!correct) {
          expect(outcome.graduated, isFalse);
          expect(outcome.record.nextLearningStep, 1);
        }
      }

      expect(forcedFailDone, isTrue);
      expect(failedId, isNotNull);
      expect(engine.isFinished, isTrue);
      expect(engine.summary.newLearned, 4);
    });

    test(
      'knownCheckFor verifies claimed known words before graduating',
      () async {
        final words = await seedBatch(4, 'known');
        final engine = LearningSessionEngine(
          newWords: words,
          workingSetSize: 4,
          random: Random(3),
        );

        final firstIntro = engine.nextCard()!;
        expect(firstIntro.kind, ReviewCardKind.intro);
        final verifyPass = engine.knownCheckFor(firstIntro)!;
        expect(verifyPass.isKnownCheck, isTrue);
        expect(verifyPass.kind.isTyped, isTrue);

        final passOutcome = engine.answer(verifyPass, correct: true);
        expect(passOutcome.graduated, isTrue);
        expect(passOutcome.record.type, StudyRecordType.knownVerified);
        expect(engine.summary.knownConfirmed, 1);

        // Next intro -> claim known -> fail -> stays in working set at step 1
        StudyCard? secondIntro;
        for (var i = 0; i < 10; i++) {
          final c = engine.nextCard()!;
          if (c.kind == ReviewCardKind.intro) {
            secondIntro = c;
            break;
          }
          engine.answer(c, correct: true);
        }
        expect(secondIntro, isNotNull);
        final verifyFail = engine.knownCheckFor(secondIntro!)!;
        final failOutcome = engine.answer(verifyFail, correct: false);
        expect(failOutcome.graduated, isFalse);
        expect(failOutcome.record.type, StudyRecordType.knownFailed);
        expect(failOutcome.record.nextLearningStep, 1);
      },
    );

    test(
      'forgetting a due review or spot-check moves it into relearning',
      () async {
        final words = await seedBatch(4, 'chk');
        final engine = LearningSessionEngine(
          reviews: [words[0]],
          spotChecks: [words[1]],
          distractors: words
              .map(
                (w) => DistractorEntry(
                  id: w.studyItem.id,
                  title: w.title,
                  partOfSpeech: w.posOrType,
                  definitionEn: w.definitionEn,
                  meaningVi: w.meaningVi,
                ),
              )
              .toList(),
          random: Random(5),
        );

        var relearnedCount = 0;
        var failedFirst = false;
        var steps = 0;
        while (!engine.isFinished && steps < 40) {
          final card = engine.nextCard()!;
          steps++;
          if ((card.role == StudyRole.review ||
                  card.role == StudyRole.spotCheck) &&
              !failedFirst) {
            failedFirst = true;
            final out = engine.answer(card, correct: false);
            expect(out.movedToRelearn, isTrue);
            expect(out.record.nextLearningStep, 2);
            expect(engine.learningCount, 1);
          } else {
            final out = engine.answer(card, correct: true);
            if (out.record.type == StudyRecordType.graduateRelearn) {
              relearnedCount++;
            }
          }
        }

        expect(engine.isFinished, isTrue);
        expect(relearnedCount, 1);
        expect(engine.summary.relearned, 1);
      },
    );
  });

  group('ReviewRepository 3-stage flow, spot-checks, leeches & streak', () {
    test('watchStartedDueCount excludes never-reviewed and in-learning items', () async {
      await seedWord(
        hwId: 'hw-1',
        senseId: 'sense-1',
        spelling: 'run',
        cefr: 'A1',
        exampleEn: 'I run every day.',
      );

      expect(await reviewRepo.watchStartedDueCount().first, 0);

      final pastDue = DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch;
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-1')))
          .write(
            LearningProgressCompanion(
              status: const Value('review'),
              dueAtMs: Value(pastDue),
            ),
          );

      expect(await reviewRepo.watchStartedDueCount().first, 1);
      final started = await reviewRepo.getStartedDueReviewItems();
      expect(started.map((e) => e.studyItem.id), ['sense-1']);
    });

    test('nextCefrIfExhausted unlocks the first higher level with new words', () async {
      await seedWord(
        hwId: 'hw-a1',
        senseId: 'sense-a1',
        spelling: 'run',
        cefr: 'A1',
        exampleEn: 'I run every day.',
      );
      await seedWord(
        hwId: 'hw-b1',
        senseId: 'sense-b1',
        spelling: 'gather',
        cefr: 'B1',
        exampleEn: 'They gather here.',
      );

      // A1 still has a new word, and no preference means nothing to unlock.
      expect(await reviewRepo.nextCefrIfExhausted(['A1']), isNull);
      expect(await reviewRepo.nextCefrIfExhausted([]), isNull);

      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-a1')))
          .write(const LearningProgressCompanion(status: Value('review')));

      // A2 is empty, so it skips to B1; nothing lies above B1.
      expect(await reviewRepo.nextCefrIfExhausted(['A1']), 'B1');
      expect(await reviewRepo.nextCefrIfExhausted(['A1', 'B1']), isNull);
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-b1')))
          .write(const LearningProgressCompanion(status: Value('review')));
      expect(await reviewRepo.nextCefrIfExhausted(['A1', 'B1']), isNull);
    });

    test('getNewWordsToLearn filters by CEFR and deduplicates headwords', () async {
      await seedWord(
        hwId: 'hw-a1',
        senseId: 'sense-a1',
        spelling: 'book',
        cefr: 'A1',
        exampleEn: 'Read a book.',
      );
      await seedWord(
        hwId: 'hw-b2',
        senseId: 'sense-b2-1',
        spelling: 'resilient',
        cefr: 'B2',
        exampleEn: 'She is very resilient.',
      );
      await db.into(db.studyItems).insert(
            StudyItemsCompanion.insert(
              id: 'sense-b2-2',
              itemType: 'sense',
              createdAtMs: 1700000000000,
            ),
          );
      await db.into(db.senses).insert(
            SensesCompanion.insert(
              id: 'sense-b2-2',
              headwordId: 'hw-b2',
              senseNumber: 2,
              partOfSpeech: 'adjective',
              definitionEn: 'Second sense',
              cefrLevel: const Value('B2'),
            ),
          );
      await db.into(db.examples).insert(
            ExamplesCompanion.insert(
              id: 'ex-sense-b2-2',
              studyItemId: 'sense-b2-2',
              englishText: 'Resilient systems recover quickly.',
            ),
          );
      await db.into(db.learningProgress).insert(
            LearningProgressCompanion.insert(
              studyItemId: 'sense-b2-2',
              status: 'new',
              updatedAtMs: 1700000000000,
            ),
          );

      final picked = await reviewRepo.getNewWordsToLearn(
        limit: 10,
        preferredCefr: const ['B2'],
      );
      expect(picked, hasLength(1));
      expect(picked.first.title, 'resilient');
      expect(picked.first.exampleTexts, isNotEmpty);
    });

    test('markAsMastered moves item to mastered with 180-day interval', () async {
      await seedWord(
        hwId: 'hw-1',
        senseId: 'sense-1',
        spelling: 'apple',
        cefr: 'A1',
        exampleEn: 'Eat an apple.',
      );

      await reviewRepo.markAsMastered('sense-1');

      final prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-1'))).getSingle();
      expect(prog.status, 'mastered');
      expect(prog.intervalDays, 180.0);
      expect(prog.learningStep, isNull);
      expect(prog.isLeech, 0);
      expect(await reviewRepo.watchStartedDueCount().first, 0);
    });

    test('getDailyStudyProgress ignores intermediate working-set steps', () async {
      await seedWord(
        hwId: 'hw-1',
        senseId: 'sense-1',
        spelling: 'focus',
        cefr: 'B1',
        exampleEn: 'Stay focused.',
      );

      final today = DateTime(2026, 12, 1, 10, 0);
      final yesterday = DateTime(2026, 11, 30, 9, 0);
      final twoDaysAgo = DateTime(2026, 11, 29, 8, 0);

      for (final entry in [
        ('ev-1', 'review', twoDaysAgo),
        ('ev-2', 'review', yesterday),
        ('ev-3', 'learn_new', today),
        ('ev-4', 'review', today.add(const Duration(minutes: 5))),
        ('ev-5', 'learning_step', today.add(const Duration(minutes: 6))),
        ('ev-6', 'relearn', today.add(const Duration(minutes: 7))),
      ]) {
        await db.into(db.reviewEvents).insert(
              ReviewEventsCompanion.insert(
                id: entry.$1,
                studyItemId: 'sense-1',
                studyMode: entry.$2,
                answeredAtMs: entry.$3.millisecondsSinceEpoch,
              ),
            );
      }

      final progress = await reviewRepo.getDailyStudyProgress(now: today);
      expect(progress.reviewedToday, 2);
      expect(progress.learnedNewToday, 1);
      expect(progress.streakDays, 3);
    });

    test('getSpotCheckCandidates selects mastered non-due items and skips recent ones', () async {
      final now = DateTime(2026, 12, 5, 12, 0);
      final nowMs = now.millisecondsSinceEpoch;

      for (var i = 0; i < 3; i++) {
        await seedWord(
          hwId: 'hw-m-$i',
          senseId: 'sense-m-$i',
          spelling: 'master$i',
          cefr: 'B1',
          exampleEn: 'I know master$i well.',
        );
      }
      // sense-m-0: mastered, not due, never spot-checked -> eligible
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-m-0')))
          .write(
            LearningProgressCompanion(
              status: const Value('mastered'),
              intervalDays: const Value(60.0),
              dueAtMs: Value(nowMs + 30 * FsrsScheduler.msPerDay),
              lastReviewedAtMs: Value(nowMs - 30 * FsrsScheduler.msPerDay),
            ),
          );
      // sense-m-1: mastered, spot-checked yesterday -> skipped
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-m-1')))
          .write(
            LearningProgressCompanion(
              status: const Value('mastered'),
              intervalDays: const Value(60.0),
              dueAtMs: Value(nowMs + 30 * FsrsScheduler.msPerDay),
              lastSpotCheckAtMs: Value(nowMs - FsrsScheduler.msPerDay),
            ),
          );
      // sense-m-2: still in short review interval -> skipped
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-m-2')))
          .write(
            LearningProgressCompanion(
              status: const Value('review'),
              intervalDays: const Value(6.0),
              dueAtMs: Value(nowMs + 5 * FsrsScheduler.msPerDay),
            ),
          );

      final spots = await reviewRepo.getSpotCheckCandidates(
        limit: 5,
        now: now,
        random: Random(1),
      );
      expect(spots.map((e) => e.studyItem.id), ['sense-m-0']);
    });

    test('recordStudyAnswer handles working steps, spot-checks, and leech flag', () async {
      await seedWord(
        hwId: 'hw-1',
        senseId: 'sense-1',
        spelling: 'tenacious',
        cefr: 'C1',
        exampleEn: 'She is tenacious.',
      );

      // Intro seen -> learningStep = 1, status = 'learning'
      await reviewRepo.recordStudyAnswer(
        const StudyAnswerRecord(
          type: StudyRecordType.introSeen,
          studyItemId: 'sense-1',
          quality: 4,
          nextLearningStep: 1,
        ),
      );
      var prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-1'))).getSingle();
      expect(prog.status, 'learning');
      expect(prog.learningStep, 1);

      // Graduate new word -> learningStep cleared, scheduled for 1 day
      await reviewRepo.recordStudyAnswer(
        const StudyAnswerRecord(
          type: StudyRecordType.graduateNew,
          studyItemId: 'sense-1',
          quality: 4,
          isCorrect: true,
        ),
      );
      prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-1'))).getSingle();
      expect(prog.status, 'review');
      expect(prog.learningStep, isNull);
      expect(prog.intervalDays, greaterThanOrEqualTo(1.0));
      expect(prog.fsrsStability, isNotNull);
      expect(prog.fsrsDifficulty, isNotNull);

      // Fail 4 times -> flagged as leech
      for (var i = 0; i < ReviewRepository.leechLapseThreshold; i++) {
        await reviewRepo.recordStudyAnswer(
          const StudyAnswerRecord(
            type: StudyRecordType.review,
            studyItemId: 'sense-1',
            quality: 1,
            isCorrect: false,
            nextLearningStep: 2,
          ),
        );
      }
      prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-1'))).getSingle();
      expect(prog.isLeech, 1);
      expect(prog.learningStep, 2);
      expect(await reviewRepo.watchLeechCount().first, 1);

      // Relearn graduates -> clears learningStep, keeps leech flag until mastered
      await reviewRepo.recordStudyAnswer(
        const StudyAnswerRecord(
          type: StudyRecordType.graduateRelearn,
          studyItemId: 'sense-1',
          quality: 4,
          isCorrect: true,
        ),
      );
      final leeches = await reviewRepo.getLeechItems();
      expect(leeches.map((e) => e.studyItem.id), ['sense-1']);

      // Mark mastered then pass spot-check -> keeps mastered & sets lastSpotCheckAtMs
      await reviewRepo.markAsMastered('sense-1');
      await reviewRepo.recordStudyAnswer(
        const StudyAnswerRecord(
          type: StudyRecordType.spotCheck,
          studyItemId: 'sense-1',
          quality: 5,
          isCorrect: true,
        ),
      );
      prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-1'))).getSingle();
      expect(prog.status, 'mastered');
      expect(prog.lastSpotCheckAtMs, isNotNull);
      expect(prog.intervalDays, 180.0);

      // Fail spot-check -> lapses and enters relearning at step 2
      await reviewRepo.recordStudyAnswer(
        const StudyAnswerRecord(
          type: StudyRecordType.spotCheck,
          studyItemId: 'sense-1',
          quality: 1,
          isCorrect: false,
          nextLearningStep: 2,
        ),
      );
      prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-1'))).getSingle();
      expect(prog.status, 'learning');
      expect(prog.learningStep, 2);
    });

    test('planSession throttles new words when review backlog is huge', () async {
      final pastDue = DateTime.now()
          .subtract(const Duration(days: 2))
          .millisecondsSinceEpoch;

      // 25 due reviews > 4 * dailyGoal(5) = 20 -> new words quota becomes 0
      for (var i = 0; i < 25; i++) {
        await seedWord(
          hwId: 'hw-due-$i',
          senseId: 'sense-due-$i',
          spelling: 'dueword$i',
          cefr: 'B1',
          exampleEn: 'Use dueword$i well.',
        );
        await (db.update(db.learningProgress)
              ..where((p) => p.studyItemId.equals('sense-due-$i')))
            .write(
              LearningProgressCompanion(
                status: const Value('review'),
                dueAtMs: Value(pastDue),
              ),
            );
      }
      for (var i = 0; i < 5; i++) {
        await seedWord(
          hwId: 'hw-new-$i',
          senseId: 'sense-new-$i',
          spelling: 'newword$i',
          cefr: 'B1',
          exampleEn: 'Learn newword$i today.',
        );
      }

      final plan = await reviewRepo.planSession(
        mode: ReviewSessionMode.smartMix,
        dailyGoal: 5,
      );
      expect(plan.reviews, isNotEmpty);
      expect(plan.newWords, isEmpty);
    });

    test('planSession syncs recently notified words and idioms', () async {
      await seedWord(
        hwId: 'hw-notified-word',
        senseId: 'sense-notified-word',
        spelling: 'resilient',
        cefr: 'B2',
        exampleEn: 'Stay resilient under pressure.',
      );
      await seedPhrase(
        phraseId: 'phr-notified-idiom',
        psId: 'ps-notified-idiom',
        phraseText: 'break the ice',
        cefr: 'B1',
        exampleEn: 'Let us play a game to break the ice.',
      );
      for (var i = 0; i < 6; i++) {
        await seedWord(
          hwId: 'hw-extra-$i',
          senseId: 'sense-extra-$i',
          spelling: 'extra$i',
          cefr: 'B1',
          exampleEn: 'This is extra$i word.',
        );
      }

      final now = DateTime(2026, 12, 2, 12, 0);
      final sentWordAt =
          now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch;
      final sentIdiomAt =
          now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;

      final notifService = NotificationService(db: db);
      await notifService.recordScheduledNotifications(
        [
          (studyItemId: 'sense-notified-word', scheduledAtMs: sentWordAt),
          (studyItemId: 'ps-notified-idiom', scheduledAtMs: sentIdiomAt),
        ],
        now: now,
      );

      final plan = await reviewRepo.planSession(
        mode: ReviewSessionMode.smartMix,
        dailyGoal: 10,
        preferredCefr: const ['B1'],
        now: now,
      );
      final allIds = {
        ...plan.newWords.map((e) => e.studyItem.id),
        ...plan.reviews.map((e) => e.studyItem.id),
      };
      expect(allIds, containsAll(['ps-notified-idiom', 'sense-notified-word']));
    });

    test('getNewWordsToLearn filters by preferredTags and hydrates inflections', () async {
      await db.into(db.tags).insert(
            TagsCompanion.insert(
              id: 'tag-biz',
              slug: 'business',
              name: 'Business',
              category: 'topic',
            ),
          );
      await seedWord(
        hwId: 'hw-biz',
        senseId: 'sense-biz',
        spelling: 'negotiate',
        cefr: 'B2',
        exampleEn: 'They negotiated a deal.',
      );
      await db.into(db.inflections).insert(
            InflectionsCompanion.insert(
              id: 'inf-neg-1',
              headwordId: 'hw-biz',
              form: 'negotiated',
              formType: 'past',
            ),
          );
      await db.into(db.itemTags).insert(
            ItemTagsCompanion.insert(
              studyItemId: 'sense-biz',
              tagId: 'tag-biz',
            ),
          );
      for (var i = 0; i < 6; i++) {
        await seedWord(
          hwId: 'hw-other-$i',
          senseId: 'sense-other-$i',
          spelling: 'other$i',
          cefr: 'B2',
          exampleEn: 'Other $i example.',
        );
      }

      final picked = await reviewRepo.getNewWordsToLearn(
        limit: 1,
        preferredCefr: const ['B2'],
        preferredTags: const ['tag-biz'],
      );
      expect(picked, hasLength(1));
      expect(picked.first.studyItem.id, 'sense-biz');
      expect(picked.first.inflections, contains('negotiated'));
    });

    test('saveMnemonic persists and clears user memory note', () async {
      await seedWord(
        hwId: 'hw-mn',
        senseId: 'sense-mn',
        spelling: 'ubiquitous',
        cefr: 'C1',
        exampleEn: 'Smartphones are ubiquitous.',
      );

      await reviewRepo.saveMnemonic('sense-mn', '  Ở đâu cũng thấy (u-bi = everywhere) ');
      var prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-mn'))).getSingle();
      expect(prog.mnemonic, 'Ở đâu cũng thấy (u-bi = everywhere)');

      await reviewRepo.saveMnemonic('sense-mn', '   ');
      prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('sense-mn'))).getSingle();
      expect(prog.mnemonic, isNull);
    });

    test('getStudyAnalytics computes 7-day forecast and 30-day retention rate', () async {
      final now = DateTime(2026, 12, 5, 10, 0);
      final dayMs = FsrsScheduler.msPerDay;

      for (var i = 0; i < 3; i++) {
        await seedWord(
          hwId: 'hw-an-$i',
          senseId: 'sense-an-$i',
          spelling: 'anword$i',
          cefr: 'B1',
          exampleEn: 'Use anword$i.',
        );
      }
      // Overdue -> bucket 0; +2 days -> bucket 2; +10 days -> outside 7d window
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-an-0')))
          .write(
            LearningProgressCompanion(
              status: const Value('review'),
              dueAtMs: Value(now.millisecondsSinceEpoch - dayMs),
            ),
          );
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-an-1')))
          .write(
            LearningProgressCompanion(
              status: const Value('review'),
              dueAtMs: Value(now.millisecondsSinceEpoch + 2 * dayMs),
            ),
          );
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-an-2')))
          .write(
            LearningProgressCompanion(
              status: const Value('mastered'),
              dueAtMs: Value(now.millisecondsSinceEpoch + 10 * dayMs),
            ),
          );

      // 3 correct, 1 wrong review in last 30d + 1 intermediate step (ignored)
      for (final e in [
        ('e1', 'review', 1),
        ('e2', 'review', 1),
        ('e3', 'spot_check', 1),
        ('e4', 'review', 0),
        ('e5', 'learning_step', 0),
      ]) {
        await db.into(db.reviewEvents).insert(
              ReviewEventsCompanion.insert(
                id: e.$1,
                studyItemId: 'sense-an-0',
                studyMode: e.$2,
                isCorrect: Value(e.$3),
                answeredAtMs: now.millisecondsSinceEpoch - 3600 * 1000,
              ),
            );
      }

      final analytics = await reviewRepo.getStudyAnalytics(now: now);
      expect(analytics.next7DaysDue, [1, 0, 1, 0, 0, 0, 0]);
      expect(analytics.totalReviews30d, 4);
      expect(analytics.retentionRate30d, closeTo(0.75, 0.001));
    });

    test('planSession blends new phrases into learnNew and caps quickReview at 8 items', () async {
      final pastDue = DateTime.now()
          .subtract(const Duration(days: 1))
          .millisecondsSinceEpoch;
      for (var i = 0; i < 12; i++) {
        await seedWord(
          hwId: 'hw-qdue-$i',
          senseId: 'sense-qdue-$i',
          spelling: 'qdue$i',
          cefr: 'B1',
          exampleEn: 'Use qdue$i daily.',
        );
        await (db.update(db.learningProgress)
              ..where((p) => p.studyItemId.equals('sense-qdue-$i')))
            .write(
              LearningProgressCompanion(
                status: const Value('review'),
                dueAtMs: Value(pastDue),
              ),
            );
      }
      for (var i = 0; i < 8; i++) {
        await seedWord(
          hwId: 'hw-qnew-$i',
          senseId: 'sense-qnew-$i',
          spelling: 'qnew$i',
          cefr: 'B1',
          exampleEn: 'Learn qnew$i.',
        );
      }
      for (var i = 0; i < 4; i++) {
        await seedPhrase(
          phraseId: 'phr-q-$i',
          psId: 'ps-q-$i',
          phraseText: 'figure out $i',
          cefr: 'B1',
          exampleEn: 'We will figure out $i soon.',
        );
      }

      // learnNew blends ~25% phrases alongside single words
      final learnPlan = await reviewRepo.planSession(
        mode: ReviewSessionMode.learnNew,
        dailyGoal: 8,
        preferredCefr: const ['B1'],
      );
      expect(learnPlan.newWords, hasLength(8));
      expect(
        learnPlan.newWords.where((c) => c.studyItem.itemType == 'phrase_sense'),
        isNotEmpty,
      );
      expect(
        learnPlan.newWords.where((c) => c.studyItem.itemType == 'sense'),
        isNotEmpty,
      );

      // quickReview caps total items at <= 8 even with 12 due items
      final quickPlan = await reviewRepo.planSession(
        mode: ReviewSessionMode.quickReview,
        dailyGoal: 20,
        preferredCefr: const ['B1'],
      );
      final quickTotal =
          quickPlan.resumeLearning.length +
          quickPlan.reviews.length +
          quickPlan.spotChecks.length +
          quickPlan.newWords.length;
      expect(quickTotal, lessThanOrEqualTo(8));
      expect(quickPlan.reviews.length, lessThanOrEqualTo(5));
    });
  });

  group('ReviewScreen widget flow', () {
    testWidgets('shows working set, intro card, and advances to choice card', (
      tester,
    ) async {
      for (var i = 0; i < 4; i++) {
        await seedWord(
          hwId: 'hw-ui-$i',
          senseId: 'sense-ui-$i',
          spelling: 'uiword$i',
          cefr: 'B1',
          exampleEn: 'We study uiword$i carefully.',
        );
      }

      final settingsRepo = SettingsRepository(db);
      await settingsRepo.savePreferences(
        // Matches the seeded level: with the default A1 the screen would
        // unlock B1 and its SnackBar would cover the bottom buttons.
        const UserPreferences(reviewAudioPrompted: true, preferredCefr: ['B1']),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewScreen(
            reviewRepo: reviewRepo,
            settingsRepo: settingsRepo,
            initialMode: ReviewSessionMode.learnNew,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Working set strip and intro card actions are visible
      expect(find.textContaining('Nhóm học'), findsOneWidget);
      expect(find.text('Đã xem, bắt đầu ghi nhớ'), findsOneWidget);
      expect(
        find.text('Tôi đã biết từ này (kiểm tra nhanh)'),
        findsOneWidget,
      );

      // Advance from intro to next card (either another intro or step-1 choice)
      await tester.tap(find.text('Đã xem, bắt đầu ghi nhớ'));
      await tester.pumpAndSettle();

      // Test known-word verification flow if still on an intro card
      if (find
          .text('Tôi đã biết từ này (kiểm tra nhanh)')
          .evaluate()
          .isNotEmpty) {
        await tester.tap(find.text('Tôi đã biết từ này (kiểm tra nhanh)'));
        await tester.pumpAndSettle();
        expect(find.text('Xác nhận đã biết'), findsOneWidget);
        expect(find.text('Kiểm tra'), findsOneWidget);
      }
    });
  });
}
