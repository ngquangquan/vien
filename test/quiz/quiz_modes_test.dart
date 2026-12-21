import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/quiz/data/quiz_repository.dart';
import 'package:vien/features/quiz/presentation/quiz_screen.dart';
import 'package:vien/features/quiz/presentation/vocab_placement_screen.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/settings/data/settings_repository.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository reviewRepo;
  late QuizRepository quizRepo;

  Future<void> seedQuizFixture() async {
    const now = 1700000000000;

    // Seed 2 headwords + 2 questions (1 meaning_choice + 1 cloze_choice)
    for (final item in [
      ('hw-1', 'resilient', 'A2', 'si-1', 'Kiên cường, bền bỉ'),
      ('hw-2', 'clarity', 'B1', 'si-2', 'Sự rõ ràng, mạch lạc'),
    ]) {
      await db.into(db.headwords).insert(
        HeadwordsCompanion.insert(
          id: item.$1,
          spelling: item.$2,
          normalizedSpelling: item.$2,
          cefrLevel: Value(item.$3),
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      await db.into(db.studyItems).insert(
        StudyItemsCompanion.insert(
          id: item.$4,
          itemType: 'sense',
          createdAtMs: now,
        ),
      );
      await db.into(db.senses).insert(
        SensesCompanion.insert(
          id: item.$4,
          headwordId: item.$1,
          senseNumber: 1,
          partOfSpeech: 'noun',
          definitionEn: 'Definition of ${item.$2}',
          meaningVi: Value(item.$5),
          cefrLevel: Value(item.$3),
        ),
      );
      await db.into(db.learningProgress).insert(
        LearningProgressCompanion.insert(
          studyItemId: item.$4,
          status: 'new',
          updatedAtMs: now,
        ),
      );
    }

    await db.into(db.questions).insert(
      QuestionsCompanion.insert(
        id: 'q-mean-1',
        targetItemId: const Value('si-1'),
        questionType: 'meaning_choice',
        prompt: 'Từ "resilient" nghĩa là gì?',
        explanation: const Value('resilient = kiên cường'),
        cefrLevel: const Value('A2'),
        contentOrigin: 'seed',
        createdAtMs: now,
      ),
    );
    await db.into(db.questionOptions).insert(
      QuestionOptionsCompanion.insert(
        id: 'opt-m-1',
        questionId: 'q-mean-1',
        optionText: 'Kiên cường, bền bỉ',
        sortOrder: 1,
        isCorrect: 1,
      ),
    );
    await db.into(db.questionOptions).insert(
      QuestionOptionsCompanion.insert(
        id: 'opt-m-2',
        questionId: 'q-mean-1',
        optionText: 'Nhàm chán',
        sortOrder: 2,
        isCorrect: 0,
      ),
    );

    await db.into(db.questions).insert(
      QuestionsCompanion.insert(
        id: 'q-cloze-1',
        targetItemId: const Value('si-2'),
        questionType: 'cloze_choice',
        prompt: 'She spoke with great _____ during the meeting.',
        explanation: const Value('clarity = sự rõ ràng'),
        cefrLevel: const Value('B1'),
        contentOrigin: 'seed',
        createdAtMs: now,
      ),
    );
    await db.into(db.questionOptions).insert(
      QuestionOptionsCompanion.insert(
        id: 'opt-c-1',
        questionId: 'q-cloze-1',
        optionText: 'clarity',
        sortOrder: 1,
        isCorrect: 1,
      ),
    );
    await db.into(db.questionOptions).insert(
      QuestionOptionsCompanion.insert(
        id: 'opt-c-2',
        questionId: 'q-cloze-1',
        optionText: 'resilient',
        sortOrder: 2,
        isCorrect: 0,
      ),
    );

    // Seed 5 phrases (phrasal verbs, idioms, collocations) with examples
    final phraseSeed = [
      ('phr-1', 'give up', 'phrasal_verb', 'A2', 'Từ bỏ', 'Never give up on your goals.'),
      ('phr-2', 'look forward to', 'phrasal_verb', 'B1', 'Mong đợi', 'I look forward to seeing you.'),
      ('phr-3', 'break a leg', 'idiom', 'B1', 'Chúc may mắn', 'Break a leg tonight!'),
      ('phr-4', 'make a decision', 'collocation', 'A2', 'Đưa ra quyết định', 'We must make a decision soon.'),
      ('phr-5', 'take a break', 'collocation', 'A1', 'Nghỉ giải lao', 'Let us take a break now.'),
    ];
    for (final p in phraseSeed) {
      await db.into(db.phrases).insert(
        PhrasesCompanion.insert(
          id: p.$1,
          phrase: p.$2,
          normalizedPhrase: p.$2.toLowerCase(),
          phraseType: p.$3,
          cefrLevel: Value(p.$4),
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      final psId = 'ps-${p.$1}';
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
          phraseId: p.$1,
          senseNumber: const Value(1),
          definitionEn: 'Definition of ${p.$2}',
          meaningVi: Value(p.$5),
          cefrLevel: Value(p.$4),
        ),
      );
      await db.into(db.learningProgress).insert(
        LearningProgressCompanion.insert(
          studyItemId: psId,
          status: 'new',
          updatedAtMs: now,
        ),
      );
      await db.into(db.examples).insert(
        ExamplesCompanion.insert(
          id: 'ex-${p.$1}',
          studyItemId: psId,
          englishText: p.$6,
        ),
      );
    }
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    reviewRepo = ReviewRepository(db);
    quizRepo = QuizRepository(db, reviewRepo);
    await seedQuizFixture();
  });

  tearDown(() async {
    await db.close();
  });

  test('QuizRepository supports clozeOnly, listening, and phrases modes with FSRS updates', () async {
    final cloze = await quizRepo.getQuizSession(mode: QuizMode.clozeOnly);
    expect(cloze, hasLength(1));
    expect(cloze.first.question.questionType, 'cloze_choice');

    final listening = await quizRepo.getQuizSession(mode: QuizMode.listening);
    expect(listening, hasLength(1));
    expect(listening.first.audioText, 'resilient');
    expect(listening.first.question.prompt, isNot(contains('resilient')));
    expect(listening.first.badgeLabel, 'NGHE CHỌN');

    final phrases = await quizRepo.getQuizSession(
      mode: QuizMode.phrases,
      limit: 4,
      random: Random(7),
    );
    expect(phrases, hasLength(4));
    for (final q in phrases) {
      expect(q.isSynthetic, isTrue);
      expect(q.options, hasLength(4));
      expect(q.options.where((o) => o.isCorrect == 1), hasLength(1));
    }

    // Submitting a synthetic phrase question records FSRS progress cleanly
    final firstPhrase = phrases.first;
    final correctOpt = firstPhrase.correctOption!;
    final result = await quizRepo.submitQuizDetailAnswer(
      detail: firstPhrase,
      selectedOptionId: correctOpt.id,
      elapsedMs: 1200,
    );
    expect(result.isCorrect, isTrue);

    final prog = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(firstPhrase.question.targetItemId!)))
        .getSingle();
    expect(prog.status, 'review');
  });

  testWidgets('QuizScreen displays mode chips and runs mistake retry round on wrong answers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: QuizScreen(quizRepo: quizRepo, initialMode: QuizMode.clozeOnly),
      ),
    );
    await tester.pumpAndSettle();

    // All 4 mode selector chips visible
    expect(find.text('Từ vựng'), findsOneWidget);
    expect(find.text('Nghe chọn'), findsOneWidget);
    expect(find.text('Điền vào câu'), findsOneWidget);
    expect(find.text('Cụm từ & Idioms'), findsOneWidget);

    // Pick wrong answer ('resilient' instead of 'clarity')
    await tester.tap(find.text('resilient'));
    await tester.pumpAndSettle();
    expect(find.text('Giải thích đáp án:'), findsOneWidget);

    await tester.ensureVisible(find.text('Xem kết quả'));
    await tester.tap(find.text('Xem kết quả'));
    await tester.pumpAndSettle();

    // Result screen offers retry missed round
    expect(find.text('Sửa lại 1 câu vừa sai'), findsOneWidget);
    await tester.tap(find.text('Sửa lại 1 câu vừa sai'));
    await tester.pumpAndSettle();

    expect(find.text('Vòng sửa lỗi (1/1)'), findsOneWidget);

    // Fix it cleanly
    await tester.tap(find.text('clarity'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Xem kết quả'));
    await tester.tap(find.text('Xem kết quả'));
    await tester.pumpAndSettle();

    expect(find.text('Đã sửa sạch toàn bộ câu sai!'), findsOneWidget);
  });

  testWidgets('VocabPlacementScreen diagnoses CEFR and applies preferredCefr without touching grammar CEFR', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settingsRepo = SettingsRepository(db);
    await settingsRepo.savePreferences(
      const UserPreferences(
        preferredCefr: ['A1'],
        preferredGrammarCefr: ['B2'],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: VocabPlacementScreen(
          quizRepo: quizRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Seed fixture has 2 questions across A2 and B1 -> placement loads 2 items
    expect(find.text('Xếp loại Từ vựng (1/2)'), findsOneWidget);

    // Answer Q1 (A2) correctly
    await tester.tap(find.text('Kiên cường, bền bỉ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Câu tiếp theo'));
    await tester.pumpAndSettle();

    // Answer Q2 (B1) wrongly -> recommended should be B1!
    await tester.tap(find.text('resilient'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem kết quả xếp loại'));
    await tester.pumpAndSettle();

    expect(find.text('Trình độ Từ vựng đề xuất: B1'), findsOneWidget);
    await tester.tap(find.text('Áp dụng trình độ [B1] cho Từ vựng'));
    await tester.pumpAndSettle();

    final prefs = await settingsRepo.getPreferences();
    expect(prefs.preferredCefr, ['B1']);
    expect(prefs.preferredGrammarCefr, ['B2']); // untouched!
  });
}
