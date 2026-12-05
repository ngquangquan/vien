import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/database/seed_service.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';
import 'package:vien/features/vocabulary/domain/models/vocabulary_models.dart';
import 'package:vien/features/phrases/data/phrases_repository.dart';
import 'package:vien/features/phrases/domain/models/phrase_models.dart';
import 'package:vien/features/tags/data/tags_repository.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/quiz/data/quiz_repository.dart';
import 'package:vien/features/settings/data/settings_repository.dart';

void main() {
  late AppDatabase db;
  late VocabularyRepository vocabRepo;
  late PhrasesRepository phrasesRepo;
  late TagsRepository tagsRepo;
  late ReviewRepository reviewRepo;
  late QuizRepository quizRepo;
  late SettingsRepository settingsRepo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final seedService = SeedService(db);

    final seedFile = File('assets/seed/initial_seed.json');
    final content = await seedFile.readAsString();
    final seedData = json.decode(content) as Map<String, dynamic>;
    await seedService.seedFromJsonMap(seedData);

    vocabRepo = VocabularyRepository(db);
    phrasesRepo = PhrasesRepository(db);
    tagsRepo = TagsRepository(db);
    reviewRepo = ReviewRepository(db);
    quizRepo = QuizRepository(db, reviewRepo);
    settingsRepo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Phase 2 - Repositories & Core Use Cases', () {
    test(
      'Vocabulary search by normalized spelling and meaning works',
      () async {
        final results1 = await vocabRepo.searchHeadwords(
          const VocabularyFilter(query: 'run'),
        );
        expect(results1.any((h) => h.spelling == 'run'), isTrue);

        final results2 = await vocabRepo.searchHeadwords(
          const VocabularyFilter(query: 'sách'),
        );
        expect(results2.any((h) => h.spelling == 'book'), isTrue);
      },
    );

    test('Vocabulary filter by CEFR level on senses works', () async {
      final c1Results = await vocabRepo.searchHeadwords(
        const VocabularyFilter(cefrLevels: ['C1']),
      );
      expect(c1Results.length, 1);
      expect(c1Results.first.spelling, 'meticulous');
    });

    test('Create new headword with multiple senses preserves distinct POS and CEFR', () async {
      final tag = await tagsRepo.createTag(
        name: 'Công nghệ',
        category: 'topic',
        slug: 'tech',
      );

      final detail = HeadwordDetail(
        headword: Headword(
          id: '',
          spelling: 'code',
          normalizedSpelling: 'code',
          homographNo: 1,
          cefrLevel: 'A2',
          notes: null,
          isArchived: 0,
          createdAtMs: 0,
          updatedAtMs: 0,
        ),
        senses: [
          SenseDetail(
            sense: Sense(
              id: '',
              headwordId: '',
              senseNumber: 1,
              partOfSpeech: 'noun',
              definitionEn:
                  'A set of instructions that a computer can understand.',
              meaningVi: 'Mã nguồn máy tính',
              cefrLevel: 'A2',
              registerLabel: null,
              domainLabel: 'technology',
              grammarNote: 'uncountable',
              usageNote: null,
              isActive: 1,
            ),
            tags: [tag],
            examples: [
              Example(
                id: '',
                studyItemId: '',
                englishText: 'He writes clean code every day.',
                vietnameseText: 'Anh ấy viết mã nguồn sạch mỗi ngày.',
                note: null,
                sortOrder: 1,
                sourceId: null,
              ),
            ],
          ),
          SenseDetail(
            sense: Sense(
              id: '',
              headwordId: '',
              senseNumber: 2,
              partOfSpeech: 'verb',
              definitionEn: 'To write programming instructions for a computer.',
              meaningVi: 'Lập trình, viết code',
              cefrLevel: 'B1',
              registerLabel: null,
              domainLabel: 'technology',
              grammarNote: 'transitive',
              usageNote: null,
              isActive: 1,
            ),
          ),
        ],
      );

      final hwId = await vocabRepo.saveHeadword(detail);
      expect(hwId, isNotEmpty);

      final loaded = await vocabRepo.getHeadwordDetail(hwId);
      expect(loaded, isNotNull);
      expect(loaded!.senses.length, 2);
      expect(loaded.senses[0].sense.partOfSpeech, 'noun');
      expect(loaded.senses[0].sense.cefrLevel, 'A2');
      expect(loaded.senses[0].examples.length, 1);
      expect(loaded.senses[0].tags.length, 1);
      expect(loaded.senses[1].sense.partOfSpeech, 'verb');
      expect(loaded.senses[1].sense.cefrLevel, 'B1');
    });

    test('Phrases repository search and filter works', () async {
      final idioms = await phrasesRepo.searchPhrases(
        const PhraseFilter(phraseTypes: ['idiom']),
      );
      expect(idioms.length, 2);

      final searchResult = await phrasesRepo.searchPhrases(
        const PhraseFilter(query: 'chúc may mắn'),
      );
      expect(searchResult.any((p) => p.phrase == 'break a leg'), isTrue);
    });

    test('Save phrase round-trips and re-saving keeps progress', () async {
      final tag = await tagsRepo.createTag(name: 'Công việc', category: 'topic');

      Example example(String text) => Example(
        id: '',
        studyItemId: '',
        englishText: text,
        vietnameseText: null,
        note: null,
        sortOrder: 1,
        sourceId: null,
      );

      final phraseId = await phrasesRepo.savePhrase(
        PhraseDetail(
          phrase: const Phrase(
            id: '',
            phrase: 'Call it a day',
            normalizedPhrase: '',
            phraseType: 'idiom',
            cefrLevel: 'B2',
            notes: null,
            isArchived: 0,
            createdAtMs: 0,
            updatedAtMs: 0,
          ),
          senses: [
            PhraseSenseDetail(
              sense: const PhraseSense(
                id: '',
                phraseId: '',
                senseNumber: 1,
                partOfSpeech: null,
                definitionEn: 'To stop working for the day.',
                meaningVi: 'Kết thúc ngày làm việc',
                cefrLevel: 'B2',
                registerLabel: null,
                domainLabel: null,
                grammarNote: null,
                usageNote: null,
                isActive: 1,
              ),
              tags: [tag],
              examples: [
                example("Let's call it a day."),
                example('   '), // blank examples are dropped
                example('We called it a day at six.'),
              ],
            ),
          ],
        ),
      );

      final loaded = (await phrasesRepo.getPhraseDetail(phraseId))!;
      expect(loaded.phrase.normalizedPhrase, 'call it a day');
      final sense = loaded.senses.single;
      expect(sense.examples.map((e) => e.englishText), [
        "Let's call it a day.",
        'We called it a day at six.',
      ]);
      expect(sense.tags.single.id, tag.id);
      expect(sense.progress!.status, 'new');

      await reviewRepo.submitReviewResult(
        studyItemId: sense.sense.id,
        quality: 4,
        studyMode: 'review',
      );
      await phrasesRepo.savePhrase(loaded);

      final resaved = (await phrasesRepo.getPhraseDetail(phraseId))!;
      expect(resaved.senses.single.sense.id, sense.sense.id);
      expect(resaved.senses.single.examples.length, 2);
      expect(resaved.senses.single.tags.single.id, tag.id);
      expect(resaved.senses.single.progress!.status, 'review');
    });

    test('Archive headword hides it from regular search', () async {
      await vocabRepo.archiveHeadword('hw-run', true);

      final activeList = await vocabRepo.searchHeadwords(
        const VocabularyFilter(onlyArchived: false),
      );
      expect(activeList.any((h) => h.id == 'hw-run'), isFalse);

      final archivedList = await vocabRepo.searchHeadwords(
        const VocabularyFilter(onlyArchived: true),
      );
      expect(archivedList.any((h) => h.id == 'hw-run'), isTrue);
    });

    test(
      'SM-2 review scheduling correctly updates progress and records events',
      () async {
        const studyItemId = 'sense-run-v1';

        // First successful review (quality 4)
        await reviewRepo.submitReviewResult(
          studyItemId: studyItemId,
          quality: 4,
          studyMode: 'review',
        );

        final p1 = await (db.select(
          db.learningProgress,
        )..where((p) => p.studyItemId.equals(studyItemId))).getSingle();
        expect(p1.repetitionCount, 1);
        expect(p1.intervalDays, greaterThanOrEqualTo(1.0));
        expect(p1.fsrsStability, greaterThan(0.0));
        expect(p1.fsrsDifficulty, inInclusiveRange(1.0, 10.0));
        expect(p1.status, 'review');

        // Second successful review (quality 4) expands interval further
        await reviewRepo.submitReviewResult(
          studyItemId: studyItemId,
          quality: 4,
          studyMode: 'review',
        );

        final p2 = await (db.select(
          db.learningProgress,
        )..where((p) => p.studyItemId.equals(studyItemId))).getSingle();
        expect(p2.repetitionCount, 2);
        expect(p2.intervalDays, greaterThan(p1.intervalDays));

        // Failure on a well-known item shortens interval to 1 day and keeps
        // repetition at 1 (partial reset instead of starting from 0)
        await reviewRepo.submitReviewResult(
          studyItemId: studyItemId,
          quality: 1,
          studyMode: 'review',
        );

        final p3 = await (db.select(
          db.learningProgress,
        )..where((p) => p.studyItemId.equals(studyItemId))).getSingle();
        expect(p3.repetitionCount, 1);
        expect(p3.intervalDays, 1.0);
        expect(p3.lapses, 1);
        expect(p3.status, 'learning');

        // Verify review_events recorded 3 events
        final events = await (db.select(
          db.reviewEvents,
        )..where((e) => e.studyItemId.equals(studyItemId))).get();
        expect(events.length, 3);
      },
    );

    test(
      'Quiz repository validates options and records answer result',
      () async {
        final session = await quizRepo.getQuizSession(limit: 5);
        expect(session, isNotEmpty);

        final q1 = session.firstWhere((q) => q.question.id == 'q-run-v1');
        expect(q1.options.length, 4);

        final correctOpt = q1.correctOption;
        expect(correctOpt, isNotNull);

        // Submit correct answer
        final result = await quizRepo.submitQuizAnswer(
          questionId: q1.question.id,
          selectedOptionId: correctOpt!.id,
          elapsedMs: 2500,
        );

        expect(result.isCorrect, isTrue);

        // Verify learning_progress updated for target item
        final prog = await (db.select(
          db.learningProgress,
        )..where((p) => p.studyItemId.equals('sense-run-v1'))).getSingle();
        expect(prog.totalCorrect, 1);
        expect(prog.totalIncorrect, 0);
      },
    );

    test(
      'Settings repository saves and retrieves UserPreferences correctly',
      () async {
        const prefs = UserPreferences(
          dailyGoal: 20,
          preferredCefr: ['B1', 'B2'],
          darkTheme: true,
        );

        await settingsRepo.savePreferences(prefs);
        final retrieved = await settingsRepo.getPreferences();

        expect(retrieved.dailyGoal, 20);
        expect(retrieved.preferredCefr, ['B1', 'B2']);
        expect(retrieved.darkTheme, isTrue);
      },
    );
  });
}
