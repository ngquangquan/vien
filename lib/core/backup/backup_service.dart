import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../../features/vocabulary/data/vocabulary_repository.dart';
import '../../features/phrases/data/phrases_repository.dart';

class BackupPreview {
  final int schemaVersion;
  final bool isProgressOnly;
  final int headwordsCount;
  final int phrasesCount;
  final int tagsCount;
  final int questionsCount;
  final int progressCount;
  final int reviewEventsCount;
  final int userSettingsCount;
  final List<String> warnings;

  const BackupPreview({
    required this.schemaVersion,
    this.isProgressOnly = false,
    required this.headwordsCount,
    required this.phrasesCount,
    required this.tagsCount,
    required this.questionsCount,
    required this.progressCount,
    required this.reviewEventsCount,
    this.userSettingsCount = 0,
    this.warnings = const [],
  });
}

class BackupService {
  final AppDatabase db;
  final VocabularyRepository vocabRepo;
  final PhrasesRepository phrasesRepo;

  BackupService(this.db, this.vocabRepo, this.phrasesRepo);

  static const int currentSchemaVersion = 3;

  /// Exports app data to JSON using bulk table reads (zero N+1 queries).
  ///
  /// Set [progressOnly] to `true` for a compact (~few KB) backup containing
  /// only FSRS progress, review history, and `user_settings` (Grammar,
  /// Listening, Speaking, Reading, Custom Passages, Writing Journal, Settings).
  Future<String> exportToJsonString({bool progressOnly = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    final settingsList = await db.select(db.userSettings).get();
    final userSettingsJson = settingsList
        .where((s) => !s.key.startsWith('seed_'))
        .map(
          (s) => {
            'key': s.key,
            'valueJson': s.valueJson,
            'updatedAtMs': s.updatedAtMs,
          },
        )
        .toList();

    final progressList = await db.select(db.learningProgress).get();
    final filteredProgress = progressOnly
        ? progressList.where(
            (p) =>
                p.status != 'new' ||
                p.isFavorite == 1 ||
                p.learningStep != null ||
                p.totalCorrect > 0 ||
                p.totalIncorrect > 0 ||
                (p.mnemonic != null && p.mnemonic!.trim().isNotEmpty),
          )
        : progressList;

    final progressJson = filteredProgress
        .map(
          (p) => {
            'studyItemId': p.studyItemId,
            'status': p.status,
            'repetitionCount': p.repetitionCount,
            'intervalDays': p.intervalDays,
            'easeFactor': p.easeFactor,
            'lapses': p.lapses,
            'dueAtMs': p.dueAtMs,
            'lastReviewedAtMs': p.lastReviewedAtMs,
            'totalCorrect': p.totalCorrect,
            'totalIncorrect': p.totalIncorrect,
            'isFavorite': p.isFavorite,
            'updatedAtMs': p.updatedAtMs,
            'learningStep': p.learningStep,
            'lastSpotCheckAtMs': p.lastSpotCheckAtMs,
            'isLeech': p.isLeech,
            'mnemonic': p.mnemonic,
            'fsrsStability': p.fsrsStability,
            'fsrsDifficulty': p.fsrsDifficulty,
          },
        )
        .toList();

    final reviewsList = await db.select(db.reviewEvents).get();
    final reviewsJson = reviewsList
        .map(
          (r) => {
            'id': r.id,
            'studyItemId': r.studyItemId,
            'questionId': r.questionId,
            'selectedOptionId': r.selectedOptionId,
            'isCorrect': r.isCorrect,
            'quality': r.quality,
            'elapsedMs': r.elapsedMs,
            'studyMode': r.studyMode,
            'answeredAtMs': r.answeredAtMs,
          },
        )
        .toList();

    if (progressOnly) {
      final exportMap = {
        'schemaVersion': currentSchemaVersion,
        'backupType': 'progress_only',
        'exportedAt': now,
        'tags': const <Map<String, dynamic>>[],
        'headwords': const <Map<String, dynamic>>[],
        'phrases': const <Map<String, dynamic>>[],
        'questions': const <Map<String, dynamic>>[],
        'learningProgress': progressJson,
        'reviewEvents': reviewsJson,
        'userSettings': userSettingsJson,
      };
      return const JsonEncoder.withIndent('  ').convert(exportMap);
    }

    // Full export via flat table reads + in-memory grouping (eliminates N+1)
    final tags = await db.select(db.tags).get();
    final headwords = await db.select(db.headwords).get();
    final pronunciations = await db.select(db.pronunciations).get();
    final inflections = await db.select(db.inflections).get();
    final senses =
        await (db.select(db.senses)
              ..orderBy([(s) => OrderingTerm(expression: s.senseNumber)]))
            .get();
    final phrases = await db.select(db.phrases).get();
    final phraseSenses =
        await (db.select(db.phraseSenses)
              ..orderBy([(s) => OrderingTerm(expression: s.senseNumber)]))
            .get();
    final itemTags = await db.select(db.itemTags).get();
    final examples =
        await (db.select(db.examples)
              ..orderBy([(e) => OrderingTerm(expression: e.sortOrder)]))
            .get();
    final questions = await db.select(db.questions).get();
    final questionOptions =
        await (db.select(db.questionOptions)
              ..orderBy([(o) => OrderingTerm(expression: o.sortOrder)]))
            .get();

    final pronsByHw = <String, List<Pronunciation>>{};
    for (final p in pronunciations) {
      final hwId = p.headwordId;
      if (hwId != null) pronsByHw.putIfAbsent(hwId, () => []).add(p);
    }
    final infsByHw = <String, List<Inflection>>{};
    for (final inf in inflections) {
      infsByHw.putIfAbsent(inf.headwordId, () => []).add(inf);
    }
    final sensesByHw = <String, List<Sense>>{};
    for (final s in senses) {
      sensesByHw.putIfAbsent(s.headwordId, () => []).add(s);
    }
    final phraseSensesByPh = <String, List<PhraseSense>>{};
    for (final s in phraseSenses) {
      phraseSensesByPh.putIfAbsent(s.phraseId, () => []).add(s);
    }
    final tagIdsByItem = <String, List<String>>{};
    for (final it in itemTags) {
      tagIdsByItem.putIfAbsent(it.studyItemId, () => []).add(it.tagId);
    }
    final examplesByItem = <String, List<Example>>{};
    for (final ex in examples) {
      examplesByItem.putIfAbsent(ex.studyItemId, () => []).add(ex);
    }
    final optionsByQ = <String, List<QuestionOption>>{};
    for (final opt in questionOptions) {
      optionsByQ.putIfAbsent(opt.questionId, () => []).add(opt);
    }

    final tagsJson = tags
        .map(
          (t) => {
            'id': t.id,
            'slug': t.slug,
            'name': t.name,
            'category': t.category,
            'description': t.description,
          },
        )
        .toList();

    final headwordsJson = headwords
        .map(
          (hw) => {
            'id': hw.id,
            'spelling': hw.spelling,
            'normalizedSpelling': hw.normalizedSpelling,
            'homographNo': hw.homographNo,
            'cefrLevel': hw.cefrLevel,
            'notes': hw.notes,
            'isArchived': hw.isArchived,
            'createdAtMs': hw.createdAtMs,
            'updatedAtMs': hw.updatedAtMs,
            'pronunciations': (pronsByHw[hw.id] ?? const [])
                .map(
                  (p) => {
                    'id': p.id,
                    'accent': p.accent,
                    'ipa': p.ipa,
                    'sourceNote': p.sourceNote,
                    'licenceNote': p.licenceNote,
                  },
                )
                .toList(),
            'inflections': (infsByHw[hw.id] ?? const [])
                .map(
                  (inf) => {
                    'id': inf.id,
                    'form': inf.form,
                    'formType': inf.formType,
                  },
                )
                .toList(),
            'senses': (sensesByHw[hw.id] ?? const [])
                .map(
                  (s) => {
                    'id': s.id,
                    'senseNumber': s.senseNumber,
                    'partOfSpeech': s.partOfSpeech,
                    'definitionEn': s.definitionEn,
                    'meaningVi': s.meaningVi,
                    'cefrLevel': s.cefrLevel,
                    'registerLabel': s.registerLabel,
                    'domainLabel': s.domainLabel,
                    'grammarNote': s.grammarNote,
                    'usageNote': s.usageNote,
                    'isActive': s.isActive,
                    'tags': tagIdsByItem[s.id] ?? const <String>[],
                    'examples': (examplesByItem[s.id] ?? const [])
                        .map(
                          (ex) => {
                            'id': ex.id,
                            'englishText': ex.englishText,
                            'vietnameseText': ex.vietnameseText,
                            'note': ex.note,
                            'sortOrder': ex.sortOrder,
                          },
                        )
                        .toList(),
                  },
                )
                .toList(),
          },
        )
        .toList();

    final phrasesJson = phrases
        .map(
          (ph) => {
            'id': ph.id,
            'phrase': ph.phrase,
            'normalizedPhrase': ph.normalizedPhrase,
            'phraseType': ph.phraseType,
            'cefrLevel': ph.cefrLevel,
            'notes': ph.notes,
            'isArchived': ph.isArchived,
            'createdAtMs': ph.createdAtMs,
            'updatedAtMs': ph.updatedAtMs,
            'senses': (phraseSensesByPh[ph.id] ?? const [])
                .map(
                  (s) => {
                    'id': s.id,
                    'senseNumber': s.senseNumber,
                    'partOfSpeech': s.partOfSpeech,
                    'definitionEn': s.definitionEn,
                    'meaningVi': s.meaningVi,
                    'cefrLevel': s.cefrLevel,
                    'registerLabel': s.registerLabel,
                    'domainLabel': s.domainLabel,
                    'grammarNote': s.grammarNote,
                    'usageNote': s.usageNote,
                    'isActive': s.isActive,
                    'tags': tagIdsByItem[s.id] ?? const <String>[],
                    'examples': (examplesByItem[s.id] ?? const [])
                        .map(
                          (ex) => {
                            'id': ex.id,
                            'englishText': ex.englishText,
                            'vietnameseText': ex.vietnameseText,
                            'note': ex.note,
                            'sortOrder': ex.sortOrder,
                          },
                        )
                        .toList(),
                  },
                )
                .toList(),
          },
        )
        .toList();

    final questionsJson = questions
        .map(
          (q) => {
            'id': q.id,
            'targetItemId': q.targetItemId,
            'questionType': q.questionType,
            'prompt': q.prompt,
            'explanation': q.explanation,
            'cefrLevel': q.cefrLevel,
            'contentOrigin': q.contentOrigin,
            'isActive': q.isActive,
            'createdAtMs': q.createdAtMs,
            'options': (optionsByQ[q.id] ?? const [])
                .map(
                  (o) => {
                    'id': o.id,
                    'optionText': o.optionText,
                    'sortOrder': o.sortOrder,
                    'isCorrect': o.isCorrect,
                  },
                )
                .toList(),
          },
        )
        .toList();

    final exportMap = {
      'schemaVersion': currentSchemaVersion,
      'backupType': 'full',
      'exportedAt': now,
      'tags': tagsJson,
      'headwords': headwordsJson,
      'phrases': phrasesJson,
      'questions': questionsJson,
      'learningProgress': progressJson,
      'reviewEvents': reviewsJson,
      'userSettings': userSettingsJson,
    };

    return const JsonEncoder.withIndent('  ').convert(exportMap);
  }

  BackupPreview previewBackup(String jsonString) {
    final Map<String, dynamic> data =
        json.decode(jsonString) as Map<String, dynamic>;
    final version =
        data['schemaVersion'] as int? ?? (data['version'] as int? ?? 1);

    final tags = (data['tags'] as List<dynamic>?) ?? [];
    final headwords = (data['headwords'] as List<dynamic>?) ?? [];
    final phrases = (data['phrases'] as List<dynamic>?) ?? [];
    final questions = (data['questions'] as List<dynamic>?) ?? [];
    final progress = (data['learningProgress'] as List<dynamic>?) ?? [];
    final reviews = (data['reviewEvents'] as List<dynamic>?) ?? [];
    final userSettings = (data['userSettings'] as List<dynamic>?) ?? [];

    final isProgressOnly =
        data['backupType'] == 'progress_only' ||
        (headwords.isEmpty &&
            phrases.isEmpty &&
            (progress.isNotEmpty ||
                reviews.isNotEmpty ||
                userSettings.isNotEmpty));

    final List<String> warnings = [];
    if (version > currentSchemaVersion) {
      warnings.add(
        'Phiên bản bản sao lưu ($version) mới hơn phiên bản ứng dụng hiện tại ($currentSchemaVersion).',
      );
    }

    return BackupPreview(
      schemaVersion: version,
      isProgressOnly: isProgressOnly,
      headwordsCount: headwords.length,
      phrasesCount: phrases.length,
      tagsCount: tags.length,
      questionsCount: questions.length,
      progressCount: progress.length,
      reviewEventsCount: reviews.length,
      userSettingsCount: userSettings.length,
      warnings: warnings,
    );
  }

  Future<void> restoreFromJsonString(
    String jsonString, {
    bool replaceMode = false,
  }) async {
    final Map<String, dynamic> data =
        json.decode(jsonString) as Map<String, dynamic>;

    final tags = (data['tags'] as List<dynamic>?) ?? [];
    final headwords = (data['headwords'] as List<dynamic>?) ?? [];
    final phrases = (data['phrases'] as List<dynamic>?) ?? [];
    final questions = (data['questions'] as List<dynamic>?) ?? [];
    final progress = (data['learningProgress'] as List<dynamic>?) ?? [];
    final reviews = (data['reviewEvents'] as List<dynamic>?) ?? [];
    final settings = (data['userSettings'] as List<dynamic>?) ?? [];

    final isProgressOnly =
        data['backupType'] == 'progress_only' ||
        (headwords.isEmpty &&
            phrases.isEmpty &&
            (progress.isNotEmpty || reviews.isNotEmpty || settings.isNotEmpty));

    await db.transaction(() async {
      final now = DateTime.now().millisecondsSinceEpoch;

      if (replaceMode) {
        if (isProgressOnly) {
          // Safe replace for progress-only backups: preserve dictionary tables
          // and reset existing learningProgress rows to 'new' so unstarted
          // status queries remain intact, then overlay backup rows below.
          await db.delete(db.reviewEvents).go();
          await db.update(db.learningProgress).write(
            LearningProgressCompanion(
              status: const Value('new'),
              repetitionCount: const Value(0),
              intervalDays: const Value(0.0),
              easeFactor: const Value(2.5),
              lapses: const Value(0),
              dueAtMs: const Value(null),
              lastReviewedAtMs: const Value(null),
              totalCorrect: const Value(0),
              totalIncorrect: const Value(0),
              isFavorite: const Value(0),
              updatedAtMs: Value(now),
              learningStep: const Value(null),
              lastSpotCheckAtMs: const Value(null),
              isLeech: const Value(0),
              mnemonic: const Value(null),
              fsrsStability: const Value(null),
              fsrsDifficulty: const Value(null),
            ),
          );
        } else {
          // Full replace: clear existing user data atomically
          await db.delete(db.reviewEvents).go();
          await db.delete(db.learningProgress).go();
          await db.delete(db.questionOptions).go();
          await db.delete(db.questions).go();
          await db.delete(db.examples).go();
          await db.delete(db.itemTags).go();
          await db.delete(db.senses).go();
          await db.delete(db.phraseSenses).go();
          await db.delete(db.studyItems).go();
          await db.delete(db.pronunciations).go();
          await db.delete(db.inflections).go();
          await db.delete(db.headwords).go();
          await db.delete(db.phrases).go();
          await db.delete(db.tags).go();
        }
      }

      // Collect companions in strict FK order for batched SQLite insertion
      final tagRows = <TagsCompanion>[];
      for (final t in tags) {
        final tm = t as Map<String, dynamic>;
        tagRows.add(
          TagsCompanion.insert(
            id: tm['id'] as String,
            slug: tm['slug'] as String,
            name: tm['name'] as String,
            category: tm['category'] as String,
            description: Value(tm['description'] as String?),
          ),
        );
      }

      final hwRows = <HeadwordsCompanion>[];
      final pronRows = <PronunciationsCompanion>[];
      final infRows = <InflectionsCompanion>[];
      final studyItemRows = <StudyItemsCompanion>[];
      final senseRows = <SensesCompanion>[];
      final phraseRows = <PhrasesCompanion>[];
      final phraseSenseRows = <PhraseSensesCompanion>[];
      final itemTagRows = <ItemTagsCompanion>[];
      final exampleRows = <ExamplesCompanion>[];
      final questionRows = <QuestionsCompanion>[];
      final optionRows = <QuestionOptionsCompanion>[];

      for (final hw in headwords) {
        final hm = hw as Map<String, dynamic>;
        final hwId = hm['id'] as String;
        hwRows.add(
          HeadwordsCompanion.insert(
            id: hwId,
            spelling: hm['spelling'] as String,
            normalizedSpelling: (hm['normalizedSpelling'] as String)
                .toLowerCase(),
            homographNo: Value(hm['homographNo'] as int? ?? 1),
            cefrLevel: Value(hm['cefrLevel'] as String?),
            notes: Value(hm['notes'] as String?),
            isArchived: Value(hm['isArchived'] as int? ?? 0),
            createdAtMs: hm['createdAtMs'] as int? ?? now,
            updatedAtMs: hm['updatedAtMs'] as int? ?? now,
          ),
        );

        for (final p in (hm['pronunciations'] as List<dynamic>?) ?? const []) {
          final pm = p as Map<String, dynamic>;
          pronRows.add(
            PronunciationsCompanion.insert(
              id: pm['id'] as String,
              headwordId: Value(hwId),
              accent: pm['accent'] as String,
              ipa: Value(pm['ipa'] as String?),
              sourceNote: Value(pm['sourceNote'] as String?),
              licenceNote: Value(pm['licenceNote'] as String?),
            ),
          );
        }

        for (final inf in (hm['inflections'] as List<dynamic>?) ?? const []) {
          final im = inf as Map<String, dynamic>;
          infRows.add(
            InflectionsCompanion.insert(
              id: im['id'] as String,
              headwordId: hwId,
              form: im['form'] as String,
              formType: im['formType'] as String,
            ),
          );
        }

        for (final s in (hm['senses'] as List<dynamic>?) ?? const []) {
          final sm = s as Map<String, dynamic>;
          final senseId = sm['id'] as String;
          studyItemRows.add(
            StudyItemsCompanion.insert(
              id: senseId,
              itemType: 'sense',
              createdAtMs: now,
            ),
          );
          senseRows.add(
            SensesCompanion.insert(
              id: senseId,
              headwordId: hwId,
              senseNumber: sm['senseNumber'] as int,
              partOfSpeech: sm['partOfSpeech'] as String,
              definitionEn: sm['definitionEn'] as String,
              meaningVi: Value(sm['meaningVi'] as String?),
              cefrLevel: Value(sm['cefrLevel'] as String?),
              registerLabel: Value(sm['registerLabel'] as String?),
              domainLabel: Value(sm['domainLabel'] as String?),
              grammarNote: Value(sm['grammarNote'] as String?),
              usageNote: Value(sm['usageNote'] as String?),
              isActive: Value(sm['isActive'] as int? ?? 1),
            ),
          );
          for (final tid in (sm['tags'] as List<dynamic>?) ?? const []) {
            itemTagRows.add(
              ItemTagsCompanion.insert(
                studyItemId: senseId,
                tagId: tid as String,
              ),
            );
          }
          for (final ex in (sm['examples'] as List<dynamic>?) ?? const []) {
            final em = ex as Map<String, dynamic>;
            exampleRows.add(
              ExamplesCompanion.insert(
                id: em['id'] as String,
                studyItemId: senseId,
                englishText: em['englishText'] as String,
                vietnameseText: Value(em['vietnameseText'] as String?),
                note: Value(em['note'] as String?),
                sortOrder: Value(em['sortOrder'] as int? ?? 0),
              ),
            );
          }
        }
      }

      for (final ph in phrases) {
        final pm = ph as Map<String, dynamic>;
        final phId = pm['id'] as String;
        phraseRows.add(
          PhrasesCompanion.insert(
            id: phId,
            phrase: pm['phrase'] as String,
            normalizedPhrase: (pm['normalizedPhrase'] as String).toLowerCase(),
            phraseType: pm['phraseType'] as String,
            cefrLevel: Value(pm['cefrLevel'] as String?),
            notes: Value(pm['notes'] as String?),
            isArchived: Value(pm['isArchived'] as int? ?? 0),
            createdAtMs: pm['createdAtMs'] as int? ?? now,
            updatedAtMs: pm['updatedAtMs'] as int? ?? now,
          ),
        );

        for (final s in (pm['senses'] as List<dynamic>?) ?? const []) {
          final sm = s as Map<String, dynamic>;
          final senseId = sm['id'] as String;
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
              senseNumber: Value(sm['senseNumber'] as int? ?? 1),
              partOfSpeech: Value(sm['partOfSpeech'] as String?),
              definitionEn: sm['definitionEn'] as String,
              meaningVi: Value(sm['meaningVi'] as String?),
              cefrLevel: Value(sm['cefrLevel'] as String?),
              registerLabel: Value(sm['registerLabel'] as String?),
              domainLabel: Value(sm['domainLabel'] as String?),
              grammarNote: Value(sm['grammarNote'] as String?),
              usageNote: Value(sm['usageNote'] as String?),
              isActive: Value(sm['isActive'] as int? ?? 1),
            ),
          );
          for (final tid in (sm['tags'] as List<dynamic>?) ?? const []) {
            itemTagRows.add(
              ItemTagsCompanion.insert(
                studyItemId: senseId,
                tagId: tid as String,
              ),
            );
          }
          for (final ex in (sm['examples'] as List<dynamic>?) ?? const []) {
            final em = ex as Map<String, dynamic>;
            exampleRows.add(
              ExamplesCompanion.insert(
                id: em['id'] as String,
                studyItemId: senseId,
                englishText: em['englishText'] as String,
                vietnameseText: Value(em['vietnameseText'] as String?),
                note: Value(em['note'] as String?),
                sortOrder: Value(em['sortOrder'] as int? ?? 0),
              ),
            );
          }
        }
      }

      for (final q in questions) {
        final qm = q as Map<String, dynamic>;
        final qId = qm['id'] as String;
        questionRows.add(
          QuestionsCompanion.insert(
            id: qId,
            targetItemId: Value(qm['targetItemId'] as String?),
            questionType: qm['questionType'] as String,
            prompt: qm['prompt'] as String,
            explanation: Value(qm['explanation'] as String?),
            cefrLevel: Value(qm['cefrLevel'] as String?),
            contentOrigin: qm['contentOrigin'] as String,
            isActive: Value(qm['isActive'] as int? ?? 1),
            createdAtMs: qm['createdAtMs'] as int? ?? now,
          ),
        );
        for (final opt in (qm['options'] as List<dynamic>?) ?? const []) {
          final om = opt as Map<String, dynamic>;
          optionRows.add(
            QuestionOptionsCompanion.insert(
              id: om['id'] as String,
              questionId: qId,
              optionText: om['optionText'] as String,
              sortOrder: om['sortOrder'] as int,
              isCorrect: om['isCorrect'] as int,
            ),
          );
        }
      }

      await db.batch((b) {
        if (tagRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.tags, tagRows);
        }
        if (hwRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.headwords, hwRows);
        }
        if (pronRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.pronunciations, pronRows);
        }
        if (infRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.inflections, infRows);
        }
        if (studyItemRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.studyItems, studyItemRows);
        }
        if (senseRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.senses, senseRows);
        }
        if (phraseRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.phrases, phraseRows);
        }
        if (phraseSenseRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.phraseSenses, phraseSenseRows);
        }
        if (itemTagRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.itemTags, itemTagRows);
        }
        if (exampleRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.examples, exampleRows);
        }
        if (questionRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.questions, questionRows);
        }
        if (optionRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.questionOptions, optionRows);
        }
      });

      // When restoring progress-only backups, filter to existing studyItemIds
      // and null out missing questionId/selectedOptionId so cross-version
      // restores never violate foreign keys while keeping streak history intact.
      Set<String>? validStudyItemIds;
      Set<String>? validQuestionIds;
      Set<String>? validOptionIds;
      if (isProgressOnly) {
        final existingItems = await (db.selectOnly(
          db.studyItems,
        )..addColumns([db.studyItems.id])).get();
        validStudyItemIds = {
          for (final row in existingItems) row.read(db.studyItems.id)!,
        };
        final existingQs = await (db.selectOnly(
          db.questions,
        )..addColumns([db.questions.id])).get();
        validQuestionIds = {
          for (final row in existingQs) row.read(db.questions.id)!,
        };
        final existingOpts = await (db.selectOnly(
          db.questionOptions,
        )..addColumns([db.questionOptions.id])).get();
        validOptionIds = {
          for (final row in existingOpts) row.read(db.questionOptions.id)!,
        };
      }

      final progressRows = <LearningProgressCompanion>[];
      for (final p in progress) {
        final pm = p as Map<String, dynamic>;
        final itemId = pm['studyItemId'] as String;
        if (validStudyItemIds != null && !validStudyItemIds.contains(itemId)) {
          continue;
        }
        progressRows.add(
          LearningProgressCompanion.insert(
            studyItemId: itemId,
            status: pm['status'] as String,
            repetitionCount: Value(pm['repetitionCount'] as int? ?? 0),
            intervalDays: Value(
              (pm['intervalDays'] as num?)?.toDouble() ?? 0.0,
            ),
            easeFactor: Value((pm['easeFactor'] as num?)?.toDouble() ?? 2.5),
            lapses: Value(pm['lapses'] as int? ?? 0),
            dueAtMs: Value(pm['dueAtMs'] as int?),
            lastReviewedAtMs: Value(pm['lastReviewedAtMs'] as int?),
            totalCorrect: Value(pm['totalCorrect'] as int? ?? 0),
            totalIncorrect: Value(pm['totalIncorrect'] as int? ?? 0),
            isFavorite: Value(pm['isFavorite'] as int? ?? 0),
            updatedAtMs: pm['updatedAtMs'] as int? ?? now,
            learningStep: Value(pm['learningStep'] as int?),
            lastSpotCheckAtMs: Value(pm['lastSpotCheckAtMs'] as int?),
            isLeech: Value(pm['isLeech'] as int? ?? 0),
            mnemonic: Value(pm['mnemonic'] as String?),
            fsrsStability: Value((pm['fsrsStability'] as num?)?.toDouble()),
            fsrsDifficulty: Value((pm['fsrsDifficulty'] as num?)?.toDouble()),
          ),
        );
      }

      final reviewRows = <ReviewEventsCompanion>[];
      for (final r in reviews) {
        final rm = r as Map<String, dynamic>;
        final itemId = rm['studyItemId'] as String;
        if (validStudyItemIds != null && !validStudyItemIds.contains(itemId)) {
          continue;
        }
        var qId = rm['questionId'] as String?;
        var optId = rm['selectedOptionId'] as String?;
        if (validQuestionIds != null &&
            qId != null &&
            !validQuestionIds.contains(qId)) {
          qId = null;
          optId = null;
        }
        if (validOptionIds != null &&
            optId != null &&
            !validOptionIds.contains(optId)) {
          optId = null;
        }
        reviewRows.add(
          ReviewEventsCompanion.insert(
            id: rm['id'] as String,
            studyItemId: itemId,
            questionId: Value(qId),
            selectedOptionId: Value(optId),
            isCorrect: Value(rm['isCorrect'] as int?),
            quality: Value(rm['quality'] as int?),
            elapsedMs: Value(rm['elapsedMs'] as int?),
            studyMode: rm['studyMode'] as String,
            answeredAtMs: rm['answeredAtMs'] as int,
          ),
        );
      }

      // 7. User settings (preferences, grammar & reading progress; skip seed_* keys)
      if (replaceMode && settings.isNotEmpty) {
        await (db.delete(
          db.userSettings,
        )..where((s) => s.key.like('seed_%').not())).go();
      }
      final settingRows = <UserSettingsCompanion>[];
      for (final s in settings) {
        final sm = s as Map<String, dynamic>;
        final key = sm['key'] as String?;
        final valueJson = sm['valueJson'] as String?;
        if (key == null || valueJson == null || key.startsWith('seed_')) {
          continue;
        }
        settingRows.add(
          UserSettingsCompanion.insert(
            key: key,
            valueJson: valueJson,
            updatedAtMs: sm['updatedAtMs'] as int? ?? now,
          ),
        );
      }

      await db.batch((b) {
        if (progressRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.learningProgress, progressRows);
        }
        if (reviewRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.reviewEvents, reviewRows);
        }
        if (settingRows.isNotEmpty) {
          b.insertAllOnConflictUpdate(db.userSettings, settingRows);
        }
      });
    });
  }
}
