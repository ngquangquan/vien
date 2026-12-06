import 'dart:math';

import '../data/review_repository.dart';
import 'cloze_helper.dart';

/// Exercise shown for a single card.
enum ReviewCardKind {
  /// First exposure: word, pronunciation, meaning and example.
  intro,

  /// Multiple choice: English word -> pick the meaning.
  choiceEnToVi,

  /// Multiple choice: meaning -> pick the English word.
  choiceViToEn,

  /// Active recall: meaning shown, type the English word.
  typeFromMeaning,

  /// Active recall: fill the masked word in the example sentence.
  cloze,

  /// Listen to the word and type it.
  dictation,
}

extension ReviewCardKindX on ReviewCardKind {
  bool get isChoice =>
      this == ReviewCardKind.choiceEnToVi ||
      this == ReviewCardKind.choiceViToEn;

  bool get isTyped =>
      this == ReviewCardKind.typeFromMeaning ||
      this == ReviewCardKind.cloze ||
      this == ReviewCardKind.dictation;
}

/// Why a card is in the session.
enum StudyRole {
  /// Item in the focused working set (new word or relearning a lapse).
  learning,

  /// Spaced-repetition review whose due date has arrived.
  review,

  /// Random confirmation of an already well-known item that is not due yet.
  spotCheck,
}

/// A candidate wrong answer for multiple-choice cards.
class DistractorEntry {
  final String id;
  final String title;
  final String partOfSpeech;
  final String definitionEn;
  final String? meaningVi;
  final String? cefrLevel;

  const DistractorEntry({
    required this.id,
    required this.title,
    required this.partOfSpeech,
    required this.definitionEn,
    this.meaningVi,
    this.cefrLevel,
  });
}

class StudyCard {
  final ReviewItemCandidate item;
  final ReviewCardKind kind;
  final StudyRole role;

  /// Working-set step of the item when the card was built (learning only).
  final int learningStep;

  /// True when the item is relearning after being forgotten.
  final bool isRelearn;

  /// True when the user claimed to know a new word and must confirm it.
  final bool isKnownCheck;

  final List<String> options;
  final int correctOptionIndex;

  const StudyCard({
    required this.item,
    required this.kind,
    required this.role,
    this.learningStep = 0,
    this.isRelearn = false,
    this.isKnownCheck = false,
    this.options = const [],
    this.correctOptionIndex = -1,
  });

  String get studyItemId => item.studyItem.id;
}

/// What must be persisted after an answer.
enum StudyRecordType {
  /// Intro card seen, item enters the working set.
  introSeen,

  /// Moved up or down a step inside the working set.
  learningStep,

  /// New word passed the recall step: first SM-2 schedule.
  graduateNew,

  /// Forgotten item relearned: already rescheduled when it lapsed.
  graduateRelearn,

  /// Due review answered.
  review,

  /// Spot-check answered.
  spotCheck,

  /// User claimed to know a new word and confirmed it.
  knownVerified,

  /// User claimed to know a new word but failed the check.
  knownFailed,
}

class StudyAnswerRecord {
  final StudyRecordType type;
  final String studyItemId;
  final bool? isCorrect;
  final int quality;

  /// Working-set step after this answer; `null` when the item leaves it.
  final int? nextLearningStep;
  final int? elapsedMs;

  const StudyAnswerRecord({
    required this.type,
    required this.studyItemId,
    required this.quality,
    this.isCorrect,
    this.nextLearningStep,
    this.elapsedMs,
  });
}

class StudyAnswerOutcome {
  final bool correct;

  /// Item left the working set after passing the recall step.
  final bool graduated;

  /// Item was forgotten and entered the working set to be relearned.
  final bool movedToRelearn;
  final StudyAnswerRecord record;

  const StudyAnswerOutcome({
    required this.correct,
    required this.record,
    this.graduated = false,
    this.movedToRelearn = false,
  });
}

class StudySessionSummary {
  int newLearned = 0;
  int relearned = 0;
  int reviewsCorrect = 0;
  int reviewsWrong = 0;
  int spotChecksPassed = 0;
  int spotChecksFailed = 0;
  int knownConfirmed = 0;
  int cardsAnswered = 0;
  int cardsCorrect = 0;

  bool get isEmpty => cardsAnswered == 0;
}

/// Converts correctness, speed and hint usage into an SM-2 quality (0-5),
/// so the learner never has to rate themselves.
class AutoGrader {
  static int quality({
    required bool correct,
    required ReviewCardKind kind,
    int? elapsedMs,
    bool usedHint = false,
  }) {
    if (!correct) return 1;
    if (usedHint) return 3;
    if (elapsedMs == null) return 4;
    final fastMs = kind.isChoice ? 4000 : 8000;
    final slowMs = kind.isChoice ? 10000 : 20000;
    if (elapsedMs <= fastMs) return 5;
    if (elapsedMs <= slowMs) return 4;
    return 3;
  }
}

class _LearningEntry {
  final ReviewItemCandidate item;
  int step;
  int readyAtTurn;
  final bool isRelearn;
  int mistakes = 0;
  bool pendingKnownCheck = false;

  _LearningEntry({
    required this.item,
    required this.step,
    required this.readyAtTurn,
    required this.isRelearn,
  });

  String get id => item.studyItem.id;
}

class _QueuedCheck {
  final ReviewItemCandidate item;
  final StudyRole role;

  const _QueuedCheck(this.item, this.role);
}

/// In-memory scheduler for one study session.
///
/// * A small working set of words is drilled through graded steps
///   (intro -> recognise meaning -> recognise word -> recall). Correct
///   answers move a word up and push it further back in the queue; mistakes
///   move it down and bring it back soon. Passing the recall step graduates
///   the word to spaced repetition and frees a slot for the next new word.
/// * Due reviews and random spot-checks are interleaved with the working
///   set. Forgetting one sends it back into the working set to be relearned.
class LearningSessionEngine {
  static const int introStep = 0;
  static const int recallStep = 3;
  static const int defaultWorkingSetSize = 6;

  final int workingSetSize;
  final String? focusStudyItemId;
  final bool allowListening;
  final Random _rng;
  final List<DistractorEntry> _distractors;
  final List<_LearningEntry> _working = [];
  final List<ReviewItemCandidate> _newQueue = [];
  final List<_QueuedCheck> _checks = [];
  final List<ReviewCardKind> _recentKinds = [];
  final StudySessionSummary summary = StudySessionSummary();

  int _turn = 0;
  int _doneUnits = 0;
  String? _lastItemId;

  LearningSessionEngine({
    List<ReviewItemCandidate> resumeLearning = const [],
    List<ReviewItemCandidate> newWords = const [],
    List<ReviewItemCandidate> reviews = const [],
    List<ReviewItemCandidate> spotChecks = const [],
    List<DistractorEntry> distractors = const [],
    this.workingSetSize = defaultWorkingSetSize,
    this.focusStudyItemId,
    this.allowListening = true,
    Random? random,
  }) : _rng = random ?? Random(),
       _distractors = [...distractors] {
    final seen = <String>{};

    for (final item in resumeLearning) {
      if (!seen.add(item.studyItem.id)) continue;
      _working.add(
        _LearningEntry(
          item: item,
          step: (item.progress.learningStep ?? introStep).clamp(
            introStep,
            recallStep,
          ),
          readyAtTurn: _working.length,
          // Relearning items were already rescheduled when they lapsed.
          isRelearn: item.progress.dueAtMs != null,
        ),
      );
    }

    final checks = <_QueuedCheck>[
      for (final item in reviews)
        if (seen.add(item.studyItem.id)) _QueuedCheck(item, StudyRole.review),
    ];
    for (final item in spotChecks) {
      if (!seen.add(item.studyItem.id)) continue;
      final queued = _QueuedCheck(item, StudyRole.spotCheck);
      if (focusStudyItemId != null && item.studyItem.id == focusStudyItemId) {
        checks.insert(0, queued);
      } else {
        final pinFront =
            focusStudyItemId != null &&
            checks.isNotEmpty &&
            checks.first.item.studyItem.id == focusStudyItemId;
        final minIdx = pinFront ? 1 : 0;
        final idx = minIdx + _rng.nextInt(checks.length - minIdx + 1);
        checks.insert(idx, queued);
      }
    }
    _checks.addAll(checks);

    for (final item in newWords) {
      if (seen.add(item.studyItem.id)) _newQueue.add(item);
    }

    // Session items double as distractors so similar words get contrasted.
    final distractorIds = _distractors.map((d) => d.id).toSet();
    for (final item in [
      ..._working.map((e) => e.item),
      ..._checks.map((c) => c.item),
      ..._newQueue,
    ]) {
      if (distractorIds.add(item.studyItem.id)) {
        _distractors.add(
          DistractorEntry(
            id: item.studyItem.id,
            title: item.title,
            partOfSpeech: item.posOrType,
            definitionEn: item.definitionEn,
            meaningVi: item.meaningVi,
            cefrLevel: item.cefrLevel,
          ),
        );
      }
    }

    _refillWorkingSet();
  }

  bool get isFinished =>
      _working.isEmpty && _newQueue.isEmpty && _checks.isEmpty;

  int get learningCount => _working.length;
  int get newWordsWaiting => _newQueue.length;

  /// Words currently in the working set with their id, title, and step (0-3).
  List<({String id, String title, int step})> get workingSnapshot => [
    for (final e in _working) (id: e.id, title: e.item.title, step: e.step),
  ];

  int get _remainingUnits {
    var units = 0;
    for (final e in _working) {
      units += recallStep + 1 - e.step;
    }
    units += _newQueue.length * (recallStep + 1);
    units += _checks.length;
    return units;
  }

  /// Rough completion ratio for the progress bar.
  double get progress {
    final total = _doneUnits + _remainingUnits;
    return total == 0 ? 1.0 : _doneUnits / total;
  }

  void _refillWorkingSet() {
    var offset = 0;
    while (_working.length < workingSetSize && _newQueue.isNotEmpty) {
      _working.add(
        _LearningEntry(
          item: _newQueue.removeAt(0),
          step: introStep,
          // Stagger introductions so intros interleave with first quizzes.
          readyAtTurn: _turn + offset,
          isRelearn: false,
        ),
      );
      offset += 2;
    }
  }

  /// Returns the next card, or `null` when the session is complete.
  StudyCard? nextCard() {
    _refillWorkingSet();
    if (isFinished) return null;

    final ready =
        _working
            .where((e) => e.readyAtTurn <= _turn && e.id != _lastItemId)
            .toList()
          ..sort(_compareEntries);

    final focusCheckFirst =
        _turn == 0 &&
        focusStudyItemId != null &&
        _checks.isNotEmpty &&
        _checks.first.item.studyItem.id == focusStudyItemId;

    final serveCheck =
        _checks.isNotEmpty &&
        (focusCheckFirst || _working.isEmpty || ready.isEmpty || _turn.isOdd);

    StudyCard card;
    if (serveCheck) {
      final check = _checks.removeAt(0);
      card = _buildCheckCard(check);
    } else {
      _LearningEntry entry;
      if (ready.isNotEmpty) {
        entry = ready.first;
      } else {
        // Nothing is due yet: take whichever comes back soonest, avoiding an
        // immediate repeat of the previous card when possible.
        final pool = [..._working]..sort(_compareEntries);
        entry = pool.firstWhere(
          (e) => e.id != _lastItemId,
          orElse: () => pool.first,
        );
      }
      card = _buildLearningCard(entry);
    }

    _turn++;
    _lastItemId = card.studyItemId;
    _recentKinds.add(card.kind);
    if (_recentKinds.length > 2) _recentKinds.removeAt(0);
    return card;
  }

  int _compareEntries(_LearningEntry a, _LearningEntry b) {
    final byReady = a.readyAtTurn.compareTo(b.readyAtTurn);
    if (byReady != 0) return byReady;
    // Consolidate words already started before introducing more.
    return b.step.compareTo(a.step);
  }

  /// Replaces an intro card with a quick recall check when the user says they
  /// already know the word. Returns `null` if [card] is not an intro card.
  StudyCard? knownCheckFor(StudyCard card) {
    if (card.role != StudyRole.learning || card.kind != ReviewCardKind.intro) {
      return null;
    }
    final entry = _entryFor(card.studyItemId);
    if (entry == null) return null;
    entry.pendingKnownCheck = true;
    return StudyCard(
      item: entry.item,
      kind: _recallKind(entry.item, allowDictation: false),
      role: StudyRole.learning,
      learningStep: entry.step,
      isRelearn: entry.isRelearn,
      isKnownCheck: true,
    );
  }

  StudyAnswerOutcome answer(
    StudyCard card, {
    required bool correct,
    int? elapsedMs,
    bool usedHint = false,
  }) {
    final isIntro = card.kind == ReviewCardKind.intro && !card.isKnownCheck;
    if (!isIntro) {
      summary.cardsAnswered++;
      if (correct) summary.cardsCorrect++;
    }

    final quality = AutoGrader.quality(
      correct: correct,
      kind: card.kind,
      elapsedMs: elapsedMs,
      usedHint: usedHint,
    );

    switch (card.role) {
      case StudyRole.learning:
        return _answerLearning(
          card,
          correct: correct,
          isIntro: isIntro,
          quality: quality,
          elapsedMs: elapsedMs,
        );
      case StudyRole.review:
      case StudyRole.spotCheck:
        return _answerCheck(
          card,
          correct: correct,
          quality: quality,
          elapsedMs: elapsedMs,
        );
    }
  }

  StudyAnswerOutcome _answerLearning(
    StudyCard card, {
    required bool correct,
    required bool isIntro,
    required int quality,
    int? elapsedMs,
  }) {
    final id = card.studyItemId;
    final entry = _entryFor(id);
    if (entry == null) {
      // Should not happen; record a plain step answer.
      return StudyAnswerOutcome(
        correct: correct,
        record: StudyAnswerRecord(
          type: StudyRecordType.learningStep,
          studyItemId: id,
          quality: quality,
          isCorrect: correct,
          nextLearningStep: card.learningStep,
          elapsedMs: elapsedMs,
        ),
      );
    }

    if (card.isKnownCheck) {
      entry.pendingKnownCheck = false;
      if (correct) {
        _doneUnits += recallStep + 1 - entry.step;
        _working.remove(entry);
        summary.knownConfirmed++;
        return StudyAnswerOutcome(
          correct: true,
          graduated: true,
          record: StudyAnswerRecord(
            type: StudyRecordType.knownVerified,
            studyItemId: id,
            quality: 5,
            isCorrect: true,
            elapsedMs: elapsedMs,
          ),
        );
      }
      entry
        ..step = 1
        ..mistakes += 1
        ..readyAtTurn = _turn + 1;
      _doneUnits++;
      return StudyAnswerOutcome(
        correct: false,
        record: StudyAnswerRecord(
          type: StudyRecordType.knownFailed,
          studyItemId: id,
          quality: 1,
          isCorrect: false,
          nextLearningStep: 1,
          elapsedMs: elapsedMs,
        ),
      );
    }

    if (isIntro) {
      entry
        ..step = 1
        ..readyAtTurn = _turn + 1;
      _doneUnits++;
      return StudyAnswerOutcome(
        correct: true,
        record: StudyAnswerRecord(
          type: StudyRecordType.introSeen,
          studyItemId: id,
          quality: quality,
          nextLearningStep: 1,
        ),
      );
    }

    if (!correct) {
      final nextStep = max(1, entry.step - 1);
      entry
        ..step = nextStep
        ..mistakes += 1
        ..readyAtTurn = _turn + 1;
      return StudyAnswerOutcome(
        correct: false,
        record: StudyAnswerRecord(
          type: StudyRecordType.learningStep,
          studyItemId: id,
          quality: quality,
          isCorrect: false,
          nextLearningStep: nextStep,
          elapsedMs: elapsedMs,
        ),
      );
    }

    _doneUnits++;
    if (entry.step >= recallStep) {
      _working.remove(entry);
      if (entry.isRelearn) {
        summary.relearned++;
      } else {
        summary.newLearned++;
      }
      return StudyAnswerOutcome(
        correct: true,
        graduated: true,
        record: StudyAnswerRecord(
          type: entry.isRelearn
              ? StudyRecordType.graduateRelearn
              : StudyRecordType.graduateNew,
          studyItemId: id,
          quality: entry.mistakes == 0 ? 4 : 3,
          isCorrect: true,
          elapsedMs: elapsedMs,
        ),
      );
    }

    // Expanding gaps inside the session: the better a word is known, the
    // more other cards come before it returns.
    final gap = entry.step + 1;
    entry
      ..step = entry.step + 1
      ..readyAtTurn = _turn + gap;
    return StudyAnswerOutcome(
      correct: true,
      record: StudyAnswerRecord(
        type: StudyRecordType.learningStep,
        studyItemId: id,
        quality: quality,
        isCorrect: true,
        nextLearningStep: entry.step,
        elapsedMs: elapsedMs,
      ),
    );
  }

  StudyAnswerOutcome _answerCheck(
    StudyCard card, {
    required bool correct,
    required int quality,
    int? elapsedMs,
  }) {
    final isSpot = card.role == StudyRole.spotCheck;
    _doneUnits++;
    if (isSpot) {
      correct ? summary.spotChecksPassed++ : summary.spotChecksFailed++;
    } else {
      correct ? summary.reviewsCorrect++ : summary.reviewsWrong++;
    }

    if (!correct) {
      _working.add(
        _LearningEntry(
          item: card.item,
          step: 2,
          readyAtTurn: _turn + 2,
          isRelearn: true,
        )..mistakes = 1,
      );
    }

    return StudyAnswerOutcome(
      correct: correct,
      movedToRelearn: !correct,
      record: StudyAnswerRecord(
        type: isSpot ? StudyRecordType.spotCheck : StudyRecordType.review,
        studyItemId: card.studyItemId,
        quality: quality,
        isCorrect: correct,
        nextLearningStep: correct ? null : 2,
        elapsedMs: elapsedMs,
      ),
    );
  }

  _LearningEntry? _entryFor(String id) {
    for (final e in _working) {
      if (e.id == id) return e;
    }
    return null;
  }

  StudyCard _buildLearningCard(_LearningEntry entry) {
    if (entry.pendingKnownCheck) {
      return StudyCard(
        item: entry.item,
        kind: _recallKind(entry.item, allowDictation: false),
        role: StudyRole.learning,
        learningStep: entry.step,
        isRelearn: entry.isRelearn,
        isKnownCheck: true,
      );
    }

    StudyCard typed(ReviewCardKind kind) => StudyCard(
      item: entry.item,
      kind: kind,
      role: StudyRole.learning,
      learningStep: entry.step,
      isRelearn: entry.isRelearn,
    );

    switch (entry.step) {
      case introStep:
        return typed(ReviewCardKind.intro);
      case 1:
      case 2:
        final kind = entry.step == 1
            ? ReviewCardKind.choiceEnToVi
            : ReviewCardKind.choiceViToEn;
        final choice = _buildChoice(entry.item, kind);
        if (choice != null) {
          return StudyCard(
            item: entry.item,
            kind: kind,
            role: StudyRole.learning,
            learningStep: entry.step,
            isRelearn: entry.isRelearn,
            options: choice.options,
            correctOptionIndex: choice.correctIndex,
          );
        }
        return typed(ReviewCardKind.typeFromMeaning);
      default:
        return typed(_recallKind(entry.item, allowDictation: false));
    }
  }

  StudyCard _buildCheckCard(_QueuedCheck check) {
    final isLeech = check.item.progress.isLeech == 1;
    final kind = isLeech
        ? ReviewCardKind.typeFromMeaning
        : _recallKind(
            check.item,
            allowDictation: allowListening && check.role == StudyRole.review,
          );
    return StudyCard(item: check.item, kind: kind, role: check.role);
  }

  /// Picks an active-recall exercise, avoiding three identical kinds in a row.
  ReviewCardKind _recallKind(
    ReviewItemCandidate item, {
    required bool allowDictation,
  }) {
    final eligible = <ReviewCardKind>[
      ReviewCardKind.typeFromMeaning,
      if (hasMaskableExample(item)) ReviewCardKind.cloze,
      if (allowDictation) ReviewCardKind.dictation,
    ];
    if (_recentKinds.length >= 2 &&
        _recentKinds[0] == _recentKinds[1] &&
        eligible.length > 1) {
      eligible.remove(_recentKinds.last);
    }
    return eligible[_rng.nextInt(eligible.length)];
  }

  ({List<String> options, int correctIndex})? _buildChoice(
    ReviewItemCandidate item,
    ReviewCardKind kind,
  ) {
    final title = item.title.trim().toLowerCase();
    final useVi = item.meaningVi?.trim().isNotEmpty == true;
    final askMeaning = kind == ReviewCardKind.choiceEnToVi;

    String meaningOf(String? vi, String en) =>
        useVi ? (vi?.trim() ?? '') : en.trim();

    final correct = askMeaning
        ? meaningOf(item.meaningVi, item.definitionEn)
        : item.title.trim();
    if (correct.isEmpty) return null;

    final pool = _distractors.where((d) {
      if (d.id == item.studyItem.id) return false;
      if (d.title.trim().toLowerCase() == title) return false;
      if (askMeaning && useVi && (d.meaningVi?.trim().isEmpty ?? true)) {
        return false;
      }
      return true;
    }).toList()..shuffle(_rng);
    // Prefer the same part of speech and CEFR level so the right answer doesn't stand out.
    int matchRank(DistractorEntry d) {
      final posScore = d.partOfSpeech == item.posOrType ? 0 : 2;
      final cefrScore =
          (item.cefrLevel != null && d.cefrLevel == item.cefrLevel) ? 0 : 1;
      return posScore + cefrScore;
    }

    pool.sort((a, b) => matchRank(a).compareTo(matchRank(b)));

    final seenTexts = {correct.toLowerCase()};
    final wrong = <String>[];
    for (final d in pool) {
      if (wrong.length >= 3) break;
      final text = askMeaning
          ? meaningOf(d.meaningVi, d.definitionEn)
          : d.title.trim();
      if (text.isEmpty || !seenTexts.add(text.toLowerCase())) continue;
      wrong.add(text);
    }
    if (wrong.isEmpty) return null;

    final options = [correct, ...wrong]..shuffle(_rng);
    return (options: options, correctIndex: options.indexOf(correct));
  }
}

bool hasMaskableExample(ReviewItemCandidate item) =>
    item.exampleTexts.isNotEmpty &&
    maskTargetWordInSentence(
          item.exampleTexts.first,
          item.title,
          inflections: item.inflections,
        ) !=
        null;
