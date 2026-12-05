import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/database/seed_service.dart';
import 'package:vien/core/backup/backup_service.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';
import 'package:vien/features/phrases/data/phrases_repository.dart';

void main() {
  late AppDatabase db;
  late VocabularyRepository vocabRepo;
  late PhrasesRepository phrasesRepo;
  late BackupService backupService;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    vocabRepo = VocabularyRepository(db);
    phrasesRepo = PhrasesRepository(db);
    backupService = BackupService(db, vocabRepo, phrasesRepo);

    final seedService = SeedService(db);
    final seedFile = File('assets/seed/initial_seed.json');
    final content = await seedFile.readAsString();
    final seedData = json.decode(content) as Map<String, dynamic>;
    await seedService.seedFromJsonMap(seedData);
  });

  tearDown(() async {
    await db.close();
  });

  group('Phase 6 - Backup & Restore Tests', () {
    test('Export produces valid JSON with correct counts', () async {
      final jsonStr = await backupService.exportToJsonString();
      expect(jsonStr, isNotEmpty);

      final preview = backupService.previewBackup(jsonStr);
      expect(preview.headwordsCount, 3);
      expect(preview.phrasesCount, 2);
      expect(preview.tagsCount, 23);
      expect(preview.questionsCount, 3);
      expect(preview.schemaVersion, 3);
    });

    test(
      'Restore preserves v3 learning fields and supports v1 backups',
      () async {
        // Set v2/v3 fields on one item
        await (db.update(db.learningProgress)
              ..where((p) => p.studyItemId.equals('sense-run-v1')))
            .write(
              const LearningProgressCompanion(
                status: Value('learning'),
                learningStep: Value(2),
                lastSpotCheckAtMs: Value(1700001234000),
                isLeech: Value(1),
                mnemonic: Value('Chạy bộ mỗi sáng'),
                fsrsStability: Value(12.5),
                fsrsDifficulty: Value(5.8),
              ),
            );

        final v3Json = await backupService.exportToJsonString();
        await backupService.restoreFromJsonString(v3Json, replaceMode: true);

        final restored = await (db.select(db.learningProgress)
              ..where((p) => p.studyItemId.equals('sense-run-v1')))
            .getSingle();
        expect(restored.learningStep, 2);
        expect(restored.lastSpotCheckAtMs, 1700001234000);
        expect(restored.isLeech, 1);
        expect(restored.mnemonic, 'Chạy bộ mỗi sáng');
        expect(restored.fsrsStability, 12.5);
        expect(restored.fsrsDifficulty, 5.8);

        // Strip v2/v3 fields to simulate a v1 backup
        final v1Map = json.decode(v3Json) as Map<String, dynamic>;
        v1Map['schemaVersion'] = 1;
        for (final entry in (v1Map['learningProgress'] as List)) {
          final map = entry as Map<String, dynamic>;
          map.remove('learningStep');
          map.remove('lastSpotCheckAtMs');
          map.remove('isLeech');
          map.remove('mnemonic');
          map.remove('fsrsStability');
          map.remove('fsrsDifficulty');
        }
        await backupService.restoreFromJsonString(
          json.encode(v1Map),
          replaceMode: true,
        );
        final v1Restored = await (db.select(db.learningProgress)
              ..where((p) => p.studyItemId.equals('sense-run-v1')))
            .getSingle();
        expect(v1Restored.learningStep, isNull);
        expect(v1Restored.lastSpotCheckAtMs, isNull);
        expect(v1Restored.isLeech, 0);
        expect(v1Restored.mnemonic, isNull);
        expect(v1Restored.fsrsStability, isNull);
        expect(v1Restored.fsrsDifficulty, isNull);
      },
    );

    test(
      'Restore in replace mode successfully restores database content',
      () async {
        final jsonStr = await backupService.exportToJsonString();

        // Clear by restoring in replace mode
        await backupService.restoreFromJsonString(jsonStr, replaceMode: true);

        final headwords = await db.select(db.headwords).get();
        expect(headwords.length, 3);

        final phrases = await db.select(db.phrases).get();
        expect(phrases.length, 2);
      },
    );

    test(
      'Backup and restore preserves user_settings and skips seed_* keys',
      () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.into(db.userSettings).insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: 'grammar_progress_v1',
            valueJson: '{"g1":{"status":"mastered"}}',
            updatedAtMs: now,
          ),
        );
        await db.into(db.userSettings).insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: 'seed_file_version_test',
            valueJson: '9',
            updatedAtMs: now,
          ),
        );

        final jsonStr = await backupService.exportToJsonString();
        final decoded = json.decode(jsonStr) as Map<String, dynamic>;
        final exportedSettings = (decoded['userSettings'] as List)
            .cast<Map<String, dynamic>>();
        expect(
          exportedSettings.any((e) => e['key'] == 'grammar_progress_v1'),
          isTrue,
        );
        expect(
          exportedSettings.any((e) => e['key'] == 'seed_file_version_test'),
          isFalse,
        );

        // Overwrite grammar progress locally, then restore
        await db.into(db.userSettings).insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: 'grammar_progress_v1',
            valueJson: '{}',
            updatedAtMs: now + 1000,
          ),
        );
        await backupService.restoreFromJsonString(jsonStr, replaceMode: true);

        final restored = await (db.select(
          db.userSettings,
        )..where((s) => s.key.equals('grammar_progress_v1'))).getSingle();
        expect(restored.valueJson, '{"g1":{"status":"mastered"}}');
      },
    );
  });
}
