import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/speaking/speaking_service.dart';
import 'package:vien/features/speaking/data/dialogue_repository.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/speaking/domain/dialogue_models.dart';
import 'package:vien/features/speaking/domain/expression_drill_helper.dart';
import 'package:vien/features/speaking/domain/sentence_cleaner.dart';
import 'package:vien/features/speaking/presentation/dialogue_practice_screen.dart';

void main() {
  group('cleanSentenceForSpeaking', () {
    test('strips dictionary frame prefixes while preserving full sentences', () {
      expect(
        cleanSentenceForSpeaking(
          'admire somebody/something, I really admire your enthusiasm.',
        ),
        'I really admire your enthusiasm.',
      );
      expect(
        cleanSentenceForSpeaking('add something, Next add the flour.'),
        'Next add the flour.',
      );
      expect(
        cleanSentenceForSpeaking(
          "in somebody's absence, The decision was made in my absence (= while I was not there).",
        ),
        'The decision was made in my absence.',
      );
    });

    test('rejects dictionary fragments and slash templates', () {
      expect(cleanSentenceForSpeaking('high/low academic standards'), isNull);
      expect(cleanSentenceForSpeaking('a man/horse/unit'), isNull);
      expect(cleanSentenceForSpeaking('to abuse alcohol/drugs'), isNull);
      expect(cleanSentenceForSpeaking('too short'), isNull);
    });

    test('preserves natural sentences that contain the word somebody', () {
      expect(
        cleanSentenceForSpeaking(
          "There's almost always somebody at home in the evenings.",
        ),
        "There's almost always somebody at home in the evenings.",
      );
    });
  });

  group('DialogueRepository & dialogues.json', () {
    late DialogueRepository repo;

    setUp(() async {
      final raw = await File('assets/seed/speaking/dialogues.json').readAsString();
      repo = DialogueRepository(rawDialoguesJson: raw);
    });

    test('contains 45 valid unique dialogues covering A1-C1', () async {
      final all = await repo.getDialogues();
      expect(all, hasLength(45));
      expect(all.map((d) => d.id).toSet(), hasLength(45));

      final levels = all.map((d) => d.cefrLevel).toSet();
      expect(levels, {'A1', 'A2', 'B1', 'B2', 'C1'});

      for (final d in all) {
        expect(d.title, isNotEmpty);
        expect(d.titleVi, isNotEmpty);
        expect(d.keyExpressions, isNotEmpty);
        expect(d.lines.length, greaterThanOrEqualTo(6));
        final speakers = d.lines.map((l) => l.speaker).toSet();
        expect(speakers, {'A', 'B'}, reason: 'Dialogue ${d.id} must have A & B');
        for (final line in d.lines) {
          expect(line.en, isNotEmpty);
          expect(line.vi, isNotEmpty);
        }
      }
    });

    test('filters dialogues by CEFR level', () async {
      expect(await repo.getDialogues(cefrLevel: 'A1'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'A2'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'B1'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'B2'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'C1'), hasLength(9));
    });

    test('normalizes all 45 dialogues into 7 topic categories and builds expression drills', () async {
      final all = await repo.getDialogues();
      expect(await repo.getTotalCount(), 45);

      var sumByCat = 0;
      for (final cat in DialogueTopicCategories.all) {
        final items = await repo.getDialogues(topicCategory: cat);
        expect(items, isNotEmpty, reason: 'Category $cat should have dialogues');
        sumByCat += items.length;
      }
      expect(sumByCat, 45);

      final coffee = all.firstWhere((d) => d.id == 'dlg-a1-coffee');
      expect(coffee.topicCategory, DialogueTopicCategories.foodShopping);
      final exprInfo = inspectDialogueExpression('Can I have...', coffee);
      expect(exprInfo.matchedLine?.en, contains('Can I have'));
      expect(exprInfo.isFrame, isTrue);
      expect(exprInfo.sampleSentences, isNotEmpty);
    });
  });

  group('DialoguePracticeScreen widget flows', () {
    late AppDatabase db;
    late SpeakingRepository speakingRepo;
    late SpeakingDialogue sampleDialogue;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      speakingRepo = SpeakingRepository(db);
      sampleDialogue = const SpeakingDialogue(
        id: 'dlg-test-cafe',
        cefrLevel: 'A1',
        topic: 'Ăn uống',
        title: 'Coffee Order',
        titleVi: 'Gọi cà phê',
        roleA: 'Barista',
        roleB: 'Khách',
        keyExpressions: ['Can I have...'],
        lines: [
          DialogueLine(
            speaker: 'A',
            en: 'Good morning! What can I get for you?',
            vi: 'Chào buổi sáng! Bạn muốn gọi gì ạ?',
          ),
          DialogueLine(
            speaker: 'B',
            en: 'Can I have a medium iced latte, please?',
            vi: 'Cho tôi một ly latte đá cỡ vừa nhé.',
          ),
        ],
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'supports blind level 3 roleplay, chat history, offline self-score, and expression FSRS save',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: DialoguePracticeScreen(
              dialogue: sampleDialogue,
              speakingService: SpeakingService(),
              speakingRepo: speakingRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap key expression chip to open drill bottom sheet and save to FSRS
        await tester.tap(find.text('Can I have...'));
        await tester.pumpAndSettle();
        expect(
          find.text('Luyện thay thế từ (Chạm để nghe & nói theo):'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Lưu vào kho ôn tập FSRS'));
        await tester.tap(find.text('Lưu vào kho ôn tập FSRS'));
        await tester.pumpAndSettle();
        expect(await speakingRepo.getSavedExpressionSet(), contains('can i have'));

        // Close bottom sheet
        Navigator.of(tester.element(find.text('Đã có trong kho ôn tập FSRS'))).pop();
        await tester.pumpAndSettle();

        // Switch to Roleplay mode and select Level 3 (Blind)
        await tester.tap(find.text('Đóng vai (Roleplay)'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Cấp 3 · Thực chiến'));
        await tester.tap(find.text('Cấp 3 · Thực chiến'));
        await tester.pumpAndSettle();

        // Partner text is hidden in Blind mode until revealed
        expect(
          find.text('Hãy nghe lại chậm hơn trước khi mở chữ nếu chưa rõ.'),
          findsOneWidget,
        );
        expect(
          find.text('Good morning! What can I get for you?'),
          findsNothing,
        );

        // Advance to user's turn -> previous turn appears in Conversation Timeline
        await tester.scrollUntilVisible(
          find.text('Đến lượt bạn'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đến lượt bạn'));
        await tester.pumpAndSettle();

        expect(find.text('Diễn biến hội thoại (1 lượt trước)'), findsOneWidget);
        expect(find.text('Cho tôi một ly latte đá cỡ vừa nhé.'), findsOneWidget);

        // Complete via 100% offline self-assessment button
        await tester.scrollUntilVisible(
          find.text('Nói trôi chảy'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nói trôi chảy'));
        await tester.pumpAndSettle();

        expect(find.text('Hoàn thành hội thoại!'), findsOneWidget);
        final prog = await speakingRepo.getProgress();
        expect(prog.dialogueProgress['dlg-test-cafe']?.highestLevelCompleted, 3);
        expect(prog.dialogueProgress['dlg-test-cafe']?.bestAccuracy, 1.0);
      },
    );
  });
}
