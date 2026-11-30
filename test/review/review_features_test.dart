import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/review/domain/cloze_helper.dart';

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
  });
}
