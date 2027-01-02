import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/features/phrases/data/phrases_repository.dart';
import 'package:vien/features/phrases/domain/models/phrase_models.dart';
import 'package:vien/features/phrases/presentation/phrases_list_screen.dart';
import 'package:vien/features/reading/data/reading_repository.dart';
import 'package:vien/features/reading/domain/reading_models.dart';
import 'package:vien/features/reading/presentation/reading_detail_screen.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';
import 'package:vien/features/vocabulary/presentation/headword_detail_screen.dart';
import 'package:vien/features/vocabulary/presentation/vocabulary_list_screen.dart';

void main() {
  late AppDatabase db;
  late VocabularyRepository vocabRepo;
  late PhrasesRepository phrasesRepo;
  late ReadingRepository readingRepo;

  Future<void> seedData() async {
    const now = 1700000000000;

    // Seed headwords: get (mastered), resilient (new, B2), habit (learning, B1)
    final words = [
      ('hw-get', 'si-get', 'get', 'verb', 'A1', 'Nhận được', 'mastered'),
      ('hw-res', 'si-res', 'resilient', 'adjective', 'B2', 'Kiên cường', 'new'),
      ('hw-hab', 'si-hab', 'habit', 'noun', 'B1', 'Thói quen', 'learning'),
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
          definitionEn: 'Definition of ${w.$3}',
          meaningVi: Value(w.$6),
          cefrLevel: Value(w.$5),
        ),
      );
      if (w.$7 != 'new') {
        await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: w.$2,
            status: w.$7,
            updatedAtMs: now,
          ),
        );
      }
    }

    // Seed phrases: 2 containing whole-word "get", 1 substring trap "together", 1 B2 idiom
    final phraseSeeds = [
      ('ph-1', 'ps-1', 'get up', 'phrasal_verb', 'A2', 'Thức dậy'),
      ('ph-2', 'ps-2', 'get rid of', 'phrasal_verb', 'B1', 'Loại bỏ'),
      ('ph-3', 'ps-3', 'pull together', 'phrasal_verb', 'B2', 'Hợp sức'),
    ];
    for (final p in phraseSeeds) {
      await db.into(db.phrases).insert(
        PhrasesCompanion.insert(
          id: p.$1,
          phrase: p.$3,
          normalizedPhrase: p.$3,
          phraseType: p.$4,
          cefrLevel: Value(p.$5),
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      await db.into(db.studyItems).insert(
        StudyItemsCompanion.insert(
          id: p.$2,
          itemType: 'phrase_sense',
          createdAtMs: now,
        ),
      );
      await db.into(db.phraseSenses).insert(
        PhraseSensesCompanion.insert(
          id: p.$2,
          phraseId: p.$1,
          senseNumber: const Value(1),
          definitionEn: 'Meaning of ${p.$3}',
          meaningVi: Value(p.$6),
          cefrLevel: Value(p.$5),
        ),
      );
    }
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    vocabRepo = VocabularyRepository(db);
    phrasesRepo = PhrasesRepository(db);
    readingRepo = ReadingRepository(db, rawPassagesJson: '{"passages":[]}');
    await seedData();
  });

  tearDown(() async {
    await db.close();
  });

  test('getRelatedPhrasesForWord matches whole words only and excludes substring traps', () async {
    final related = await vocabRepo.getRelatedPhrasesForWord('get');
    expect(related.map((r) => r.phrase.phrase), ['get rid of', 'get up']);
    expect(related.first.meaningVi, 'Loại bỏ');
    // "pull together" contains "get" as substring only and must NOT match
    expect(related.any((r) => r.phrase.phrase == 'pull together'), isFalse);
  });

  test('PhrasesRepository filters cleanly by CEFR level', () async {
    final b2 = await phrasesRepo.searchPhrases(
      const PhraseFilter(cefrLevels: ['B2']),
    );
    expect(b2.map((p) => p.phrase), ['pull together']);
  });

  test('ReadingRepository.analyzePassageVocabulary computes coverage and batch-adds new words', () async {
    const passage = ReadingPassage(
      id: 'p-test',
      cefrLevel: 'B1',
      topic: 'Growth',
      title: 'Building Habits',
      estimatedMinutes: 2,
      keyWords: ['resilient'],
      paragraphs: [
        ReadingParagraph(
          en: 'People get stronger when they build daily habits and stay resilient.',
          vi: 'Mọi người trở nên mạnh mẽ hơn khi xây dựng thói quen hằng ngày và kiên cường.',
        ),
      ],
      questions: [],
    );

    final cov = await readingRepo.analyzePassageVocabulary(passage);
    expect(cov.totalDictionaryWords, 3);
    expect(cov.masteredCount, 1); // get
    expect(cov.learningCount, 1); // habits -> habit
    expect(cov.newCount, 1); // resilient
    expect(cov.topNewWords.map((w) => w.spelling), ['resilient']);

    final added = await readingRepo.addManyToWorkingSet(
      cov.topNewWords.map((w) => w.primaryStudyItemId),
    );
    expect(added, 1);

    final after = await readingRepo.analyzePassageVocabulary(passage);
    expect(after.newCount, 0);
    expect(after.learningCount, 2);
    expect(after.knownRatio, 1.0);
  });

  testWidgets('HeadwordDetailScreen displays related phrases and opens PhraseDetailScreen on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: HeadwordDetailScreen(
          headwordId: 'hw-get',
          vocabRepo: vocabRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cụm từ & Phrasal verbs liên quan'), findsOneWidget);
    expect(find.text('get up'), findsOneWidget);
    expect(find.text('get rid of'), findsOneWidget);
    expect(find.text('pull together'), findsNothing);

    await tester.ensureVisible(find.text('get up'));
    await tester.tap(find.text('get up'));
    await tester.pumpAndSettle();
    expect(find.text('Thức dậy'), findsOneWidget);
  });

  testWidgets('VocabularyListScreen removes C2 chip and PhrasesListScreen filters by CEFR on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: VocabularyListScreen(vocabRepo: vocabRepo)),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.text('C1'), findsOneWidget);
    expect(find.text('C2'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(home: PhrasesListScreen(phrasesRepo: phrasesRepo)),
    );
    await tester.pumpAndSettle();
    expect(find.text('get up'), findsOneWidget);
    expect(find.text('pull together'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(FilterChip, 'B2'),
      250,
      scrollable: find.descendant(
        of: find.byType(ListView).first,
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'B2'));
    await tester.pumpAndSettle();

    expect(find.text('pull together'), findsOneWidget);
    expect(find.text('get up'), findsNothing);

    // Unmount StreamBuilder and flush Drift's zero-duration stream cleanup timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('ReadingDetailScreen shows vocab coverage card and batch-adds new words on 360px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const passage = ReadingPassage(
      id: 'p-ui',
      cefrLevel: 'B1',
      topic: 'Growth',
      title: 'Building Habits',
      estimatedMinutes: 2,
      keyWords: ['resilient'],
      paragraphs: [
        ReadingParagraph(
          en: 'People get stronger when they build daily habits and stay resilient.',
          vi: 'Mọi người trở nên mạnh mẽ hơn.',
        ),
      ],
      questions: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ReadingDetailScreen(
          passage: passage,
          readingRepo: readingRepo,
          vocabRepo: vocabRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Phủ từ vựng bài đọc: 67% (2/3 từ)'), findsOneWidget);
    expect(find.text('Thêm nhanh 1 từ mới vào FSRS'), findsOneWidget);
    expect(find.byTooltip('Nghe đoạn 1'), findsOneWidget);

    await tester.ensureVisible(find.text('Thêm nhanh 1 từ mới vào FSRS'));
    await tester.tap(find.text('Thêm nhanh 1 từ mới vào FSRS'));
    await tester.pumpAndSettle();

    expect(find.text('Phủ từ vựng bài đọc: 100% (3/3 từ)'), findsOneWidget);
    expect(find.text('Thêm nhanh 1 từ mới vào FSRS'), findsNothing);
  });
}
