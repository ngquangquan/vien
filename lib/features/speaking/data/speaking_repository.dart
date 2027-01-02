import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/study_item_store.dart';
import '../domain/sentence_cleaner.dart';

class DialogueProgressRecord {
  final String dialogueId;
  final int completedCount;
  final double bestAccuracy;
  final int highestLevelCompleted; // 1 = guided, 2 = semi-guided, 3 = blind
  final int lastPracticedAtMs;

  const DialogueProgressRecord({
    required this.dialogueId,
    required this.completedCount,
    required this.bestAccuracy,
    this.highestLevelCompleted = 1,
    required this.lastPracticedAtMs,
  });

  Map<String, dynamic> toJson() => {
    'dialogueId': dialogueId,
    'completedCount': completedCount,
    'bestAccuracy': bestAccuracy,
    'highestLevelCompleted': highestLevelCompleted,
    'lastPracticedAtMs': lastPracticedAtMs,
  };

  factory DialogueProgressRecord.fromJson(Map<String, dynamic> json) {
    return DialogueProgressRecord(
      dialogueId: json['dialogueId'] as String? ?? '',
      completedCount: json['completedCount'] as int? ?? 0,
      bestAccuracy: (json['bestAccuracy'] as num?)?.toDouble() ?? 0.0,
      highestLevelCompleted: json['highestLevelCompleted'] as int? ?? 1,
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
  final String source; // 'shadowing' | 'dictation' | 'reflex'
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
  final int totalClozeAttempts;
  final double clozeAccuracySum;
  final int totalReflexAttempts;
  final int reflexFluentCount;
  final int pronunciationCorrect;
  final int pronunciationTotal;
  final int? lastListeningAtMs;
  final int? lastSpeakingAtMs;
  final Map<String, DialogueProgressRecord> dialogueProgress;
  final List<MissedSpeakingSentence> missedSentences;

  const SpeakingListeningProgress({
    this.totalShadowingAttempts = 0,
    this.shadowingAccuracySum = 0.0,
    this.totalDictationAttempts = 0,
    this.dictationAccuracySum = 0.0,
    this.totalClozeAttempts = 0,
    this.clozeAccuracySum = 0.0,
    this.totalReflexAttempts = 0,
    this.reflexFluentCount = 0,
    this.pronunciationCorrect = 0,
    this.pronunciationTotal = 0,
    this.lastListeningAtMs,
    this.lastSpeakingAtMs,
    this.dialogueProgress = const {},
    this.missedSentences = const [],
  });

  static const SpeakingListeningProgress empty = SpeakingListeningProgress();

  SpeakingListeningProgress copyWith({
    int? totalShadowingAttempts,
    double? shadowingAccuracySum,
    int? totalDictationAttempts,
    double? dictationAccuracySum,
    int? totalClozeAttempts,
    double? clozeAccuracySum,
    int? totalReflexAttempts,
    int? reflexFluentCount,
    int? pronunciationCorrect,
    int? pronunciationTotal,
    int? lastListeningAtMs,
    int? lastSpeakingAtMs,
    Map<String, DialogueProgressRecord>? dialogueProgress,
    List<MissedSpeakingSentence>? missedSentences,
  }) {
    return SpeakingListeningProgress(
      totalShadowingAttempts:
          totalShadowingAttempts ?? this.totalShadowingAttempts,
      shadowingAccuracySum: shadowingAccuracySum ?? this.shadowingAccuracySum,
      totalDictationAttempts:
          totalDictationAttempts ?? this.totalDictationAttempts,
      dictationAccuracySum: dictationAccuracySum ?? this.dictationAccuracySum,
      totalClozeAttempts: totalClozeAttempts ?? this.totalClozeAttempts,
      clozeAccuracySum: clozeAccuracySum ?? this.clozeAccuracySum,
      totalReflexAttempts: totalReflexAttempts ?? this.totalReflexAttempts,
      reflexFluentCount: reflexFluentCount ?? this.reflexFluentCount,
      pronunciationCorrect: pronunciationCorrect ?? this.pronunciationCorrect,
      pronunciationTotal: pronunciationTotal ?? this.pronunciationTotal,
      lastListeningAtMs: lastListeningAtMs ?? this.lastListeningAtMs,
      lastSpeakingAtMs: lastSpeakingAtMs ?? this.lastSpeakingAtMs,
      dialogueProgress: dialogueProgress ?? this.dialogueProgress,
      missedSentences: missedSentences ?? this.missedSentences,
    );
  }

  double get avgShadowingAccuracy => totalShadowingAttempts <= 0
      ? 0.0
      : (shadowingAccuracySum / totalShadowingAttempts).clamp(0.0, 1.0);

  double get avgDictationAccuracy => totalDictationAttempts <= 0
      ? 0.0
      : (dictationAccuracySum / totalDictationAttempts).clamp(0.0, 1.0);

  double get avgClozeAccuracy => totalClozeAttempts <= 0
      ? 0.0
      : (clozeAccuracySum / totalClozeAttempts).clamp(0.0, 1.0);

  double get reflexFluencyRate => totalReflexAttempts <= 0
      ? 0.0
      : (reflexFluentCount / totalReflexAttempts).clamp(0.0, 1.0);

  double get pronunciationAccuracy => pronunciationTotal <= 0
      ? 0.0
      : (pronunciationCorrect / pronunciationTotal).clamp(0.0, 1.0);

  int get completedDialoguesCount => dialogueProgress.entries
      .where((e) => !e.key.startsWith('br-') && e.value.completedCount > 0)
      .length;

  int get completedBranchingCount => dialogueProgress.entries
      .where((e) => e.key.startsWith('br-') && e.value.completedCount > 0)
      .length;

  List<MissedSpeakingSentence> missedBySource(String source) =>
      missedSentences.where((m) => m.source == source).toList();

  Map<String, dynamic> toJson() => {
    'totalShadowingAttempts': totalShadowingAttempts,
    'shadowingAccuracySum': shadowingAccuracySum,
    'totalDictationAttempts': totalDictationAttempts,
    'dictationAccuracySum': dictationAccuracySum,
    'totalClozeAttempts': totalClozeAttempts,
    'clozeAccuracySum': clozeAccuracySum,
    'totalReflexAttempts': totalReflexAttempts,
    'reflexFluentCount': reflexFluentCount,
    'pronunciationCorrect': pronunciationCorrect,
    'pronunciationTotal': pronunciationTotal,
    if (lastListeningAtMs != null) 'lastListeningAtMs': lastListeningAtMs,
    if (lastSpeakingAtMs != null) 'lastSpeakingAtMs': lastSpeakingAtMs,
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
      totalClozeAttempts: json['totalClozeAttempts'] as int? ?? 0,
      clozeAccuracySum:
          (json['clozeAccuracySum'] as num?)?.toDouble() ?? 0.0,
      totalReflexAttempts: json['totalReflexAttempts'] as int? ?? 0,
      reflexFluentCount: json['reflexFluentCount'] as int? ?? 0,
      pronunciationCorrect: json['pronunciationCorrect'] as int? ?? 0,
      pronunciationTotal: json['pronunciationTotal'] as int? ?? 0,
      lastListeningAtMs: json['lastListeningAtMs'] as int?,
      lastSpeakingAtMs: json['lastSpeakingAtMs'] as int?,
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
  static const int _maxMissedPerSource = 20;
  static const _uuid = Uuid();

  final AppDatabase db;
  late final _studyItems = StudyItemStore(db);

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
    final others = current.where((m) => m.source != source).toList();
    final sameSource = current
        .where((m) => m.source == source && m.id != item.id)
        .toList();
    if (accuracy < 0.8) {
      sameSource.insert(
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
    return [...sameSource.take(_maxMissedPerSource), ...others];
  }

  Future<SpeakingListeningProgress> recordShadowingResult({
    required SpeakingPracticeItem item,
    required double accuracy,
  }) async {
    final clamped = accuracy.clamp(0.0, 1.0);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prev = await getProgress();
    final updated = prev.copyWith(
      totalShadowingAttempts: prev.totalShadowingAttempts + 1,
      shadowingAccuracySum: prev.shadowingAccuracySum + clamped,
      lastSpeakingAtMs: nowMs,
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
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prev = await getProgress();
    final updated = prev.copyWith(
      totalDictationAttempts: prev.totalDictationAttempts + 1,
      dictationAccuracySum: prev.dictationAccuracySum + clamped,
      lastListeningAtMs: nowMs,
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

  Future<SpeakingListeningProgress> recordListeningClozeResult({
    required double accuracy,
  }) async {
    final clamped = accuracy.clamp(0.0, 1.0);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prev = await getProgress();
    final updated = prev.copyWith(
      totalClozeAttempts: prev.totalClozeAttempts + 1,
      clozeAccuracySum: prev.clozeAccuracySum + clamped,
      lastListeningAtMs: nowMs,
    );
    await _saveProgress(updated);
    return updated;
  }

  Future<SpeakingListeningProgress> recordReflexResult({
    required SpeakingPracticeItem item,
    required bool fluent,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prev = await getProgress();
    final updated = prev.copyWith(
      totalReflexAttempts: prev.totalReflexAttempts + 1,
      reflexFluentCount: prev.reflexFluentCount + (fluent ? 1 : 0),
      lastSpeakingAtMs: nowMs,
      missedSentences: _updateMissedList(
        prev.missedSentences,
        item: item,
        source: 'reflex',
        accuracy: fluent ? 1.0 : 0.0,
      ),
    );
    await _saveProgress(updated);
    return updated;
  }

  Future<SpeakingListeningProgress> recordPronunciationResult({
    required bool correct,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prev = await getProgress();
    final updated = prev.copyWith(
      pronunciationCorrect: prev.pronunciationCorrect + (correct ? 1 : 0),
      pronunciationTotal: prev.pronunciationTotal + 1,
      lastSpeakingAtMs: nowMs,
    );
    await _saveProgress(updated);
    return updated;
  }

  Future<SpeakingListeningProgress> recordDialogueResult({
    required String dialogueId,
    required double accuracy,
    int level = 1,
  }) async {
    final clamped = accuracy.clamp(0.0, 1.0);
    final clampedLevel = level.clamp(1, 3);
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
      highestLevelCompleted: clampedLevel > (old?.highestLevelCompleted ?? 0)
          ? clampedLevel
          : (old?.highestLevelCompleted ?? clampedLevel),
      lastPracticedAtMs: nowMs,
    );
    final updated = prev.copyWith(
      dialogueProgress: map,
      lastSpeakingAtMs: nowMs,
    );
    await _saveProgress(updated);
    return updated;
  }

  /// Strips trailing ellipsis (`...` / `…`) so saved spoken frames work cleanly
  /// in FSRS Cloze masking, typing hints, and TTS.
  static String cleanExpressionForFsrs(String raw) {
    return raw
        .trim()
        .replaceAll(RegExp(r'(\.\.\.|…)+[?!.,]*$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String normalizeExpressionKey(String raw) =>
      cleanExpressionForFsrs(raw).toLowerCase();

  /// Returns normalized keys of expressions/phrases already saved in the
  /// local phrase library (for showing "Đã lưu FSRS" badges offline).
  Future<Set<String>> getSavedExpressionSet() async {
    final rows = await (db.select(
      db.phrases,
    )..where((p) => p.isArchived.equals(0))).get();
    return rows.map((r) => normalizeExpressionKey(r.normalizedPhrase)).toSet();
  }

  /// Saves a dialogue key expression into the offline `phrases` / FSRS
  /// learning deck (`status: 'learning'`). If the phrase already exists,
  /// promotes its first sense into the active learning set instead of
  /// duplicating rows.
  ///
  /// Returns `true` if newly added or promoted to learning, `false` if it was
  /// already in active learning/review/mastered.
  Future<bool> saveExpressionToFsrs({
    required String expression,
    required String cefrLevel,
    String? exampleEn,
    String? exampleVi,
    String? dialogueTitleVi,
  }) async {
    final cleanExpr = cleanExpressionForFsrs(expression);
    if (cleanExpr.isEmpty) return false;
    final normalized = cleanExpr.toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;

    final existing = await (db.select(
      db.phrases,
    )..where((p) => p.normalizedPhrase.equals(normalized))).getSingleOrNull();

    if (existing != null) {
      final firstSense =
          await (db.select(db.phraseSenses)
                ..where((s) => s.phraseId.equals(existing.id))
                ..orderBy([(s) => OrderingTerm(expression: s.senseNumber)])
                ..limit(1))
              .getSingleOrNull();
      if (firstSense != null) {
        final prog = await (db.select(
          db.learningProgress,
        )..where((p) => p.studyItemId.equals(firstSense.id))).getSingleOrNull();
        if (prog == null) {
          await db
              .into(db.learningProgress)
              .insert(
                LearningProgressCompanion.insert(
                  studyItemId: firstSense.id,
                  status: 'learning',
                  learningStep: const Value(0),
                  updatedAtMs: now,
                ),
              );
          return true;
        }
        if (prog.status == 'new') {
          await (db.update(
            db.learningProgress,
          )..where((p) => p.studyItemId.equals(firstSense.id))).write(
            LearningProgressCompanion(
              status: const Value('learning'),
              learningStep: const Value(0),
              updatedAtMs: Value(now),
            ),
          );
          return true;
        }
      }
      return false;
    }

    final phraseId = 'expr-${_uuid.v4()}';
    final senseId = 'ps-${_uuid.v4()}';
    final level = cefrLevel.trim().isEmpty ? 'A1' : cefrLevel.trim().toUpperCase();
    final meaningVi = (exampleVi != null && exampleVi.trim().isNotEmpty)
        ? exampleVi.trim()
        : (dialogueTitleVi != null && dialogueTitleVi.trim().isNotEmpty
              ? 'Mẫu câu giao tiếp ($dialogueTitleVi)'
              : 'Mẫu câu giao tiếp thông dụng');
    final defEn = (exampleEn != null && exampleEn.trim().isNotEmpty)
        ? 'Spoken expression used in context: "${exampleEn.trim()}"'
        : 'Common spoken expression: "$cleanExpr"';

    await db.transaction(() async {
      await db
          .into(db.phrases)
          .insert(
            PhrasesCompanion.insert(
              id: phraseId,
              phrase: cleanExpr,
              normalizedPhrase: normalized,
              phraseType: 'expression',
              cefrLevel: Value(level),
              notes: Value(
                dialogueTitleVi != null ? 'Từ hội thoại: $dialogueTitleVi' : null,
              ),
              createdAtMs: now,
              updatedAtMs: now,
            ),
          );

      await _studyItems.save(
        senseId,
        itemType: 'phrase_sense',
        tags: const [],
        examples: [
          if (exampleEn != null && exampleEn.trim().isNotEmpty)
            Example(
              id: _uuid.v4(),
              studyItemId: senseId,
              englishText: exampleEn.trim(),
              vietnameseText: exampleVi?.trim(),
              note: null,
              sortOrder: 1,
            ),
        ],
        now: now,
      );

      await db
          .into(db.phraseSenses)
          .insert(
            PhraseSensesCompanion.insert(
              id: senseId,
              phraseId: phraseId,
              senseNumber: const Value(1),
              partOfSpeech: const Value('expression'),
              definitionEn: defEn,
              meaningVi: Value(meaningVi),
              cefrLevel: Value(level),
              registerLabel: const Value('spoken'),
              domainLabel: const Value('conversation'),
            ),
          );

      await (db.update(
        db.learningProgress,
      )..where((p) => p.studyItemId.equals(senseId))).write(
        LearningProgressCompanion(
          status: const Value('learning'),
          learningStep: const Value(0),
          updatedAtMs: Value(now),
        ),
      );
    });

    return true;
  }

  Future<List<SpeakingPracticeItem>> getPracticeSentences({
    int limit = 20,
    List<String> preferredCefr = const [],
    bool prioritizeLearning = false,
  }) async {
    if (limit <= 0) return const [];
    final normalizedCefr = preferredCefr
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    Future<List<SpeakingPracticeItem>> queryBatch(
      List<String> cefrFilter, {
      required bool onlyLearning,
    }) async {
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
      if (onlyLearning) {
        final activeIds = db.selectOnly(db.learningProgress)
          ..addColumns([db.learningProgress.studyItemId])
          ..where(
            db.learningProgress.status.isIn(const ['learning', 'review']),
          );
        wordWhere = wordWhere & db.senses.id.isInQuery(activeIds);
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
        if (onlyLearning) {
          final activeIds = db.selectOnly(db.learningProgress)
            ..addColumns([db.learningProgress.studyItemId])
            ..where(
              db.learningProgress.status.isIn(const ['learning', 'review']),
            );
          phraseWhere = phraseWhere & db.phraseSenses.id.isInQuery(activeIds);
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

    if (prioritizeLearning) {
      final learned = await queryBatch(normalizedCefr, onlyLearning: true);
      if (learned.length >= limit) return learned;
      final extra = await queryBatch(normalizedCefr, onlyLearning: false);
      final seen = learned.map((e) => e.id).toSet();
      final combined = <SpeakingPracticeItem>[
        ...learned,
        for (final item in extra)
          if (seen.add(item.id)) item,
      ];
      if (combined.isNotEmpty) return combined.take(limit).toList();
    }

    var list = await queryBatch(normalizedCefr, onlyLearning: false);
    if (list.isEmpty && normalizedCefr.isNotEmpty) {
      list = await queryBatch(const [], onlyLearning: false);
    }
    return list;
  }
}
