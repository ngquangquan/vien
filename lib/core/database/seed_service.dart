import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app_database.dart';

Map<String, dynamic> _decodeJsonMap(String raw) =>
    json.decode(raw) as Map<String, dynamic>;

/// Manages seeding of initial/updated content into the database.
///
/// Architecture: manifest-based, per-file versioning.
/// - [assets/seed/manifest.json] lists every seed file and its version.
/// - Each file installed version is stored in [user_settings] under key
///   `seed_file:<relative-path>`.
/// - Only files whose manifest version exceeds the installed version are
///   processed — unchanged files are never read after first install.
/// - Large JSON files are parsed in a background isolate via [compute] and
///   written with Drift [Batch] operations to keep UI startup smooth.
///
/// To add new data: edit the relevant file and bump its version in manifest.json.
class SeedService {
  final AppDatabase db;

  static const String _manifestPath = 'assets/seed/manifest.json';
  static const String _seedFileKeyPrefix = 'seed_file:';
  static const int _backgroundDecodeThresholdBytes = 64 * 1024;

  SeedService(this.db);

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Main entry point for production. Reads manifest and seeds only changed files.
  Future<void> seedFromAssets({
    void Function(double progress, String message)? onProgress,
  }) async {
    try {
      final manifestString = await rootBundle.loadString(_manifestPath);
      final manifest = json.decode(manifestString) as Map<String, dynamic>;
      final files = (manifest['files'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final total = files.length;
      var completed = 0;

      for (final entry in files) {
        final relativePath = entry['path'] as String;
        final targetVersion = entry['version'] as int;
        final settingKey = '$_seedFileKeyPrefix$relativePath';

        final installed = await _installedVersion(settingKey);
        if (installed < targetVersion) {
          onProgress?.call(completed / total, 'Đang nạp $relativePath');
          await _processAssetFile(
            'assets/seed/$relativePath',
            settingKey,
            targetVersion,
            // Nothing to prune on first install; skipping it keeps the
            // first launch fast.
            replaceExisting: installed > 0,
          );
        }
        completed++;
        onProgress?.call(
          completed / total,
          'Đã nạp $completed/$total nguồn dữ liệu',
        );
      }
    } catch (e) {
      debugPrint('SeedService: manifest error — $e');
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Test / legacy helpers
  // ---------------------------------------------------------------------------

  /// Used by unit tests: accepts a pre-decoded JSON map and seeds it.
  /// Respects the top-level [version] field via a legacy seed_version gate.
  Future<bool> seedFromJsonMap(Map<String, dynamic> data) async {
    final seedVersion = data['version'] as int? ?? 1;

    final existing = await (db.select(
      db.userSettings,
    )..where((tbl) => tbl.key.equals('seed_version'))).getSingleOrNull();

    if (existing != null) {
      final installed = int.tryParse(existing.valueJson) ?? 0;
      if (installed >= seedVersion) return false;
    }

    await _runSeedTransaction(data, replaceExisting: true);

    final now = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: 'seed_version',
            valueJson: seedVersion.toString(),
            updatedAtMs: now,
          ),
        );
    return true;
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  Future<int> _installedVersion(String settingKey) async {
    final row = await (db.select(
      db.userSettings,
    )..where((t) => t.key.equals(settingKey))).getSingleOrNull();
    return row != null ? (int.tryParse(row.valueJson) ?? 0) : 0;
  }

  Future<void> _processAssetFile(
    String assetPath,
    String settingKey,
    int targetVersion, {
    required bool replaceExisting,
  }) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      final data = raw.length > _backgroundDecodeThresholdBytes
          ? await compute(_decodeJsonMap, raw)
          : _decodeJsonMap(raw);
      await _runSeedTransaction(data, replaceExisting: replaceExisting);

      final now = DateTime.now().millisecondsSinceEpoch;
      await db
          .into(db.userSettings)
          .insertOnConflictUpdate(
            UserSettingsCompanion.insert(
              key: settingKey,
              valueJson: targetVersion.toString(),
              updatedAtMs: now,
            ),
          );
    } catch (e) {
      debugPrint('SeedService: failed to process $assetPath — $e');
      rethrow;
    }
  }

  /// Core seed logic. Processes whichever sections are present in [data]
  /// using batched upserts in strict foreign-key topological order.
  Future<void> _runSeedTransaction(
    Map<String, dynamic> data, {
    bool replaceExisting = false,
  }) async {
    await db.transaction(() async {
      if (replaceExisting) {
        await _pruneStaleSeedData(data);
      }
      final now = DateTime.now().millisecondsSinceEpoch;

      final sourceRows = <ContentSourcesCompanion>[];
      for (final s in _maps(data['sources'])) {
        sourceRows.add(
          ContentSourcesCompanion.insert(
            id: s['id'] as String,
            name: s['name'] as String,
            licence: Value(s['licence'] as String?),
            url: Value(s['url'] as String?),
          ),
        );
      }

      final tagRows = <TagsCompanion>[];
      for (final tag in _maps(data['tags'])) {
        tagRows.add(
          TagsCompanion.insert(
            id: tag['id'] as String,
            slug: tag['slug'] as String,
            name: tag['name'] as String,
            category: tag['category'] as String,
            description: Value(tag['description'] as String?),
          ),
        );
      }

      final headwordRows = <HeadwordsCompanion>[];
      final pronunciationRows = <PronunciationsCompanion>[];
      final inflectionRows = <InflectionsCompanion>[];
      final studyItemRows = <StudyItemsCompanion>[];
      final senseRows = <SensesCompanion>[];
      final itemTagRows = <ItemTagsCompanion>[];
      final exampleRows = <ExamplesCompanion>[];
      final progressRows = <LearningProgressCompanion>[];

      void collectTagsAndExamples(
        Map<String, dynamic> sMap,
        String studyItemId,
      ) {
        for (final tagId in (sMap['tags'] as List<dynamic>? ?? const [])) {
          itemTagRows.add(
            ItemTagsCompanion.insert(
              studyItemId: studyItemId,
              tagId: tagId as String,
            ),
          );
        }
        for (final exMap in _maps(sMap['examples'])) {
          exampleRows.add(
            ExamplesCompanion.insert(
              id: exMap['id'] as String,
              studyItemId: studyItemId,
              englishText: exMap['englishText'] as String,
              vietnameseText: Value(exMap['vietnameseText'] as String?),
              note: Value(exMap['note'] as String?),
              sortOrder: Value(exMap['sortOrder'] as int? ?? 0),
            ),
          );
        }
        progressRows.add(
          LearningProgressCompanion.insert(
            studyItemId: studyItemId,
            status: 'new',
            updatedAtMs: now,
          ),
        );
      }

      for (final hwMap in _maps(data['headwords'])) {
        final hwId = hwMap['id'] as String;
        headwordRows.add(
          HeadwordsCompanion.insert(
            id: hwId,
            spelling: hwMap['spelling'] as String,
            normalizedSpelling: (hwMap['normalizedSpelling'] as String)
                .toLowerCase()
                .trim(),
            homographNo: Value(hwMap['homographNo'] as int? ?? 1),
            cefrLevel: Value(hwMap['cefrLevel'] as String?),
            notes: Value(hwMap['notes'] as String?),
            isArchived: Value(hwMap['isArchived'] as int? ?? 0),
            createdAtMs: hwMap['createdAtMs'] as int? ?? now,
            updatedAtMs: hwMap['updatedAtMs'] as int? ?? now,
          ),
        );

        for (final pMap in _maps(hwMap['pronunciations'])) {
          pronunciationRows.add(
            PronunciationsCompanion.insert(
              id: pMap['id'] as String,
              headwordId: Value(hwId),
              accent: pMap['accent'] as String,
              ipa: Value(pMap['ipa'] as String?),
            ),
          );
        }

        for (final infMap in _maps(hwMap['inflections'])) {
          final inflectionFormType = infMap['form'] as String?;
          final inflectionForm = infMap['value'] as String?;
          if (inflectionFormType == null ||
              inflectionForm == null ||
              inflectionForm.isEmpty) {
            continue;
          }
          inflectionRows.add(
            InflectionsCompanion.insert(
              id: 'inf-$hwId-$inflectionFormType-$inflectionForm',
              headwordId: hwId,
              form: inflectionForm,
              formType: inflectionFormType,
            ),
          );
        }

        for (final sMap in _maps(hwMap['senses'])) {
          final senseId = sMap['id'] as String;
          studyItemRows.add(
            StudyItemsCompanion.insert(
              id: senseId,
              itemType: 'sense',
              createdAtMs: sMap['createdAtMs'] as int? ?? now,
            ),
          );
          senseRows.add(
            SensesCompanion.insert(
              id: senseId,
              headwordId: hwId,
              senseNumber: sMap['senseNumber'] as int,
              partOfSpeech: sMap['partOfSpeech'] as String,
              definitionEn: sMap['definitionEn'] as String,
              meaningVi: Value(sMap['meaningVi'] as String?),
              cefrLevel: Value(sMap['cefrLevel'] as String?),
              registerLabel: Value(sMap['registerLabel'] as String?),
              domainLabel: Value(sMap['domainLabel'] as String?),
              grammarNote: Value(sMap['grammarNote'] as String?),
              usageNote: Value(sMap['usageNote'] as String?),
              isActive: Value(sMap['isActive'] as int? ?? 1),
            ),
          );
          collectTagsAndExamples(sMap, senseId);
        }
      }

      final phraseRows = <PhrasesCompanion>[];
      final phraseSenseRows = <PhraseSensesCompanion>[];
      for (final phMap in _maps(data['phrases'])) {
        final phId = phMap['id'] as String;
        phraseRows.add(
          PhrasesCompanion.insert(
            id: phId,
            phrase: phMap['phrase'] as String,
            normalizedPhrase: (phMap['normalizedPhrase'] as String)
                .toLowerCase()
                .trim(),
            phraseType: phMap['phraseType'] as String,
            cefrLevel: Value(phMap['cefrLevel'] as String?),
            notes: Value(phMap['notes'] as String?),
            isArchived: Value(phMap['isArchived'] as int? ?? 0),
            createdAtMs: phMap['createdAtMs'] as int? ?? now,
            updatedAtMs: phMap['updatedAtMs'] as int? ?? now,
          ),
        );

        for (final sMap in _maps(phMap['senses'])) {
          final senseId = sMap['id'] as String;
          studyItemRows.add(
            StudyItemsCompanion.insert(
              id: senseId,
              itemType: 'phrase_sense',
              createdAtMs: now,
            ),
          );
          phraseSenseRows.add(
            PhraseSensesCompanion.insert(
              id: senseId,
              phraseId: phId,
              senseNumber: Value(sMap['senseNumber'] as int? ?? 1),
              partOfSpeech: Value(sMap['partOfSpeech'] as String?),
              definitionEn: sMap['definitionEn'] as String,
              meaningVi: Value(sMap['meaningVi'] as String?),
              cefrLevel: Value(sMap['cefrLevel'] as String?),
              registerLabel: Value(sMap['registerLabel'] as String?),
              domainLabel: Value(sMap['domainLabel'] as String?),
              grammarNote: Value(sMap['grammarNote'] as String?),
              usageNote: Value(sMap['usageNote'] as String?),
              isActive: Value(sMap['isActive'] as int? ?? 1),
            ),
          );
          collectTagsAndExamples(sMap, senseId);
        }
      }

      final questionRows = <QuestionsCompanion>[];
      final optionRows = <QuestionOptionsCompanion>[];
      for (final qMap in _maps(data['questions'])) {
        final qId = qMap['id'] as String;
        questionRows.add(
          QuestionsCompanion.insert(
            id: qId,
            targetItemId: Value(qMap['targetItemId'] as String?),
            questionType: qMap['questionType'] as String,
            prompt: qMap['prompt'] as String,
            explanation: Value(qMap['explanation'] as String?),
            cefrLevel: Value(qMap['cefrLevel'] as String?),
            contentOrigin: qMap['contentOrigin'] as String,
            isActive: Value(qMap['isActive'] as int? ?? 1),
            createdAtMs: qMap['createdAtMs'] as int? ?? now,
          ),
        );
        for (final optMap in _maps(qMap['options'])) {
          optionRows.add(
            QuestionOptionsCompanion.insert(
              id: optMap['id'] as String,
              questionId: qId,
              optionText: optMap['optionText'] as String,
              sortOrder: optMap['sortOrder'] as int,
              isCorrect: optMap['isCorrect'] as int,
            ),
          );
        }
      }

      await db.batch((batch) {
        if (sourceRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.contentSources, sourceRows);
        }
        if (tagRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.tags, tagRows);
        }
        if (headwordRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.headwords, headwordRows);
        }
        if (phraseRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.phrases, phraseRows);
        }
        if (pronunciationRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.pronunciations, pronunciationRows);
        }
        if (inflectionRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.inflections, inflectionRows);
        }
        if (studyItemRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.studyItems, studyItemRows);
        }
        if (senseRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.senses, senseRows);
        }
        if (phraseSenseRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.phraseSenses, phraseSenseRows);
        }
        if (itemTagRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.itemTags, itemTagRows);
        }
        if (exampleRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.examples, exampleRows);
        }
        if (progressRows.isNotEmpty) {
          // Never overwrite existing user learning progress on re-seed.
          batch.insertAll(
            db.learningProgress,
            progressRows,
            mode: InsertMode.insertOrIgnore,
          );
        }
        if (questionRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.questions, questionRows);
        }
        if (optionRows.isNotEmpty) {
          batch.insertAllOnConflictUpdate(db.questionOptions, optionRows);
        }
      });
    });
  }

  static List<Map<String, dynamic>> _maps(dynamic list) =>
      (list as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

  static List<String> _ids(dynamic list) => [
    for (final m in _maps(list)) m['id'] as String,
  ];

  /// Deletes only the child rows the new seed no longer contains. Rows that
  /// survive keep their id and are upserted afterwards, so user data hanging
  /// off them (learning progress, review events, quiz targets) is preserved.
  /// Never delete the headword / phrase / study item itself here: that cascades
  /// into learning_progress and review_events.
  Future<void> _pruneStaleSeedData(Map<String, dynamic> data) async {
    for (final hw in _maps(data['headwords'])) {
      final hwId = hw['id'] as String;
      await (db.delete(
        db.pronunciations,
      )..where((t) => t.headwordId.equals(hwId))).go();
      await (db.delete(
        db.inflections,
      )..where((t) => t.headwordId.equals(hwId))).go();
      await (db.delete(db.senses)..where(
            (t) => t.headwordId.equals(hwId) & t.id.isNotIn(_ids(hw['senses'])),
          ))
          .go();
      // Free the (headword_id, sense_number) unique key so renumbered senses
      // can be upserted in any order.
      await db.customStatement(
        'UPDATE senses SET sense_number = -sense_number WHERE headword_id = ?',
        [hwId],
      );
      await _pruneSenseChildren(hw['senses']);
    }

    for (final ph in _maps(data['phrases'])) {
      final phId = ph['id'] as String;
      await (db.delete(db.phraseSenses)..where(
            (t) => t.phraseId.equals(phId) & t.id.isNotIn(_ids(ph['senses'])),
          ))
          .go();
      await db.customStatement(
        'UPDATE phrase_senses SET sense_number = -sense_number WHERE phrase_id = ?',
        [phId],
      );
      await _pruneSenseChildren(ph['senses']);
    }

    for (final q in _maps(data['questions'])) {
      await (db.delete(db.questionOptions)..where(
            (t) =>
                t.questionId.equals(q['id'] as String) &
                t.id.isNotIn(_ids(q['options'])),
          ))
          .go();
    }
  }

  Future<void> _pruneSenseChildren(dynamic senses) async {
    for (final s in _maps(senses)) {
      final id = s['id'] as String;
      await (db.delete(db.itemTags)..where((t) => t.studyItemId.equals(id)))
          .go();
      await (db.delete(db.examples)..where(
            (t) => t.studyItemId.equals(id) & t.id.isNotIn(_ids(s['examples'])),
          ))
          .go();
    }
  }
}
