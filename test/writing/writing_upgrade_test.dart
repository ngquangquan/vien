import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/writing/data/writing_repository.dart';
import 'package:vien/features/writing/domain/writing_linter.dart';
import 'package:vien/features/writing/domain/writing_templates.dart';
import 'package:vien/features/writing/presentation/writing_studio_screen.dart';

void main() {
  group('Offline Writing Linter', () {
    test('detects common Vietnamese learner errors and applies 1-tap fixes', () {
      // 1. Lowercase standalone "i"
      final iIssues = lintEnglishWriting("Yesterday i went home and i'm tired.");
      expect(iIssues.where((e) => e.ruleId == 'lowercase_i'), hasLength(2));
      expect(
        applyLintFix("Yesterday i went home.", iIssues.first),
        'Yesterday I went home.',
      );

      // 2. Repeated word
      final rep = lintEnglishWriting('I saw the the movie.');
      expect(rep.any((e) => e.ruleId == 'repeated_word'), isTrue);
      expect(applyLintFix('I saw the the movie.', rep.first), 'I saw the movie.');

      // 3. Article a/an including university & hour exceptions
      final aApple = lintEnglishWriting('She ate a apple.');
      expect(aApple.single.ruleId, 'article_a_an');
      expect(applyLintFix('She ate a apple.', aApple.single), 'She ate an apple.');

      final anUni = lintEnglishWriting('He attends an university.');
      expect(anUni.single.ruleId, 'article_a_an');
      expect(
        applyLintFix('He attends an university.', anUni.single),
        'He attends a university.',
      );

      final aHour = lintEnglishWriting('Wait a hour please.');
      expect(aHour.single.ruleId, 'article_a_an');
      expect(
        applyLintFix('Wait a hour please.', aHour.single),
        'Wait an hour please.',
      );

      // 4. Subject-verb agreement (don't/doesn't, be, have)
      expect(
        lintEnglishWriting("He don't like coffee.").single.suggestion,
        "He doesn't",
      );
      expect(
        lintEnglishWriting("They doesn't agree.").single.suggestion,
        "They don't",
      );
      expect(
        lintEnglishWriting('They is ready.').single.suggestion,
        'They are',
      );
      expect(
        lintEnglishWriting('We was late.').single.suggestion,
        'We were',
      );
      expect(
        lintEnglishWriting('She have two cats.').single.suggestion,
        'She has',
      );

      // 5. Double past after did / didn't
      final didWent = lintEnglishWriting('I did went there.');
      expect(didWent.single.ruleId, 'double_past_did');
      expect(applyLintFix('I did went there.', didWent.single), 'I did go there.');

      // 6. Be + bare verb trap (no auto-fix, guidance only)
      final beVerb = lintEnglishWriting('I am agree with you.');
      expect(beVerb.single.ruleId, 'be_plus_bare_verb');
      expect(beVerb.single.canAutoFix, isFalse);

      // 7. Modal + to
      final modalTo = lintEnglishWriting('We can to finish today.');
      expect(modalTo.single.ruleId, 'modal_to_verb');
      expect(
        applyLintFix('We can to finish today.', modalTo.single),
        'We can finish today.',
      );

      // 8. Vietnamese literal traps (case-preserving)
      final discuss = lintEnglishWriting('Discuss about the plan.');
      expect(discuss.single.ruleId, 'vietnamese_transfer');
      expect(
        applyLintFix('Discuss about the plan.', discuss.single),
        'Discuss the plan.',
      );

      // 9. Many + uncountable noun
      final manyMoney = lintEnglishWriting('Many money was spent.');
      expect(manyMoney.single.ruleId, 'many_uncountable');
      expect(
        applyLintFix('Many money was spent.', manyMoney.single),
        'A lot of money was spent.',
      );

      // 10. Sentence capitalization & missing space after comma
      final punct = lintEnglishWriting('Hello,world. next sentence.');
      expect(punct.any((e) => e.ruleId == 'missing_space_punct'), isTrue);
      expect(punct.any((e) => e.ruleId == 'sentence_capitalization'), isTrue);
    });

    test('produces zero false positives on valid English sentences', () {
      const validSentences = [
        'Does she have a university degree and an hour to spare?',
        'Will he have enough time to finish the report?',
        "Doesn't it have a useful feature?",
        "He's read the book and she's come home early.",
        'An MBA is a useful degree, e.g. for finance roles.',
        'I went to the library, i.e. the quiet study room.',
        'Yesterday I completed my tasks and relaxed in the evening.',
      ];

      for (final s in validSentences) {
        expect(
          lintEnglishWriting(s),
          isEmpty,
          reason: 'Expected no lint issues for valid sentence: "$s"',
        );
      }
    });
  });

  group('WritingTemplate catalog', () {
    test('provides 12 unique templates across A1-C1 with clean model answers', () {
      expect(WritingTemplate.templates, hasLength(12));
      expect(
        WritingTemplate.templates.map((t) => t.id).toSet(),
        hasLength(12),
      );
      expect(
        WritingTemplate.templates.map((t) => t.cefrLevel).toSet(),
        {'A1', 'A2', 'B1', 'B2', 'C1'},
      );

      for (final tpl in WritingTemplate.templates) {
        expect(tpl.titleVi, isNotEmpty);
        expect(tpl.taskVi, isNotEmpty);
        expect(tpl.checklistVi, isNotEmpty);
        expect(tpl.starterFrames, isNotEmpty);
        expect(tpl.targetKeywords, hasLength(3));
        expect(tpl.sampleEn, isNotEmpty);
        expect(tpl.sampleVi, isNotEmpty);

        // Every model answer must pass our offline linter without errors
        final errors = lintEnglishWriting(tpl.sampleEn)
            .where((i) => i.severity == WritingLintSeverity.error)
            .toList();
        expect(
          errors,
          isEmpty,
          reason: 'Template ${tpl.id} sampleEn triggered linter errors: $errors',
        );

        // Every model answer should use all 3 target keywords
        final tokens = WritingRepository.extractWordTokens(tpl.sampleEn);
        final full = WritingRepository.normalizeFullText(tpl.sampleEn);
        for (final kw in tpl.targetKeywords) {
          expect(
            kw.isUsedIn(tokens, normalizedFullText: full),
            isTrue,
            reason:
                'Template ${tpl.id} sampleEn should contain target "${kw.spelling}"',
          );
        }
      }
    });
  });

  group('WritingRepository.updateEntry & WritingStudioScreen upgrades', () {
    late AppDatabase db;
    late WritingRepository writingRepo;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      writingRepo = WritingRepository(db);
      const now = 1700000000000;
      for (final w in [
        ('hw-1', 'si-1', 'focus', 'verb', 'A2', 'Tập trung'),
        ('hw-2', 'si-2', 'plan', 'noun', 'A1', 'Kế hoạch'),
        ('hw-3', 'si-3', 'finish', 'verb', 'A1', 'Hoàn thành'),
      ]) {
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
      }
    });

    tearDown(() async {
      await db.close();
    });

    test('updateEntry updates text, wordCount, and matchedWords in place', () async {
      final prompt = WritingPrompt(
        targets: [
          WritingTargetWord(
            spelling: 'focus',
            meaningVi: 'tập trung',
            partOfSpeech: 'verb',
            acceptedForms: WritingRepository.buildAcceptedForms('focus'),
          ),
          WritingTargetWord(
            spelling: 'finish',
            meaningVi: 'hoàn thành',
            partOfSpeech: 'verb',
            acceptedForms: WritingRepository.buildAcceptedForms('finish'),
          ),
        ],
      );

      final created = await writingRepo.saveEntry(
        prompt: prompt,
        text: 'I will focus today.',
        templateTitle: 'Test template',
      );
      expect(created.matchedWords, ['focus']);
      expect(created.templateTitle, 'Test template');

      final updated = await writingRepo.updateEntry(
        id: created.id,
        text: 'I focused hard and finished everything cleanly.',
      );
      expect(updated, isNotNull);
      expect(updated!.id, created.id);
      expect(updated.createdAtMs, created.createdAtMs);
      expect(updated.templateTitle, 'Test template');
      expect(updated.matchedWords, containsAll(['focus', 'finish']));
      expect(updated.wordCount, 7);

      final persisted = await writingRepo.getEntries();
      expect(persisted, hasLength(1));
      expect(persisted.first.text, 'I focused hard and finished everything cleanly.');

      expect(
        await writingRepo.updateEntry(id: 'missing-id', text: 'Nope'),
        isNull,
      );
    });

    testWidgets(
      'WritingStudioScreen supports live linter quick-fix, templates, and journal editing on 360px phone',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: WritingStudioScreen(writingRepo: writingRepo),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Live linter detects "a apple" and 1-tap "Sửa nhanh" fixes it
        await tester.enterText(find.byType(TextField), 'I ate a apple.');
        await tester.pumpAndSettle();

        expect(find.textContaining('Kiểm tra lỗi viết offline'), findsOneWidget);
        expect(find.text('Sửa nhanh'), findsOneWidget);

        await tester.ensureVisible(find.text('Sửa nhanh'));
        await tester.tap(find.text('Sửa nhanh'));
        await tester.pumpAndSettle();

        final textField = tester.widget<TextField>(find.byType(TextField));
        expect(textField.controller?.text, 'I ate an apple.');
        expect(find.textContaining('Kiểm tra lỗi viết offline'), findsNothing);

        // 2. Switch to Real-Life Templates mode, filter B1, insert starter frame, view sample, save
        await tester.ensureVisible(find.text('Mẫu viết thực tế (12)'));
        await tester.tap(find.text('Mẫu viết thực tế (12)'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('B1'));
        await tester.tap(find.text('B1'));
        await tester.pumpAndSettle();

        expect(find.text('Email xin nghỉ phép có kế hoạch'), findsOneWidget);

        // Toggle model answer
        await tester.ensureVisible(find.text('Xem bài mẫu tham khảo'));
        await tester.tap(find.text('Xem bài mẫu tham khảo'));
        await tester.pumpAndSettle();
        expect(find.text('Bài mẫu tham khảo:'), findsOneWidget);

        // Write & save template draft
        await tester.enterText(
          find.byType(TextField),
          'I would like to request leave after I complete and hand over my work.',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Kiểm tra & Lưu bài viết'));
        await tester.tap(find.text('Kiểm tra & Lưu bài viết'));
        await tester.pumpAndSettle();
        expect(find.text('Sổ viết (1)'), findsOneWidget);

        // 3. Open Journal tab, edit saved entry, and save changes
        await tester.tap(find.text('Sổ viết (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Email xin nghỉ phép có kế hoạch'), findsOneWidget);

        await tester.tap(find.byTooltip('Chỉnh sửa bài viết'));
        await tester.pumpAndSettle();

        expect(find.text('Đang chỉnh sửa bài viết từ Sổ viết'), findsOneWidget);
        expect(find.text('Email xin nghỉ phép có kế hoạch'), findsOneWidget);
        expect(find.text('Từ vựng FSRS'), findsNothing);
        await tester.enterText(
          find.byType(TextField),
          'Dear Manager, I request leave and will complete and hand over all tasks.',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Lưu thay đổi bài viết'));
        await tester.tap(find.text('Lưu thay đổi bài viết'));
        await tester.pumpAndSettle();

        final entries = await writingRepo.getEntries();
        expect(entries, hasLength(1));
        expect(
          entries.first.text,
          'Dear Manager, I request leave and will complete and hand over all tasks.',
        );
        expect(entries.first.matchedWords, hasLength(3));
      },
    );
  });
}
