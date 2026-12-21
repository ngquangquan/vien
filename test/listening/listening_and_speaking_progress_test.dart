import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/listening/presentation/listening_hub_screen.dart';
import 'package:vien/features/reading/data/reading_repository.dart';
import 'package:vien/features/reading/presentation/reading_detail_screen.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';

void main() {
  late AppDatabase db;
  late SpeakingRepository speakingRepo;
  late ReadingRepository readingRepo;
  late VocabularyRepository vocabRepo;
  late String rawReadingJson;

  Future<void> seedSentence() async {
    const now = 1700000000000;
    await db.into(db.headwords).insert(
      HeadwordsCompanion.insert(
        id: 'hw-1',
        spelling: 'morning',
        normalizedSpelling: 'morning',
        cefrLevel: const Value('A1'),
        createdAtMs: now,
        updatedAtMs: now,
      ),
    );
    await db.into(db.studyItems).insert(
      StudyItemsCompanion.insert(
        id: 'si-1',
        itemType: 'sense',
        createdAtMs: now,
      ),
    );
    await db.into(db.senses).insert(
      SensesCompanion.insert(
        id: 'si-1',
        headwordId: 'hw-1',
        senseNumber: 1,
        partOfSpeech: 'noun',
        definitionEn: 'Early part of the day',
        meaningVi: const Value('Buổi sáng'),
        cefrLevel: const Value('A1'),
      ),
    );
    await db.into(db.examples).insert(
      ExamplesCompanion.insert(
        id: 'ex-1',
        studyItemId: 'si-1',
        englishText: 'She runs five kilometers every morning.',
        vietnameseText: const Value('Cô ấy chạy năm km mỗi sáng.'),
      ),
    );
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    rawReadingJson = await File('assets/seed/reading/passages.json').readAsString();
    speakingRepo = SpeakingRepository(db);
    readingRepo = ReadingRepository(db, rawPassagesJson: rawReadingJson);
    vocabRepo = VocabularyRepository(db);
    await seedSentence();
  });

  tearDown(() async {
    await db.close();
  });

  test('SpeakingRepository persists shadowing, dictation, dialogue stats and weak sentences', () async {
    const item = SpeakingPracticeItem(
      id: 'ex-1',
      targetWord: 'morning',
      sentenceEn: 'She runs five kilometers every morning.',
      sentenceVi: 'Cô ấy chạy năm km mỗi sáng.',
      meaningVi: 'Buổi sáng',
      cefrLevel: 'A1',
    );

    // Shadowing weak score adds to missedSentences; strong score clears it
    final s1 = await speakingRepo.recordShadowingResult(item: item, accuracy: 0.5);
    expect(s1.totalShadowingAttempts, 1);
    expect(s1.avgShadowingAccuracy, closeTo(0.5, 0.001));
    expect(s1.missedBySource('shadowing'), hasLength(1));

    final s2 = await speakingRepo.recordShadowingResult(item: item, accuracy: 0.9);
    expect(s2.totalShadowingAttempts, 2);
    expect(s2.avgShadowingAccuracy, closeTo(0.7, 0.001));
    expect(s2.missedBySource('shadowing'), isEmpty);

    // Dictation tracking
    final d1 = await speakingRepo.recordDictationResult(item: item, accuracy: 0.6);
    expect(d1.totalDictationAttempts, 1);
    expect(d1.missedBySource('dictation'), hasLength(1));

    // Dialogue tracking keeps best accuracy and counts completions
    await speakingRepo.recordDialogueResult(dialogueId: 'dlg-a1-coffee', accuracy: 0.85);
    final d2 = await speakingRepo.recordDialogueResult(
      dialogueId: 'dlg-a1-coffee',
      accuracy: 0.7,
    );
    expect(d2.completedDialoguesCount, 1);
    expect(d2.dialogueProgress['dlg-a1-coffee']!.completedCount, 2);
    expect(d2.dialogueProgress['dlg-a1-coffee']!.bestAccuracy, 0.85);
  });

  testWidgets('ListeningHubScreen grades typed dictation and persists progress', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: ListeningHubScreen(
          speakingRepo: speakingRepo,
          readingRepo: readingRepo,
          vocabRepo: vocabRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chép chính tả'), findsOneWidget);
    expect(find.text('Nghe hiểu (20 bài)'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'She runs 5 kilometers every morning',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Kiểm tra chính tả'));
    await tester.tap(find.text('Kiểm tra chính tả'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Tuyệt vời! Chính xác 100%'), findsOneWidget);
    final prog = await speakingRepo.getProgress();
    expect(prog.totalDictationAttempts, 1);
    expect(prog.avgDictationAccuracy, 1.0);
  });

  testWidgets('ReadingDetailScreen hides transcript in initialListeningMode and reveals on tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final passage = (await readingRepo.getPassages()).first;

    await tester.pumpWidget(
      MaterialApp(
        home: ReadingDetailScreen(
          passage: passage,
          readingRepo: readingRepo,
          vocabRepo: vocabRepo,
          initialListeningMode: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chế độ Nghe hiểu · Văn bản đang ẩn'), findsOneWidget);
    await tester.tap(find.text('Mở văn bản (Transcript) ngay'));
    await tester.pumpAndSettle();

    expect(find.text('Chế độ Nghe hiểu · Văn bản đang ẩn'), findsNothing);
    expect(find.text('Từ đang học'), findsOneWidget);
  });
}
