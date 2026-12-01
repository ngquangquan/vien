import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/review/domain/cloze_helper.dart';
import 'package:vien/features/review/presentation/review_screen.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository reviewRepo;

  Future<void> seedWord({
    required String hwId,
    required String senseId,
    required String spelling,
    required String cefr,
    required String exampleEn,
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
            partOfSpeech: 'verb',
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

  group('Cloze helper', () {
    test('masks target word including inflected forms', () {
      expect(
        maskTargetWordInSentence('She runs five kilometers every morning.', 'run'),
        'She _____ five kilometers every morning.',
      );
      expect(
        maskTargetWordInSentence('We avoided the traffic jam.', 'avoid'),
        'We _____ the traffic jam.',
      );
      expect(
        maskTargetWordInSentence('Hello world', 'missing'),
        isNull,
      );
    });

    test('isTypedAnswerCorrect ignores case, spaces, and punctuation', () {
      expect(isTypedAnswerCorrect('  Meticulous! ', 'meticulous'), isTrue);
      expect(isTypedAnswerCorrect('run   out', 'run out'), isTrue);
      expect(isTypedAnswerCorrect('apple', 'orange'), isFalse);
    });
  });

  group('ReviewRepository new learning flow, mastery, and streak', () {
    test('watchStartedDueCount excludes never-reviewed new items', () async {
      await seedWord(
        hwId: 'hw-1',
        senseId: 'sense-1',
        spelling: 'run',
        cefr: 'A1',
        exampleEn: 'I run every day.',
      );

      expect(await reviewRepo.watchDueCount().first, 1);
      expect(await reviewRepo.watchStartedDueCount().first, 0);

      // Simulate past-due started item
      final pastDue = DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch;
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-1')))
          .write(
            LearningProgressCompanion(
              status: const Value('learning'),
              dueAtMs: Value(pastDue),
            ),
          );

      expect(await reviewRepo.watchStartedDueCount().first, 1);
      final started = await reviewRepo.getStartedDueReviewItems();
      expect(started.map((e) => e.studyItem.id), ['sense-1']);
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
      // Second sense on same headword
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
      expect(prog.dueAtMs, isNotNull);
      expect(await reviewRepo.watchStartedDueCount().first, 0);
    });

    test('getDailyStudyProgress counts today events and consecutive streak', () async {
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

      await db.into(db.reviewEvents).insert(
            ReviewEventsCompanion.insert(
              id: 'ev-1',
              studyItemId: 'sense-1',
              studyMode: 'review',
              answeredAtMs: twoDaysAgo.millisecondsSinceEpoch,
            ),
          );
      await db.into(db.reviewEvents).insert(
            ReviewEventsCompanion.insert(
              id: 'ev-2',
              studyItemId: 'sense-1',
              studyMode: 'review',
              answeredAtMs: yesterday.millisecondsSinceEpoch,
            ),
          );
      await db.into(db.reviewEvents).insert(
            ReviewEventsCompanion.insert(
              id: 'ev-3',
              studyItemId: 'sense-1',
              studyMode: 'learn_new',
              answeredAtMs: today.millisecondsSinceEpoch,
            ),
          );
      await db.into(db.reviewEvents).insert(
            ReviewEventsCompanion.insert(
              id: 'ev-4',
              studyItemId: 'sense-1',
              studyMode: 'review',
              answeredAtMs: today.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
            ),
          );

      final progress = await reviewRepo.getDailyStudyProgress(now: today);
      expect(progress.reviewedToday, 2);
      expect(progress.learnedNewToday, 1);
      expect(progress.streakDays, 3);
    });

    test('getSmartMixedSession mixes due reviews and new words respecting CEFR', () async {
      final pastDue = DateTime.now()
          .subtract(const Duration(hours: 3))
          .millisecondsSinceEpoch;

      for (var i = 0; i < 6; i++) {
        await seedWord(
          hwId: 'hw-due-$i',
          senseId: 'sense-due-$i',
          spelling: 'dueword$i',
          cefr: 'B1',
          exampleEn: 'I practice dueword$i daily.',
        );
        await (db.update(db.learningProgress)
              ..where((p) => p.studyItemId.equals('sense-due-$i')))
            .write(
              LearningProgressCompanion(
                status: const Value('learning'),
                dueAtMs: Value(pastDue),
              ),
            );
      }

      for (var i = 0; i < 8; i++) {
        await seedWord(
          hwId: 'hw-new-$i',
          senseId: 'sense-new-$i',
          spelling: 'newword$i',
          cefr: 'B1',
          exampleEn: 'She learns newword$i quickly.',
        );
      }
      await seedWord(
        hwId: 'hw-a1-other',
        senseId: 'sense-a1-other',
        spelling: 'apple',
        cefr: 'A1',
        exampleEn: 'An apple a day.',
      );

      final mixed = await reviewRepo.getSmartMixedSession(
        totalLimit: 10,
        newWordsQuota: 4,
        preferredCefr: const ['B1'],
      );
      expect(mixed, hasLength(10));
      expect(mixed.map((e) => e.studyItem.id).toSet(), hasLength(10));

      final dueCount = mixed.where((e) => e.progress.status != 'new').length;
      final newCount = mixed.where((e) => e.progress.status == 'new').length;
      expect(dueCount, 6);
      expect(newCount, 4);
      expect(
        mixed
            .where((e) => e.progress.status == 'new')
            .every((e) => e.cefrLevel == 'B1'),
        isTrue,
      );
    });

    test('getSmartMixedSession fills with new words when no due items exist', () async {
      for (var i = 0; i < 5; i++) {
        await seedWord(
          hwId: 'hw-only-new-$i',
          senseId: 'sense-only-new-$i',
          spelling: 'word$i',
          cefr: 'A2',
          exampleEn: 'This is word$i in context.',
        );
      }

      final mixed = await reviewRepo.getSmartMixedSession(
        totalLimit: 5,
        newWordsQuota: 2,
      );
      expect(mixed, hasLength(5));
      expect(mixed.every((e) => e.progress.status == 'new'), isTrue);
    });

    test('getRecentlyNotifiedCandidates & getSmartMixedSession sync recently notified words and idioms', () async {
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
      await seedWord(
        hwId: 'hw-future-only',
        senseId: 'sense-future-only',
        spelling: 'upcoming',
        cefr: 'B1',
        exampleEn: 'An upcoming event.',
      );
      await seedWord(
        hwId: 'hw-already-reviewed',
        senseId: 'sense-already-reviewed',
        spelling: 'reviewed',
        cefr: 'B1',
        exampleEn: 'We reviewed the notes.',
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
      final sentWordAt = now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch;
      final sentIdiomAt = now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
      final futureAt = now.add(const Duration(hours: 3)).millisecondsSinceEpoch;

      // Mark sense-already-reviewed as reviewed AFTER its notification arrived
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-already-reviewed')))
          .write(
            LearningProgressCompanion(
              status: const Value('learning'),
              lastReviewedAtMs: Value(
                now.subtract(const Duration(minutes: 30)).millisecondsSinceEpoch,
              ),
            ),
          );

      final notifService = NotificationService(db: db);
      await notifService.recordScheduledNotifications(
        [
          (studyItemId: 'sense-notified-word', scheduledAtMs: sentWordAt),
          (studyItemId: 'ps-notified-idiom', scheduledAtMs: sentIdiomAt),
          (studyItemId: 'sense-future-only', scheduledAtMs: futureAt),
          (studyItemId: 'sense-already-reviewed', scheduledAtMs: sentWordAt),
        ],
        now: now,
      );

      final candidates = await reviewRepo.getRecentlyNotifiedCandidates(
        limit: 10,
        now: now,
      );
      expect(
        candidates.map((c) => c.studyItem.id).toList(),
        ['ps-notified-idiom', 'sense-notified-word'],
      );
      expect(candidates.every((c) => c.fromNotification), isTrue);
      expect(candidates.first.exampleTexts, isNotEmpty);

      final mixed = await reviewRepo.getSmartMixedSession(
        totalLimit: 6,
        newWordsQuota: 3,
        preferredCefr: const ['B1'],
        now: now,
      );
      expect(mixed, hasLength(6));
      final notifiedInSession = mixed.where((c) => c.fromNotification).toList();
      expect(
        notifiedInSession.map((c) => c.studyItem.id).toSet(),
        {'ps-notified-idiom', 'sense-notified-word'},
      );
    });
  });

  group('assignRandomExerciseKinds', () {
    test('varies kinds, skips cloze without maskable example, and avoids 3 in a row', () async {
      for (var i = 0; i < 16; i++) {
        await seedWord(
          hwId: 'hw-mix-$i',
          senseId: 'sense-mix-$i',
          spelling: 'focus$i',
          cefr: 'B1',
          exampleEn: i.isEven
              ? 'We should focus$i on speaking clearly.'
              : 'Unrelated sentence without target.',
        );
      }

      final items = await reviewRepo.getNewWordsToLearn(limit: 16);
      final kinds = assignRandomExerciseKinds(
        items,
        filter: ReviewExerciseFilter.mixed,
        random: Random(7),
      );

      expect(kinds, hasLength(items.length));
      expect(kinds.toSet().length, greaterThanOrEqualTo(3));

      for (var i = 0; i < items.length; i++) {
        final hasMask = maskTargetWordInSentence(
              items[i].exampleTexts.first,
              items[i].title,
            ) !=
            null;
        if (!hasMask) {
          expect(kinds[i], isNot(ReviewCardKind.cloze));
        }
        if (i >= 2) {
          final threeSame = kinds[i] == kinds[i - 1] &&
              kinds[i - 1] == kinds[i - 2];
          expect(threeSame, isFalse);
        }
      }
    });
  });
}
