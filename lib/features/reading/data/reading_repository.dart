import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/database/app_database.dart';
import '../domain/reading_models.dart';

class ReadingRepository {
  static const String _passagesAssetPath = 'assets/seed/reading/passages.json';
  static const String _progressSettingKey = 'reading_progress_v1';
  static const String _customPassagesKey = 'custom_reading_passages_v1';

  final AppDatabase db;
  final String? rawPassagesJson;
  List<ReadingPassage>? _cachedPassages;

  ReadingRepository(this.db, {this.rawPassagesJson});

  Future<List<ReadingPassage>> getPassages({
    String? cefrLevel,
    bool includeCustom = true,
  }) async {
    if (_cachedPassages == null) {
      final raw =
          rawPassagesJson ?? await rootBundle.loadString(_passagesAssetPath);
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = (decoded['passages'] as List<dynamic>? ?? const []);
      _cachedPassages = list
          .map((e) => ReadingPassage.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    final custom = includeCustom
        ? await getCustomPassages()
        : const <ReadingPassage>[];
    final combined = <ReadingPassage>[...custom, ..._cachedPassages!];

    if (cefrLevel == null || cefrLevel.trim().isEmpty) {
      return combined;
    }
    final target = cefrLevel.trim().toUpperCase();
    return combined
        .where((p) => p.cefrLevel.toUpperCase() == target)
        .toList();
  }

  /// Loads user-pasted custom English articles stored in `user_settings`.
  Future<List<ReadingPassage>> getCustomPassages() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_customPassagesKey))).getSingleOrNull();
    if (row == null) return const [];
    try {
      final decoded = json.decode(row.valueJson);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map(
              (m) => ReadingPassage.fromJson(Map<String, dynamic>.from(m)),
            )
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveCustomPassages(List<ReadingPassage> list) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _customPassagesKey,
            valueJson: json.encode([for (final p in list) p.toJson()]),
            updatedAtMs: nowMs,
          ),
        );
  }

  /// Parses raw pasted English text into paragraphs and saves it as a personal
  /// reading article that supports offline tap-to-lookup, TTS, and Listening Mode.
  Future<ReadingPassage> saveCustomPassage({
    String? id,
    required String title,
    required String rawText,
    String cefrLevel = 'B1',
    String topic = 'Bài tự nhập',
  }) async {
    final cleanedTitle = title.trim().isEmpty ? 'Bài đọc tự nhập' : title.trim();
    final rawBlocks = rawText
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'\n\s*\n|\n'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final paragraphs = rawBlocks.isEmpty
        ? const [ReadingParagraph(en: '', vi: '')]
        : [for (final b in rawBlocks) ReadingParagraph(en: b, vi: '')];
    final wordCount = rawText
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final estimatedMinutes = max(1, (wordCount / 130).ceil());

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final passageId = id != null && id.startsWith('custom-')
        ? id
        : 'custom-$nowMs';
    final passage = ReadingPassage(
      id: passageId,
      cefrLevel: cefrLevel.trim().toUpperCase(),
      topic: topic.trim().isEmpty ? 'Bài tự nhập' : topic.trim(),
      title: cleanedTitle,
      estimatedMinutes: estimatedMinutes,
      paragraphs: paragraphs,
      questions: const [],
    );

    final existing = await getCustomPassages();
    final updated = <ReadingPassage>[
      passage,
      for (final p in existing)
        if (p.id != passageId) p,
    ];
    await _saveCustomPassages(updated);
    return passage;
  }

  Future<void> deleteCustomPassage(String id) async {
    final existing = await getCustomPassages();
    final updated = existing.where((p) => p.id != id).toList();
    await _saveCustomPassages(updated);

    // Also remove any orphaned progress entry for the deleted custom passage
    final progMap = await getProgressMap();
    if (progMap.remove(id) != null) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await db
          .into(db.userSettings)
          .insertOnConflictUpdate(
            UserSettingsCompanion.insert(
              key: _progressSettingKey,
              valueJson: json.encode({
                for (final e in progMap.entries) e.key: e.value.toJson(),
              }),
              updatedAtMs: nowMs,
            ),
          );
    }
  }

  Future<Map<String, ReadingProgress>> getProgressMap() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_progressSettingKey))).getSingleOrNull();
    if (row == null) return {};

    try {
      final decoded = json.decode(row.valueJson) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          entry.key: ReadingProgress.fromJson(
            entry.value as Map<String, dynamic>,
          ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<ReadingProgress> savePassageResult({
    required String passageId,
    required int correctCount,
    required int totalCount,
    DateTime? now,
  }) async {
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final accuracy = totalCount <= 0
        ? 1.0
        : (correctCount / totalCount).clamp(0.0, 1.0);
    final map = await getProgressMap();
    final prev = map[passageId];

    final updated = ReadingProgress(
      passageId: passageId,
      completedCount: (prev?.completedCount ?? 0) + 1,
      lastAccuracy: accuracy,
      bestAccuracy: accuracy > (prev?.bestAccuracy ?? 0.0)
          ? accuracy
          : (prev?.bestAccuracy ?? accuracy),
      lastReadAtMs: nowMs,
    );
    map[passageId] = updated;

    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _progressSettingKey,
            valueJson: json.encode({
              for (final e in map.entries) e.key: e.value.toJson(),
            }),
            updatedAtMs: nowMs,
          ),
        );
    return updated;
  }

  /// Builds a lowercase lookup map from word forms (base spellings + stored
  /// inflections) to their highlight state (`leech` > `learning` > `mastered`)
  /// so reading passages automatically highlight words the user is studying.
  Future<Map<String, ReadingWordHighlight>> getTrackedWordHighlights() async {
    final lp = db.learningProgress;
    final rows =
        await (db.select(lp).join([
              innerJoin(db.senses, db.senses.id.equalsExp(lp.studyItemId)),
              innerJoin(
                db.headwords,
                db.headwords.id.equalsExp(db.senses.headwordId),
              ),
            ])..where(
              lp.status.isNotValue('new') & db.headwords.isArchived.equals(0),
            ))
            .get();

    if (rows.isEmpty) return const {};

    final hwState = <String, ReadingWordHighlight>{};
    final result = <String, ReadingWordHighlight>{};

    int rank(ReadingWordHighlight h) => switch (h) {
      ReadingWordHighlight.leech => 3,
      ReadingWordHighlight.learning => 2,
      ReadingWordHighlight.mastered => 1,
      ReadingWordHighlight.none => 0,
    };

    void record(String form, ReadingWordHighlight next) {
      final key = form.trim().toLowerCase();
      if (key.isEmpty) return;
      final prev = result[key];
      if (prev == null || rank(next) > rank(prev)) {
        result[key] = next;
      }
    }

    for (final row in rows) {
      final prog = row.readTable(lp);
      final hw = row.readTable(db.headwords);
      final highlight = prog.isLeech == 1
          ? ReadingWordHighlight.leech
          : (prog.status == 'mastered'
                ? ReadingWordHighlight.mastered
                : ReadingWordHighlight.learning);

      final prevHw = hwState[hw.id];
      if (prevHw == null || rank(highlight) > rank(prevHw)) {
        hwState[hw.id] = highlight;
      }
      record(hw.normalizedSpelling, highlight);
    }

    // Propagate highlights to inflected forms (e.g. "went", "running", "cities")
    if (hwState.isNotEmpty) {
      final infRows = await (db.select(
        db.inflections,
      )..where((inf) => inf.headwordId.isIn(hwState.keys))).get();
      for (final inf in infRows) {
        final state = hwState[inf.headwordId];
        if (state != null) record(inf.form, state);
      }
    }

    return result;
  }

  /// Offline dictionary tap-to-lookup for any word token tapped in a passage.
  /// Checks exact headword spelling, stored `inflections`, and regular suffix stems.
  Future<WordLookupResult?> lookupWord(String rawToken) async {
    final cleaned = rawToken
        .trim()
        .toLowerCase()
        .replaceAll('\u2019', "'")
        .replaceAll(RegExp(r"^[^a-z]+|[^a-z]+$"), '');
    if (cleaned.isEmpty) return null;

    Headword? hw = await (db.select(db.headwords)
          ..where(
            (h) => h.normalizedSpelling.equals(cleaned) & h.isArchived.equals(0),
          )
          ..limit(1))
        .getSingleOrNull();

    // Try exact match in inflections table (handles irregulars like "went", "children")
    if (hw == null) {
      final infMatch =
          await (db.select(db.inflections).join([
                  innerJoin(
                    db.headwords,
                    db.headwords.id.equalsExp(db.inflections.headwordId),
                  ),
                ])
                ..where(
                  db.inflections.form.lower().equals(cleaned) &
                      db.headwords.isArchived.equals(0),
                )
                ..limit(1))
              .getSingleOrNull();
      hw = infMatch?.readTable(db.headwords);
    }

    // Fallback to simple English suffix stripping (-s, -es, -ies, -ed, -ied, -ing)
    if (hw == null) {
      final stems = _candidateStems(cleaned);
      if (stems.isNotEmpty) {
        final candidates = await (db.select(db.headwords)
              ..where(
                (h) => h.normalizedSpelling.isIn(stems) & h.isArchived.equals(0),
              ))
            .get();
        if (candidates.isNotEmpty) {
          candidates.sort(
            (a, b) => stems
                .indexOf(a.normalizedSpelling)
                .compareTo(stems.indexOf(b.normalizedSpelling)),
          );
          hw = candidates.first;
        }
      }
    }

    if (hw == null) return null;

    final senses =
        await (db.select(db.senses)
              ..where((s) => s.headwordId.equals(hw!.id) & s.isActive.equals(1))
              ..orderBy([(s) => OrderingTerm(expression: s.senseNumber)]))
            .get();
    if (senses.isEmpty) return null;
    final primary = senses.first;

    final prons = await (db.select(
      db.pronunciations,
    )..where((p) => p.headwordId.equals(hw!.id))).get();
    String? ipa;
    for (final p in prons) {
      if (p.ipa == null || p.ipa!.trim().isEmpty) continue;
      ipa ??= p.ipa;
      if (p.accent.toLowerCase() == 'uk' || p.accent.toLowerCase() == 'gb') {
        ipa = p.ipa;
      }
    }

    final prog = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(primary.id))).getSingleOrNull();

    return WordLookupResult(
      headwordId: hw.id,
      primaryStudyItemId: primary.id,
      spelling: hw.spelling,
      ipa: ipa,
      cefrLevel: primary.cefrLevel ?? hw.cefrLevel,
      partOfSpeech: primary.partOfSpeech,
      definitionEn: primary.definitionEn,
      meaningVi: primary.meaningVi,
      status: prog?.status ?? 'new',
      inWorkingSet: prog?.learningStep != null,
      isLeech: prog?.isLeech == 1,
    );
  }

  /// Pushes a looked-up word directly into the user's focused working set
  /// (`learningStep = 0`) so it appears immediately in the next review session.
  Future<void> addToWorkingSet(String studyItemId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = await (db.select(
      db.learningProgress,
    )..where((p) => p.studyItemId.equals(studyItemId))).getSingleOrNull();

    if (existing == null) {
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
      return;
    }

    await (db.update(db.learningProgress)
          ..where((p) => p.studyItemId.equals(studyItemId)))
        .write(
          LearningProgressCompanion(
            status: Value(
              existing.status == 'new' ? 'learning' : existing.status,
            ),
            learningStep: Value(existing.learningStep ?? 0),
            updatedAtMs: Value(now),
          ),
        );
  }

  static List<String> _candidateStems(String word) {
    final stems = <String>[];
    void add(String s) {
      if (s.length >= 2 && !stems.contains(s)) stems.add(s);
    }

    if (word.endsWith('ies') && word.length > 4) {
      add('${word.substring(0, word.length - 3)}y');
    }
    if (word.endsWith('ied') && word.length > 4) {
      add('${word.substring(0, word.length - 3)}y');
    }
    if (word.endsWith('es') && word.length > 3) {
      add(word.substring(0, word.length - 2));
    }
    if (word.endsWith('s') && word.length > 3) {
      add(word.substring(0, word.length - 1));
    }
    if (word.endsWith('ed') && word.length > 3) {
      final base = word.substring(0, word.length - 2);
      add(base);
      add('${base}e');
      if (base.length >= 2 && base[base.length - 1] == base[base.length - 2]) {
        add(base.substring(0, base.length - 1));
      }
    }
    if (word.endsWith('ing') && word.length > 4) {
      final base = word.substring(0, word.length - 3);
      add(base);
      add('${base}e');
      if (base.length >= 2 && base[base.length - 1] == base[base.length - 2]) {
        add(base.substring(0, base.length - 1));
      }
    }
    return stems;
  }
}
