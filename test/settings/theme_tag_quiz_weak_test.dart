import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/backup/backup_service.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/phrases/data/phrases_repository.dart';
import 'package:vien/features/quiz/data/quiz_repository.dart';
import 'package:vien/features/quiz/presentation/quiz_screen.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/settings/data/settings_repository.dart';
import 'package:vien/features/settings/presentation/settings_screen.dart';
import 'package:vien/features/tags/data/tags_repository.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';
import 'package:vien/features/vocabulary/presentation/vocabulary_list_screen.dart';

void main() {
  late AppDatabase db;
  late VocabularyRepository vocabRepo;
  late PhrasesRepository phrasesRepo;
  late ReviewRepository reviewRepo;
  late QuizRepository quizRepo;
  late SettingsRepository settingsRepo;
  late TagsRepository tagsRepo;
  late BackupService backupService;

  Future<void> seedWordsAndTags() async {
    const now = 1700000000000;
    await db.into(db.tags).insert(
      TagsCompanion.insert(
        id: 'tag-travel',
        slug: 'travel',
        name: 'Du lịch',
        category: 'topic',
      ),
    );
    await db.into(db.tags).insert(
      TagsCompanion.insert(
        id: 'tag-work',
        slug: 'work',
        name: 'Công việc',
        category: 'topic',
      ),
    );

    final words = [
      ('hw-1', 'si-1', 'airport', 'Sân bay', 'A1', 'tag-travel', 'learning', 1, 3),
      ('hw-2', 'si-2', 'deadline', 'Hạn chót', 'B1', 'tag-work', 'new', 0, 0),
      ('hw-3', 'si-3', 'ticket', 'Vé', 'A1', 'tag-travel', 'new', 0, 0),
      ('hw-4', 'si-4', 'meeting', 'Cuộc họp', 'A2', 'tag-work', 'new', 0, 0),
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
          partOfSpeech: 'noun',
          definitionEn: 'Def ${w.$3}',
          meaningVi: Value(w.$4),
          cefrLevel: Value(w.$5),
        ),
      );
      await db.into(db.itemTags).insert(
        ItemTagsCompanion.insert(
          studyItemId: w.$2,
          tagId: w.$6,
        ),
      );
      if (w.$7 != 'new') {
        await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: w.$2,
            status: w.$7,
            isLeech: Value(w.$8),
            totalIncorrect: Value(w.$9),
            updatedAtMs: now,
          ),
        );
      }
    }
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    vocabRepo = VocabularyRepository(db);
    phrasesRepo = PhrasesRepository(db);
    reviewRepo = ReviewRepository(db);
    quizRepo = QuizRepository(db, reviewRepo);
    settingsRepo = SettingsRepository(db);
    tagsRepo = TagsRepository(db);
    backupService = BackupService(db, vocabRepo, phrasesRepo);
    await seedWordsAndTags();
  });

  tearDown(() async {
    await db.close();
  });

  test('SettingsRepository watches and persists themeMode with legacy darkTheme compatibility', () async {
    final legacyDark = UserPreferences.fromJson({'darkTheme': true});
    expect(legacyDark.themeMode, 'dark');

    final streamEvents = <String>[];
    final sub = settingsRepo.watchPreferences().listen((p) {
      streamEvents.add(p.themeMode);
    });

    await settingsRepo.savePreferences(
      const UserPreferences(themeMode: 'dark'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));

    final saved = await settingsRepo.getPreferences();
    expect(saved.themeMode, 'dark');
    expect(saved.darkTheme, isTrue);
    expect(streamEvents, contains('dark'));
    await sub.cancel();
  });

  test('QuizRepository.learningWeak targets active/leech words and phrases cleanly', () async {
    // Also add an active learning phrase_sense
    const now = 1700000000000;
    await db.into(db.phrases).insert(
      PhrasesCompanion.insert(
        id: 'ph-weak',
        phrase: 'break the ice',
        normalizedPhrase: 'break the ice',
        phraseType: 'idiom',
        cefrLevel: const Value('B1'),
        createdAtMs: now,
        updatedAtMs: now,
      ),
    );
    await db.into(db.studyItems).insert(
      StudyItemsCompanion.insert(
        id: 'ps-weak',
        itemType: 'phrase_sense',
        createdAtMs: now,
      ),
    );
    await db.into(db.phraseSenses).insert(
      PhraseSensesCompanion.insert(
        id: 'ps-weak',
        phraseId: 'ph-weak',
        senseNumber: const Value(1),
        definitionEn: 'Start a friendly conversation',
        meaningVi: const Value('Phá vỡ bầu không khí ngại ngùng'),
        cefrLevel: const Value('B1'),
      ),
    );
    await db.into(db.learningProgress).insert(
      LearningProgressCompanion.insert(
        studyItemId: 'ps-weak',
        status: 'learning',
        updatedAtMs: now,
      ),
    );

    final questions = await quizRepo.getQuizSession(
      mode: QuizMode.learningWeak,
      limit: 5,
    );
    expect(questions, hasLength(2));
    expect(questions.first.targetItemTitle, 'airport');
    expect(questions.first.badgeLabel, 'TỪ HAY SAI');
    expect(questions.first.options, hasLength(4));
    expect(questions.first.correctOption?.optionText, 'Sân bay');

    final phraseQ = questions.firstWhere(
      (q) => q.targetItemTitle == 'break the ice',
    );
    expect(phraseQ.badgeLabel, 'CỤM ĐANG HỌC');
    expect(phraseQ.correctOption?.optionText, 'Phá vỡ bầu không khí ngại ngùng');
  });

  testWidgets('SettingsScreen lets user switch themeMode cleanly on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          settingsRepo: settingsRepo,
          tagsRepo: tagsRepo,
          backupService: backupService,
          notifService: NotificationService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Giao diện hiển thị'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tối'));
    await tester.pumpAndSettle();

    final prefs = await settingsRepo.getPreferences();
    expect(prefs.themeMode, 'dark');
  });

  testWidgets('VocabularyListScreen filters by Tag sheet cleanly on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: VocabularyListScreen(vocabRepo: vocabRepo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('airport'), findsOneWidget);
    expect(find.text('deadline'), findsOneWidget);

    // Scroll status row to reveal "Thẻ chủ đề" chip completely inside viewport
    final tagChip = find.widgetWithText(FilterChip, 'Thẻ chủ đề');
    await tester.scrollUntilVisible(
      tagChip,
      250,
      scrollable: find.descendant(
        of: find.byType(ListView).at(1),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.drag(find.byType(ListView).at(1), const Offset(-200, 0));
    await tester.pumpAndSettle();

    await tester.tap(tagChip);
    await tester.pumpAndSettle();

    expect(find.text('Lọc từ vựng theo thẻ chủ đề (Tag)'), findsOneWidget);
    await tester.tap(find.text('Du lịch'));
    await tester.pumpAndSettle();

    expect(find.text('airport'), findsOneWidget);
    expect(find.text('ticket'), findsOneWidget);
    expect(find.text('deadline'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('QuizScreen displays Từ đang học / Yếu mode on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: QuizScreen(
          quizRepo: quizRepo,
          initialMode: QuizMode.learningWeak,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Từ đang học / Yếu'), findsOneWidget);
    expect(find.text('TỪ HAY SAI'), findsOneWidget);
    expect(find.text('Sân bay'), findsOneWidget);
  });
}
