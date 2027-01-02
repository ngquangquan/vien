import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/listening/domain/listening_cloze_builder.dart';
import 'package:vien/features/listening/presentation/listening_hub_screen.dart';
import 'package:vien/features/reading/data/reading_repository.dart';
import 'package:vien/features/speaking/data/dialogue_repository.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';

void main() {
  late AppDatabase db;
  late SpeakingRepository speakingRepo;
  late ReadingRepository readingRepo;
  late VocabularyRepository vocabRepo;
  late DialogueRepository dialogueRepo;
  late String rawReadingJson;
  late String rawDialoguesJson;

  Future<void> seedVocabSentences() async {
    const now = 1700000000000;
    final items = [
      ('hw-1', 'si-1', 'ex-1', 'morning', 'Buổi sáng', 'A1', 'She runs five kilometers every morning.', 'Cô ấy chạy năm km mỗi sáng.', 'learning'),
      ('hw-2', 'si-2', 'ex-2', 'coffee', 'Cà phê', 'A1', 'He drinks black coffee before work.', 'Anh ấy uống cà phê đen trước giờ làm.', 'new'),
    ];
    for (final it in items) {
      await db.into(db.headwords).insert(
        HeadwordsCompanion.insert(
          id: it.$1,
          spelling: it.$4,
          normalizedSpelling: it.$4,
          cefrLevel: Value(it.$6),
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      await db.into(db.studyItems).insert(
        StudyItemsCompanion.insert(
          id: it.$2,
          itemType: 'sense',
          createdAtMs: now,
        ),
      );
      await db.into(db.senses).insert(
        SensesCompanion.insert(
          id: it.$2,
          headwordId: it.$1,
          senseNumber: 1,
          partOfSpeech: 'noun',
          definitionEn: 'Def ${it.$4}',
          meaningVi: Value(it.$5),
          cefrLevel: Value(it.$6),
        ),
      );
      await db.into(db.examples).insert(
        ExamplesCompanion.insert(
          id: it.$3,
          studyItemId: it.$2,
          englishText: it.$7,
          vietnameseText: Value(it.$8),
        ),
      );
      if (it.$9 != 'new') {
        await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: it.$2,
            status: it.$9,
            updatedAtMs: now,
          ),
        );
      }
    }
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    rawReadingJson = await File('assets/seed/reading/passages.json').readAsString();
    rawDialoguesJson = await File('assets/seed/speaking/dialogues.json').readAsString();
    speakingRepo = SpeakingRepository(db);
    readingRepo = ReadingRepository(db, rawPassagesJson: rawReadingJson);
    vocabRepo = VocabularyRepository(db);
    dialogueRepo = DialogueRepository(rawDialoguesJson: rawDialoguesJson);
    await seedVocabSentences();
  });

  tearDown(() async {
    await db.close();
  });

  test('buildListeningClozeExercise generates valid cloze exercises for all 40 reading passages', () async {
    final passages = await readingRepo.getPassages();
    expect(passages, hasLength(40));

    for (final p in passages) {
      final ex = buildListeningClozeExercise(passage: p);
      expect(ex, isNotNull, reason: 'Passage ${p.id} should produce a ListeningClozeExercise');
      expect(ex!.blanks.length, inInclusiveRange(2, 6));
      expect(ex.wordBank.length, greaterThanOrEqualTo(ex.blanks.length));

      // Reconstructing segments with exact blank answers reproduces fullTextEn identically
      final reconstructed = ex.segments
          .map((s) => s.isBlank ? ex.blanks[s.blankIndex! - 1].answer : s.text)
          .join();
      expect(reconstructed, ex.fullTextEn);

      // Every blank answer appears in the word bank
      final bankLower = ex.wordBank.map((w) => w.toLowerCase()).toSet();
      for (final b in ex.blanks) {
        expect(bankLower, contains(b.answer.toLowerCase()));
      }
    }
  });

  test('gradeListeningCloze grades case-insensitively and ignores outer punctuation', () async {
    final passage = (await readingRepo.getPassages()).first;
    final ex = buildListeningClozeExercise(passage: passage)!;

    final perfectAnswers = [
      for (final b in ex.blanks) ' ${b.answer.toUpperCase()}. ',
    ];
    final perfect = gradeListeningCloze(
      exercise: ex,
      userAnswers: perfectAnswers,
    );
    expect(perfect.correctCount, ex.blanks.length);
    expect(perfect.accuracy, 1.0);

    final partialAnswers = [
      ex.blanks.first.answer,
      for (var i = 1; i < ex.blanks.length; i++) 'wrongword',
    ];
    final partial = gradeListeningCloze(
      exercise: ex,
      userAnswers: partialAnswers,
    );
    expect(partial.correctCount, 1);
    expect(partial.perBlankCorrect.first, isTrue);
    expect(partial.perBlankCorrect.skip(1), everyElement(isFalse));
  });

  test('SpeakingRepository persists Listening Cloze stats alongside Dictation stats', () async {
    final c1 = await speakingRepo.recordListeningClozeResult(accuracy: 0.8);
    expect(c1.totalClozeAttempts, 1);
    expect(c1.avgClozeAccuracy, closeTo(0.8, 0.001));

    const item = SpeakingPracticeItem(
      id: 'ex-1',
      targetWord: 'morning',
      sentenceEn: 'She runs five kilometers every morning.',
      sentenceVi: 'Cô ấy chạy năm km mỗi sáng.',
      meaningVi: 'Buổi sáng',
      cefrLevel: 'A1',
    );
    final afterDict = await speakingRepo.recordDictationResult(
      item: item,
      accuracy: 1.0,
    );
    // Cloze progress must be preserved when recording other skill results
    expect(afterDict.totalClozeAttempts, 1);
    expect(afterDict.avgClozeAccuracy, closeTo(0.8, 0.001));
    expect(afterDict.totalDictationAttempts, 1);
  });

  testWidgets(
    'ListeningHubScreen supports FSRS/Dialogue dictation sources and Listening Cloze on 360px phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: ListeningHubScreen(
            speakingRepo: speakingRepo,
            readingRepo: readingRepo,
            vocabRepo: vocabRepo,
            dialogueRepo: dialogueRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify all 3 tabs and 3 dictation sources exist without overflow
      expect(find.text('Chép chính tả'), findsOneWidget);
      expect(find.text('Điền từ nghe'), findsOneWidget);
      expect(find.text('Nghe hiểu (40 bài)'), findsOneWidget);
      expect(find.text('Từ điển'), findsOneWidget);
      expect(find.text('Đang học FSRS'), findsOneWidget);
      expect(find.text('Hội thoại (45)'), findsOneWidget);

      // Switch Dictation source to Dialogues (45)
      await tester.tap(find.text('Hội thoại (45)'));
      await tester.pumpAndSettle();
      expect(find.text('Nghe câu hội thoại thực tế và chép lại:'), findsOneWidget);

      // Switch to Listening Cloze tab
      await tester.tap(find.text('Điền từ nghe'));
      await tester.pumpAndSettle();

      expect(find.text('Nghe đoạn văn'), findsOneWidget);
      expect(find.text('Hộp từ gợi ý'), findsOneWidget);

      // Enable optional Word Bank and tap a word to fill blank #1
      await tester.tap(find.text('Hộp từ gợi ý'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chạm từ để điền vào ô #1'), findsOneWidget);

      // Type answers into the first blank and submit
      final firstPassage = (await readingRepo.getPassages()).first;
      final expectedExercise = buildListeningClozeExercise(passage: firstPassage)!;
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(expectedExercise.blanks.length));

      for (var i = 0; i < expectedExercise.blanks.length; i++) {
        await tester.enterText(fields.at(i), expectedExercise.blanks[i].answer);
      }
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Kiểm tra bài điền từ'));
      await tester.tap(find.text('Kiểm tra bài điền từ'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Đúng ${expectedExercise.blanks.length}/${expectedExercise.blanks.length} chỗ trống (100%)',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Bản dịch:'), findsOneWidget);

      final prog = await speakingRepo.getProgress();
      expect(prog.totalClozeAttempts, 1);
      expect(prog.avgClozeAccuracy, 1.0);
    },
  );
}
