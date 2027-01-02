import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/study_item_store.dart';
import '../domain/models/vocabulary_models.dart';

class VocabularyRepository {
  final AppDatabase db;
  final _uuid = const Uuid();
  late final _items = StudyItemStore(db);

  VocabularyRepository(this.db);

  Stream<List<Headword>> watchHeadwords(VocabularyFilter filter) {
    return _buildHeadwordsQuery(filter).watch();
  }

  Future<List<Headword>> searchHeadwords(VocabularyFilter filter) {
    return _buildHeadwordsQuery(filter).get();
  }

  SimpleSelectStatement<$HeadwordsTable, Headword> _buildHeadwordsQuery(
    VocabularyFilter filter,
  ) {
    final query = db.select(db.headwords);

    query.where((tbl) {
      final List<Expression<bool>> predicates = [];

      predicates.add(tbl.isArchived.equals(filter.onlyArchived ? 1 : 0));

      if (filter.query != null && filter.query!.trim().isNotEmpty) {
        final rawTerm = filter.query!.trim().toLowerCase();
        final searchPattern = '%$rawTerm%';

        final hwMatchingMeaning = db.selectOnly(db.senses)
          ..addColumns([db.senses.headwordId])
          ..where(
            db.senses.definitionEn.lower().like(searchPattern) |
                db.senses.meaningVi.lower().like(searchPattern),
          );

        predicates.add(
          tbl.normalizedSpelling.like(searchPattern) |
              tbl.id.isInQuery(hwMatchingMeaning),
        );
      }

      if (filter.cefrLevels.isNotEmpty) {
        final hwMatchingCefr = db.selectOnly(db.senses)
          ..addColumns([db.senses.headwordId])
          ..where(db.senses.cefrLevel.isIn(filter.cefrLevels));

        predicates.add(tbl.id.isInQuery(hwMatchingCefr));
      }

      if (filter.partsOfSpeech.isNotEmpty) {
        final hwMatchingPos = db.selectOnly(db.senses)
          ..addColumns([db.senses.headwordId])
          ..where(db.senses.partOfSpeech.isIn(filter.partsOfSpeech));

        predicates.add(tbl.id.isInQuery(hwMatchingPos));
      }

      if (filter.tagIds.isNotEmpty) {
        final senseIdsWithTags = db.selectOnly(db.itemTags)
          ..addColumns([db.itemTags.studyItemId])
          ..where(db.itemTags.tagId.isIn(filter.tagIds));

        final hwWithTags = db.selectOnly(db.senses)
          ..addColumns([db.senses.headwordId])
          ..where(db.senses.id.isInQuery(senseIdsWithTags));

        predicates.add(tbl.id.isInQuery(hwWithTags));
      }

      if (filter.isFavorite != null) {
        final favSenseIds = db.selectOnly(db.learningProgress)
          ..addColumns([db.learningProgress.studyItemId])
          ..where(
            db.learningProgress.isFavorite.equals(filter.isFavorite! ? 1 : 0),
          );

        final hwWithFav = db.selectOnly(db.senses)
          ..addColumns([db.senses.headwordId])
          ..where(db.senses.id.isInQuery(favSenseIds));

        predicates.add(tbl.id.isInQuery(hwWithFav));
      }

      if (filter.statusFilter != LearningStatusFilter.all) {
        final lp = db.learningProgress;
        final Expression<bool> lpCond = switch (filter.statusFilter) {
          LearningStatusFilter.unstarted => lp.status.equals('new'),
          LearningStatusFilter.learning =>
            lp.status.isIn(const ['learning', 'review']),
          LearningStatusFilter.leech => lp.isLeech.equals(1),
          LearningStatusFilter.mastered => lp.status.equals('mastered'),
          LearningStatusFilter.all => const Constant(true),
        };
        final matchingSenseIds = db.selectOnly(lp)
          ..addColumns([lp.studyItemId])
          ..where(lpCond);
        final matchingHwIds = db.selectOnly(db.senses)
          ..addColumns([db.senses.headwordId])
          ..where(db.senses.id.isInQuery(matchingSenseIds));
        predicates.add(tbl.id.isInQuery(matchingHwIds));
      }

      return Expression.and(predicates);
    });

    final term = filter.query?.trim().toLowerCase() ?? '';
    query.orderBy([
      // Meaning matches are noisy: keep spelling matches (prefix first) on top.
      if (term.isNotEmpty) ...[
        (tbl) => OrderingTerm.desc(tbl.normalizedSpelling.like('$term%')),
        (tbl) => OrderingTerm.desc(tbl.normalizedSpelling.like('%$term%')),
      ],
      (tbl) => OrderingTerm(expression: tbl.spelling),
    ]);
    return query;
  }

  Future<HeadwordDetail?> getHeadwordDetail(String id) async {
    final headword = await (db.select(
      db.headwords,
    )..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    if (headword == null) return null;

    final pronunciations = await (db.select(
      db.pronunciations,
    )..where((tbl) => tbl.headwordId.equals(id))).get();
    final inflections = await (db.select(
      db.inflections,
    )..where((tbl) => tbl.headwordId.equals(id))).get();

    final sensesRows =
        await (db.select(db.senses)
              ..where((tbl) => tbl.headwordId.equals(id))
              ..orderBy([(s) => OrderingTerm(expression: s.senseNumber)]))
            .get();

    final List<SenseDetail> senseDetails = [];

    for (final s in sensesRows) {
      final item = await _items.load(s.id);
      senseDetails.add(
        SenseDetail(
          sense: s,
          examples: item.examples,
          tags: item.tags,
          progress: item.progress,
        ),
      );
    }

    return HeadwordDetail(
      headword: headword,
      pronunciations: pronunciations,
      inflections: inflections,
      senses: senseDetails,
    );
  }

  Future<String> saveHeadword(HeadwordDetail detail) async {
    final spelling = detail.headword.spelling.trim();
    if (spelling.isEmpty) {
      throw ArgumentError('Từ vựng không được để trống.');
    }
    final normalized = spelling.toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;
    final hwId = detail.headword.id.trim().isEmpty
        ? _uuid.v4()
        : detail.headword.id;

    if (detail.senses.isEmpty) {
      throw ArgumentError('Mỗi từ vựng phải có ít nhất một nét nghĩa (sense).');
    }

    for (final s in detail.senses) {
      if (s.sense.partOfSpeech.trim().isEmpty) {
        throw ArgumentError('Mỗi nghĩa phải có từ loại (Part of Speech).');
      }
      if (s.sense.definitionEn.trim().isEmpty) {
        throw ArgumentError(
          'Định nghĩa tiếng Anh (definition_en) là bắt buộc cho mỗi nghĩa.',
        );
      }
    }

    await db.transaction(() async {
      await db
          .into(db.headwords)
          .insertOnConflictUpdate(
            HeadwordsCompanion.insert(
              id: hwId,
              spelling: spelling,
              normalizedSpelling: normalized,
              homographNo: Value(detail.headword.homographNo),
              cefrLevel: Value(detail.headword.cefrLevel),
              notes: Value(detail.headword.notes),
              isArchived: Value(detail.headword.isArchived),
              createdAtMs: detail.headword.createdAtMs == 0
                  ? now
                  : detail.headword.createdAtMs,
              updatedAtMs: now,
            ),
          );

      // Clean existing pronunciations & inflections for full overwrite
      await (db.delete(
        db.pronunciations,
      )..where((p) => p.headwordId.equals(hwId))).go();
      for (final p in detail.pronunciations) {
        await db
            .into(db.pronunciations)
            .insert(
              PronunciationsCompanion.insert(
                id: p.id.trim().isEmpty ? _uuid.v4() : p.id,
                headwordId: Value(hwId),
                accent: p.accent,
                ipa: Value(p.ipa),
                sourceNote: Value(p.sourceNote),
                licenceNote: Value(p.licenceNote),
              ),
            );
      }

      await (db.delete(
        db.inflections,
      )..where((inf) => inf.headwordId.equals(hwId))).go();
      for (final inf in detail.inflections) {
        await db
            .into(db.inflections)
            .insert(
              InflectionsCompanion.insert(
                id: inf.id.trim().isEmpty ? _uuid.v4() : inf.id,
                headwordId: hwId,
                form: inf.form.trim(),
                formType: inf.formType.trim(),
              ),
            );
      }

      // Senses handling
      final existingSenses = await (db.select(
        db.senses,
      )..where((s) => s.headwordId.equals(hwId))).get();
      final existingSenseIds = existingSenses.map((s) => s.id).toSet();
      final newSenseIds = detail.senses
          .map((s) => s.sense.id)
          .where((id) => id.isNotEmpty)
          .toSet();

      // Delete removed senses
      final sensesToDelete = existingSenseIds.difference(newSenseIds);
      for (final senseId in sensesToDelete) {
        await (db.delete(db.senses)..where((s) => s.id.equals(senseId))).go();
      }

      int senseNumber = 1;
      for (final s in detail.senses) {
        final senseId = s.sense.id.trim().isEmpty ? _uuid.v4() : s.sense.id;

        await _items.save(
          senseId,
          itemType: 'sense',
          tags: s.tags,
          examples: s.examples,
          now: now,
        );

        await db
            .into(db.senses)
            .insertOnConflictUpdate(
              SensesCompanion.insert(
                id: senseId,
                headwordId: hwId,
                senseNumber: senseNumber++,
                partOfSpeech: s.sense.partOfSpeech.trim(),
                definitionEn: s.sense.definitionEn.trim(),
                meaningVi: Value(s.sense.meaningVi?.trim()),
                cefrLevel: Value(s.sense.cefrLevel?.trim()),
                registerLabel: Value(s.sense.registerLabel?.trim()),
                domainLabel: Value(s.sense.domainLabel?.trim()),
                grammarNote: Value(s.sense.grammarNote?.trim()),
                usageNote: Value(s.sense.usageNote?.trim()),
                isActive: Value(s.sense.isActive),
              ),
            );
      }
    });

    return hwId;
  }

  Future<void> archiveHeadword(String id, bool archive) async {
    await (db.update(db.headwords)..where((h) => h.id.equals(id))).write(
      HeadwordsCompanion(
        isArchived: Value(archive ? 1 : 0),
        updatedAtMs: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<int> deleteHeadword(String id) async {
    return (db.delete(db.headwords)..where((h) => h.id.equals(id))).go();
  }

  Future<void> toggleFavorite(String studyItemId) async {
    final progress = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();
    final now = DateTime.now().millisecondsSinceEpoch;

    if (progress == null) {
      await db
          .into(db.learningProgress)
          .insert(
            LearningProgressCompanion.insert(
              studyItemId: studyItemId,
              status: 'new',
              isFavorite: const Value(1),
              updatedAtMs: now,
            ),
          );
    } else {
      final newFav = progress.isFavorite == 1 ? 0 : 1;
      await (db.update(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals(studyItemId))).write(
        LearningProgressCompanion(
          isFavorite: Value(newFav),
          updatedAtMs: Value(now),
        ),
      );
    }
  }

  /// Pushes a word sense directly into the user's focused working set
  /// (`learningStep = 0`) so it appears immediately in the next review session.
  Future<void> addSenseToWorkingSet(String studyItemId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final progress = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

    if (progress == null) {
      await db
          .into(db.learningProgress)
          .insert(
            LearningProgressCompanion.insert(
              studyItemId: studyItemId,
              status: 'learning',
              learningStep: const Value(0),
              updatedAtMs: now,
            ),
          );
    } else {
      await (db.update(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals(studyItemId))).write(
        LearningProgressCompanion(
          status: Value(progress.status == 'new' ? 'learning' : progress.status),
          learningStep: Value(progress.learningStep ?? 0),
          updatedAtMs: Value(now),
        ),
      );
    }
  }

  Future<void> markSenseAsMastered(String studyItemId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    const masteredDays = 180.0;
    final dueAt = now + (masteredDays * 86400 * 1000).round();
    final current = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

    await db
        .into(db.learningProgress)
        .insertOnConflictUpdate(
          LearningProgressCompanion.insert(
            studyItemId: studyItemId,
            status: 'mastered',
            repetitionCount: const Value(5),
            intervalDays: const Value(masteredDays),
            easeFactor: const Value(2.5),
            lapses: Value(current?.lapses ?? 0),
            dueAtMs: Value(dueAt),
            lastReviewedAtMs: Value(now),
            totalCorrect: Value((current?.totalCorrect ?? 0) + 1),
            totalIncorrect: Value(current?.totalIncorrect ?? 0),
            isFavorite: Value(current?.isFavorite ?? 0),
            updatedAtMs: now,
            learningStep: const Value(null),
            isLeech: const Value(0),
            mnemonic: Value(current?.mnemonic),
            fsrsStability: const Value(masteredDays),
            fsrsDifficulty: const Value(3.0),
          ),
        );
  }

  Future<void> resetSenseProgress(String studyItemId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final current = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

    await db
        .into(db.learningProgress)
        .insertOnConflictUpdate(
          LearningProgressCompanion.insert(
            studyItemId: studyItemId,
            status: 'new',
            repetitionCount: const Value(0),
            intervalDays: const Value(0.0),
            easeFactor: const Value(2.5),
            lapses: const Value(0),
            dueAtMs: const Value(null),
            lastReviewedAtMs: const Value(null),
            totalCorrect: const Value(0),
            totalIncorrect: const Value(0),
            isFavorite: Value(current?.isFavorite ?? 0),
            updatedAtMs: now,
            learningStep: const Value(null),
            lastSpotCheckAtMs: const Value(null),
            isLeech: const Value(0),
            mnemonic: Value(current?.mnemonic),
            fsrsStability: const Value(null),
            fsrsDifficulty: const Value(null),
          ),
        );
  }

  /// Finds offline idioms, phrasal verbs, collocations, and expressions that
  /// contain [spelling] as a whole word (word-boundary match, never substring
  /// false positives like "get" inside "together").
  Future<List<RelatedPhraseSummary>> getRelatedPhrasesForWord(
    String spelling, {
    int limit = 12,
  }) async {
    final cleaned = spelling.trim().toLowerCase();
    if (cleaned.length < 2) return const [];

    final candidates =
        await (db.select(db.phrases)
              ..where(
                (p) =>
                    p.isArchived.equals(0) &
                    p.normalizedPhrase.like('%$cleaned%'),
              )
              ..orderBy([(p) => OrderingTerm(expression: p.phrase)])
              ..limit(limit * 5))
            .get();

    if (candidates.isEmpty) return const [];

    final boundary = RegExp(
      r'(?:^|[^a-z])' + RegExp.escape(cleaned) + r'(?:$|[^a-z])',
    );
    final matched = candidates
        .where((p) {
          final norm = p.normalizedPhrase.trim();
          return norm != cleaned && boundary.hasMatch(norm);
        })
        .take(limit)
        .toList();

    if (matched.isEmpty) return const [];

    final phraseIds = matched.map((p) => p.id).toList();
    final senses =
        await (db.select(db.phraseSenses)
              ..where((s) => s.phraseId.isIn(phraseIds))
              ..orderBy([(s) => OrderingTerm(expression: s.senseNumber)]))
            .get();

    final firstSenseByPhrase = <String, PhraseSense>{};
    for (final s in senses) {
      firstSenseByPhrase.putIfAbsent(s.phraseId, () => s);
    }

    return [
      for (final p in matched)
        RelatedPhraseSummary(
          phrase: p,
          meaningVi: firstSenseByPhrase[p.id]?.meaningVi,
          definitionEn: firstSenseByPhrase[p.id]?.definitionEn,
        ),
    ];
  }
}
