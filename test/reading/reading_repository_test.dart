import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/database/seed_service.dart';
import 'package:vien/features/reading/data/reading_repository.dart';
import 'package:vien/features/reading/domain/reading_models.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';
import 'package:vien/features/vocabulary/domain/models/vocabulary_models.dart';

void main() {
  late AppDatabase db;
  late String rawPassagesJson;
  late ReadingRepository readingRepo;
  late VocabularyRepository vocabRepo;

  Future<void> seedWord({
    required String hwId,
    required String senseId,
    required String spelling,
    required String cefr,
    List<String> inflections = const [],
    String status = 'new',
    int isLeech = 0,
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
    for (var i = 0; i < inflections.length; i++) {
      await db.into(db.inflections).insert(
            InflectionsCompanion.insert(
              id: 'inf-$hwId-$i',
              headwordId: hwId,
              form: inflections[i],
              formType: 'inflected',
            ),
          );
    }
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
    await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: senseId,
            status: status,
            isLeech: Value(isLeech),
            updatedAtMs: now,
          ),
        );
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    rawPassagesJson = await File(
      'assets/seed/reading/passages.json',
    ).readAsString();
    readingRepo = ReadingRepository(db, rawPassagesJson: rawPassagesJson);
    vocabRepo = VocabularyRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Reading comprehension passages & tap-to-lookup', () {
    test('assets/seed/reading/passages.json contains 40 valid passages across A1-C1', () async {
      final passages = await readingRepo.getPassages();
      expect(passages, hasLength(40));

      for (final level in const ['A1', 'A2', 'B1', 'B2', 'C1']) {
        expect(await readingRepo.getPassages(cefrLevel: level), hasLength(8));
      }

      final ids = passages.map((p) => p.id).toSet();
      expect(ids, hasLength(40));

      for (final p in passages) {
        expect(p.title, isNotEmpty);
        expect(p.paragraphs.length, greaterThanOrEqualTo(3));
        for (final para in p.paragraphs) {
          expect(para.en.trim(), isNotEmpty);
          expect(para.vi.trim(), isNotEmpty);
        }
        expect(p.questions.length, greaterThanOrEqualTo(3));
        for (final q in p.questions) {
          expect(q.options, hasLength(4));
          expect(q.correctIndex, inInclusiveRange(0, 3));
          expect(q.explanation.trim(), isNotEmpty);
        }
      }
    });

    test('lookupWord resolves exact headword, irregular inflection, and suffix stem', () async {
      await seedWord(
        hwId: 'hw-go',
        senseId: 'sense-go',
        spelling: 'go',
        cefr: 'A1',
        inflections: const ['went', 'gone'],
      );
      await seedWord(
        hwId: 'hw-walk',
        senseId: 'sense-walk',
        spelling: 'walk',
        cefr: 'A1',
      );

      final exact = await readingRepo.lookupWord('Go.');
      expect(exact?.spelling, 'go');

      final irregular = await readingRepo.lookupWord('went,');
      expect(irregular?.spelling, 'go');
      expect(irregular?.primaryStudyItemId, 'sense-go');

      final stemmed = await readingRepo.lookupWord('walking');
      expect(stemmed?.spelling, 'walk');

      expect(await readingRepo.lookupWord('unknownwordxyz'), isNull);
    });

    test('addToWorkingSet and getTrackedWordHighlights highlight learning, leech, and mastered forms', () async {
      await seedWord(
        hwId: 'hw-go',
        senseId: 'sense-go',
        spelling: 'go',
        cefr: 'A1',
        inflections: const ['went'],
        status: 'new',
      );
      await seedWord(
        hwId: 'hw-hard',
        senseId: 'sense-hard',
        spelling: 'resilient',
        cefr: 'B2',
        status: 'learning',
        isLeech: 1,
      );
      await seedWord(
        hwId: 'hw-done',
        senseId: 'sense-done',
        spelling: 'focus',
        cefr: 'B1',
        status: 'mastered',
      );

      await readingRepo.addToWorkingSet('sense-go');
      final highlights = await readingRepo.getTrackedWordHighlights();
      expect(highlights['go'], ReadingWordHighlight.learning);
      expect(highlights['went'], ReadingWordHighlight.learning);
      expect(highlights['resilient'], ReadingWordHighlight.leech);
      expect(highlights['focus'], ReadingWordHighlight.mastered);
    });

    test('savePassageResult tracks completions and best accuracy', () async {
      final p1 = await readingRepo.savePassageResult(
        passageId: 'read-a1-morning-routine',
        correctCount: 2,
        totalCount: 3,
      );
      expect(p1.completedCount, 1);
      expect(p1.bestAccuracy, closeTo(2 / 3, 0.001));

      final p2 = await readingRepo.savePassageResult(
        passageId: 'read-a1-morning-routine',
        correctCount: 3,
        totalCount: 3,
      );
      expect(p2.completedCount, 2);
      expect(p2.bestAccuracy, 1.0);
    });

    test('Custom Reader saves, lists at top of getPassages, and deletes pasted articles', () async {
      final saved = await readingRepo.saveCustomPassage(
        title: 'My Tech Article',
        rawText: 'Paragraph one explains AI.\n\nParagraph two discusses design.',
        cefrLevel: 'B2',
      );
      expect(saved.isCustom, isTrue);
      expect(saved.paragraphs, hasLength(2));
      expect(saved.cefrLevel, 'B2');

      final all = await readingRepo.getPassages();
      expect(all.first.id, saved.id);
      expect(all.length, 41);

      await readingRepo.savePassageResult(
        passageId: saved.id,
        correctCount: 1,
        totalCount: 1,
      );
      expect((await readingRepo.getProgressMap()).containsKey(saved.id), isTrue);

      await readingRepo.deleteCustomPassage(saved.id);
      expect(await readingRepo.getCustomPassages(), isEmpty);
      expect((await readingRepo.getPassages()).length, 40);
      expect((await readingRepo.getProgressMap()).containsKey(saved.id), isFalse);
    });
  });

  group('Vocabulary status filter & new phrase seed files', () {
    test('VocabularyFilter.statusFilter filters unstarted, learning, leech, and mastered', () async {
      await seedWord(hwId: 'hw-1', senseId: 's-1', spelling: 'alpha', cefr: 'A1', status: 'new');
      await seedWord(hwId: 'hw-2', senseId: 's-2', spelling: 'beta', cefr: 'A1', status: 'learning');
      await seedWord(hwId: 'hw-3', senseId: 's-3', spelling: 'gamma', cefr: 'B1', status: 'learning', isLeech: 1);
      await seedWord(hwId: 'hw-4', senseId: 's-4', spelling: 'delta', cefr: 'B2', status: 'mastered');

      expect(
        (await vocabRepo.searchHeadwords(const VocabularyFilter(statusFilter: LearningStatusFilter.unstarted)))
            .map((h) => h.spelling),
        ['alpha'],
      );
      expect(
        (await vocabRepo.searchHeadwords(const VocabularyFilter(statusFilter: LearningStatusFilter.learning)))
            .map((h) => h.spelling),
        ['beta', 'gamma'],
      );
      expect(
        (await vocabRepo.searchHeadwords(const VocabularyFilter(statusFilter: LearningStatusFilter.leech)))
            .map((h) => h.spelling),
        ['gamma'],
      );
      expect(
        (await vocabRepo.searchHeadwords(const VocabularyFilter(statusFilter: LearningStatusFilter.mastered)))
            .map((h) => h.spelling),
        ['delta'],
      );

      // Pushing an unstarted word into the working set updates its status to learning
      await vocabRepo.addSenseToWorkingSet('s-1');
      final prog = await (db.select(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals('s-1'))).getSingle();
      expect(prog.status, 'learning');
      expect(prog.learningStep, 0);
    });

    test('phrasal_verbs.json, collocations.json, and idioms.json seed cleanly into SQLite including A1 phrases', () async {
      final seeder = SeedService(db);
      final tagsData = json.decode(
        await File('assets/seed/tags/tags.json').readAsString(),
      ) as Map<String, dynamic>;
      final pvData = json.decode(
        await File('assets/seed/phrases/phrasal_verbs.json').readAsString(),
      ) as Map<String, dynamic>;
      final colData = json.decode(
        await File('assets/seed/phrases/collocations.json').readAsString(),
      ) as Map<String, dynamic>;
      final idiomData = json.decode(
        await File('assets/seed/phrases/idioms.json').readAsString(),
      ) as Map<String, dynamic>;

      final manifest = json.decode(
        await File('assets/seed/manifest.json').readAsString(),
      ) as Map<String, dynamic>;
      final manifestPaths = (manifest['files'] as List)
          .map((e) => (e as Map<String, dynamic>)['path'] as String)
          .toSet();
      expect(
        manifestPaths,
        containsAll([
          'phrases/phrasal_verbs.json',
          'phrases/collocations.json',
          'phrases/idioms.json',
        ]),
      );

      await seeder.seedFromJsonMap({
        'version': 1,
        'tags': tagsData['tags'],
        'phrases': [
          ...(pvData['phrases'] as List),
          ...(colData['phrases'] as List),
          ...(idiomData['phrases'] as List),
        ],
      });

      final allPhrases = await db.select(db.phrases).get();
      final pvCount = allPhrases.where((p) => p.phraseType == 'phrasal_verb').length;
      final colCount = allPhrases.where((p) => p.phraseType == 'collocation').length;
      final a1Count = allPhrases.where((p) => p.cefrLevel == 'A1').length;
      expect(pvCount, greaterThanOrEqualTo(270));
      expect(colCount, greaterThanOrEqualTo(175));
      expect(a1Count, 90);
      expect(
        allPhrases.map((p) => p.normalizedPhrase.trim().toLowerCase()).toSet(),
        hasLength(allPhrases.length),
      );
    });
  });
}
