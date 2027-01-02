import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/ipa_pronunciation_bar.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../grammar/data/grammar_repository.dart';
import '../../grammar/domain/grammar_models.dart';
import '../../grammar/presentation/grammar_guided_lesson_screen.dart';
import '../../grammar/presentation/grammar_practice_screen.dart';
import '../../settings/data/settings_repository.dart';
import '../../speaking/domain/speech_evaluator.dart';
import '../data/review_repository.dart';
import '../domain/cloze_helper.dart';
import '../domain/learning_session_engine.dart';
import 'inline_grammar_card.dart';

export '../data/review_repository.dart' show ReviewSessionMode;

class _DailyGrammarItem {
  final GrammarLesson lesson;
  final GrammarExercise exercise;
  final GrammarContrastivePack? contrastivePack;

  const _DailyGrammarItem({
    required this.lesson,
    required this.exercise,
    this.contrastivePack,
  });

  bool get isContrastiveCrossCheck => contrastivePack != null;
}

class ReviewScreen extends StatefulWidget {
  final ReviewRepository reviewRepo;
  final SettingsRepository settingsRepo;
  final ReviewSessionMode initialMode;
  final SpeakingService? speakingService;
  final NotificationService? notifService;
  final GrammarRepository? grammarRepo;
  final String? focusStudyItemId;

  const ReviewScreen({
    super.key,
    required this.reviewRepo,
    required this.settingsRepo,
    this.initialMode = ReviewSessionMode.smartMix,
    this.speakingService,
    this.notifService,
    this.grammarRepo,
    this.focusStudyItemId,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  LearningSessionEngine? _engine;
  StudyCard? _currentCard;
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _autoSpeak = true;
  bool _hasPersistedChanges = false;
  bool _didUseInitialFocus = false;

  late ReviewSessionMode _sessionMode;
  late final GrammarRepository _grammarRepo;

  // Remembered study-environment preferences
  bool _allowListening = true;
  bool _allowSpeaking = true;
  bool _includeGrammar = true;
  StudyFocusMode _focusMode = StudyFocusMode.balanced;
  SessionPlan? _sessionPlan;
  bool _loadBannerDismissed = false;

  // Interleaved grammar exercises inside the unified daily session
  GrammarLesson? _grammarLesson;
  final List<_DailyGrammarItem> _grammarQueue = [];
  final Set<String> _grammarWrongIds = {};
  final Set<String> _grammarClearedIds = {};
  final Set<String> _grammarRequeuedIds = {};
  _DailyGrammarItem? _activeGrammarItem;
  bool _grammarNeedsIntro = false;
  bool _grammarIntroIsRemediation = false;
  bool _showGrammarIntro = false;
  bool _grammarCompletedDeepDrill = false;
  int _grammarTotal = 0;
  int _grammarPrimaryTotal = 0;
  int _grammarPrimaryCorrect = 0;
  int _grammarCompleted = 0;
  int _grammarCorrect = 0;
  int _vocabTurnsSinceGrammar = 0;
  bool _grammarProgressSaved = false;

  final TextEditingController _answerController = TextEditingController();
  final FocusNode _answerFocusNode = FocusNode();
  final Stopwatch _cardStopwatch = Stopwatch();
  final Map<String, String?> _mnemonicCache = {};

  int? _selectedOptionIndex;
  TypedAnswerVerdict? _typedVerdict;
  String? _lastClozeExpectedForm;
  StudyAnswerOutcome? _lastOutcome;
  int _hintLetters = 0;
  bool _usedHint = false;

  // Optional speaking pronunciation practice
  bool _canRecognizeSpeech = false;
  bool _isListeningSpeech = false;
  String _spokenTranscript = '';
  SpeechEvaluation? _speechEval;

  @override
  void initState() {
    super.initState();
    _sessionMode = widget.initialMode;
    _grammarRepo =
        widget.grammarRepo ?? GrammarRepository(widget.reviewRepo.db);
    _initSpeaking();
    _loadSession();
  }

  void _bindSpeechCallbacks(SpeakingService service) {
    service.onSpeechPartial = (partial) {
      if (!mounted || !_isListeningSpeech) return;
      setState(() => _spokenTranscript = partial);
    };
    service.onSpeechResult = (finalText) {
      if (!mounted) return;
      final target = _currentCard?.item.title ?? '';
      setState(() {
        _isListeningSpeech = false;
        _spokenTranscript = finalText;
        _speechEval = target.isEmpty
            ? null
            : evaluateSpeech(expectedSentence: target, spokenText: finalText);
      });
    };
    service.onSpeechError = (_) {
      if (!mounted) return;
      setState(() => _isListeningSpeech = false);
    };
  }

  Future<void> _initSpeaking() async {
    final service = widget.speakingService;
    if (service == null) return;
    final caps = await service.getCapabilities();
    if (!mounted) return;
    if (caps.canRecognize) {
      _bindSpeechCallbacks(service);
      setState(() => _canRecognizeSpeech = true);
    }
  }

  @override
  void dispose() {
    _answerController.dispose();
    _answerFocusNode.dispose();
    _cardStopwatch.stop();
    TtsService().stop();
    final service = widget.speakingService;
    if (service != null) {
      if (_isListeningSpeech) {
        service.stopListening();
      }
      service.onSpeechPartial = null;
      service.onSpeechResult = null;
      service.onSpeechError = null;
    }
    if (_hasPersistedChanges) {
      unawaited(_rescheduleNotificationsQuietly());
    }
    super.dispose();
  }

  Future<void> _rescheduleNotificationsQuietly() async {
    final notif = widget.notifService;
    if (notif == null) return;
    try {
      final prefs = await widget.settingsRepo.getPreferences();
      if (!prefs.reminderEnabled) return;
      if (!await notif.hasNotificationPermission()) return;
      await notif.scheduleFromCron(
        cronExpression: prefs.reminderCronExpression,
        title: 'Đã đến giờ học từ vựng!',
        body: 'Dành vài phút ôn tập từ vựng và làm trắc nghiệm hôm nay nhé.',
        payload: '/review',
        preferredCefr: prefs.preferredCefr,
        preferredGrammarCefr: prefs.preferredGrammarCefr,
        includeIdioms: prefs.reminderIncludeIdioms,
        includeGrammar: prefs.reminderIncludeGrammar,
        spacedRepetition: prefs.reminderSpacedRepetition,
      );
    } catch (_) {}
  }

  Future<UserPreferences> _ensureAudioSetupIfNeeded(
    UserPreferences prefs,
  ) async {
    if (prefs.reviewAudioPrompted || !mounted) return prefs;

    // Wait for the first frame so the bottom sheet attaches cleanly on entry.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return prefs;

    var allowListening = prefs.reviewAllowListening;
    var allowSpeaking = prefs.reviewAllowSpeaking;
    var includeGrammar = prefs.reviewIncludeGrammar;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Môi trường ôn tập hôm nay',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bạn có thể tắt Nghe hoặc Nói nếu đang ở nơi không tiện dùng loa/micro. App sẽ nhớ lựa chọn này cho các lần sau (đổi lại bất cứ lúc nào ở nút 🎛️).',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.headphones_outlined),
                    title: const Text('Bài tập Nghe & tự đọc'),
                    subtitle: const Text(
                      'Nghe-chép chính tả và tự phát âm thanh từ mới',
                    ),
                    value: allowListening,
                    onChanged: (v) => setSheetState(() => allowListening = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.mic_none_rounded),
                    title: const Text('Bài tập Nói (Micro / STT)'),
                    subtitle: const Text(
                      'Hiện thanh nói thử phát âm sau khi xem đáp án',
                    ),
                    value: allowSpeaking,
                    onChanged: (v) => setSheetState(() => allowSpeaking = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.spellcheck_outlined),
                    title: const Text('Trộn bài tập Ngữ pháp'),
                    subtitle: const Text(
                      'Xen kẽ 2–3 câu ngữ pháp đến hạn ngay trong phiên ôn',
                    ),
                    value: includeGrammar,
                    onChanged: (v) => setSheetState(() => includeGrammar = v),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Lưu & Bắt đầu học'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    final updated = prefs.copyWith(
      reviewAudioPrompted: true,
      reviewAllowListening: allowListening,
      reviewAllowSpeaking: allowSpeaking,
      reviewIncludeGrammar: includeGrammar,
    );
    await widget.settingsRepo.savePreferences(updated);
    return updated;
  }

  Future<void> _prepareGrammarQueue(
    UserPreferences prefs, {
    bool pauseNewGrammar = false,
  }) async {
    _grammarLesson = null;
    _grammarQueue.clear();
    _grammarWrongIds.clear();
    _grammarClearedIds.clear();
    _grammarRequeuedIds.clear();
    _activeGrammarItem = null;
    _grammarNeedsIntro = false;
    _grammarIntroIsRemediation = false;
    _showGrammarIntro = false;
    _grammarCompletedDeepDrill = false;
    _grammarTotal = 0;
    _grammarPrimaryTotal = 0;
    _grammarPrimaryCorrect = 0;
    _grammarCompleted = 0;
    _grammarCorrect = 0;
    _vocabTurnsSinceGrammar = 0;
    _grammarProgressSaved = false;

    final supportsGrammar =
        _sessionMode == ReviewSessionMode.smartMix ||
        _sessionMode == ReviewSessionMode.quickReview ||
        _sessionMode == ReviewSessionMode.dueReview;
    if (!_includeGrammar || !supportsGrammar) return;

    try {
      final dueLessons = await _grammarRepo.getDueLessons();
      GrammarLesson? chosen = dueLessons.isNotEmpty ? dueLessons.first : null;
      final progressMap = await _grammarRepo.getProgressMap();

      if (chosen == null && _sessionMode != ReviewSessionMode.dueReview) {
        final candidate = await _grammarRepo.getRecommendedNextLesson(
          preferredCefr: prefs.preferredGrammarCefr,
        );
        // When overloaded (new words paused), only drill grammar lessons that
        // actually need remediation — don't pile on a brand-new grammar topic.
        if (candidate != null) {
          final candProg = progressMap[candidate.id];
          final isNewTopic =
              candProg == null ||
              (candProg.lastPracticedAtMs == null && !candProg.needsRemediation);
          if (!pauseNewGrammar || !isNewTopic) {
            chosen = candidate;
          }
        }
      }

      if (chosen == null || chosen.exercises.isEmpty) return;

      final prog = progressMap[chosen.id];
      final missedIds = prog?.missedExerciseIds.toSet() ?? const <String>{};
      final isWeakLesson =
          missedIds.isNotEmpty || (prog?.needsRemediation == true);

      // Scale grammar drill count by focus mode & weakness so shaky topics get
      // more consolidation practice.
      final int count;
      if (_sessionMode == ReviewSessionMode.quickReview) {
        count = 2;
      } else if (_focusMode == StudyFocusMode.consolidate && isWeakLesson) {
        count = missedIds.length >= 4 ? 5 : 4;
      } else if (_focusMode == StudyFocusMode.balanced && isWeakLesson) {
        count = 4;
      } else {
        count = 3;
      }

      // If learner already passed basics (>= 2 stars), ensure at least one deep
      // production drill (sentenceTransform / viToEn) appears so daily review
      // can unlock 3-star mastery.
      final preferDeep = (prog?.masteryStars ?? 0) >= 2;
      final picked = pickSessionExercises(
        chosen.exercises,
        sessionSize: count,
        priorityIds: missedIds,
        preferDeepDrill: preferDeep,
      );
      _grammarLesson = chosen;
      for (final ex in picked) {
        _grammarQueue.add(_DailyGrammarItem(lesson: chosen, exercise: ex));
      }
      _grammarPrimaryTotal = picked.length;

      // Cross-check Contrastive Drill: if learner has practiced >= 2 lessons in
      // any contrastive pack, weave 1 hidden-title contrastive question into
      // the daily session to test real tense/structure discrimination!
      if (_sessionMode != ReviewSessionMode.quickReview) {
        final studiedLessonIds = progressMap.entries
            .where((e) => e.value.lastPracticedAtMs != null)
            .map((e) => e.key)
            .toSet();
        for (final pack in GrammarContrastivePack.defaults) {
          final studiedInPack = pack.lessonIds
              .where(studiedLessonIds.contains)
              .length;
          if (studiedInPack >= 2) {
            final entries = await _grammarRepo.getContrastiveEntries(
              pack,
              limit: 4,
            );
            final existingExIds = picked.map((e) => e.id).toSet();
            final crossPick = entries.where(
              (e) => !existingExIds.contains(e.exercise.id),
            );
            if (crossPick.isNotEmpty) {
              final chosenCross = crossPick.first;
              _grammarQueue.add(
                _DailyGrammarItem(
                  lesson: chosenCross.lesson,
                  exercise: chosenCross.exercise,
                  contrastivePack: pack,
                ),
              );
              break;
            }
          }
        }
      }

      _grammarTotal = _grammarQueue.length;

      // Teach the rule first via InlineGrammarIntroCard when the learner has
      // not completed the lesson theory yet or scored below 60% last time.
      final isUnlearned = prog == null || !prog.lessonCompleted;
      final isLowAccuracy =
          prog != null && prog.lastPracticedAtMs != null && prog.lastAccuracy < 0.6;
      _grammarNeedsIntro = isUnlearned || isLowAccuracy;
      _grammarIntroIsRemediation = isLowAccuracy;
    } catch (_) {
      // Grammar seed optional in isolated widget/unit tests.
    }
  }

  Future<void> _loadSession() async {
    TtsService().stop();
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _currentCard = null;
      _activeGrammarItem = null;
      _lastOutcome = null;
    });

    var prefs = await widget.settingsRepo.getPreferences();
    prefs = await _ensureAudioSetupIfNeeded(prefs);
    if (!mounted) return;

    // Unlock the next vocabulary level once the chosen one has no new words
    // left, instead of silently falling back to random words of any level.
    // ponytail: only checked here, so reminders pick up the new level at the
    // next reschedule; move into the repository if another entry point needs it.
    final nextCefr = await widget.reviewRepo.nextCefrIfExhausted(
      prefs.preferredCefr,
    );
    if (nextCefr != null) {
      prefs = prefs.copyWith(
        preferredCefr: [...prefs.preferredCefr, nextCefr],
      );
      await widget.settingsRepo.savePreferences(prefs);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Bạn đã học hết từ mới ở trình độ hiện tại — đã mở thêm $nextCefr.',
          ),
        ),
      );
    }

    _allowListening = prefs.reviewAllowListening;
    _allowSpeaking = prefs.reviewAllowSpeaking;
    _includeGrammar = prefs.reviewIncludeGrammar;
    _focusMode = prefs.focusMode;
    _autoSpeak = _allowListening;
    _loadBannerDismissed = false;

    final focusId = _didUseInitialFocus ? null : widget.focusStudyItemId;
    _didUseInitialFocus = true;

    var weakGrammarCount = 0;
    try {
      weakGrammarCount = await _grammarRepo.getWeakLessonCount();
    } catch (_) {}

    final plan = await widget.reviewRepo.planSession(
      mode: _sessionMode,
      dailyGoal: prefs.dailyGoal,
      preferredCefr: prefs.preferredCefr,
      preferredTags: prefs.preferredTags,
      focusStudyItemId: focusId,
      focusMode: _focusMode,
      weakGrammarCount: weakGrammarCount,
    );
    await _prepareGrammarQueue(prefs, pauseNewGrammar: plan.newWordsPaused);

    if (!mounted) return;
    final engine = plan.toEngine(allowListening: _allowListening);
    final first = engine.nextCard();
    _DailyGrammarItem? firstGrammar;
    var showIntroNow = false;
    if (first == null && _grammarQueue.isNotEmpty) {
      firstGrammar = _grammarQueue.removeAt(0);
      if (_grammarNeedsIntro && !firstGrammar.isContrastiveCrossCheck) {
        showIntroNow = true;
        _grammarNeedsIntro = false;
      }
    }
    _resetCardUi();
    setState(() {
      _sessionPlan = plan;
      _engine = engine;
      _currentCard = first;
      _activeGrammarItem = firstGrammar;
      _showGrammarIntro = showIntroNow;
      _isLoading = false;
    });
    _onCardPresented(first);
  }

  void _resetCardUi() {
    _answerController.clear();
    _selectedOptionIndex = null;
    _typedVerdict = null;
    _lastClozeExpectedForm = null;
    _lastOutcome = null;
    _hintLetters = 0;
    _usedHint = false;
    _spokenTranscript = '';
    _speechEval = null;
    if (_isListeningSpeech) {
      _isListeningSpeech = false;
      widget.speakingService?.stopListening();
    }
    _cardStopwatch
      ..reset()
      ..start();
  }

  void _onCardPresented(StudyCard? card) {
    if (card == null) return;
    if (_allowListening &&
        (card.kind == ReviewCardKind.dictation ||
            (_autoSpeak && card.kind == ReviewCardKind.intro))) {
      TtsService().speak(card.item.title);
    }
    if (card.kind.isTyped) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _answerFocusNode.requestFocus();
      });
    }
  }

  String? _mnemonicFor(ReviewItemCandidate item) {
    final id = item.studyItem.id;
    if (_mnemonicCache.containsKey(id)) return _mnemonicCache[id];
    return item.mnemonic;
  }

  Future<void> _editMnemonic(ReviewItemCandidate item) async {
    final controller = TextEditingController(text: _mnemonicFor(item) ?? '');
    final saved = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mẹo nhớ cho "${item.title}"'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(
            hintText: 'VD: liên tưởng hình ảnh, từ đồng âm, ngữ cảnh...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Lưu mẹo nhớ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || !mounted) return;
    final cleaned = saved.trim().isEmpty ? null : saved.trim();
    await widget.reviewRepo.saveMnemonic(item.studyItem.id, cleaned);
    if (!mounted) return;
    setState(() {
      _mnemonicCache[item.studyItem.id] = cleaned;
    });
  }

  Future<void> _toggleSpeechPractice() async {
    final service = widget.speakingService;
    if (service == null || !_canRecognizeSpeech) return;
    if (_isListeningSpeech) {
      await service.stopListening();
      if (!mounted) return;
      setState(() => _isListeningSpeech = false);
      return;
    }

    TtsService().stop();
    final caps = await service.getCapabilities();
    if (!caps.hasPermission) {
      final granted = await service.requestMicPermission();
      if (!granted) return;
    }
    if (!mounted) return;
    // Re-bind callbacks in case a nested GrammarSpeakPracticeBar overwrote them
    _bindSpeechCallbacks(service);
    setState(() {
      _isListeningSpeech = true;
      _spokenTranscript = '';
      _speechEval = null;
    });
    final started = await service.startListening(locale: 'en-US');
    if (!started && mounted) {
      setState(() => _isListeningSpeech = false);
    }
  }

  void _advanceToNextCard() {
    if (_isSubmitting) return;
    TtsService().stop();

    _vocabTurnsSinceGrammar++;
    if (_grammarQueue.isNotEmpty && _vocabTurnsSinceGrammar >= 3) {
      final grammarNext = _grammarQueue.removeAt(0);
      _vocabTurnsSinceGrammar = 0;
      final showIntroNow =
          _grammarNeedsIntro && !grammarNext.isContrastiveCrossCheck;
      if (showIntroNow) _grammarNeedsIntro = false;
      _resetCardUi();
      setState(() {
        _activeGrammarItem = grammarNext;
        _showGrammarIntro = showIntroNow;
      });
      return;
    }

    final next = _engine?.nextCard();
    if (next == null && _grammarQueue.isNotEmpty) {
      final grammarNext = _grammarQueue.removeAt(0);
      final showIntroNow =
          _grammarNeedsIntro && !grammarNext.isContrastiveCrossCheck;
      if (showIntroNow) _grammarNeedsIntro = false;
      _resetCardUi();
      setState(() {
        _currentCard = null;
        _activeGrammarItem = grammarNext;
        _showGrammarIntro = showIntroNow;
      });
      return;
    }

    _resetCardUi();
    setState(() {
      _activeGrammarItem = null;
      _currentCard = next;
    });
    _onCardPresented(next);
  }

  Future<void> _handleGrammarCompleted(bool isCorrect) async {
    TtsService().stop();
    final finishedItem = _activeGrammarItem;
    final finishedExercise = finishedItem?.exercise;
    final isRetryItem =
        finishedExercise != null &&
        _grammarRequeuedIds.contains(finishedExercise.id);

    if (!isRetryItem && finishedItem != null && finishedExercise != null) {
      _grammarCompleted++;
      if (isCorrect) _grammarCorrect++;

      if (finishedItem.isContrastiveCrossCheck) {
        // Persist contrastive cross-check against its own lesson directly.
        try {
          await _grammarRepo.recordSingleExerciseOutcome(
            lessonId: finishedItem.lesson.id,
            exerciseId: finishedExercise.id,
            isCorrect: isCorrect,
          );
          _hasPersistedChanges = true;
        } catch (_) {}
        if (!isCorrect) {
          _grammarRequeuedIds.add(finishedExercise.id);
          _grammarQueue.add(finishedItem);
        }
      } else {
        if (isCorrect) {
          _grammarPrimaryCorrect++;
          _grammarClearedIds.add(finishedExercise.id);
          if (finishedExercise.isDeepProduction) {
            _grammarCompletedDeepDrill = true;
          }
        } else {
          _grammarWrongIds.add(finishedExercise.id);
          _grammarRequeuedIds.add(finishedExercise.id);
          _grammarQueue.add(finishedItem);
          try {
            await _grammarRepo.addMistakeExercise(
              lessonId: finishedItem.lesson.id,
              exerciseId: finishedExercise.id,
            );
            _hasPersistedChanges = true;
          } catch (_) {}
        }
      }
    }

    if (_grammarQueue.isEmpty &&
        _grammarLesson != null &&
        !_grammarProgressSaved &&
        _grammarPrimaryTotal > 0) {
      _grammarProgressSaved = true;
      try {
        await _grammarRepo.submitPracticeResult(
          lessonId: _grammarLesson!.id,
          correctCount: _grammarPrimaryCorrect,
          totalCount: _grammarPrimaryTotal,
          wrongExerciseIds: _grammarWrongIds.toList(),
          clearedExerciseIds: _grammarClearedIds.toList(),
          completedDeepDrill: _grammarCompletedDeepDrill,
        );
        _hasPersistedChanges = true;
      } catch (_) {}
    }

    if (!mounted) return;
    final nextVocab = _engine?.nextCard();
    if (nextVocab != null) {
      _resetCardUi();
      setState(() {
        _activeGrammarItem = null;
        _currentCard = nextVocab;
      });
      _onCardPresented(nextVocab);
      return;
    }

    if (_grammarQueue.isNotEmpty) {
      final nextGrammar = _grammarQueue.removeAt(0);
      final showIntroNow =
          _grammarNeedsIntro && !nextGrammar.isContrastiveCrossCheck;
      if (showIntroNow) _grammarNeedsIntro = false;
      setState(() {
        _currentCard = null;
        _activeGrammarItem = nextGrammar;
        _showGrammarIntro = showIntroNow;
      });
      return;
    }

    setState(() {
      _currentCard = null;
      _activeGrammarItem = null;
    });
  }

  Future<void> _handleIntroContinue() async {
    final card = _currentCard;
    final engine = _engine;
    if (card == null || engine == null || _isSubmitting) return;
    TtsService().stop();

    setState(() => _isSubmitting = true);
    try {
      final outcome = engine.answer(card, correct: true);
      await widget.reviewRepo.recordStudyAnswer(outcome.record);
      _hasPersistedChanges = true;
      if (!mounted) return;

      final next = engine.nextCard();
      _resetCardUi();
      setState(() {
        _isSubmitting = false;
        _currentCard = next;
      });
      _onCardPresented(next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể lưu kết quả: $e')));
    }
  }

  void _startKnownCheck() {
    final card = _currentCard;
    final engine = _engine;
    if (card == null || engine == null || _isSubmitting) return;
    final check = engine.knownCheckFor(card);
    if (check == null) return;
    TtsService().stop();
    _resetCardUi();
    setState(() {
      _currentCard = check;
    });
    _onCardPresented(check);
  }

  Future<void> _submitChoice(int index) async {
    final card = _currentCard;
    final engine = _engine;
    if (card == null ||
        engine == null ||
        _isSubmitting ||
        _lastOutcome != null) {
      return;
    }

    _cardStopwatch.stop();
    final correct = index == card.correctOptionIndex;
    final outcome = engine.answer(
      card,
      correct: correct,
      elapsedMs: _cardStopwatch.elapsedMilliseconds,
    );

    setState(() {
      _selectedOptionIndex = index;
      _lastOutcome = outcome;
      _isSubmitting = true;
    });
    if (_autoSpeak) TtsService().speak(card.item.title);

    try {
      await widget.reviewRepo.recordStudyAnswer(outcome.record);
      _hasPersistedChanges = true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Không thể lưu kết quả: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  ClozeMaskResult? _clozeDetailFor(ReviewItemCandidate item) {
    if (item.exampleTexts.isEmpty) return null;
    return maskTargetWordDetail(
      item.exampleTexts.first,
      item.title,
      inflections: item.inflections,
    );
  }

  Future<void> _submitTyped() async {
    final card = _currentCard;
    final engine = _engine;
    if (card == null ||
        engine == null ||
        _isSubmitting ||
        _lastOutcome != null) {
      return;
    }
    if (_answerController.text.trim().isEmpty) return;

    _cardStopwatch.stop();
    final clozeDetail = card.kind == ReviewCardKind.cloze
        ? _clozeDetailFor(card.item)
        : null;
    final acceptedForms = <String>[
      if (clozeDetail != null) clozeDetail.matchedForm,
    ];
    final verdict = judgeTypedAnswer(
      _answerController.text,
      card.item.title,
      acceptedForms: acceptedForms,
    );
    final correct = verdict != TypedAnswerVerdict.wrong;
    final effectiveHint = _usedHint || verdict == TypedAnswerVerdict.nearMiss;

    final outcome = engine.answer(
      card,
      correct: correct,
      elapsedMs: _cardStopwatch.elapsedMilliseconds,
      usedHint: effectiveHint,
    );

    setState(() {
      _typedVerdict = verdict;
      _lastClozeExpectedForm = clozeDetail?.matchedForm;
      _lastOutcome = outcome;
      _isSubmitting = true;
    });
    if (_autoSpeak) TtsService().speak(card.item.title);

    try {
      await widget.reviewRepo.recordStudyAnswer(outcome.record);
      _hasPersistedChanges = true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Không thể lưu kết quả: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _giveUpTyped() async {
    final card = _currentCard;
    final engine = _engine;
    if (card == null ||
        engine == null ||
        _isSubmitting ||
        _lastOutcome != null) {
      return;
    }

    _cardStopwatch.stop();
    final clozeDetail = card.kind == ReviewCardKind.cloze
        ? _clozeDetailFor(card.item)
        : null;
    final outcome = engine.answer(
      card,
      correct: false,
      elapsedMs: _cardStopwatch.elapsedMilliseconds,
    );

    setState(() {
      _typedVerdict = TypedAnswerVerdict.wrong;
      _lastClozeExpectedForm = clozeDetail?.matchedForm;
      _lastOutcome = outcome;
      _isSubmitting = true;
    });
    if (_autoSpeak) TtsService().speak(card.item.title);

    try {
      await widget.reviewRepo.recordStudyAnswer(outcome.record);
      _hasPersistedChanges = true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Không thể lưu kết quả: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _revealLetterHint(StudyCard card) {
    final target =
        (card.kind == ReviewCardKind.cloze
            ? _clozeDetailFor(card.item)?.matchedForm
            : null) ??
        card.item.title;
    final maxReveal = (target.replaceAll(RegExp(r'\s+'), '').length - 1).clamp(
      1,
      5,
    );
    if (_hintLetters >= maxReveal) return;
    setState(() {
      _hintLetters++;
      _usedHint = true;
    });
  }

  Future<void> _handleGrammarIntroContinue() async {
    final lesson = _grammarLesson;
    if (lesson != null) {
      try {
        await _grammarRepo.markLessonCompleted(lesson.id);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _showGrammarIntro = false);
  }

  Future<void> _openGuidedGrammarFromIntro() async {
    final lesson = _grammarLesson;
    if (lesson == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            GrammarGuidedLessonScreen(lesson: lesson, grammarRepo: _grammarRepo),
      ),
    );
    if (!mounted) return;
    setState(() => _showGrammarIntro = false);
  }

  Future<void> _openTuneSheet() async {
    var tempMode = _sessionMode;
    var tempListening = _allowListening;
    var tempSpeaking = _allowSpeaking;
    var tempGrammar = _includeGrammar;
    var tempFocusMode = _focusMode;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Tùy chỉnh phiên ôn tập',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mỗi lần tập trung 5–6 từ mới qua các bậc khó dần, đan xen ôn đúng hạn (FSRS) và ngữ pháp.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Học thông minh (Khuyên dùng)'),
                        selected: tempMode == ReviewSessionMode.smartMix,
                        onSelected: (_) => setSheetState(
                          () => tempMode = ReviewSessionMode.smartMix,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Ôn nhanh (~8 thẻ)'),
                        selected: tempMode == ReviewSessionMode.quickReview,
                        onSelected: (_) => setSheetState(
                          () => tempMode = ReviewSessionMode.quickReview,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Chỉ ôn đến hạn'),
                        selected: tempMode == ReviewSessionMode.dueReview,
                        onSelected: (_) => setSheetState(
                          () => tempMode = ReviewSessionMode.dueReview,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Chỉ học từ mới'),
                        selected: tempMode == ReviewSessionMode.learnNew,
                        onSelected: (_) => setSheetState(
                          () => tempMode = ReviewSessionMode.learnNew,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Từ khó cần ôn'),
                        selected: tempMode == ReviewSessionMode.leeches,
                        onSelected: (_) => setSheetState(
                          () => tempMode = ReviewSessionMode.leeches,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.headphones_outlined),
                    title: const Text('Bài tập Nghe & tự đọc'),
                    subtitle: const Text(
                      'Tắt khi ở nơi không tiện mở âm thanh',
                    ),
                    value: tempListening,
                    onChanged: (v) => setSheetState(() => tempListening = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.mic_none_rounded),
                    title: const Text('Bài tập Nói (Micro / STT)'),
                    subtitle: const Text(
                      'Tắt khi không tiện đọc to thành tiếng',
                    ),
                    value: tempSpeaking,
                    onChanged: (v) => setSheetState(() => tempSpeaking = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.spellcheck_outlined),
                    title: const Text('Trộn bài tập Ngữ pháp'),
                    subtitle: const Text(
                      'Chèn bài giảng nhanh & câu ngữ pháp vào phiên ôn',
                    ),
                    value: tempGrammar,
                    onChanged: (v) => setSheetState(() => tempGrammar = v),
                  ),
                  const Divider(height: 20),
                  const Text(
                    'Mức cân bằng Học mới & Ôn tập',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<StudyFocusMode>(
                    segments: const [
                      ButtonSegment<StudyFocusMode>(
                        value: StudyFocusMode.consolidate,
                        label: Text('Củng cố'),
                      ),
                      ButtonSegment<StudyFocusMode>(
                        value: StudyFocusMode.balanced,
                        label: Text('Cân bằng'),
                      ),
                      ButtonSegment<StudyFocusMode>(
                        value: StudyFocusMode.expand,
                        label: Text('Mở rộng'),
                      ),
                    ],
                    selected: {tempFocusMode},
                    onSelectionChanged: (s) =>
                        setSheetState(() => tempFocusMode = s.first),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tempFocusMode.description,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Lưu & Áp dụng'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (applied != true || !mounted) return;
    final needsReload =
        tempMode != _sessionMode ||
        tempListening != _allowListening ||
        tempGrammar != _includeGrammar ||
        tempFocusMode != _focusMode;
    final prefs = await widget.settingsRepo.getPreferences();
    await widget.settingsRepo.savePreferences(
      prefs.copyWith(
        reviewAudioPrompted: true,
        reviewAllowListening: tempListening,
        reviewAllowSpeaking: tempSpeaking,
        reviewIncludeGrammar: tempGrammar,
        studyFocusMode: tempFocusMode.key,
      ),
    );
    if (!mounted) return;
    setState(() {
      _sessionMode = tempMode;
      _allowListening = tempListening;
      _allowSpeaking = tempSpeaking;
      _includeGrammar = tempGrammar;
      _focusMode = tempFocusMode;
      _autoSpeak = tempListening;
    });
    if (needsReload) {
      await _loadSession();
    }
  }

  String _titleForMode(ReviewSessionMode mode) => switch (mode) {
    ReviewSessionMode.smartMix => 'Học thông minh',
    ReviewSessionMode.quickReview => 'Ôn nhanh',
    ReviewSessionMode.dueReview => 'Ôn tập đến hạn',
    ReviewSessionMode.learnNew => 'Học từ mới',
    ReviewSessionMode.leeches => 'Từ khó cần ôn',
  };

  String _kindLabel(ReviewCardKind kind) => switch (kind) {
    ReviewCardKind.intro => 'Làm quen',
    ReviewCardKind.choiceEnToVi => 'Chọn nghĩa',
    ReviewCardKind.choiceViToEn => 'Chọn từ',
    ReviewCardKind.typeFromMeaning => 'Gõ từ',
    ReviewCardKind.cloze => 'Điền vào câu',
    ReviewCardKind.dictation => 'Nghe & Gõ',
  };

  ({String label, Color color}) _roleBadge(StudyCard card) {
    if (card.isKnownCheck) {
      return (label: 'Xác nhận đã biết', color: AppTheme.greenColor);
    }
    switch (card.role) {
      case StudyRole.learning:
        final stepLabel = card.learningStep == 0
            ? 'Làm quen'
            : 'Bậc ${card.learningStep}/${LearningSessionEngine.recallStep}';
        if (card.isRelearn) {
          return (label: 'Học lại • $stepLabel', color: AppTheme.amberColor);
        }
        return (label: 'Từ mới • $stepLabel', color: AppTheme.accentColor);
      case StudyRole.review:
        return (label: 'Ôn đến hạn', color: AppTheme.primaryColor);
      case StudyRole.spotCheck:
        return (label: 'Kiểm tra chéo', color: AppTheme.secondaryColor);
    }
  }

  String _outcomeMessage(StudyCard card, StudyAnswerOutcome outcome) {
    switch (outcome.record.type) {
      case StudyRecordType.graduateNew:
        return 'Tuyệt vời! Bạn đã nắm vững từ này — FSRS đã xếp lịch ôn tối ưu.';
      case StudyRecordType.graduateRelearn:
        return 'Đã ghi nhớ lại thành công!';
      case StudyRecordType.knownVerified:
        return 'Đã xác nhận! Từ được chuyển sang Thuần thục.';
      case StudyRecordType.knownFailed:
        return 'Chưa chính xác — từ sẽ được đưa vào nhóm học tập trung.';
      case StudyRecordType.learningStep:
        if (outcome.correct) {
          final next = outcome.record.nextLearningStep ?? card.learningStep;
          return 'Chính xác! Tiến lên bậc $next/${LearningSessionEngine.recallStep}.';
        }
        return 'Chưa đúng — từ này sẽ quay lại sớm để bạn nhớ kỹ hơn.';
      case StudyRecordType.review:
        if (outcome.correct) {
          return 'Chính xác! Khoảng cách ôn được FSRS tự động giãn rộng.';
        }
        return 'Chưa chính xác — từ được đưa vào nhóm học lại ngay trong phiên này.';
      case StudyRecordType.spotCheck:
        if (outcome.correct) {
          return 'Chính xác! Bạn vẫn nhớ rất chắc từ đã thuộc này.';
        }
        return 'Hơi quên rồi — từ được đưa về nhóm học lại để củng cố.';
      case StudyRecordType.introSeen:
        return '';
    }
  }

  Widget _buildAdaptiveLoadBanner(BuildContext context) {
    final plan = _sessionPlan;
    if (_loadBannerDismissed || plan == null || !plan.newWordsThrottled) {
      return const SizedBox.shrink();
    }

    final parts = <String>[
      if (plan.weakVocabCount > 0) '${plan.weakVocabCount} từ chưa vững',
      if (plan.weakGrammarCount > 0) '${plan.weakGrammarCount} bài ngữ pháp yếu',
    ];
    final loadText = parts.isEmpty
        ? 'kiến thức cần củng cố'
        : parts.join(' & ');
    final actionText = plan.newWordsPaused
        ? 'tạm dừng từ mới'
        : 'giảm bớt từ mới';

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.amberColor.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.amberColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.shield_outlined,
            size: 18,
            color: AppTheme.amberColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Ưu tiên củng cố $loadText — $actionText để tránh quá tải (${plan.focusMode.shortLabel}).',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () => setState(() => _loadBannerDismissed = true),
            icon: const Icon(Icons.close, size: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkingSetStrip(BuildContext context, StudyCard currentCard) {
    final engine = _engine;
    if (engine == null || engine.learningCount == 0) {
      return const SizedBox.shrink();
    }
    final cs = Theme.of(context).colorScheme;
    final snapshot = engine.workingSnapshot;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.layers_outlined, size: 16, color: cs.primary),
          const SizedBox(width: 6),
          Text(
            'Nhóm học (${snapshot.length}):',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < snapshot.length; i++) ...[
                    _buildSlotMeter(
                      step: snapshot[i].step,
                      isActive:
                          currentCard.role == StudyRole.learning &&
                          snapshot[i].id == currentCard.studyItemId,
                    ),
                    if (i < snapshot.length - 1) const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          if (engine.newWordsWaiting > 0) ...[
            const SizedBox(width: 8),
            Text(
              '+${engine.newWordsWaiting} chờ',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSlotMeter({required int step, required bool isActive}) {
    const totalSteps = LearningSessionEngine.recallStep;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: isActive
            ? AppTheme.primaryColor.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isActive
              ? AppTheme.primaryColor
              : Colors.grey.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var s = 1; s <= totalSteps; s++) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: step >= s
                    ? AppTheme.greenColor
                    : (isActive
                          ? AppTheme.primaryColor.withValues(alpha: 0.25)
                          : Colors.grey.withValues(alpha: 0.3)),
              ),
            ),
            if (s < totalSteps) const SizedBox(width: 3),
          ],
        ],
      ),
    );
  }

  Widget _buildMnemonicCallout(
    BuildContext context,
    ReviewItemCandidate item, {
    required bool allowEdit,
    bool emphasizeWhenEmpty = false,
  }) {
    final text = _mnemonicFor(item);
    if (text == null || text.isEmpty) {
      if (!allowEdit) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _editMnemonic(item),
          icon: Icon(
            Icons.lightbulb_outline,
            size: 16,
            color: emphasizeWhenEmpty ? AppTheme.amberColor : null,
          ),
          label: Text(
            emphasizeWhenEmpty
                ? 'Thêm mẹo nhớ cho từ khó này'
                : 'Thêm mẹo nhớ (mnemonic)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: emphasizeWhenEmpty ? FontWeight.bold : null,
              color: emphasizeWhenEmpty ? AppTheme.amberColor : null,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.amberColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.amberColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lightbulb_rounded,
            size: 18,
            color: AppTheme.amberColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mẹo nhớ của bạn',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.amberColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
          if (allowEdit)
            IconButton(
              onPressed: () => _editMnemonic(item),
              icon: const Icon(Icons.edit_outlined, size: 16),
              tooltip: 'Sửa mẹo nhớ',
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }

  Widget _buildSpeakingPracticeBar() {
    if (!_allowSpeaking || !_canRecognizeSpeech) return const SizedBox.shrink();
    final eval = _speechEval;
    final pct = eval == null ? null : (eval.accuracy * 100).round();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          OutlinedButton.icon(
            onPressed: _toggleSpeechPractice,
            style: OutlinedButton.styleFrom(
              foregroundColor: _isListeningSpeech
                  ? AppTheme.redColor
                  : AppTheme.primaryColor,
            ),
            icon: Icon(_isListeningSpeech ? Icons.mic : Icons.mic_none),
            label: Text(
              _isListeningSpeech ? 'Đang nghe... (Chạm để dừng)' : 'Tập phát âm từ này',
            ),
          ),
          if (_spokenTranscript.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              pct != null
                  ? 'Bạn đọc: "$_spokenTranscript" ($pct%)'
                  : 'Đang nhận diện: "$_spokenTranscript"',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: pct == null
                    ? Colors.grey
                    : (pct >= 80 ? AppTheme.greenColor : AppTheme.amberColor),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCardBody(BuildContext context, StudyCard card) {
    final item = card.item;
    final cs = Theme.of(context).colorScheme;
    final isAnswered = _lastOutcome != null;
    final firstExample = item.exampleTexts.isNotEmpty
        ? item.exampleTexts.first
        : null;
    final firstViExample =
        item.exampleTranslations.isNotEmpty &&
            item.exampleTranslations.first.trim().isNotEmpty
        ? item.exampleTranslations.first.trim()
        : null;
    final clozeDetail = _clozeDetailFor(item);
    final maskedSentence = clozeDetail?.maskedSentence;
    final primaryMeaning = item.meaningVi?.trim().isNotEmpty == true
        ? item.meaningVi!.trim()
        : item.definitionEn;

    switch (card.kind) {
      case ReviewCardKind.intro:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    item.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SpeakButton(
                  text: item.title,
                  iconSize: 28,
                  tooltip: 'Nghe phát âm',
                ),
              ],
            ),
            if (item.pronunciations.isNotEmpty) ...[
              const SizedBox(height: 6),
              IpaPronunciationBar(
                text: item.title,
                pronunciations: item.pronunciations,
                fontSize: 15,
              ),
            ],
            const SizedBox(height: 16),
            _buildMeaningBox(context, item),
            _buildMnemonicCallout(context, item, allowEdit: true),
            _buildSpeakingPracticeBar(),
          ],
        );

      case ReviewCardKind.choiceEnToVi:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Chọn nghĩa đúng của từ sau:',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    item.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SpeakButton(text: item.title, iconSize: 26),
              ],
            ),
            if (item.pronunciations.isNotEmpty) ...[
              const SizedBox(height: 6),
              IpaPronunciationBar(
                text: item.title,
                pronunciations: item.pronunciations,
                fontSize: 14,
              ),
            ],
            if (item.progress.isLeech == 1 && firstExample != null) ...[
              const SizedBox(height: 10),
              Text(
                '"$firstExample"',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  fontSize: 14,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            if (!isAnswered && item.progress.isLeech == 1)
              _buildMnemonicCallout(context, item, allowEdit: false),
            const SizedBox(height: 20),
            _buildOptionsList(card),
          ],
        );

      case ReviewCardKind.choiceViToEn:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Chọn từ tiếng Anh tương ứng:',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            Text(
              primaryMeaning,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppTheme.accentColor,
              ),
            ),
            if (item.meaningVi?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                item.definitionEn,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
              ),
            ],
            if (maskedSentence != null) ...[
              const SizedBox(height: 10),
              Text(
                '"$maskedSentence"',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  fontSize: 14,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            if (!isAnswered && item.progress.isLeech == 1)
              _buildMnemonicCallout(context, item, allowEdit: false),
            const SizedBox(height: 20),
            _buildOptionsList(card),
          ],
        );

      case ReviewCardKind.typeFromMeaning:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              card.isKnownCheck
                  ? 'Gõ lại từ tiếng Anh để xác nhận bạn đã thuộc:'
                  : 'Nhớ lại và gõ từ tiếng Anh:',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            Text(
              primaryMeaning,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.accentColor,
              ),
            ),
            if (item.meaningVi?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                item.definitionEn,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
              ),
            ],
            if (maskedSentence != null) ...[
              const SizedBox(height: 12),
              Text(
                '"$maskedSentence"',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  fontSize: 15,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            if (!isAnswered && item.progress.isLeech == 1)
              _buildMnemonicCallout(context, item, allowEdit: false),
            if (!isAnswered) _buildTypedInput(card),
          ],
        );

      case ReviewCardKind.cloze:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Điền từ còn thiếu vào câu:',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            if (maskedSentence != null)
              Text(
                maskedSentence,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            const SizedBox(height: 10),
            Text(
              firstViExample ?? primaryMeaning,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: cs.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
            if (item.meaningVi?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                'Nghĩa: ${item.meaningVi!.trim()}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (!isAnswered && item.progress.isLeech == 1)
              _buildMnemonicCallout(context, item, allowEdit: false),
            if (!isAnswered) _buildTypedInput(card),
          ],
        );

      case ReviewCardKind.dictation:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Nghe và gõ lại từ tiếng Anh',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (item.progress.isLeech == 1 &&
                item.meaningVi?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                'Gợi ý nghĩa: ${item.meaningVi!.trim()}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => TtsService().speak(item.title),
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Nghe phát âm'),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      TtsService().speak(item.title, customRate: 0.35),
                  icon: const Icon(Icons.slow_motion_video),
                  label: const Text('Nghe chậm'),
                ),
              ],
            ),
            if (!isAnswered) _buildTypedInput(card),
          ],
        );
    }
  }

  Widget _buildOptionsList(StudyCard card) {
    final cs = Theme.of(context).colorScheme;
    final answered = _lastOutcome != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < card.options.length; i++) ...[
          Builder(
            builder: (context) {
              final isSelected = _selectedOptionIndex == i;
              final isCorrect = i == card.correctOptionIndex;

              Color borderColor = cs.outlineVariant;
              Color bgColor = cs.surface;
              IconData? trailingIcon;
              Color? iconColor;

              if (answered) {
                if (isCorrect) {
                  borderColor = AppTheme.greenColor;
                  bgColor = AppTheme.greenColor.withValues(alpha: 0.12);
                  trailingIcon = Icons.check_circle;
                  iconColor = AppTheme.greenColor;
                } else if (isSelected) {
                  borderColor = AppTheme.redColor;
                  bgColor = AppTheme.redColor.withValues(alpha: 0.12);
                  trailingIcon = Icons.cancel;
                  iconColor = AppTheme.redColor;
                }
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  onTap: answered ? null : () => _submitChoice(i),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: borderColor,
                        width: answered && (isCorrect || isSelected)
                            ? 1.8
                            : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            String.fromCharCode(65 + i),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            card.options[i],
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (trailingIcon != null)
                          Icon(trailingIcon, color: iconColor, size: 20),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildTypedInput(StudyCard card) {
    final cs = Theme.of(context).colorScheme;
    final hintTarget =
        (card.kind == ReviewCardKind.cloze
            ? _clozeDetailFor(card.item)?.matchedForm
            : null) ??
        card.item.title;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        if (_hintLetters > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppTheme.amberColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Gợi ý: ${buildTypingHint(hintTarget, _hintLetters)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: AppTheme.amberColor,
              ),
            ),
          ),
        ],
        TextField(
          controller: _answerController,
          focusNode: _answerFocusNode,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitTyped(),
          decoration: InputDecoration(
            hintText: card.kind == ReviewCardKind.dictation
                ? 'Gõ từ bạn nghe được...'
                : 'Nhập từ tiếng Anh...',
            prefixIcon: Icon(
              card.kind == ReviewCardKind.dictation
                  ? Icons.hearing
                  : Icons.keyboard_alt_outlined,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _submitTyped,
                icon: const Icon(Icons.check),
                label: const Text('Kiểm tra'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () => _revealLetterHint(card),
              icon: const Icon(Icons.lightbulb_outline, size: 18),
              label: const Text('Gợi ý chữ cái'),
            ),
            TextButton.icon(
              onPressed: _giveUpTyped,
              style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
              icon: const Icon(Icons.help_outline, size: 18),
              label: const Text('Không nhớ'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMeaningBox(BuildContext context, ReviewItemCandidate item) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.meaningVi?.trim().isNotEmpty == true) ...[
            Text(
              'Nghĩa tiếng Việt:',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.meaningVi!.trim(),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.accentColor,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            'Định nghĩa (EN):',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.definitionEn,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: cs.onSurface,
            ),
          ),
          if (item.exampleTexts.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < item.exampleTexts.length; i++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '"${item.exampleTexts[i]}"',
                          style: TextStyle(
                            fontStyle: FontStyle.italic,
                            color: cs.onSurface,
                          ),
                        ),
                        if (i < item.exampleTranslations.length &&
                            item.exampleTranslations[i].trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              item.exampleTranslations[i].trim(),
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SpeakButton(text: item.exampleTexts[i], iconSize: 18),
                ],
              ),
              if (i < item.exampleTexts.length - 1) const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildRevealedFeedback(
    BuildContext context,
    StudyCard card,
    StudyAnswerOutcome outcome,
  ) {
    final isNearMiss = _typedVerdict == TypedAnswerVerdict.nearMiss;
    final bannerColor = outcome.correct
        ? (isNearMiss ? AppTheme.amberColor : AppTheme.greenColor)
        : AppTheme.redColor;
    final bannerIcon = outcome.correct
        ? (isNearMiss ? Icons.info_outline : Icons.check_circle)
        : Icons.cancel;

    final expectedDisplay =
        (_lastClozeExpectedForm != null &&
            _lastClozeExpectedForm!.toLowerCase() !=
                card.item.title.toLowerCase())
        ? '${_lastClozeExpectedForm!} (${card.item.title})'
        : card.item.title;

    final typedLine = switch (_typedVerdict) {
      TypedAnswerVerdict.exact => 'Chính xác: $expectedDisplay',
      TypedAnswerVerdict.nearMiss =>
        'Gần đúng (lỗi chính tả nhỏ) — Đáp án chuẩn: $expectedDisplay',
      TypedAnswerVerdict.wrong =>
        _answerController.text.trim().isEmpty
            ? 'Đáp án đúng: $expectedDisplay'
            : 'Bạn gõ "${_answerController.text.trim()}" — Đáp án đúng: $expectedDisplay',
      null => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bannerColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: bannerColor),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(bannerIcon, color: bannerColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (typedLine != null) ...[
                      Text(
                        typedLine,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      _outcomeMessage(card, outcome),
                      style: TextStyle(
                        fontWeight: typedLine == null
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                card.item.title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SpeakButton(text: card.item.title, iconSize: 24),
          ],
        ),
        if (card.item.pronunciations.isNotEmpty) ...[
          const SizedBox(height: 6),
          IpaPronunciationBar(
            text: card.item.title,
            pronunciations: card.item.pronunciations,
            fontSize: 14,
          ),
        ],
        const SizedBox(height: 12),
        _buildMeaningBox(context, card.item),
        _buildMnemonicCallout(
          context,
          card.item,
          allowEdit: true,
          emphasizeWhenEmpty:
              card.item.progress.isLeech == 1 || !outcome.correct,
        ),
        _buildSpeakingPracticeBar(),
      ],
    );
  }

  Widget _buildSessionSummary(BuildContext context, String titleText) {
    final summary = _engine?.summary ?? StudySessionSummary();
    final totalAnswered = summary.cardsAnswered + _grammarCompleted;
    final totalCorrect = summary.cardsCorrect + _grammarCorrect;
    final hasAnyWork = !summary.isEmpty || _grammarCompleted > 0;
    final accuracy = totalAnswered == 0
        ? 0
        : ((totalCorrect / totalAnswered) * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: Text(titleText),
        actions: [
          IconButton(
            onPressed: _openTuneSheet,
            tooltip: 'Tùy chỉnh phiên ôn tập',
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 600,
          expand: true,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.greenColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle_outline,
                      size: 72,
                      color: AppTheme.greenColor,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    !hasAnyWork
                        ? 'Không còn mục nào!'
                        : 'Hoàn thành phiên học!',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    !hasAnyWork
                        ? 'Hiện không có mục nào cần học trong chế độ này.'
                        : 'Độ chính xác phiên này: $accuracy% ($totalCorrect/$totalAnswered câu)',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, color: Colors.grey),
                  ),
                  if (hasAnyWork) ...[
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            if (summary.newLearned > 0 || !summary.isEmpty)
                              _buildSummaryRow(
                                'Từ mới đã nắm vững',
                                '${summary.newLearned}',
                                AppTheme.accentColor,
                              ),
                            if (summary.relearned > 0)
                              _buildSummaryRow(
                                'Từ đã học lại thành công',
                                '${summary.relearned}',
                                AppTheme.amberColor,
                              ),
                            if (summary.reviewsCorrect + summary.reviewsWrong >
                                0)
                              _buildSummaryRow(
                                'Ôn tập đến hạn',
                                '${summary.reviewsCorrect}/${summary.reviewsCorrect + summary.reviewsWrong} đúng',
                                AppTheme.primaryColor,
                              ),
                            if (summary.spotChecksPassed +
                                    summary.spotChecksFailed >
                                0)
                              _buildSummaryRow(
                                'Kiểm tra chéo từ đã thuộc',
                                '${summary.spotChecksPassed}/${summary.spotChecksPassed + summary.spotChecksFailed} đạt',
                                AppTheme.secondaryColor,
                              ),
                            if (summary.knownConfirmed > 0)
                              _buildSummaryRow(
                                'Xác nhận đã biết',
                                '${summary.knownConfirmed}',
                                AppTheme.greenColor,
                              ),
                            if (_grammarCompleted > 0)
                              _buildSummaryRow(
                                'Ngữ pháp (${_grammarLesson?.title ?? 'Ôn tập'})',
                                '$_grammarCorrect/$_grammarCompleted đúng',
                                const Color(0xFFEC4899),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _loadSession,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Học tiếp lượt mới'),
                      ),
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Quay lại'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 14)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleText = _titleForMode(_sessionMode);

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(titleText)),
        body: const SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    final activeGrammarItem = _activeGrammarItem;
    if (activeGrammarItem != null) {
      final grammarLesson = activeGrammarItem.lesson;
      final activeGrammar = activeGrammarItem.exercise;
      final cs = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(
          title: Text(titleText),
          actions: [
            IconButton(
              onPressed: _openTuneSheet,
              tooltip: 'Tùy chỉnh phiên ôn tập',
              icon: const Icon(Icons.tune),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (_engine?.progress ?? 0).clamp(0.0, 1.0),
              backgroundColor: cs.surfaceContainerHighest,
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFEC4899),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: ResponsiveContainer(
            maxWidth: 680,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _showGrammarIntro
                  ? InlineGrammarIntroCard(
                      lesson: grammarLesson,
                      allowListening: _allowListening,
                      isRemediation: _grammarIntroIsRemediation,
                      onContinue: _handleGrammarIntroContinue,
                      onOpenGuidedLesson: _openGuidedGrammarFromIntro,
                    )
                  : InlineGrammarCard(
                      lesson: grammarLesson,
                      exercise: activeGrammar,
                      index: _grammarCompleted + 1,
                      total: _grammarTotal,
                      allowListening: _allowListening,
                      allowSpeaking: _allowSpeaking,
                      speakingService: widget.speakingService,
                      isRetry: _grammarRequeuedIds.contains(activeGrammar.id),
                      hideLessonTitle:
                          activeGrammarItem.isContrastiveCrossCheck,
                      contrastivePackTitle:
                          activeGrammarItem.contrastivePack?.title,
                      onCompleted: _handleGrammarCompleted,
                    ),
            ),
          ),
        ),
      );
    }

    final card = _currentCard;
    if (card == null) {
      return _buildSessionSummary(context, titleText);
    }

    final roleBadge = _roleBadge(card);
    final isIntro = card.kind == ReviewCardKind.intro && !card.isKnownCheck;
    final outcome = _lastOutcome;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(titleText),
        actions: [
          IconButton(
            onPressed: () => setState(() => _autoSpeak = !_autoSpeak),
            tooltip: _autoSpeak ? 'Tắt tự đọc phát âm' : 'Bật tự đọc phát âm',
            icon: Icon(
              _autoSpeak ? Icons.volume_up_outlined : Icons.volume_off_outlined,
            ),
          ),
          IconButton(
            onPressed: _openTuneSheet,
            tooltip: 'Đổi chế độ học',
            icon: const Icon(Icons.tune),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_engine?.progress ?? 0).clamp(0.0, 1.0),
            backgroundColor: cs.surfaceContainerHighest,
            valueColor: const AlwaysStoppedAnimation<Color>(
              AppTheme.primaryColor,
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: Column(
            children: [
              _buildAdaptiveLoadBanner(context),
              _buildWorkingSetStrip(context, card),
              Expanded(
                child: Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: roleBadge.color.withValues(alpha: 0.35),
                      width: 1.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _pill(roleBadge.label, roleBadge.color),
                              _pill(
                                _kindLabel(card.kind),
                                cs.onSurfaceVariant,
                                bg: cs.surfaceContainerHighest,
                              ),
                              if (card.item.progress.isLeech == 1)
                                _pill(
                                  'Từ khó',
                                  AppTheme.redColor,
                                  icon: Icons.warning_amber_rounded,
                                ),
                              if (card.item.fromNotification)
                                _pill(
                                  'Vừa thông báo',
                                  AppTheme.amberColor,
                                  icon: Icons.notifications_active_outlined,
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.inverseSurface,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  card.item.posOrType.toUpperCase(),
                                  style: TextStyle(
                                    color: cs.onInverseSurface,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              if (card.item.cefrLevel != null)
                                CefrBadge(level: card.item.cefrLevel),
                            ],
                          ),
                          const SizedBox(height: 20),
                          _buildCardBody(context, card),
                          if (outcome != null)
                            _buildRevealedFeedback(context, card, outcome),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (isIntro) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _handleIntroContinue,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Đã xem, bắt đầu ghi nhớ'),
                  ),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: _isSubmitting ? null : _startKnownCheck,
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: const Text('Tôi đã biết từ này (kiểm tra nhanh)'),
                ),
              ] else if (outcome != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _advanceToNextCard,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Tiếp tục'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String label, Color color, {Color? bg, IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg ?? color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
