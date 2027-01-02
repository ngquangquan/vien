import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/speaking/speaking_service.dart';
import 'package:vien/core/tts/tts_service.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/speaking/domain/connected_speech_drills.dart';
import 'package:vien/features/speaking/domain/qa_rapid_fire.dart';
import 'package:vien/features/speaking/domain/sentence_rhythm_helper.dart';
import 'package:vien/features/speaking/presentation/pronunciation_drill_screen.dart';
import 'package:vien/features/speaking/presentation/qa_reflex_view.dart';
import 'package:vien/shared/widgets/mic_level_meter.dart';

void main() {
  group('SentenceRhythmHelper', () {
    test('stresses content words and negative contractions while pausing at clauses', () {
      final tokens = analyzeSentenceRhythm(
        "I don't think we should leave early, because the train arrives later.",
      );
      expect(tokens, isNotEmpty);

      // 'I' is unstressed, "don't" & 'think' are stressed
      expect(tokens[0].isStressed, isFalse);
      expect(tokens[1].isStressed, isTrue); // don't
      expect(tokens[2].isStressed, isTrue); // think

      // Pause after comma at 'early,'
      final earlyToken = tokens.firstWhere((t) => t.text == 'early,');
      expect(earlyToken.pauseAfter, isTrue);

      final preview = formatRhythmPreview(
        'I enjoy coffee and I practice speaking every morning.',
      );
      expect(preview, contains('|'));
      expect(preview, contains('COFFEE'));
      expect(preview, contains('MORNING.'));

      // Contractions stay unstressed while real words ("ill", "well", "ID") stay stressed
      final contrast = analyzeSentenceRhythm(
        "I'll stay well and show my ID if I feel ill.",
      );
      final byWord = {for (final t in contrast) t.text: t.isStressed};
      expect(byWord["I'll"], isFalse);
      expect(byWord['well'], isTrue);
      expect(byWord['ID'], isTrue);
      expect(byWord['ill.'], isTrue);
    });
  });

  group('Phase 2 offline communication catalogs', () {
    test('QaRapidFireItem covers 30 unique prompts across A1–C1', () {
      expect(QaRapidFireItem.items, hasLength(30));
      expect(QaRapidFireItem.items.map((e) => e.id).toSet(), hasLength(30));
      for (final lvl in const ['A1', 'A2', 'B1', 'B2', 'C1']) {
        expect(QaRapidFireItem.filtered(cefrLevel: lvl), hasLength(6));
      }
      for (final q in QaRapidFireItem.items) {
        expect(q.questionEn, isNotEmpty);
        expect(q.questionVi, isNotEmpty);
        expect(q.suggestedIdeasVi, isNotEmpty);
        expect(q.sentenceFrames, isNotEmpty);
        expect(q.sampleAnswerEn, isNotEmpty);
        expect(q.usefulKeywords, isNotEmpty);
      }
      expect(SurvivalChunkGroup.groups, hasLength(4));
      final totalChunks = SurvivalChunkGroup.groups.fold<int>(
        0,
        (sum, g) => sum + g.chunks.length,
      );
      expect(totalChunks, 16);
    });

    test('ConnectedSpeechItem covers 24 unique items across 3 categories', () {
      expect(ConnectedSpeechItem.items, hasLength(24));
      expect(ConnectedSpeechItem.items.map((e) => e.id).toSet(), hasLength(24));
      for (final cat in ConnectedSpeechCategory.values) {
        expect(ConnectedSpeechItem.byCategory(cat), hasLength(8));
      }
      for (final item in ConnectedSpeechItem.items) {
        expect(item.spokenGuide, isNotEmpty);
        expect(item.ipa, startsWith('/'));
        expect(item.distractors, hasLength(2));
        expect(
          {item.writtenForm, ...item.distractors},
          hasLength(3),
        );
      }
    });
  });

  group('Phase 2 widget flows on 360px phone', () {
    late AppDatabase db;
    late SpeakingRepository speakingRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      speakingRepo = SpeakingRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'PronunciationDrillView supports Connected Speech mode and persists accuracy',
      (tester) async {
        tester.view.physicalSize = const Size(360, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PronunciationDrillView(speakingRepo: speakingRepo),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Nối âm'));
        await tester.pumpAndSettle();

        expect(find.text('Nối âm (C+V)'), findsOneWidget);
        expect(find.text('“tur-ni-toff”'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('turn it off'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('turn it off'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Chính xác!'), findsOneWidget);
        final prog = await speakingRepo.getProgress();
        expect(prog.pronunciationTotal, 1);
        expect(prog.pronunciationCorrect, 1);
      },
    );

    testWidgets(
      'QaRapidFireView toggles blind mode, shows hints/sample, and persists reflex progress',
      (tester) async {
        tester.view.physicalSize = const Size(360, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  QaRapidFireView(
                    speakingRepo: speakingRepo,
                    speakingService: SpeakingService(),
                    accent: TtsAccent.us,
                    selectedCefr: 'A1',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('What do you usually do on weekends?'),
          findsOneWidget,
        );

        // Toggle hide text (listen-first reflex)
        await tester.tap(find.text('Ẩn chữ'));
        await tester.pumpAndSettle();
        expect(
          find.text('What do you usually do on weekends?'),
          findsNothing,
        );

        // Reveal ideas, frames, and sample answer
        await tester.tap(find.text('Gợi ý ý tưởng'));
        await tester.pumpAndSettle();
        expect(find.text('Gợi ý hướng trả lời nhanh:'), findsOneWidget);

        await tester.tap(find.text('Khung câu'));
        await tester.pumpAndSettle();
        expect(find.textContaining('On weekends, I usually...'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Trả lời trôi chảy'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trả lời trôi chảy'));
        await tester.pumpAndSettle();

        final prog = await speakingRepo.getProgress();
        expect(prog.totalReflexAttempts, 1);
        expect(prog.reflexFluentCount, 1);
      },
    );

    testWidgets('SurvivalChunksView saves chunk into FSRS and MicLevelMeter renders cleanly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const MicLevelMeter(
                  isActive: true,
                  level: 0.75,
                  color: Colors.teal,
                  label: 'Đang thu âm...',
                ),
                const SizedBox(height: 8),
                SurvivalChunksView(
                  speakingRepo: speakingRepo,
                  accent: TtsAccent.us,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đang thu âm...'), findsOneWidget);
      expect(find.text('Hỏi lại khi nghe không rõ'), findsOneWidget);

      await tester.tap(find.byTooltip('Lưu vào ôn tập FSRS').first);
      await tester.pumpAndSettle();

      final saved = await speakingRepo.getSavedExpressionSet();
      expect(saved, contains("sorry, i didn't quite catch that."));
    });
  });
}
