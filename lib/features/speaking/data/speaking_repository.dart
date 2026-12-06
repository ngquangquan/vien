import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/sentence_cleaner.dart';

class SpeakingPracticeItem {
  final String id;
  final String targetWord;
  final String sentenceEn;
  final String sentenceVi;
  final String meaningVi;
  final String? cefrLevel;
  final List<Pronunciation> pronunciations;

  const SpeakingPracticeItem({
    required this.id,
    required this.targetWord,
    required this.sentenceEn,
    required this.sentenceVi,
    required this.meaningVi,
    required this.cefrLevel,
    this.pronunciations = const [],
  });
}

class SpeakingRepository {
  final AppDatabase db;

  SpeakingRepository(this.db);

  Future<List<SpeakingPracticeItem>> getPracticeSentences({
    int limit = 20,
    List<String> preferredCefr = const [],
  }) async {
    if (limit <= 0) return const [];
    final normalizedCefr = preferredCefr
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    Future<List<SpeakingPracticeItem>> queryBatch(List<String> cefrFilter) async {
      final results = <SpeakingPracticeItem>[];
      final itemHeadwordIds = <String, String>{};
      final itemSenseIds = <String, String>{};
      final seenIds = <String>{};

      Expression<bool> wordWhere =
          db.senses.isActive.equals(1) &
          db.headwords.isArchived.equals(0) &
          db.examples.englishText.length.isBiggerThanValue(4);
      if (cefrFilter.isNotEmpty) {
        wordWhere =
            wordWhere &
            (db.senses.cefrLevel.isIn(cefrFilter) |
                (db.senses.cefrLevel.isNull() &
                    db.headwords.cefrLevel.isIn(cefrFilter)));
      }

      final wordRows =
          await (db.select(db.examples).join([
                innerJoin(
                  db.senses,
                  db.senses.id.equalsExp(db.examples.studyItemId),
                ),
                innerJoin(
                  db.headwords,
                  db.headwords.id.equalsExp(db.senses.headwordId),
                ),
              ])
                ..where(wordWhere)
                ..orderBy([OrderingTerm.random()])
                ..limit(limit * 5))
              .get();

      final phraseQuota = limit >= 4 ? (limit / 4).round() : 0;
      final wordQuota = limit - phraseQuota;

      for (final row in wordRows) {
        if (results.length >= wordQuota) break;
        final ex = row.readTable(db.examples);
        final cleanedSentence = cleanSentenceForSpeaking(ex.englishText);
        if (cleanedSentence == null) continue;
        final sense = row.readTable(db.senses);
        final hw = row.readTable(db.headwords);
        if (!seenIds.add(hw.id)) continue;
        itemHeadwordIds[ex.id] = hw.id;
        itemSenseIds[ex.id] = sense.id;
        results.add(
          SpeakingPracticeItem(
            id: ex.id,
            targetWord: hw.spelling,
            sentenceEn: cleanedSentence,
            sentenceVi: (ex.vietnameseText ?? '').trim(),
            meaningVi: (sense.meaningVi?.trim().isNotEmpty == true)
                ? sense.meaningVi!.trim()
                : sense.definitionEn.trim(),
            cefrLevel: sense.cefrLevel ?? hw.cefrLevel,
          ),
        );
      }

      if (results.length < limit) {
        Expression<bool> phraseWhere =
            db.phraseSenses.isActive.equals(1) &
            db.phrases.isArchived.equals(0) &
            db.examples.englishText.length.isBiggerThanValue(4);
        if (cefrFilter.isNotEmpty) {
          phraseWhere =
              phraseWhere &
              (db.phraseSenses.cefrLevel.isIn(cefrFilter) |
                  (db.phraseSenses.cefrLevel.isNull() &
                      db.phrases.cefrLevel.isIn(cefrFilter)));
        }

        final phraseRows =
            await (db.select(db.examples).join([
                  innerJoin(
                    db.phraseSenses,
                    db.phraseSenses.id.equalsExp(db.examples.studyItemId),
                  ),
                  innerJoin(
                    db.phrases,
                    db.phrases.id.equalsExp(db.phraseSenses.phraseId),
                  ),
                ])
                  ..where(phraseWhere)
                  ..orderBy([OrderingTerm.random()])
                  ..limit(limit * 2))
                .get();

        for (final row in phraseRows) {
          if (results.length >= limit) break;
          final ex = row.readTable(db.examples);
          final cleanedSentence = cleanSentenceForSpeaking(ex.englishText);
          if (cleanedSentence == null) continue;
          final ps = row.readTable(db.phraseSenses);
          final phrase = row.readTable(db.phrases);
          if (!seenIds.add(phrase.id)) continue;
          itemSenseIds[ex.id] = ps.id;
          results.add(
            SpeakingPracticeItem(
              id: ex.id,
              targetWord: phrase.phrase,
              sentenceEn: cleanedSentence,
              sentenceVi: (ex.vietnameseText ?? '').trim(),
              meaningVi: (ps.meaningVi?.trim().isNotEmpty == true)
                  ? ps.meaningVi!.trim()
                  : ps.definitionEn.trim(),
              cefrLevel: ps.cefrLevel ?? phrase.cefrLevel,
            ),
          );
        }
      }

      // If phrases didn't fill the remaining slots, top up with extra word examples.
      if (results.length < limit) {
        for (final row in wordRows) {
          if (results.length >= limit) break;
          final ex = row.readTable(db.examples);
          final cleanedSentence = cleanSentenceForSpeaking(ex.englishText);
          if (cleanedSentence == null) continue;
          final sense = row.readTable(db.senses);
          final hw = row.readTable(db.headwords);
          if (!seenIds.add(hw.id)) continue;
          results.add(
            SpeakingPracticeItem(
              id: ex.id,
              targetWord: hw.spelling,
              sentenceEn: cleanedSentence,
              sentenceVi: (ex.vietnameseText ?? '').trim(),
              meaningVi: (sense.meaningVi?.trim().isNotEmpty == true)
                  ? sense.meaningVi!.trim()
                  : sense.definitionEn.trim(),
              cefrLevel: sense.cefrLevel ?? hw.cefrLevel,
            ),
          );
        }
      }

      // Hydrate IPA pronunciations for all picked items in one query.
      final headwordIds = itemHeadwordIds.values.toSet();
      final senseIds = itemSenseIds.values.toSet();
      if (results.isNotEmpty &&
          (headwordIds.isNotEmpty || senseIds.isNotEmpty)) {
        final pronRows = await (db.select(db.pronunciations)
              ..where((p) {
                Expression<bool>? expr;
                if (senseIds.isNotEmpty) {
                  expr = p.senseId.isIn(senseIds);
                }
                if (headwordIds.isNotEmpty) {
                  final hwExpr = p.headwordId.isIn(headwordIds);
                  expr = expr == null ? hwExpr : (expr | hwExpr);
                }
                return expr!;
              }))
            .get();
        final pronBySense = <String, List<Pronunciation>>{};
        final pronByHw = <String, List<Pronunciation>>{};
        for (final p in pronRows) {
          if (p.ipa == null || p.ipa!.trim().isEmpty) continue;
          if (p.senseId != null) {
            pronBySense.putIfAbsent(p.senseId!, () => []).add(p);
          }
          if (p.headwordId != null) {
            pronByHw.putIfAbsent(p.headwordId!, () => []).add(p);
          }
        }
        for (var i = 0; i < results.length; i++) {
          final item = results[i];
          final sId = itemSenseIds[item.id];
          final hId = itemHeadwordIds[item.id];
          final senseProns = sId == null ? null : pronBySense[sId];
          final hwProns = hId == null ? null : pronByHw[hId];
          final resolved = (senseProns != null && senseProns.isNotEmpty)
              ? senseProns
              : (hwProns ?? const <Pronunciation>[]);
          if (resolved.isNotEmpty) {
            results[i] = SpeakingPracticeItem(
              id: item.id,
              targetWord: item.targetWord,
              sentenceEn: item.sentenceEn,
              sentenceVi: item.sentenceVi,
              meaningVi: item.meaningVi,
              cefrLevel: item.cefrLevel,
              pronunciations: resolved,
            );
          }
        }
      }

      results.shuffle();
      return results;
    }

    var list = await queryBatch(normalizedCefr);
    if (list.isEmpty && normalizedCefr.isNotEmpty) {
      list = await queryBatch(const []);
    }
    return list;
  }
}
