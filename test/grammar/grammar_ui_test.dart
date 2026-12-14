import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/grammar/data/grammar_repository.dart';
import 'package:vien/features/grammar/domain/grammar_models.dart';
import 'package:vien/features/grammar/presentation/grammar_guided_lesson_screen.dart';
import 'package:vien/features/grammar/presentation/grammar_practice_screen.dart';
import 'package:vien/features/grammar/presentation/grammar_reference_screen.dart';
import 'package:vien/features/review/presentation/inline_grammar_card.dart';

void main() {
  late AppDatabase db;
  late GrammarRepository repo;
  late GrammarLesson lesson;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final raw = await File('assets/seed/grammar/lessons.json').readAsString();
    repo = GrammarRepository(db, rawLessonsJson: raw);
    lesson = (await repo.getLessonById('gram-a1-be-sentence-basics'))!;
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('GrammarPracticeScreen provides hints, formula sheet, and enforces retry on wrong answer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fillEx = lesson.exercises.firstWhere(
      (e) => e.type == GrammarExerciseType.fillBlank,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GrammarPracticeScreen(
          lesson: lesson,
          grammarRepo: repo,
          onlyExerciseIds: [fillEx.id],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Formula sheet button works
    await tester.tap(find.text('Công thức'));
    await tester.pumpAndSettle();
    expect(find.text('Công thức nhanh'), findsOneWidget);
    Navigator.of(tester.element(find.text('Công thức nhanh'))).pop();
    await tester.pumpAndSettle();

    // Hint button reveals guidance and eliminates 2 wrong options (50/50)
    await tester.tap(find.text('Gợi ý'));
    await tester.pumpAndSettle();
    expect(find.text('Đã hiện gợi ý'), findsOneWidget);

    // Pick a wrong option that was NOT eliminated by 50/50 hint
    final remainingWrong = fillEx.options.firstWhere((o) {
      if (o == fillEx.correctAnswer) return false;
      final tile = find.text(o);
      final opacity = tester.widget<Opacity>(
        find.ancestor(of: tile, matching: find.byType(Opacity)).first,
      );
      return opacity.opacity == 1.0;
    });
    await tester.ensureVisible(find.text(remainingWrong));
    await tester.tap(find.text(remainingWrong));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kiểm tra'));
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();

    expect(find.text('Chưa chính xác!'), findsOneWidget);
    expect(find.textContaining('Đáp án đúng:'), findsOneWidget);
    expect(find.text('Sửa lại 1 câu vừa sai'), findsOneWidget);

    // Enter retry round and fix the answer
    await tester.ensureVisible(find.text('Sửa lại 1 câu vừa sai'));
    await tester.tap(find.text('Sửa lại 1 câu vừa sai'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vòng sửa lỗi'), findsOneWidget);

    await tester.ensureVisible(find.text(fillEx.correctAnswer!));
    await tester.tap(find.text(fillEx.correctAnswer!));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kiểm tra'));
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();
    expect(find.text('Đã sửa đúng!'), findsOneWidget);

    await tester.ensureVisible(find.text('Xem kết quả'));
    await tester.tap(find.text('Xem kết quả'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa đạt — Cần xem lại lý thuyết!'), findsOneWidget);

    final map = await repo.getProgressMap();
    expect(map[lesson.id]?.missedExerciseIds, contains(fillEx.id));
  });

  testWidgets('GrammarGuidedLessonScreen renders teaching steps and reference screen renders tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GrammarGuidedLessonScreen(lesson: lesson, grammarRepo: repo),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1. Công thức vàng'), findsOneWidget);
    expect(find.text('Hiểu rồi, bước tiếp theo'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(home: GrammarReferenceScreen(grammarRepo: repo)),
    );
    await tester.pumpAndSettle();
    expect(find.text('12 Thì'), findsOneWidget);
    expect(find.text('Bất quy tắc'), findsOneWidget);
    expect(find.text('Đặt câu'), findsOneWidget);
  });

  testWidgets('InlineGrammarIntroCard displays formula, signals, conjugation and triggers callbacks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var continued = false;
    var openedGuided = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InlineGrammarIntroCard(
            lesson: lesson,
            allowListening: false,
            onContinue: () => continued = true,
            onOpenGuidedLesson: () => openedGuided = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Học nhanh Ngữ pháp'), findsOneWidget);
    expect(find.text('Công thức trọng tâm'), findsOneWidget);
    expect(find.text('Bảng chia nhanh:'), findsOneWidget);

    await tester.tap(find.text('Đã hiểu, bắt đầu làm bài'));
    await tester.pumpAndSettle();
    expect(continued, isTrue);

    await tester.tap(find.text('Học kỹ từng bước trước'));
    await tester.pumpAndSettle();
    expect(openedGuided, isTrue);
  });
}
