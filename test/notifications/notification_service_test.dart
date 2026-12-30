import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/grammar/domain/grammar_models.dart';
import 'package:vien/features/review/domain/learning_session_engine.dart';
import 'package:vien/features/settings/data/settings_repository.dart';
import 'package:vien/features/speaking/domain/pronunciation_drills.dart';

void main() {
  late AppDatabase db;
  late NotificationService notifService;
  late SettingsRepository settingsRepo;

  Future<void> insertWord({
    required String id,
    required String spelling,
    String? headwordCefr,
    List<({String senseId, String? senseCefr, String meaning})> senses = const [],
    int? dueAtMs,
    String status = 'new',
    int lapses = 0,
  }) async {
    const now = 1700000000000;
    await db.into(db.headwords).insert(
          HeadwordsCompanion.insert(
            id: id,
            spelling: spelling,
            normalizedSpelling: spelling.toLowerCase(),
            cefrLevel: Value(headwordCefr),
            createdAtMs: now,
            updatedAtMs: now,
          ),
        );

    final senseList = senses.isEmpty
        ? [(senseId: 'sense-$id-1', senseCefr: headwordCefr, meaning: 'Nghĩa của $spelling')]
        : senses;

    for (var i = 0; i < senseList.length; i++) {
      final s = senseList[i];
      await db.into(db.studyItems).insert(
            StudyItemsCompanion.insert(
              id: s.senseId,
              itemType: 'sense',
              createdAtMs: now,
            ),
          );
      await db.into(db.senses).insert(
            SensesCompanion.insert(
              id: s.senseId,
              headwordId: id,
              senseNumber: i + 1,
              partOfSpeech: 'noun',
              definitionEn: 'Definition of $spelling ${i + 1}',
              meaningVi: Value(s.meaning),
              cefrLevel: Value(s.senseCefr),
            ),
          );
      await db.into(db.learningProgress).insert(
            LearningProgressCompanion.insert(
              studyItemId: s.senseId,
              status: status,
              lapses: Value(lapses),
              dueAtMs: Value(dueAtMs),
              updatedAtMs: now,
            ),
          );
    }
  }

  Future<void> insertPhrase({
    required String id,
    required String phrase,
    String? cefr,
    required String meaning,
    String status = 'new',
    int lapses = 0,
    int? dueAtMs,
  }) async {
    const now = 1700000000000;
    await db.into(db.phrases).insert(
          PhrasesCompanion.insert(
            id: id,
            phrase: phrase,
            normalizedPhrase: phrase.toLowerCase(),
            phraseType: 'idiom',
            cefrLevel: Value(cefr),
            createdAtMs: now,
            updatedAtMs: now,
          ),
        );
    final psId = 'ps-$id';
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
            phraseId: id,
            definitionEn: 'Definition of $phrase',
            meaningVi: Value(meaning),
            cefrLevel: Value(cefr),
          ),
        );
    await db.into(db.learningProgress).insert(
          LearningProgressCompanion.insert(
            studyItemId: psId,
            status: status,
            lapses: Value(lapses),
            dueAtMs: Value(dueAtMs),
            updatedAtMs: now,
          ),
        );
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    notifService = NotificationService(db: db);
    settingsRepo = SettingsRepository(db);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await db.close();
  });

  group('NotificationService vocabulary selection & batching', () {
    test('filters strictly by preferred CEFR level including headword fallback', () async {
      // Seed A1 words first (mimicking production manifest.json order)
      for (var i = 0; i < 60; i++) {
        await insertWord(
          id: 'hw-a1-$i',
          spelling: 'a1word${i.toString().padLeft(3, '0')}',
          headwordCefr: 'A1',
        );
      }
      await insertWord(
        id: 'hw-b2-1',
        spelling: 'ubiquitous',
        headwordCefr: 'B2',
      );
      await insertWord(
        id: 'hw-c1-1',
        spelling: 'meticulous',
        headwordCefr: 'C1',
      );
      // Sense cefrLevel is null, only headword.cefrLevel is C1
      await insertWord(
        id: 'hw-c1-hwonly',
        spelling: 'ephemeral',
        headwordCefr: 'C1',
        senses: const [
          (senseId: 'sense-ephemeral-1', senseCefr: null, meaning: 'Ngắn ngủi'),
        ],
      );

      final c1Only = await notifService.selectVocabulariesForNotification(
        limit: 10,
        preferredCefr: const ['C1'],
      );
      expect(c1Only.map((w) => w.headwordId).toSet(), {'hw-c1-1', 'hw-c1-hwonly'});
      expect(c1Only.every((w) => w.cefrLevel == 'C1'), isTrue);

      final b2C1 = await notifService.selectVocabulariesForNotification(
        limit: 10,
        preferredCefr: const ['B2', 'C1'],
      );
      expect(b2C1.map((w) => w.headwordId).toSet(), {
        'hw-b2-1',
        'hw-c1-1',
        'hw-c1-hwonly',
      });
    });

    test('loads preferredCefr automatically from UserPreferences when omitted', () async {
      for (var i = 0; i < 40; i++) {
        await insertWord(
          id: 'hw-a1-$i',
          spelling: 'a1_${i.toString().padLeft(2, '0')}',
          headwordCefr: 'A1',
        );
      }
      for (var i = 0; i < 10; i++) {
        await insertWord(
          id: 'hw-c1-$i',
          spelling: 'c1_${i.toString().padLeft(2, '0')}',
          headwordCefr: 'C1',
        );
      }

      await settingsRepo.savePreferences(
        const UserPreferences(preferredCefr: ['C1']),
      );

      final selected = await notifService.selectVocabulariesForNotification(
        limit: 20,
      );
      expect(selected, hasLength(10));
      expect(selected.every((w) => w.cefrLevel == 'C1'), isTrue);
    });

    test('falls back to available words when selected CEFR has zero matches', () async {
      await insertWord(id: 'hw-a1-1', spelling: 'apple', headwordCefr: 'A1');
      await insertWord(id: 'hw-b1-1', spelling: 'acquire', headwordCefr: 'B1');

      final selected = await notifService.selectVocabulariesForNotification(
        limit: 10,
        preferredCefr: const ['C2'],
      );
      expect(selected.map((w) => w.headwordId).toSet(), {'hw-a1-1', 'hw-b1-1'});
    });

    test('tops up from non-due active words of the same CEFR level before falling back', () async {
      final futureDue = DateTime.now()
          .add(const Duration(days: 30))
          .millisecondsSinceEpoch;

      // Due A1 words exist, while C1 words are all reviewed (not due yet)
      await insertWord(id: 'hw-a1-due', spelling: 'book', headwordCefr: 'A1');
      await insertWord(
        id: 'hw-c1-future',
        spelling: 'eloquent',
        headwordCefr: 'C1',
        dueAtMs: futureDue,
      );

      final selected = await notifService.selectVocabulariesForNotification(
        limit: 10,
        preferredCefr: const ['C1'],
      );
      expect(selected.map((w) => w.headwordId).toList(), ['hw-c1-future']);
    });

    test('selects randomly across all words and deduplicates headwords with multiple senses', () async {
      for (var i = 0; i < 100; i++) {
        final pad = i.toString().padLeft(3, '0');
        await insertWord(
          id: 'hw-$pad',
          spelling: 'w$pad',
          headwordCefr: 'A1',
          senses: [
            (senseId: 'sense-$pad-1', senseCefr: 'A1', meaning: 'Meaning $pad A'),
            (senseId: 'sense-$pad-2', senseCefr: 'A1', meaning: 'Meaning $pad B'),
          ],
        );
      }

      final batch1 = await notifService.selectVocabulariesForNotification(
        limit: 25,
      );
      final batch2 = await notifService.selectVocabulariesForNotification(
        limit: 25,
      );

      expect(batch1, hasLength(25));
      expect(batch1.map((w) => w.headwordId).toSet(), hasLength(25));

      final first25Sequential = [
        for (var i = 0; i < 25; i++) 'hw-${i.toString().padLeft(3, '0')}',
      ];
      expect(
        batch1.map((w) => w.headwordId).toList(),
        isNot(equals(first25Sequential)),
      );
      expect(
        batch1.map((w) => w.headwordId).toList(),
        isNot(equals(batch2.map((w) => w.headwordId).toList())),
      );
    });

    test('defaultOccurrencesCount uses 100 on Android and 50 on iOS/desktop', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(notifService.defaultOccurrencesCount, 100);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(notifService.defaultOccurrencesCount, 50);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(notifService.defaultOccurrencesCount, 50);
    });

    test('selectPhrasesForNotification and selectMixedItemsForNotification include idioms and respect CEFR', () async {
      for (var i = 0; i < 12; i++) {
        await insertWord(
          id: 'hw-b1-$i',
          spelling: 'word$i',
          headwordCefr: 'B1',
        );
      }
      await insertWord(id: 'hw-a1-x', spelling: 'apple', headwordCefr: 'A1');

      await insertPhrase(
        id: 'phr-b1-1',
        phrase: 'break a leg',
        cefr: 'B1',
        meaning: 'Chúc may mắn',
      );
      await insertPhrase(
        id: 'phr-b1-2',
        phrase: 'call it a day',
        cefr: 'B1',
        meaning: 'Kết thúc công việc trong ngày',
      );
      await insertPhrase(
        id: 'phr-a1-1',
        phrase: 'piece of cake',
        cefr: 'A1',
        meaning: 'Dễ như ăn bánh',
      );

      final phrasesB1 = await notifService.selectPhrasesForNotification(
        limit: 10,
        preferredCefr: const ['B1'],
      );
      expect(phrasesB1.map((p) => p.headwordId).toSet(), {'phr-b1-1', 'phr-b1-2'});
      expect(phrasesB1.every((p) => p.isPhrase), isTrue);
      expect(phrasesB1.first.buildNotificationTitle(), startsWith('💬 '));
      expect(phrasesB1.first.notificationPayload, startsWith('phrase:'));

      final mixed = await notifService.selectMixedItemsForNotification(
        limit: 10,
        preferredCefr: const ['B1'],
        includeIdioms: true,
      );
      expect(mixed, hasLength(10));
      expect(mixed.where((m) => m.isPhrase), isNotEmpty);
      expect(mixed.where((m) => !m.isPhrase), isNotEmpty);
      expect(mixed.every((m) => m.cefrLevel == 'B1'), isTrue);

      final vocabOnly = await notifService.selectMixedItemsForNotification(
        limit: 10,
        preferredCefr: const ['B1'],
        includeIdioms: false,
      );
      expect(vocabOnly.every((m) => !m.isPhrase), isTrue);
    });

    test('buildSpacedNotificationSchedule repeats items on spaced offsets without back-to-back duplicates', () {
      final items = [
        for (var i = 0; i < 30; i++)
          NotificationVocabulary(
            headwordId: 'item-$i',
            spelling: 'word$i',
            ipa: null,
            meaning: 'Nghĩa $i',
            cefrLevel: 'B1',
            isPhrase: i % 4 == 0,
          ),
      ];

      final slots = buildSpacedNotificationSchedule(items, slotCount: 100);
      expect(slots, hasLength(100));

      for (var i = 1; i < slots.length; i++) {
        expect(
          slots[i].item.headwordId,
          isNot(equals(slots[i - 1].item.headwordId)),
          reason: 'Adjacent slots $i and ${i - 1} should not repeat',
        );
      }

      final firstItemSlots = [
        for (var i = 0; i < slots.length; i++)
          if (slots[i].item.headwordId == 'item-0') (index: i, slot: slots[i]),
      ];
      expect(firstItemSlots.length, greaterThanOrEqualTo(3));
      expect(firstItemSlots[0].slot.exposureNumber, 1);
      expect(firstItemSlots[1].slot.exposureNumber, 2);
      expect(
        firstItemSlots[1].slot.item.buildNotificationBody(
          exposureNumber: firstItemSlots[1].slot.exposureNumber,
          totalExposures: firstItemSlots[1].slot.totalExposures,
        ),
        startsWith('[Ôn lại 2/4] '),
      );
    });

    test('UserPreferences defaults reminderIncludeIdioms and reminderSpacedRepetition to true', () {
      final legacy = UserPreferences.fromJson(const {'dailyGoal': 15});
      expect(legacy.reminderIncludeIdioms, isTrue);
      expect(legacy.reminderSpacedRepetition, isTrue);

      final roundTrip = UserPreferences.fromJson(
        legacy
            .copyWith(
              reminderIncludeIdioms: false,
              reminderSpacedRepetition: false,
            )
            .toJson(),
      );
      expect(roundTrip.reminderIncludeIdioms, isFalse);
      expect(roundTrip.reminderSpacedRepetition, isFalse);
    });

    test('prioritizes actively studied words and phrases (~60% active / ~40% new) and populates studyItemId', () async {
      // Seed 50 new words so random selection without prioritization would drown active ones
      for (var i = 0; i < 50; i++) {
        await insertWord(
          id: 'hw-new-$i',
          spelling: 'newword$i',
          headwordCefr: 'B1',
          status: 'new',
        );
      }
      // Seed 8 actively studied words, two with lapses
      for (var i = 0; i < 6; i++) {
        await insertWord(
          id: 'hw-act-$i',
          spelling: 'active$i',
          headwordCefr: 'B1',
          status: 'learning',
          lapses: i == 0 ? 3 : 0,
          dueAtMs: 1700000000000 + i * 1000,
        );
      }
      for (var i = 6; i < 8; i++) {
        await insertWord(
          id: 'hw-act-$i',
          spelling: 'active$i',
          headwordCefr: 'B1',
          status: 'review',
          lapses: i == 6 ? 2 : 0,
          dueAtMs: 1700000000000 + i * 1000,
        );
      }

      final selectedWords = await notifService.selectVocabulariesForNotification(
        limit: 10,
        preferredCefr: const ['B1'],
      );
      expect(selectedWords, hasLength(10));
      expect(selectedWords.every((w) => w.studyItemId != null), isTrue);

      final activeSelected = selectedWords
          .where((w) => w.headwordId.startsWith('hw-act-'))
          .toList();
      final newSelected = selectedWords
          .where((w) => w.headwordId.startsWith('hw-new-'))
          .toList();
      expect(activeSelected, hasLength(6));
      expect(newSelected, hasLength(4));
      // Highest-lapse active items appear at the front
      expect(selectedWords.first.headwordId, 'hw-act-0');
      expect(selectedWords[1].headwordId, 'hw-act-6');

      // Phrases also prioritize active idioms + populate studyItemId
      for (var i = 0; i < 10; i++) {
        await insertPhrase(
          id: 'phr-new-$i',
          phrase: 'new idiom $i',
          cefr: 'B1',
          meaning: 'Thành ngữ mới $i',
          status: 'new',
        );
      }
      for (var i = 0; i < 3; i++) {
        await insertPhrase(
          id: 'phr-act-$i',
          phrase: 'active idiom $i',
          cefr: 'B1',
          meaning: 'Thành ngữ đang học $i',
          status: 'learning',
          lapses: i == 1 ? 4 : 0,
        );
      }

      final selectedPhrases = await notifService.selectPhrasesForNotification(
        limit: 5,
        preferredCefr: const ['B1'],
      );
      expect(selectedPhrases, hasLength(5));
      expect(selectedPhrases.every((p) => p.studyItemId != null), isTrue);
      expect(
        selectedPhrases.where((p) => p.headwordId.startsWith('phr-act-')),
        hasLength(3),
      );
      expect(selectedPhrases.first.headwordId, 'phr-act-1');
    });

    test('recordScheduledNotifications persists past 7d deliveries and replaces stale future slots', () async {
      final now = DateTime(2026, 12, 2, 10, 0);
      final expiredPast = now.subtract(const Duration(days: 8)).millisecondsSinceEpoch;
      final recentPast = now.subtract(const Duration(hours: 4)).millisecondsSinceEpoch;
      final oldFuture = now.add(const Duration(hours: 2)).millisecondsSinceEpoch;
      final newFuture = now.add(const Duration(hours: 6)).millisecondsSinceEpoch;

      await notifService.recordScheduledNotifications(
        [
          (studyItemId: 'sense-expired', scheduledAtMs: expiredPast),
          (studyItemId: 'sense-recent', scheduledAtMs: recentPast),
          (studyItemId: 'sense-old-future', scheduledAtMs: oldFuture),
        ],
        now: now,
      );

      await notifService.recordScheduledNotifications(
        [(studyItemId: 'sense-new-future', scheduledAtMs: newFuture)],
        replaceFuture: true,
        now: now,
      );

      final row = await (db.select(
        db.userSettings,
      )..where((s) => s.key.equals(NotificationService.notificationLogSettingKey))).getSingle();
      final decoded = (json.decode(row.valueJson) as List).cast<Map<String, dynamic>>();
      final ids = decoded.map((e) => e['id']).toList();

      expect(ids, ['sense-recent', 'sense-new-future']);
    });

    test('resolves active-recall notification styles and parses enriched payloads', () {
      const vocab = NotificationVocabulary(
        headwordId: 'hw-1',
        studyItemId: 'sense-1',
        spelling: 'go',
        ipa: 'ɡoʊ',
        meaning: 'đi',
        cefrLevel: 'A1',
        exampleEn: 'They went to school early.',
        exampleVi: 'Họ đi học sớm.',
        mnemonic: 'Go = đi tới',
        inflections: ['went', 'gone'],
        status: 'new',
      );

      // Exposure 1 of new word -> intro with example & mnemonic in BigText
      expect(vocab.resolveCardStyle(exposureNumber: 1), NotificationCardStyle.intro);
      final introBig = vocab.buildExpandedBigText(
        exposureNumber: 1,
        totalExposures: 4,
        style: NotificationCardStyle.intro,
      );
      expect(introBig, contains('Ví dụ: "They went to school early."'));
      expect(introBig, contains('💡 Mẹo nhớ: Go = đi tới'));

      // Exposure 2 -> recallMeaning without leaking meaning
      expect(
        vocab.resolveCardStyle(exposureNumber: 2),
        NotificationCardStyle.recallMeaning,
      );
      final recallBody = vocab.buildNotificationBody(
        exposureNumber: 2,
        totalExposures: 4,
        style: NotificationCardStyle.recallMeaning,
      );
      expect(recallBody, startsWith('[Ôn lại 2/4] '));

      // Exposure 3 -> cloze masking irregular inflection "went"
      expect(vocab.resolveCardStyle(exposureNumber: 3), NotificationCardStyle.cloze);
      final clozeBody = vocab.buildNotificationBody(
        exposureNumber: 3,
        totalExposures: 4,
        style: NotificationCardStyle.cloze,
      );
      expect(clozeBody, contains('They _____ to school early.'));

      // Enriched payload parses cleanly while keeping vocabulary: prefix
      final payload = vocab.buildPayload(
        style: NotificationCardStyle.cloze,
        correctChoiceIndex: 1,
      );
      expect(payload, startsWith('vocabulary:hw-1'));
      final parsed = NotificationPayload.parse(payload);
      expect(parsed, isNotNull);
      expect(parsed!.targetId, 'hw-1');
      expect(parsed.studyItemId, 'sense-1');
      expect(parsed.isRecall, isTrue);
      expect(parsed.isSpotCheck, isFalse);
      expect(parsed.correctChoiceIndex, 1);

      // Quiz options for recallMeaning (Vietnamese meanings) & cloze (English words)
      const distractors = [
        DistractorEntry(
          id: 'sense-2',
          title: 'run',
          partOfSpeech: 'verb',
          meaningVi: 'chạy',
          definitionEn: 'to move fast',
          cefrLevel: 'A1',
        ),
        DistractorEntry(
          id: 'sense-3',
          title: 'make',
          partOfSpeech: 'verb',
          meaningVi: 'làm, tạo ra; chế tạo',
          definitionEn: 'to create',
          cefrLevel: 'A1',
        ),
        DistractorEntry(
          id: 'sense-4',
          title: 'ubiquitous',
          partOfSpeech: 'adjective',
          meaningVi: 'có mặt khắp nơi',
          definitionEn: 'everywhere',
          cefrLevel: 'C1',
        ),
      ];
      final meaningQuiz = buildNotificationQuizOptions(
        item: vocab,
        style: NotificationCardStyle.recallMeaning,
        distractors: distractors,
        random: Random(42),
      );
      expect(meaningQuiz, isNotNull);
      expect(meaningQuiz!.options, hasLength(3));
      expect(meaningQuiz.options[meaningQuiz.correctIndex], 'đi');
      // Same CEFR (A1) distractors preferred over C1
      expect(meaningQuiz.options, isNot(contains('có mặt khắp nơi')));

      final clozeQuiz = buildNotificationQuizOptions(
        item: vocab,
        style: NotificationCardStyle.cloze,
        distractors: distractors,
        random: Random(7),
      );
      expect(clozeQuiz, isNotNull);
      expect(clozeQuiz!.options, hasLength(3));
      expect(clozeQuiz.options[clozeQuiz.correctIndex], 'go');
      final clozeBig = vocab.buildExpandedBigText(
        exposureNumber: 3,
        totalExposures: 4,
        style: NotificationCardStyle.cloze,
        quiz: clozeQuiz,
      );
      expect(clozeBig, contains('A. ${clozeQuiz.options[0]}'));
      expect(clozeBig, contains('B. ${clozeQuiz.options[1]}'));
      expect(clozeBig, contains('C. ${clozeQuiz.options[2]}'));

      // Intro cards do not generate quiz options
      expect(
        buildNotificationQuizOptions(
          item: vocab,
          style: NotificationCardStyle.intro,
          distractors: distractors,
        ),
        isNull,
      );

      // Button label formatting keeps concise A/B/C prefix
      expect(
        NotificationQuizOptions.formatButtonLabel(1, 'làm, tạo ra; chế tạo'),
        'B. làm, tạo ra',
      );

      // Legacy payload without metadata still parses cleanly
      final legacy = NotificationPayload.parse('phrase:phr-legacy');
      expect(legacy!.isPhrase, isTrue);
      expect(legacy.targetId, 'phr-legacy');
      expect(legacy.studyItemId, isNull);
      expect(legacy.correctChoiceIndex, isNull);
    });

    test('prioritizes leeches and working-set items, and selects mastered spot-checks', () async {
      await insertWord(
        id: 'hw-normal',
        spelling: 'normal',
        headwordCefr: 'B1',
        status: 'review',
        lapses: 1,
      );
      await insertWord(
        id: 'hw-working',
        spelling: 'working',
        headwordCefr: 'B1',
        status: 'learning',
      );
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-working-1')))
          .write(const LearningProgressCompanion(learningStep: Value(2)));

      await insertWord(
        id: 'hw-leech',
        spelling: 'leechword',
        headwordCefr: 'B1',
        status: 'learning',
        lapses: 5,
      );
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-leech-1')))
          .write(const LearningProgressCompanion(isLeech: Value(1)));

      final futureDue =
          DateTime.now().add(const Duration(days: 60)).millisecondsSinceEpoch;
      await insertWord(
        id: 'hw-mastered',
        spelling: 'masteredword',
        headwordCefr: 'B1',
        status: 'mastered',
        dueAtMs: futureDue,
      );

      final vocabs = await notifService.selectVocabulariesForNotification(
        limit: 5,
        preferredCefr: const ['B1'],
      );
      expect(vocabs.first.headwordId, 'hw-leech');
      expect(vocabs.first.isLeech, isTrue);
      expect(vocabs[1].headwordId, 'hw-working');

      final spots = await notifService.selectSpotChecksForNotification(
        limit: 5,
        preferredCefr: const ['B1'],
      );
      expect(spots.map((s) => s.headwordId), ['hw-mastered']);
      expect(spots.first.isSpotCheck, isTrue);
      expect(
        spots.first.resolveCardStyle(),
        NotificationCardStyle.spotCheck,
      );
    });

    test('handleNotificationAction grades 3-choice quiz actions and legacy fallback actions', () async {
      await insertWord(
        id: 'hw-act',
        spelling: 'resilient',
        headwordCefr: 'B2',
        status: 'review',
      );
      const quizPayload =
          'vocabulary:hw-act|item:sense-hw-act-1|mode:recall|ans:1';

      // Pick correct choice (B = choice_1) -> advances FSRS & clears learningStep
      final okChoice = await notifService.handleNotificationAction(
        actionId: NotificationService.choiceActionIds[1],
        payload: quizPayload,
      );
      expect(okChoice, isTrue);
      var prog = await (db.select(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-act-1')))
          .getSingle();
      expect(prog.totalCorrect, 1);
      expect(prog.fsrsStability, isNotNull);
      expect(prog.learningStep, isNull);

      // Pick wrong choice (A = choice_0) -> records lapse & enters working set at step 2
      final wrongChoice = await notifService.handleNotificationAction(
        actionId: NotificationService.choiceActionIds[0],
        payload: quizPayload,
      );
      expect(wrongChoice, isTrue);
      prog = await (db.select(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-act-1')))
          .getSingle();
      expect(prog.lapses, 1);
      expect(prog.status, 'learning');
      expect(prog.learningStep, 2);

      // Spot-check correct choice (C = choice_2) -> preserves mastered & stamps lastSpotCheckAtMs
      await (db.update(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-act-1')))
          .write(
            const LearningProgressCompanion(
              status: Value('mastered'),
              intervalDays: Value(180.0),
              learningStep: Value(null),
            ),
          );
      final okSpot = await notifService.handleNotificationAction(
        actionId: NotificationService.choiceActionIds[2],
        payload: 'vocabulary:hw-act|item:sense-hw-act-1|mode:spot|ans:2',
      );
      expect(okSpot, isTrue);
      prog = await (db.select(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-act-1')))
          .getSingle();
      expect(prog.status, 'mastered');
      expect(prog.intervalDays, 180.0);
      expect(prog.lastSpotCheckAtMs, isNotNull);

      // Spot-check wrong choice -> drops back into learning working set at step 2
      final wrongSpot = await notifService.handleNotificationAction(
        actionId: NotificationService.choiceActionIds[0],
        payload: 'vocabulary:hw-act|item:sense-hw-act-1|mode:spot|ans:2',
      );
      expect(wrongSpot, isTrue);
      prog = await (db.select(db.learningProgress)
            ..where((p) => p.studyItemId.equals('sense-hw-act-1')))
          .getSingle();
      expect(prog.status, 'learning');
      expect(prog.learningStep, 2);

      // Legacy action buttons still work for already-scheduled notifications
      final okLegacy = await notifService.handleNotificationAction(
        actionId: NotificationService.actionRememberedId,
        payload: 'vocabulary:hw-act|item:sense-hw-act-1|mode:recall',
      );
      expect(okLegacy, isTrue);

      // UserPreferences round-trip for notification flags
      final prefJson = const UserPreferences()
          .copyWith(
            reminderActiveRecall: false,
            reminderPauseOnGoalReached: true,
          )
          .toJson();
      final decoded = UserPreferences.fromJson(prefJson);
      expect(decoded.reminderActiveRecall, isFalse);
      expect(decoded.reminderPauseOnGoalReached, isTrue);
    });

    test('supports reverseRecall (Vi->En), errorSpot, hidden-title Contrastive, and pronunciation ending notifications', () async {
      // 1. Reverse Recall (Vi -> En) builds 3 English choices
      const vocab = NotificationVocabulary(
        headwordId: 'hw-rev',
        studyItemId: 'si-rev',
        spelling: 'resilient',
        ipa: '/rɪˈzɪliənt/',
        meaning: 'Kiên cường, bền bỉ',
        cefrLevel: 'B2',
        status: 'review',
      );
      expect(
        vocab.resolveCardStyle(exposureNumber: 4),
        NotificationCardStyle.reverseRecall,
      );
      final revQuiz = buildNotificationQuizOptions(
        item: vocab,
        style: NotificationCardStyle.reverseRecall,
        distractors: const [
          DistractorEntry(
            id: 'd1',
            title: 'reluctant',
            partOfSpeech: 'adjective',
            meaningVi: 'Miễn cưỡng',
            definitionEn: 'Unwilling',
            cefrLevel: 'B2',
          ),
          DistractorEntry(
            id: 'd2',
            title: 'relevant',
            partOfSpeech: 'adjective',
            meaningVi: 'Liên quan',
            definitionEn: 'Connected',
            cefrLevel: 'B2',
          ),
        ],
        random: Random(3),
      );
      expect(revQuiz, isNotNull);
      expect(revQuiz!.options, containsAll(['resilient', 'reluctant', 'relevant']));
      expect(revQuiz.options[revQuiz.correctIndex], 'resilient');
      expect(
        vocab.buildNotificationTitle(style: NotificationCardStyle.reverseRecall),
        contains('Chọn đúng từ tiếng Anh'),
      );

      // 2. Grammar errorSpot & hidden-title Contrastive mode
      const errEx = GrammarExercise(
        id: 'ex-err-1',
        type: GrammarExerciseType.errorSpot,
        prompt: 'Tìm cụm sai:',
        explanation: 'Ngôi 3 số ít dùng doesn\'t.',
        segments: ['She', "don't", 'like', 'coffee.'],
        errorIndex: 1,
        correction: "doesn't",
      );
      final errQuiz = buildGrammarNotificationQuizOptions(errEx, random: Random(5));
      expect(errQuiz, isNotNull);
      expect(errQuiz!.options, hasLength(3));
      expect(errQuiz.options[errQuiz.correctIndex], "don't");

      const dummyLesson = GrammarLesson(
        id: 'gram-a1-present-simple',
        cefrLevel: 'A1',
        title: 'Hiện tại đơn',
        subtitle: '',
        summary: '',
        formulas: ['S + V(s/es)'],
        usages: [],
        commonMistakes: [],
        examples: [],
        exercises: [errEx],
      );
      final hiddenItem = NotificationGrammarItem(
        lesson: dummyLesson,
        exercise: errEx,
        quiz: errQuiz,
        hideLessonTitle: true,
      );
      expect(hiddenItem.buildNotificationTitle(), isNot(contains('Hiện tại đơn')));
      expect(hiddenItem.buildNotificationTitle(), contains('Tìm lỗi sai ngữ pháp'));

      // 3. Pronunciation ending-sound notification (-ed & -s/-es)
      final pronCard = NotificationPronunciationItem.fromEnding(
        EndingSoundItem.edItems.firstWhere((e) => e.inflectedWord == 'watched'),
      );
      expect(pronCard.quiz.options, const ['/t/', '/d/', '/ɪd/']);
      expect(pronCard.quiz.correctIndex, 0);
      final pronPayload = pronCard.buildPayload();
      final parsedPron = NotificationPayload.parse(pronPayload);
      expect(parsedPron, isNotNull);
      expect(parsedPron!.isPronunciation, isTrue);
      expect(parsedPron.targetId, 'watched');
      expect(parsedPron.correctChoiceIndex, 0);

      final handledPron = await notifService.handleNotificationAction(
        actionId: NotificationService.choiceActionIds[0],
        payload: pronPayload,
        showFeedback: false,
      );
      expect(handledPron, isTrue);

      // 4. Word-stress notification (Âm 1 / Âm 2 / Âm 3)
      final stressCard = NotificationWordStressItem.fromWordStress(
        WordStressItem.items.firstWhere((e) => e.word == 'develop'),
      );
      expect(stressCard.quiz.options, const ['Âm 1', 'Âm 2', 'Âm 3']);
      expect(stressCard.quiz.correctIndex, 1);
      final stressPayload = stressCard.buildPayload();
      final parsedStress = NotificationPayload.parse(stressPayload);
      expect(parsedStress, isNotNull);
      expect(parsedStress!.isWordStress, isTrue);
      expect(parsedStress.targetId, 'develop');
      expect(parsedStress.correctChoiceIndex, 1);
      expect(
        await notifService.handleNotificationAction(
          actionId: NotificationService.choiceActionIds[1],
          payload: stressPayload,
          showFeedback: false,
        ),
        isTrue,
      );

      // 5. Irregular-verb notification (V1 - V2 - V3)
      final irrCard = NotificationIrregularVerbItem.fromDrill(
        IrregularVerbDrillItem.items.firstWhere((e) => e.v1 == 'choose'),
        random: Random(7),
      );
      expect(irrCard.quiz.options, hasLength(3));
      expect(irrCard.quiz.options[irrCard.quiz.correctIndex], 'chosen');
      final irrPayload = irrCard.buildPayload();
      final parsedIrr = NotificationPayload.parse(irrPayload);
      expect(parsedIrr, isNotNull);
      expect(parsedIrr!.isIrregularVerb, isTrue);
      expect(parsedIrr.targetId, 'choose');
      expect(parsedIrr.correctChoiceIndex, irrCard.quiz.correctIndex);
      expect(
        await notifService.handleNotificationAction(
          actionId: NotificationService.choiceActionIds[irrCard.quiz.correctIndex],
          payload: irrPayload,
          showFeedback: false,
        ),
        isTrue,
      );
    });
  });
}
