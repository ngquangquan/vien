import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/review/domain/cloze_helper.dart';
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

    test('uses true LCS so repeated words or >4-word skips do not drift tail matches', () {
      final res = evaluateSpeech(
        expectedSentence:
            'I think we should take the morning train to the station tomorrow',
        spokenText: 'I think to the station tomorrow',
      );
      // Skipped 6 words ("we should take the morning train"), yet tail aligns cleanly.
      expect(res.tokens[0].matched, isTrue); // I
      expect(res.tokens[1].matched, isTrue); // think
      expect(res.tokens[8].matched, isTrue); // to
      expect(res.tokens[9].matched, isTrue); // the
      expect(res.tokens[10].matched, isTrue); // station
      expect(res.tokens[11].matched, isTrue); // tomorrow
      expect(res.matchedCount, 6);
    });

    test('supports acceptable alternatives, content-word accuracy, and spoken forms', () {
      final altRes = evaluateSpeech(
        expectedSentence: 'Can I have a medium iced latte, please?',
        alternatives: const ["I'd like a medium iced latte, please."],
        spokenText: 'I would like a medium iced latte please',
      );
      expect(altRes.accuracy, 1.0);
      expect(altRes.isCommunicativePass, isTrue);

      final spokenRes = evaluateSpeech(
        expectedSentence:
            'What is the price? It is \$6.50 and we leave at 6:30 to go home.',
        spokenText:
            "what's the price it's six dollars fifty and we leave at six thirty to go home",
      );
      expect(spokenRes.accuracy, 1.0);

      final wannaRes = evaluateSpeech(
        expectedSentence: 'I want to buy 25 apples.',
        spokenText: 'I wanna buy twenty five apples',
      );
      expect(wannaRes.accuracy, 1.0);

      final hundredRes = evaluateSpeech(
        expectedSentence: 'It costs one hundred dollars.',
        spokenText: 'It costs 100 dollars',
      );
      expect(hundredRes.accuracy, 1.0);

      final contentPass = evaluateSpeech(
        expectedSentence: 'Could you please tell me the train schedule?',
        spokenText: 'tell train schedule',
        requiredKeywords: const ['train', 'schedule'],
      );
      expect(contentPass.keywordsSatisfied, isTrue);
      expect(contentPass.contentWordAccuracy, 1.0);
      expect(contentPass.isCommunicativePass, isTrue);

      final keywords = extractContentKeywords(
        'Can I have a medium iced latte, please?',
      );
      expect(keywords, containsAll(['medium', 'iced', 'latte']));
      expect(keywords, isNot(contains('a')));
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

    test('persists reflex, pronunciation, dialogue level, FSRS expressions, and prioritizes learning words', () async {
      const now = 1700000000000;
      for (final entry in [
        ('hw-learn', 'negotiate', 'learning', 'We need to negotiate a fair price today.'),
        ('hw-new', 'garden', 'new', 'The garden looks peaceful after the rain.'),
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
        await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: 'sense-${entry.$1}',
            status: entry.$3,
            updatedAtMs: now,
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

      // Prioritizing active FSRS learning words surfaces them first.
      final prioritized = await repo.getPracticeSentences(
        limit: 1,
        prioritizeLearning: true,
      );
      expect(prioritized, hasLength(1));
      expect(prioritized.first.targetWord, 'negotiate');

      // Reflex & pronunciation persistence
      final r1 = await repo.recordReflexResult(
        item: prioritized.first,
        fluent: false,
      );
      expect(r1.totalReflexAttempts, 1);
      expect(r1.reflexFluentCount, 0);
      expect(r1.missedBySource('reflex'), hasLength(1));

      final r2 = await repo.recordReflexResult(
        item: prioritized.first,
        fluent: true,
      );
      expect(r2.totalReflexAttempts, 2);
      expect(r2.reflexFluentCount, 1);
      expect(r2.missedBySource('reflex'), isEmpty);

      await repo.recordPronunciationResult(correct: true);
      final p2 = await repo.recordPronunciationResult(correct: false);
      expect(p2.pronunciationCorrect, 1);
      expect(p2.pronunciationTotal, 2);
      expect(p2.pronunciationAccuracy, closeTo(0.5, 0.001));

      // Dialogue level persistence keeps highest level completed
      await repo.recordDialogueResult(
        dialogueId: 'dlg-a1-coffee',
        accuracy: 0.85,
        level: 3,
      );
      final dlgProg = await repo.recordDialogueResult(
        dialogueId: 'dlg-a1-coffee',
        accuracy: 0.9,
        level: 1,
      );
      expect(dlgProg.dialogueProgress['dlg-a1-coffee']!.highestLevelCompleted, 3);
      expect(dlgProg.dialogueProgress['dlg-a1-coffee']!.bestAccuracy, 0.9);

      // Save key expression into FSRS (strips trailing "..." for clean Cloze & typing)
      final added = await repo.saveExpressionToFsrs(
        expression: 'Can I have...',
        cefrLevel: 'A1',
        exampleEn: 'Can I have a medium iced latte, please?',
        exampleVi: 'Cho mình một ly latte đá cỡ vừa nhé.',
        dialogueTitleVi: 'Gọi đồ uống tại quán cà phê',
      );
      expect(added, isTrue);
      final savedSet = await repo.getSavedExpressionSet();
      expect(savedSet, contains('can i have'));

      final storedPhrase = await (db.select(db.phrases)).getSingle();
      expect(storedPhrase.phrase, 'Can I have');
      expect(
        maskTargetWordInSentence(
          'Can I have a medium iced latte, please?',
          storedPhrase.phrase,
        ),
        '_____ a medium iced latte, please?',
      );

      final duplicate = await repo.saveExpressionToFsrs(
        expression: 'Can I have...',
        cefrLevel: 'A1',
      );
      expect(duplicate, isFalse);
    });
  });
}
