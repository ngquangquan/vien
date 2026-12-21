import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/sentence_cleaner.dart';

class DialogueProgressRecord {
  final String dialogueId;
  final int completedCount;
  final double bestAccuracy;
  final int lastPracticedAtMs;

  const DialogueProgressRecord({
    required this.dialogueId,
    required this.completedCount,
    required this.bestAccuracy,
    required this.lastPracticedAtMs,
  });

  Map<String, dynamic> toJson() => {
    'dialogueId': dialogueId,
    'completedCount': completedCount,
    'bestAccuracy': bestAccuracy,
    'lastPracticedAtMs': lastPracticedAtMs,
  };

  factory DialogueProgressRecord.fromJson(Map<String, dynamic> json) {
    return DialogueProgressRecord(
      dialogueId: json['dialogueId'] as String? ?? '',
      completedCount: json['completedCount'] as int? ?? 0,
      bestAccuracy: (json['bestAccuracy'] as num?)?.toDouble() ?? 0.0,
      lastPracticedAtMs: json['lastPracticedAtMs'] as int? ?? 0,
    );
  }
}

class MissedSpeakingSentence {
  final String id;
  final String targetWord;
  final String sentenceEn;
  final String sentenceVi;
  final String meaningVi;
  final String? cefrLevel;
  final String source; // 'shadowing' | 'dictation'
  final double lastAccuracy;

  const MissedSpeakingSentence({
    required this.id,
    required this.targetWord,
    required this.sentenceEn,
    required this.sentenceVi,
    required this.meaningVi,
    this.cefrLevel,
    required this.source,
    required this.lastAccuracy,
  });

  SpeakingPracticeItem toPracticeItem() => SpeakingPracticeItem(
    id: id,
    targetWord: targetWord,
    sentenceEn: sentenceEn,
    sentenceVi: sentenceVi,
    meaningVi: meaningVi,
    cefrLevel: cefrLevel,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'targetWord': targetWord,
    'sentenceEn': sentenceEn,
    'sentenceVi': sentenceVi,
    'meaningVi': meaningVi,
    'cefrLevel': cefrLevel,
    'source': source,
    'lastAccuracy': lastAccuracy,
  };

  factory MissedSpeakingSentence.fromJson(Map<String, dynamic> json) {
    return MissedSpeakingSentence(
      id: json['id'] as String? ?? '',
      targetWord: json['targetWord'] as String? ?? '',
      sentenceEn: json['sentenceEn'] as String? ?? '',
      sentenceVi: json['sentenceVi'] as String? ?? '',
      meaningVi: json['meaningVi'] as String? ?? '',
      cefrLevel: json['cefrLevel'] as String?,
      source: json['source'] as String? ?? 'shadowing',
      lastAccuracy: (json['lastAccuracy'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class SpeakingListeningProgress {
  final int totalShadowingAttempts;
  final double shadowingAccuracySum;
  final int totalDictationAttempts;
  final double dictationAccuracySum;
  final Map<String, DialogueProgressRecord> dialogueProgress;
  final List<MissedSpeakingSentence> missedSentences;

  const SpeakingListeningProgress({
    this.totalShadowingAttempts = 0,
    this.shadowingAccuracySum = 0.0,
    this.totalDictationAttempts = 0,
    this.dictationAccuracySum = 0.0,
    this.dialogueProgress = const {},
    this.missedSentences = const [],
  });

  static const SpeakingListeningProgress empty = SpeakingListeningProgress();

  double get avgShadowingAccuracy => totalShadowingAttempts <= 0
      ? 0.0
      : (shadowingAccuracySum / totalShadowingAttempts).clamp(0.0, 1.0);

  double get avgDictationAccuracy => totalDictationAttempts <= 0
      ? 0.0
      : (dictationAccuracySum / totalDictationAttempts).clamp(0.0, 1.0);

  int get completedDialoguesCount =>
      dialogueProgress.values.where((d) => d.completedCount > 0).length;

  List<MissedSpeakingSentence> missedBySource(String source) =>
      missedSentences.where((m) => m.source == source).toList();

  Map<String, dynamic> toJson() => {
    'totalShadowingAttempts': totalShadowingAttempts,
    'shadowingAccuracySum': shadowingAccuracySum,
    'totalDictationAttempts': totalDictationAttempts,
    'dictationAccuracySum': dictationAccuracySum,
    'dialogueProgress': {
      for (final e in dialogueProgress.entries) e.key: e.value.toJson(),
    },
    'missedSentences': [for (final m in missedSentences) m.toJson()],
  };

  factory SpeakingListeningProgress.fromJson(Map<String, dynamic> json) {
    final rawDlg = json['dialogueProgress'];
    final dlgMap = <String, DialogueProgressRecord>{};
    if (rawDlg is Map) {
      for (final entry in rawDlg.entries) {
        if (entry.value is Map) {
          dlgMap[entry.key.toString()] = DialogueProgressRecord.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    final rawMissed = json['missedSentences'];
    final missed = <MissedSpeakingSentence>[];
    if (rawMissed is List) {
      for (final item in rawMissed) {
        if (item is Map) {
          missed.add(
            MissedSpeakingSentence.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return SpeakingListeningProgress(
      totalShadowingAttempts: json['totalShadowingAttempts'] as int? ?? 0,
      shadowingAccuracySum:
          (json['shadowingAccuracySum'] as num?)?.toDouble() ?? 0.0,
      totalDictationAttempts: json['totalDictationAttempts'] as int? ?? 0,
      dictationAccuracySum:
          (json['dictationAccuracySum'] as num?)?.toDouble() ?? 0.0,
      dialogueProgress: dlgMap,
      missedSentences: missed,
    );
  }
}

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
  static const String _progressSettingKey = 'speaking_progress_v1';
  static const int _maxMissedSentences = 20;

  final AppDatabase db;

  SpeakingRepository(this.db);

  Future<SpeakingListeningProgress> getProgress() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_progressSettingKey))).getSingleOrNull();
    if (row == null) return SpeakingListeningProgress.empty;
    try {
      final decoded = json.decode(row.valueJson);
      if (decoded is Map<String, dynamic>) {
        return SpeakingListeningProgress.fromJson(decoded);
      }
      return SpeakingListeningProgress.empty;
    } catch (_) {
      return SpeakingListeningProgress.empty;
    }
  }

  Future<void> _saveProgress(SpeakingListeningProgress progress) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _progressSettingKey,
            valueJson: json.encode(progress.toJson()),
            updatedAtMs: nowMs,
          ),
        );
  }

  List<MissedSpeakingSentence> _updateMissedList(
    List<MissedSpeakingSentence> current, {
    required SpeakingPracticeItem item,
    required String source,
    required double accuracy,
  }) {
    final updated = current
        .where((m) => !(m.id == item.id && m.source == source))
        .toList();
    if (accuracy < 0.8) {
      updated.insert(
        0,
        MissedSpeakingSentence(
          id: item.id,
          targetWord: item.targetWord,
          sentenceEn: item.sentenceEn,
          sentenceVi: item.sentenceVi,
          meaningVi: item.meaningVi,
          cefrLevel: item.cefrLevel,
          source: source,
          lastAccuracy: accuracy,
        ),
      );
    }
    return updated.take(_maxMissedSentences).toList();
  }

  Future<SpeakingListeningProgress> recordShadowingResult({
    required SpeakingPracticeItem item,
    required double accuracy,
  }) async {
    final clamped = accuracy.clamp(0.0, 1.0);
    final prev = await getProgress();
    final updated = SpeakingListeningProgress(
      totalShadowingAttempts: prev.totalShadowingAttempts + 1,
      shadowingAccuracySum: prev.shadowingAccuracySum + clamped,
      totalDictationAttempts: prev.totalDictationAttempts,
      dictationAccuracySum: prev.dictationAccuracySum,
      dialogueProgress: prev.dialogueProgress,
      missedSentences: _updateMissedList(
        prev.missedSentences,
        item: item,
        source: 'shadowing',
        accuracy: clamped,
      ),
    );
    await _saveProgress(updated);
    return updated;
  }

  Future<SpeakingListeningProgress> recordDictationResult({
    required SpeakingPracticeItem item,
    required double accuracy,
  }) async {
    final clamped = accuracy.clamp(0.0, 1.0);
    final prev = await getProgress();
    final updated = SpeakingListeningProgress(
      totalShadowingAttempts: prev.totalShadowingAttempts,
      shadowingAccuracySum: prev.shadowingAccuracySum,
      totalDictationAttempts: prev.totalDictationAttempts + 1,
      dictationAccuracySum: prev.dictationAccuracySum + clamped,
      dialogueProgress: prev.dialogueProgress,
      missedSentences: _updateMissedList(
        prev.missedSentences,
        item: item,
        source: 'dictation',
        accuracy: clamped,
      ),
    );
    await _saveProgress(updated);
    return updated;
  }

  Future<SpeakingListeningProgress> recordDialogueResult({
    required String dialogueId,
    required double accuracy,
  }) async {
    final clamped = accuracy.clamp(0.0, 1.0);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prev = await getProgress();
    final map = Map<String, DialogueProgressRecord>.from(prev.dialogueProgress);
    final old = map[dialogueId];
    map[dialogueId] = DialogueProgressRecord(
      dialogueId: dialogueId,
      completedCount: (old?.completedCount ?? 0) + 1,
      bestAccuracy: clamped > (old?.bestAccuracy ?? 0.0)
          ? clamped
          : (old?.bestAccuracy ?? clamped),
      lastPracticedAtMs: nowMs,
    );
    final updated = SpeakingListeningProgress(
      totalShadowingAttempts: prev.totalShadowingAttempts,
      shadowingAccuracySum: prev.shadowingAccuracySum,
      totalDictationAttempts: prev.totalDictationAttempts,
      dictationAccuracySum: prev.dictationAccuracySum,
      dialogueProgress: map,
      missedSentences: prev.missedSentences,
    );
    await _saveProgress(updated);
    return updated;
  }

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
