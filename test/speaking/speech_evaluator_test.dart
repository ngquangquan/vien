import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/speaking/domain/speech_evaluator.dart';

void main() {
  group('SpeechEvaluator', () {
    test('returns 100% accuracy for exact match ignoring punctuation and case', () {
      final res = evaluateSpeech(
        expectedSentence: 'She runs five kilometers every morning!',
        spokenText: 'she runs five kilometers every morning',
      );
      expect(res.accuracy, 1.0);
      expect(res.matchedCount, 6);
      expect(res.tokens.every((t) => t.matched), isTrue);
    });

    test('handles contractions equivalently', () {
      final res = evaluateSpeech(
        expectedSentence: "I don't think it's ready yet.",
        spokenText: 'I do not think it is ready yet',
      );
      expect(res.accuracy, 1.0);
      expect(res.tokens.every((t) => t.matched), isTrue);
    });

    test('highlights missing or mispronounced words accurately', () {
      final res = evaluateSpeech(
        expectedSentence: 'Practice speaking English every single day',
        spokenText: 'Practice English every day',
      );
      expect(res.matchedCount, 4);
      expect(res.totalCount, 6);
      expect(res.tokens[0].matched, isTrue); // Practice
      expect(res.tokens[1].matched, isFalse); // speaking
      expect(res.tokens[2].matched, isTrue); // English
      expect(res.tokens[3].matched, isTrue); // every
      expect(res.tokens[4].matched, isFalse); // single
      expect(res.tokens[5].matched, isTrue); // day
      expect(res.missedWords, ['speaking', 'single']);
    });

    test('normalizes numbers to words, p.m./a.m., and extended contractions', () {
      final numRes = evaluateSpeech(
        expectedSentence: 'We met at 8 p.m. and bought 3 tickets.',
        spokenText: 'We met at eight pm and bought three tickets',
      );
      expect(numRes.accuracy, 1.0);
      expect(numRes.missedWords, isEmpty);

      final contrRes = evaluateSpeech(
        expectedSentence: "They hadn't left because they'll stay until 10.",
        spokenText: 'They had not left because they will stay until ten',
      );
      expect(contrRes.accuracy, 1.0);
    });
  });

  group('SpeakingRepository', () {
    late AppDatabase db;
    late SpeakingRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = SpeakingRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('filters sentences by preferred CEFR and falls back when empty', () async {
      const now = 1700000000000;
      for (final entry in [('hw-a1', 'apple', 'A1', 'I eat an apple.'), ('hw-b2', 'resilient', 'B2', 'Teams stay resilient under pressure.')]) {
        await db.into(db.headwords).insert(
              HeadwordsCompanion.insert(
                id: entry.$1,
                spelling: entry.$2,
                normalizedSpelling: entry.$2,
                cefrLevel: Value(entry.$3),
                createdAtMs: now,
                updatedAtMs: now,
              ),
            );
        await db.into(db.studyItems).insert(
              StudyItemsCompanion.insert(
                id: 'sense-${entry.$1}',
                itemType: 'sense',
                createdAtMs: now,
              ),
            );
        await db.into(db.senses).insert(
              SensesCompanion.insert(
                id: 'sense-${entry.$1}',
                headwordId: entry.$1,
                senseNumber: 1,
                partOfSpeech: 'noun',
                definitionEn: 'def',
                meaningVi: Value('nghĩa ${entry.$2}'),
                cefrLevel: Value(entry.$3),
              ),
            );
        await db.into(db.examples).insert(
              ExamplesCompanion.insert(
                id: 'ex-${entry.$1}',
                studyItemId: 'sense-${entry.$1}',
                englishText: entry.$4,
                vietnameseText: const Value('Ví dụ'),
              ),
            );
      }

      final b2Only = await repo.getPracticeSentences(
        limit: 10,
        preferredCefr: const ['B2'],
      );
      expect(b2Only, hasLength(1));
      expect(b2Only.first.targetWord, 'resilient');

      final c2Fallback = await repo.getPracticeSentences(
        limit: 10,
        preferredCefr: const ['C2'],
      );
      expect(c2Fallback, hasLength(2));
    });

    test('cleans dictionary frames and drops slash fragments from DB results', () async {
      const now = 1700000000000;
      for (final entry in [
        ('hw-bad', 'academic', 'high/low academic standards'),
        ('hw-framed', 'admire', 'admire somebody/something, I really admire your enthusiasm.'),
      ]) {
        await db.into(db.headwords).insert(
              HeadwordsCompanion.insert(
                id: entry.$1,
                spelling: entry.$2,
                normalizedSpelling: entry.$2,
                cefrLevel: const Value('B1'),
                createdAtMs: now,
                updatedAtMs: now,
              ),
            );
        await db.into(db.studyItems).insert(
              StudyItemsCompanion.insert(
                id: 'sense-${entry.$1}',
                itemType: 'sense',
                createdAtMs: now,
              ),
            );
        await db.into(db.senses).insert(
              SensesCompanion.insert(
                id: 'sense-${entry.$1}',
                headwordId: entry.$1,
                senseNumber: 1,
                partOfSpeech: 'verb',
                definitionEn: 'def',
                meaningVi: const Value('nghĩa'),
                cefrLevel: const Value('B1'),
              ),
            );
        await db.into(db.examples).insert(
              ExamplesCompanion.insert(
                id: 'ex-${entry.$1}',
                studyItemId: 'sense-${entry.$1}',
                englishText: entry.$3,
              ),
            );
      }

      final items = await repo.getPracticeSentences(limit: 10);
      expect(items, hasLength(1));
      expect(items.first.targetWord, 'admire');
      expect(items.first.sentenceEn, 'I really admire your enthusiasm.');
    });
  });
}
