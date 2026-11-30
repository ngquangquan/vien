import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/settings/data/settings_repository.dart';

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
              status: 'new',
              dueAtMs: Value(dueAtMs),
              updatedAtMs: now,
            ),
          );
    }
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
  });
}
