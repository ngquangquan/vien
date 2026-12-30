import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/speaking/domain/pronunciation_drills.dart';
import 'package:vien/features/speaking/presentation/pronunciation_drill_screen.dart';
import 'package:vien/features/writing/data/writing_repository.dart';
import 'package:vien/features/writing/presentation/writing_studio_screen.dart';

void main() {
  late AppDatabase db;
  late WritingRepository writingRepo;
  late ReviewRepository reviewRepo;

  Future<void> seedWords() async {
    const now = 1700000000000;
    final words = [
      ('hw-go', 'si-go', 'go', 'verb', 'A1', 'Đi', ['went', 'going', 'goes']),
      ('hw-ach', 'si-ach', 'achieve', 'verb', 'B1', 'Đạt được', ['achieved', 'achieving']),
      ('hw-goal', 'si-goal', 'goal', 'noun', 'A2', 'Mục tiêu', ['goals']),
    ];
    for (final w in words) {
      await db.into(db.headwords).insert(
        HeadwordsCompanion.insert(
          id: w.$1,
          spelling: w.$3,
          normalizedSpelling: w.$3,
          cefrLevel: Value(w.$5),
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      await db.into(db.studyItems).insert(
        StudyItemsCompanion.insert(
          id: w.$2,
          itemType: 'sense',
          createdAtMs: now,
        ),
      );
      await db.into(db.senses).insert(
        SensesCompanion.insert(
          id: w.$2,
          headwordId: w.$1,
          senseNumber: 1,
          partOfSpeech: w.$4,
          definitionEn: 'Def ${w.$3}',
          meaningVi: Value(w.$6),
          cefrLevel: Value(w.$5),
        ),
      );
      await db.into(db.learningProgress).insert(
        LearningProgressCompanion.insert(
          studyItemId: w.$2,
          status: 'learning',
          updatedAtMs: now,
        ),
      );
      for (var i = 0; i < w.$7.length; i++) {
        await db.into(db.inflections).insert(
          InflectionsCompanion.insert(
            id: 'inf-${w.$1}-$i',
            headwordId: w.$1,
            form: w.$7[i],
            formType: 'inflected',
          ),
        );
      }
    }
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    writingRepo = WritingRepository(db);
    reviewRepo = ReviewRepository(db);
    await seedWords();
  });

  tearDown(() async {
    await db.close();
  });

  test('Pronunciation drill catalog covers 8 minimal pair groups and 120 ending sound items', () {
    expect(MinimalPairGroup.defaults, hasLength(8));
    for (final g in MinimalPairGroup.defaults) {
      expect(g.pairs, hasLength(8));
      for (final p in g.pairs) {
        expect(p.wordA, isNotEmpty);
        expect(p.wordB, isNotEmpty);
        expect(p.ipaA, startsWith('/'));
        expect(p.ipaB, startsWith('/'));
      }
    }
    expect(EndingSoundItem.edItems, hasLength(60));
    expect(
      EndingSoundItem.edItems.map((e) => e.inflectedWord.toLowerCase()).toSet(),
      hasLength(60),
    );
    expect(
      EndingSoundItem.edItems.map((e) => e.soundGroup).toSet(),
      {'/t/', '/d/', '/ɪd/'},
    );
    expect(EndingSoundItem.sEsItems, hasLength(60));
    expect(
      EndingSoundItem.sEsItems.map((e) => e.inflectedWord.toLowerCase()).toSet(),
      hasLength(60),
    );
    expect(
      EndingSoundItem.sEsItems.map((e) => e.soundGroup).toSet(),
      {'/s/', '/z/', '/ɪz/'},
    );

    expect(WordStressItem.items, hasLength(45));
    expect(
      WordStressItem.items.map((e) => e.word.toLowerCase()).toSet(),
      hasLength(45),
    );
    expect(WordStressItem.items.map((e) => e.stressSyllable).toSet(), {1, 2, 3});
    for (final s in WordStressItem.items) {
      expect(s.ipa, startsWith('/'));
      expect(s.syllables, contains('·'));
      expect(s.ruleVi, isNotEmpty);
    }

    expect(IrregularVerbDrillItem.items, hasLength(45));
    expect(
      IrregularVerbDrillItem.items.map((e) => e.v1.toLowerCase()).toSet(),
      hasLength(45),
    );
    for (final v in IrregularVerbDrillItem.items) {
      expect(v.sentence, contains('_____'));
      expect(v.distractors, hasLength(2));
      expect({v.correctAnswer, ...v.distractors}, hasLength(3));
      expect(v.explanationVi, isNotEmpty);
    }
  });

  test('WritingRepository evaluates inflected target words and persists journal entries', () async {
    final prompt = await writingRepo.generatePrompt(wordCount: 3, random: Random(5));
    expect(prompt.targets, hasLength(3));

    final eval = writingRepo.evaluateDraft(
      text: 'Yesterday I went to the library and achieved all my goals.',
      targets: prompt.targets,
    );
    expect(eval.allTargetsUsed, isTrue);
    expect(eval.matchedSpellings, containsAll(['go', 'achieve', 'goal']));
    expect(eval.hasCapitalStart, isTrue);
    expect(eval.hasEndingPunctuation, isTrue);

    // Multi-word target matching works cleanly
    const multiTarget = WritingTargetWord(
      spelling: 'ice cream',
      meaningVi: 'kem',
      partOfSpeech: 'noun',
      acceptedForms: {'ice cream'},
    );
    final multiEval = writingRepo.evaluateDraft(
      text: 'We ate delicious ice cream after dinner.',
      targets: const [multiTarget],
    );
    expect(multiEval.allTargetsUsed, isTrue);

    final saved = await writingRepo.saveEntry(
      prompt: prompt,
      text: 'Yesterday I went to the library and achieved all my goals.',
    );
    expect((await writingRepo.getEntries()).length, 1);

    await writingRepo.deleteEntry(saved.id);
    expect(await writingRepo.getEntries(), isEmpty);
  });

  test('StudyAnalytics computes past7DaysReviews accurately across days', () async {
    final ref = DateTime(2026, 12, 22, 10, 0);
    final twoDaysAgo = DateTime(2026, 12, 20, 15, 0);

    await db.into(db.reviewEvents).insert(
      ReviewEventsCompanion.insert(
        id: 'ev-1',
        studyItemId: 'si-go',
        isCorrect: const Value(1),
        quality: const Value(4),
        studyMode: 'review',
        answeredAtMs: ref.millisecondsSinceEpoch,
      ),
    );
    await db.into(db.reviewEvents).insert(
      ReviewEventsCompanion.insert(
        id: 'ev-2',
        studyItemId: 'si-ach',
        isCorrect: const Value(1),
        quality: const Value(4),
        studyMode: 'quiz',
        answeredAtMs: ref.millisecondsSinceEpoch,
      ),
    );
    await db.into(db.reviewEvents).insert(
      ReviewEventsCompanion.insert(
        id: 'ev-3',
        studyItemId: 'si-goal',
        isCorrect: const Value(0),
        quality: const Value(1),
        studyMode: 'review',
        answeredAtMs: twoDaysAgo.millisecondsSinceEpoch,
      ),
    );

    final analytics = await reviewRepo.getStudyAnalytics(now: ref);
    expect(analytics.past7DaysReviews, hasLength(7));
    expect(analytics.past7DaysReviews[6], 2); // today
    expect(analytics.past7DaysReviews[4], 1); // 2 days ago
    expect(analytics.past7DaysReviews[5], 0); // yesterday
  });

  testWidgets('PronunciationDrillView renders Minimal Pairs, Ending Sounds, and Word Stress cleanly on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PronunciationDrillView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cặp âm'), findsOneWidget);
    expect(find.text('Đuôi -ed/-s'), findsOneWidget);
    expect(find.text('Trọng âm'), findsOneWidget);
    expect(find.text('ship'), findsOneWidget);
    expect(find.text('sheep'), findsOneWidget);

    // Switch to Ending Sounds mode and answer 'wanted' -> '/ɪd/' without overflow
    await tester.tap(find.text('Đuôi -ed/-s'));
    await tester.pumpAndSettle();
    expect(find.text('wanted'), findsOneWidget);

    await tester.ensureVisible(find.text('/ɪd/'));
    await tester.tap(find.text('/ɪd/'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chính xác!'), findsOneWidget);

    // Switch to Word Stress mode and answer 'comfortable' -> 'Âm 1' without overflow
    await tester.tap(find.text('Trọng âm'));
    await tester.pumpAndSettle();
    expect(find.text('comfortable'), findsOneWidget);

    await tester.ensureVisible(find.text('Âm 1'));
    await tester.tap(find.text('Âm 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chính xác!'), findsOneWidget);
  });

  testWidgets('WritingStudioScreen tracks target words live and saves to Journal tab on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: WritingStudioScreen(writingRepo: writingRepo),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'I went early and achieved my goals.',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Kiểm tra & Lưu bài viết'));
    await tester.tap(find.text('Kiểm tra & Lưu bài viết'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Đã dùng 3/3 từ mục tiêu'), findsOneWidget);
    expect(find.text('Sổ viết (1)'), findsOneWidget);
  });
}
