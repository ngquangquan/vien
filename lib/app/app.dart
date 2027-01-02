import 'dart:async';

import 'package:flutter/material.dart';

import '../core/database/app_database.dart';
import '../core/database/seed_service.dart';
import '../core/backup/backup_service.dart';
import '../core/notifications/notification_service.dart';
import '../core/speaking/speaking_service.dart';
import '../core/tts/tts_service.dart';
import '../features/vocabulary/data/vocabulary_repository.dart';
import '../features/phrases/data/phrases_repository.dart';
import '../features/tags/data/tags_repository.dart';
import '../features/review/data/review_repository.dart';
import '../features/quiz/data/quiz_repository.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/speaking/data/speaking_repository.dart';
import '../features/speaking/presentation/pronunciation_drill_screen.dart';
import '../features/grammar/data/grammar_repository.dart';
import '../features/grammar/presentation/grammar_detail_screen.dart';
import '../features/grammar/presentation/grammar_practice_screen.dart';
import '../features/phrases/presentation/phrase_detail_screen.dart';
import '../features/review/presentation/review_screen.dart';
import '../features/vocabulary/presentation/headword_detail_screen.dart';
import 'main_scaffold.dart';
import 'theme.dart';

class EnglishLearningApp extends StatefulWidget {
  final AppDatabase db;
  final NotificationService notifService;

  const EnglishLearningApp({
    super.key,
    required this.db,
    required this.notifService,
  });

  @override
  State<EnglishLearningApp> createState() => _EnglishLearningAppState();
}

class _EnglishLearningAppState extends State<EnglishLearningApp>
    with WidgetsBindingObserver {
  final navigatorKey = GlobalKey<NavigatorState>();
  late final VocabularyRepository vocabRepo;
  late final PhrasesRepository phrasesRepo;
  late final TagsRepository tagsRepo;
  late final ReviewRepository reviewRepo;
  late final QuizRepository quizRepo;
  late final SettingsRepository settingsRepo;
  late final BackupService backupService;
  late final SpeakingRepository speakingRepo;
  late final GrammarRepository grammarRepo;
  late final SpeakingService speakingService;
  late final Stream<UserPreferences> _prefsStream;
  UserPreferences _initialPrefs = const UserPreferences();
  bool _shouldAutoOpenOnboarding = false;
  bool _isReady = false;
  bool _seedFailed = false;
  double _seedProgress = 0;
  String _seedMessage = 'Đang chuẩn bị dữ liệu...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    vocabRepo = VocabularyRepository(widget.db);
    phrasesRepo = PhrasesRepository(widget.db);
    tagsRepo = TagsRepository(widget.db);
    reviewRepo = ReviewRepository(widget.db);
    quizRepo = QuizRepository(widget.db, reviewRepo);
    settingsRepo = SettingsRepository(widget.db);
    backupService = BackupService(widget.db, vocabRepo, phrasesRepo);
    speakingRepo = SpeakingRepository(widget.db);
    grammarRepo = GrammarRepository(widget.db);
    speakingService = SpeakingService();
    _prefsStream = settingsRepo.watchPreferences();

    _initApp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isReady) {
      unawaited(_rescheduleReminders(onlyIfLow: true));
    }
  }

  Future<void> _initApp() async {
    if (mounted && _seedFailed) {
      setState(() {
        _seedFailed = false;
        _seedProgress = 0;
        _seedMessage = 'Đang chuẩn bị dữ liệu...';
      });
    }
    final seeded = await _seedAssets();
    if (!seeded) return;

    try {
      final prefs = await settingsRepo.getPreferences();
      _initialPrefs = prefs;
      await TtsService().setSpeechRate(prefs.ttsSpeechRate);
      if (!prefs.onboardingCompleted) {
        final stats = await reviewRepo.getLearningStats();
        final started =
            (stats['learning'] ?? 0) +
            (stats['review'] ?? 0) +
            (stats['mastered'] ?? 0);
        _shouldAutoOpenOnboarding = started < 10;
      }
    } catch (e) {
      debugPrint('TTS rate load error: $e');
    }

    try {
      // Initialize notification service
      await widget.notifService.initialize(
        onSelectNotification: _openPayload,
        onActionHandled: () => unawaited(_rescheduleReminders()),
      );
    } catch (e, st) {
      debugPrint('Notification initialization error: $e\n$st');
    }

    unawaited(_rescheduleReminders());

    if (mounted) {
      setState(() => _isReady = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openLaunchNotification();
      });
    }
  }

  /// Only a finite batch of occurrences is ever scheduled (and desktop timers
  /// live in memory), so top the schedule up on every launch and resume —
  /// otherwise reminders silently stop once the batch runs out.
  Future<void> _rescheduleReminders({bool onlyIfLow = false}) async {
    try {
      final prefs = await settingsRepo.getPreferences();
      if (!prefs.reminderEnabled) return;
      if (!await widget.notifService.hasNotificationPermission()) return;
      if (onlyIfLow) {
        await widget.notifService.rescheduleFromCronIfNeeded(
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
      } else {
        await widget.notifService.scheduleFromCron(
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
      }
    } catch (e, st) {
      debugPrint('Reminder reschedule error: $e\n$st');
    }
  }

  Future<bool> _seedAssets() async {
    try {
      final seeder = SeedService(widget.db);
      await seeder.seedFromAssets(
        onProgress: (progress, message) {
          if (!mounted) return;
          setState(() {
            _seedProgress = progress;
            _seedMessage = message;
          });
        },
      );
      return true;
    } catch (e, st) {
      debugPrint('Seed initialization error: $e\n$st');
      if (mounted) {
        setState(() {
          _seedFailed = true;
          _seedMessage = 'Không thể nạp dữ liệu. $e';
        });
      }
      return false;
    }
  }

  Future<void> _openPayload(String? payload) async {
    if (payload == null) return;
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    if (payload == '/review') {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ReviewScreen(
            reviewRepo: reviewRepo,
            settingsRepo: settingsRepo,
            speakingService: speakingService,
            notifService: widget.notifService,
            grammarRepo: grammarRepo,
          ),
        ),
      );
      return;
    }

    final parsed = NotificationPayload.parse(payload);
    if (parsed == null) return;

    if (parsed.isPronunciation || parsed.isWordStress) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: Text(
                parsed.isWordStress
                    ? 'Luyện trọng âm từ'
                    : 'Luyện phát âm (-ed / -s)',
              ),
            ),
            body: SafeArea(
              child: PronunciationDrillView(
                speakingService: speakingService,
                speakingRepo: speakingRepo,
                initialMode: parsed.isWordStress
                    ? PronunciationDrillMode.wordStress
                    : PronunciationDrillMode.endingSounds,
              ),
            ),
          ),
        ),
      );
      return;
    }

    if (parsed.isIrregularVerb) {
      final lesson = await grammarRepo.getLessonById('gram-a2-irregular-verbs');
      if (lesson == null) return;
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => GrammarDetailScreen(
            lesson: lesson,
            grammarRepo: grammarRepo,
            speakingService: speakingService,
          ),
        ),
      );
      return;
    }

    if (parsed.isGrammar) {
      final lesson = await grammarRepo.getLessonById(parsed.targetId);
      if (lesson == null) return;
      if (parsed.isGrammarTeach) {
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => GrammarDetailScreen(
              lesson: lesson,
              grammarRepo: grammarRepo,
              speakingService: speakingService,
            ),
          ),
        );
      } else {
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => GrammarPracticeScreen(
              lesson: lesson,
              grammarRepo: grammarRepo,
              priorityExerciseIds: parsed.grammarExerciseId != null
                  ? [parsed.grammarExerciseId!]
                  : const [],
              speakingService: speakingService,
            ),
          ),
        );
      }
      return;
    }

    if (parsed.isRecall && parsed.studyItemId != null) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ReviewScreen(
            reviewRepo: reviewRepo,
            settingsRepo: settingsRepo,
            speakingService: speakingService,
            notifService: widget.notifService,
            grammarRepo: grammarRepo,
            focusStudyItemId: parsed.studyItemId,
          ),
        ),
      );
      return;
    }

    if (parsed.isPhrase) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PhraseDetailScreen(
            phraseId: parsed.targetId,
            phrasesRepo: phrasesRepo,
          ),
        ),
      );
      return;
    }

    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => HeadwordDetailScreen(
          headwordId: parsed.targetId,
          vocabRepo: vocabRepo,
        ),
      ),
    );
  }

  Future<void> _openLaunchNotification() async {
    final payload = await widget.notifService.getLaunchPayload();
    if (payload != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openPayload(payload);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isReady) {
      final percent = (_seedProgress * 100).round();
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_seedFailed) ...[
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: AppTheme.redColor,
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(_seedMessage, textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _initApp,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  ] else ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      'Đang khởi tạo từ điển offline: $percent%',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: LinearProgressIndicator(value: _seedProgress),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(_seedMessage, textAlign: TextAlign.center),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return StreamBuilder<UserPreferences>(
      stream: _prefsStream,
      initialData: _initialPrefs,
      builder: (context, snapshot) {
        final modeStr = snapshot.data?.themeMode ?? _initialPrefs.themeMode;
        final resolvedThemeMode = switch (modeStr) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        };
        return MaterialApp(
          navigatorKey: navigatorKey,
          title: 'English Learning',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: resolvedThemeMode,
          home: MainScaffold(
            vocabRepo: vocabRepo,
            phrasesRepo: phrasesRepo,
            reviewRepo: reviewRepo,
            quizRepo: quizRepo,
            tagsRepo: tagsRepo,
            settingsRepo: settingsRepo,
            backupService: backupService,
            notifService: widget.notifService,
            speakingRepo: speakingRepo,
            grammarRepo: grammarRepo,
            speakingService: speakingService,
            autoOpenOnboarding: _shouldAutoOpenOnboarding,
          ),
        );
      },
    );
  }
}
