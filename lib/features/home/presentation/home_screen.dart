import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/utils/responsive.dart';
import '../../grammar/data/grammar_repository.dart';
import '../../grammar/presentation/grammar_list_screen.dart';
import '../../listening/presentation/listening_hub_screen.dart';
import '../../phrases/data/phrases_repository.dart';
import '../../phrases/presentation/phrases_list_screen.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/presentation/quiz_screen.dart';
import '../../reading/data/reading_repository.dart';
import '../../reading/presentation/reading_list_screen.dart';
import '../../review/data/review_repository.dart';
import '../../review/presentation/review_screen.dart';
import '../../settings/data/settings_repository.dart';
import '../../speaking/data/dialogue_repository.dart';
import '../../speaking/data/speaking_repository.dart';
import '../../speaking/presentation/speaking_hub_screen.dart';
import '../../vocabulary/data/vocabulary_repository.dart';
import '../../vocabulary/presentation/vocabulary_list_screen.dart';
import '../../writing/data/writing_repository.dart';
import '../../writing/presentation/writing_studio_screen.dart';
import '../domain/daily_checklist.dart';
import 'quick_onboarding_screen.dart';

class HomeScreen extends StatefulWidget {
  final VocabularyRepository vocabRepo;
  final PhrasesRepository phrasesRepo;
  final ReviewRepository reviewRepo;
  final QuizRepository quizRepo;
  final SettingsRepository settingsRepo;
  final NotificationService? notifService;
  final SpeakingRepository? speakingRepo;
  final GrammarRepository? grammarRepo;
  final ReadingRepository? readingRepo;
  final DialogueRepository? dialogueRepo;
  final SpeakingService? speakingService;
  final ValueListenable<int>? refreshListenable;

  const HomeScreen({
    super.key,
    required this.vocabRepo,
    required this.phrasesRepo,
    required this.reviewRepo,
    required this.quizRepo,
    required this.settingsRepo,
    this.notifService,
    this.speakingRepo,
    this.grammarRepo,
    this.readingRepo,
    this.dialogueRepo,
    this.speakingService,
    this.refreshListenable,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  Map<String, int> _stats = {};
  DailyStudyProgress _dailyProgress = const DailyStudyProgress(
    reviewedToday: 0,
    learnedNewToday: 0,
    streakDays: 0,
  );
  UserPreferences _prefs = const UserPreferences();
  StudyAnalytics _analytics = StudyAnalytics.empty;
  int _dueGrammarCount = 0;
  int _grammarMistakeCount = 0;
  int _grammarTotalLessons = 50;
  int _grammarEarnedStars = 0;
  int _grammarMaxStars = 150;
  int _readingCompletedCount = 0;
  int _readingTotalCount = 40;
  int _dialogueTotalCount = 45;
  int _writingJournalCount = 0;
  SpeakingListeningProgress _speakingProgress = SpeakingListeningProgress.empty;
  DailyActivitySnapshot _dailyActivity = const DailyActivitySnapshot(
    reviewedToday: 0,
    dailyGoal: 10,
    didListeningToday: false,
    didSpeakingToday: false,
    didReadingToday: false,
    didGrammarToday: false,
    didWritingToday: false,
  );
  bool _hasNotifPermission = true;
  bool _requestingNotifPerm = false;
  bool _isLoading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.refreshListenable?.addListener(_onExternalRefresh);
    _loadData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        _prefs.reminderEnabled &&
        widget.notifService != null) {
      _recheckNotifPermissionOnResume();
    }
  }

  Future<void> _recheckNotifPermissionOnResume() async {
    try {
      final granted = await widget.notifService!.hasNotificationPermission();
      if (!mounted || granted == _hasNotifPermission) return;
      setState(() => _hasNotifPermission = granted);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshListenable != widget.refreshListenable) {
      oldWidget.refreshListenable?.removeListener(_onExternalRefresh);
      widget.refreshListenable?.addListener(_onExternalRefresh);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.refreshListenable?.removeListener(_onExternalRefresh);
    super.dispose();
  }

  void _onExternalRefresh() {
    if (mounted) _loadData();
  }

  Future<void> _loadData() async {
    final gen = ++_loadGeneration;
    final stats = await widget.reviewRepo.getLearningStats();
    final dailyProgress = await widget.reviewRepo.getDailyStudyProgress();
    final prefs = await widget.settingsRepo.getPreferences();
    final analytics = await widget.reviewRepo.getStudyAnalytics();
    final grammarRepo =
        widget.grammarRepo ?? GrammarRepository(widget.vocabRepo.db);
    final dueGrammar = await grammarRepo.getDueLessons();
    final grammarProgress = await grammarRepo.getProgressMap();
    final grammarMistakes = await grammarRepo.getMistakeEntries();
    final grammarStats = await grammarRepo.getCategoryMasteryStats();
    final grammarEarnedStars = grammarStats.fold<int>(
      0,
      (sum, s) => sum + s.earnedStars,
    );
    final grammarMaxStars = grammarStats.fold<int>(
      0,
      (sum, s) => sum + s.maxStars,
    );
    final grammarTotalLessons = grammarStats.fold<int>(
      0,
      (sum, s) => sum + s.totalLessons,
    );
    final readingRepo =
        widget.readingRepo ?? ReadingRepository(widget.vocabRepo.db);
    final readingProgress = await readingRepo.getProgressMap();
    int readingTotal = 40;
    int readingCompleted = 0;
    try {
      final passages = await readingRepo.getPassages();
      readingTotal = passages.length;
      readingCompleted = passages
          .where((p) => (readingProgress[p.id]?.completedCount ?? 0) > 0)
          .length;
    } catch (_) {
      readingTotal = 40;
      readingCompleted = readingProgress.values
          .where((p) => p.completedCount > 0)
          .length;
    }
    final speakingRepo =
        widget.speakingRepo ?? SpeakingRepository(widget.vocabRepo.db);
    final speakingProgress = await speakingRepo.getProgress();
    int dialogueTotal = 45;
    try {
      dialogueTotal = await (widget.dialogueRepo ?? DialogueRepository())
          .getTotalCount();
    } catch (_) {
      dialogueTotal = 45;
    }
    final writingRepo = WritingRepository(
      widget.vocabRepo.db,
      grammarRepo: grammarRepo,
    );
    final writingEntries = await writingRepo.getEntries();
    var hasNotifPerm = true;
    if (prefs.reminderEnabled && widget.notifService != null) {
      try {
        hasNotifPerm = await widget.notifService!.hasNotificationPermission();
      } catch (_) {
        hasNotifPerm = true;
      }
    }
    final now = DateTime.now();
    final dailyActivity = DailyActivitySnapshot(
      reviewedToday: dailyProgress.reviewedToday,
      dailyGoal: prefs.dailyGoal,
      didListeningToday: isTimestampToday(
        speakingProgress.lastListeningAtMs,
        now: now,
      ),
      didSpeakingToday:
          isTimestampToday(speakingProgress.lastSpeakingAtMs, now: now) ||
          speakingProgress.dialogueProgress.values.any(
            (d) => isTimestampToday(d.lastPracticedAtMs, now: now),
          ),
      didReadingToday: readingProgress.values.any(
        (r) => isTimestampToday(r.lastReadAtMs, now: now),
      ),
      didGrammarToday: grammarProgress.values.any(
        (g) => isTimestampToday(g.lastPracticedAtMs, now: now),
      ),
      didWritingToday: writingEntries.any(
        (w) => isTimestampToday(w.createdAtMs, now: now),
      ),
    );
    if (mounted && gen == _loadGeneration) {
      setState(() {
        _stats = stats;
        _dailyProgress = dailyProgress;
        _prefs = prefs;
        _analytics = analytics;
        _dueGrammarCount = dueGrammar.length;
        _grammarMistakeCount = grammarMistakes.length;
        _grammarTotalLessons = grammarTotalLessons > 0 ? grammarTotalLessons : 50;
        _grammarEarnedStars = grammarEarnedStars;
        _grammarMaxStars = grammarMaxStars > 0 ? grammarMaxStars : 150;
        _readingCompletedCount = readingCompleted;
        _readingTotalCount = readingTotal > 0 ? readingTotal : 40;
        _dialogueTotalCount = dialogueTotal > 0 ? dialogueTotal : 45;
        _writingJournalCount = writingEntries.length;
        _speakingProgress = speakingProgress;
        _dailyActivity = dailyActivity;
        _hasNotifPermission = hasNotifPerm;
        _isLoading = false;
      });
    }
  }

  Future<void> _openQuickOnboarding() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => QuickOnboardingScreen(
          settingsRepo: widget.settingsRepo,
          quizRepo: widget.quizRepo,
          notifService: widget.notifService,
        ),
      ),
    );
    if (changed == true && mounted) {
      _loadData();
    }
  }

  Future<void> _openChecklistAction(DailyChecklistAction action) async {
    final grammarRepo =
        widget.grammarRepo ?? GrammarRepository(widget.vocabRepo.db);
    final speakingRepo =
        widget.speakingRepo ?? SpeakingRepository(widget.vocabRepo.db);
    final readingRepo = ReadingRepository(widget.vocabRepo.db);
    final writingRepo = WritingRepository(
      widget.vocabRepo.db,
      grammarRepo: grammarRepo,
    );

    final Widget screen = switch (action) {
      DailyChecklistAction.review => ReviewScreen(
        reviewRepo: widget.reviewRepo,
        settingsRepo: widget.settingsRepo,
        speakingService: widget.speakingService,
        notifService: widget.notifService,
        grammarRepo: grammarRepo,
      ),
      DailyChecklistAction.listening => ListeningHubScreen(
        speakingRepo: speakingRepo,
        readingRepo: readingRepo,
        vocabRepo: widget.vocabRepo,
        settingsRepo: widget.settingsRepo,
      ),
      DailyChecklistAction.speaking => SpeakingHubScreen(
        speakingRepo: speakingRepo,
        settingsRepo: widget.settingsRepo,
        speakingService: widget.speakingService,
      ),
      DailyChecklistAction.reading => ReadingListScreen(
        readingRepo: readingRepo,
        vocabRepo: widget.vocabRepo,
      ),
      DailyChecklistAction.grammar => GrammarListScreen(
        grammarRepo: grammarRepo,
        settingsRepo: widget.settingsRepo,
        speakingService: widget.speakingService,
      ),
      DailyChecklistAction.writing => WritingStudioScreen(
        writingRepo: writingRepo,
        settingsRepo: widget.settingsRepo,
      ),
    };

    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _loadData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: SafeArea(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.auto_stories, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'English Learning',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _openQuickOnboarding,
            tooltip: 'Thiết lập lộ trình học (30 giây)',
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              ResponsiveContainer(
                maxWidth: 1080,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
            if (!_prefs.onboardingCompleted &&
                ((_stats['learning'] ?? 0) +
                        (_stats['review'] ?? 0) +
                        (_stats['mastered'] ?? 0)) <
                    10) ...[
              _buildQuickOnboardingBanner(context),
              const SizedBox(height: 16),
            ] else if (_prefs.reminderEnabled &&
                widget.notifService != null &&
                !_hasNotifPermission) ...[
              _buildNotifPermissionBanner(context),
              const SizedBox(height: 16),
            ],
            StreamBuilder<int>(
              stream: widget.reviewRepo.watchStartedDueCount(),
              builder: (context, snapshot) {
                final dueCount = snapshot.data ?? 0;

                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1E40AF), Color(0xFF3B82F6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Học & Ôn tập thông minh',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              dueCount > 0 && _dueGrammarCount > 0
                                  ? '$dueCount từ · $_dueGrammarCount ngữ pháp đến hạn'
                                  : dueCount > 0
                                  ? '$dueCount mục đến hạn'
                                  : _dueGrammarCount > 0
                                  ? '$_dueGrammarCount bài ngữ pháp đến hạn'
                                  : 'Đã hoàn thành ôn tập',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        dueCount > 0 || _dueGrammarCount > 0
                            ? 'Ôn tập hôm nay'
                            : 'Phiên học thông minh hôm nay',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dueCount > 0 || _dueGrammarCount > 0
                            ? 'Gộp từ vựng FSRS, ngữ pháp đến hạn & bài tập theo môi trường học'
                            : 'Học nhóm 5–6 từ mới + ngữ pháp theo bậc khó dần, tự chấm điểm',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF1E40AF),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                              ),
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (ctx) => ReviewScreen(
                                      reviewRepo: widget.reviewRepo,
                                      settingsRepo: widget.settingsRepo,
                                      speakingService: widget.speakingService,
                                      notifService: widget.notifService,
                                      grammarRepo: widget.grammarRepo,
                                    ),
                                  ),
                                );
                                _loadData();
                              },
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text(
                                'Bắt đầu học ngay',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.65),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 14,
                                ),
                              ),
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (ctx) => ReviewScreen(
                                      reviewRepo: widget.reviewRepo,
                                      settingsRepo: widget.settingsRepo,
                                      initialMode:
                                          ReviewSessionMode.quickReview,
                                      speakingService: widget.speakingService,
                                      notifService: widget.notifService,
                                      grammarRepo: widget.grammarRepo,
                                    ),
                                  ),
                                );
                                _loadData();
                              },
                              icon: const Icon(Icons.bolt_rounded, size: 18),
                              label: const Text(
                                'Ôn nhanh',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 24),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Mục tiêu hàng ngày',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.amberColor.withValues(
                                  alpha: 0.16,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '🔥 ${_dailyProgress.streakDays} ngày',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: Colors.deepOrange,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${_dailyProgress.reviewedToday} / ${_prefs.dailyGoal} lượt',
                              style: const TextStyle(
                                color: AppTheme.primaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value:
                            (_dailyProgress.reviewedToday /
                                    (_prefs.dailyGoal > 0
                                        ? _prefs.dailyGoal
                                        : 10))
                                .clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppTheme.accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            _buildDailyChecklistCard(context),

            const SizedBox(height: 24),
            const Text(
              'Khám phá & Học tập',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            LayoutBuilder(
              builder: (context, constraints) {
                int crossAxisCount = 2;
                double childAspectRatio = 1.15;
                if (constraints.maxWidth >= 840) {
                  crossAxisCount = 4;
                  childAspectRatio = 1.35;
                } else if (constraints.maxWidth >= 540) {
                  crossAxisCount = 2;
                  childAspectRatio = 1.35;
                } else if (constraints.maxWidth < 330) {
                  crossAxisCount = 1;
                  childAspectRatio = 1.9;
                }

                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  childAspectRatio: childAspectRatio,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildActionCard(
                      context,
                      title: 'Từ vựng (CEFR)',
                      subtitle: '${_stats['total'] ?? 0} mục từ',
                      icon: Icons.menu_book,
                      color: const Color(0xFF3B82F6),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (ctx) => VocabularyListScreen(
                            vocabRepo: widget.vocabRepo,
                            quizRepo: widget.quizRepo,
                            settingsRepo: widget.settingsRepo,
                          ),
                        ),
                      ),
                    ),
                    _buildActionCard(
                      context,
                      title: 'Cụm từ & Phrasal Verbs',
                      subtitle: 'Idioms, Collocations & PV',
                      icon: Icons.format_quote,
                      color: const Color(0xFF0D9488),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (ctx) =>
                              PhrasesListScreen(phrasesRepo: widget.phrasesRepo),
                        ),
                      ),
                    ),
                    _buildActionCard(
                      context,
                      title: 'Đọc hiểu (A1–C1)',
                      subtitle: 'Chạm từ tra ngay & Quiz',
                      icon: Icons.auto_stories_outlined,
                      color: const Color(0xFF6366F1),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => ReadingListScreen(
                              readingRepo: ReadingRepository(widget.vocabRepo.db),
                              vocabRepo: widget.vocabRepo,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                    _buildActionCard(
                      context,
                      title: 'Ngữ pháp (A1–C1)',
                      subtitle: _grammarMistakeCount > 0
                          ? '$_grammarMistakeCount câu sai · $_dueGrammarCount bài cần ôn'
                          : (_dueGrammarCount > 0
                                ? '$_dueGrammarCount bài cần ôn (FSRS)'
                                : '$_grammarTotalLessons bài học dễ → khó & 12 Thì'),
                      icon: Icons.spellcheck,
                      color: const Color(0xFFEC4899),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => GrammarListScreen(
                              grammarRepo:
                                  widget.grammarRepo ??
                                  GrammarRepository(widget.vocabRepo.db),
                              settingsRepo: widget.settingsRepo,
                              speakingService: widget.speakingService,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                    _buildActionCard(
                      context,
                      title: 'Luyện Nghe (Listening)',
                      subtitle: (_speakingProgress.totalDictationAttempts +
                                  _speakingProgress.totalClozeAttempts) >
                              0
                          ? '${_speakingProgress.totalDictationAttempts} chép · ${_speakingProgress.totalClozeAttempts} điền từ'
                          : 'Dictation · Điền từ Cloze · $_readingTotalCount bài',
                      icon: Icons.headphones_rounded,
                      color: const Color(0xFF0284C7),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => ListeningHubScreen(
                              speakingRepo:
                                  widget.speakingRepo ??
                                  SpeakingRepository(widget.vocabRepo.db),
                              readingRepo: ReadingRepository(
                                widget.vocabRepo.db,
                              ),
                              vocabRepo: widget.vocabRepo,
                              settingsRepo: widget.settingsRepo,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                    _buildActionCard(
                      context,
                      title: 'Luyện nói & Shadowing',
                      subtitle: _speakingProgress.completedDialoguesCount > 0
                          ? '${_speakingProgress.completedDialoguesCount}/$_dialogueTotalCount hội thoại · TB ${(_speakingProgress.avgShadowingAccuracy * 100).round()}%'
                          : (_speakingProgress.totalShadowingAttempts > 0
                                ? '${_speakingProgress.totalShadowingAttempts} lượt · TB ${(_speakingProgress.avgShadowingAccuracy * 100).round()}%'
                                : '$_dialogueTotalCount hội thoại · Phản xạ & Phát âm'),
                      icon: Icons.record_voice_over,
                      color: const Color(0xFF10B981),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => SpeakingHubScreen(
                              speakingRepo:
                                  widget.speakingRepo ??
                                  SpeakingRepository(widget.vocabRepo.db),
                              settingsRepo: widget.settingsRepo,
                              speakingService: widget.speakingService,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                    _buildActionCard(
                      context,
                      title: 'Luyện Viết & Nhật ký',
                      subtitle: _writingJournalCount > 0
                          ? 'Đã lưu $_writingJournalCount bài tự viết'
                          : '12 mẫu viết & soát lỗi offline',
                      icon: Icons.edit_note_rounded,
                      color: const Color(0xFFEA580C),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => WritingStudioScreen(
                              writingRepo: WritingRepository(
                                widget.vocabRepo.db,
                                grammarRepo:
                                    widget.grammarRepo ??
                                    GrammarRepository(widget.vocabRepo.db),
                              ),
                              settingsRepo: widget.settingsRepo,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                    _buildActionCard(
                      context,
                      title: 'Trắc nghiệm (Quiz)',
                      subtitle: 'Kiểm tra phản xạ CEFR',
                      icon: Icons.quiz_outlined,
                      color: const Color(0xFF8B5CF6),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (ctx) => QuizScreen(
                            quizRepo: widget.quizRepo,
                            settingsRepo: widget.settingsRepo,
                          ),
                        ),
                      ),
                    ),
                    _buildActionCard(
                      context,
                      title: 'Học & Ôn thông minh',
                      subtitle: 'Nhóm tập trung & FSRS',
                      icon: Icons.psychology_outlined,
                      color: const Color(0xFFF59E0B),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => ReviewScreen(
                              reviewRepo: widget.reviewRepo,
                              settingsRepo: widget.settingsRepo,
                              speakingService: widget.speakingService,
                              notifService: widget.notifService,
                              grammarRepo: widget.grammarRepo,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 24),
            const Text(
              'Thống kê tiến trình',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 360) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatPill(
                              'Mới',
                              _stats['new'] ?? 0,
                              const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildStatPill(
                              'Đang học',
                              _stats['learning'] ?? 0,
                              AppTheme.amberColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatPill(
                              'Ôn tập',
                              _stats['review'] ?? 0,
                              AppTheme.primaryColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildStatPill(
                              'Thuần thục',
                              _stats['mastered'] ?? 0,
                              AppTheme.greenColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(
                      child: _buildStatPill(
                        'Mới',
                        _stats['new'] ?? 0,
                        const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildStatPill(
                        'Đang học',
                        _stats['learning'] ?? 0,
                        AppTheme.amberColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildStatPill(
                        'Ôn tập',
                        _stats['review'] ?? 0,
                        AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildStatPill(
                        'Thuần thục',
                        _stats['mastered'] ?? 0,
                        AppTheme.greenColor,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            StreamBuilder<int>(
              stream: widget.reviewRepo.watchLeechCount(),
              builder: (context, snapshot) {
                final leechCount = snapshot.data ?? 0;
                if (leechCount == 0) return const SizedBox.shrink();
                return Card(
                  color: AppTheme.redColor.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: AppTheme.redColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: ListTile(
                    leading: const Icon(
                      Icons.warning_amber_rounded,
                      color: AppTheme.redColor,
                    ),
                    title: Text(
                      '$leechCount từ khó hay quên',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'Ôn riêng với đầy đủ ví dụ & ngữ cảnh',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (ctx) => ReviewScreen(
                              reviewRepo: widget.reviewRepo,
                              settingsRepo: widget.settingsRepo,
                              initialMode: ReviewSessionMode.leeches,
                              speakingService: widget.speakingService,
                              notifService: widget.notifService,
                              grammarRepo: widget.grammarRepo,
                            ),
                        ),
                      );
                      _loadData();
                    },
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            _buildMultiSkillDashboard(context),
            const SizedBox(height: 16),
            _buildWeeklyActivityCard(context),
            const SizedBox(height: 16),
            _buildForecastCard(context),
            const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: 22),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatPill(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiSkillDashboard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final vocabTotal = _stats['total'] ?? 0;
    final vocabStarted =
        (_stats['learning'] ?? 0) +
        (_stats['review'] ?? 0) +
        (_stats['mastered'] ?? 0);
    final vocabRatio = vocabTotal == 0
        ? 0.0
        : (vocabStarted / vocabTotal).clamp(0.0, 1.0);
    final grammarRatio = _grammarMaxStars == 0
        ? 0.0
        : (_grammarEarnedStars / _grammarMaxStars).clamp(0.0, 1.0);
    final listeningAttempts =
        _speakingProgress.totalDictationAttempts +
        _speakingProgress.totalClozeAttempts;
    final listeningRatio = (listeningAttempts / 30.0).clamp(0.0, 1.0);
    final listeningAvgPct = listeningAttempts <= 0
        ? 0
        : (((_speakingProgress.dictationAccuracySum +
                    _speakingProgress.clozeAccuracySum) /
                listeningAttempts) *
            100)
            .round();
    final speakingRatio = _dialogueTotalCount == 0
        ? 0.0
        : (_speakingProgress.completedDialoguesCount / _dialogueTotalCount)
              .clamp(0.0, 1.0);
    final readingRatio = _readingTotalCount == 0
        ? 0.0
        : (_readingCompletedCount / _readingTotalCount).clamp(0.0, 1.0);

    final rows = [
      (
        label: 'Từ vựng',
        detail: '$vocabStarted / $vocabTotal từ (${_stats['mastered'] ?? 0} thuộc)',
        ratio: vocabRatio,
        color: const Color(0xFF3B82F6),
        icon: Icons.menu_book_rounded,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VocabularyListScreen(
              vocabRepo: widget.vocabRepo,
              quizRepo: widget.quizRepo,
              settingsRepo: widget.settingsRepo,
            ),
          ),
        ),
      ),
      (
        label: 'Ngữ pháp',
        detail: '$_grammarEarnedStars / $_grammarMaxStars ⭐',
        ratio: grammarRatio,
        color: const Color(0xFFEC4899),
        icon: Icons.spellcheck_rounded,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => GrammarListScreen(
                grammarRepo:
                    widget.grammarRepo ?? GrammarRepository(widget.vocabRepo.db),
                settingsRepo: widget.settingsRepo,
                speakingService: widget.speakingService,
              ),
            ),
          );
          _loadData();
        },
      ),
      (
        label: 'Nghe (Dictation & Cloze)',
        detail: listeningAttempts > 0
            ? '$listeningAttempts bài · TB $listeningAvgPct%'
            : 'Chưa luyện',
        ratio: listeningRatio,
        color: const Color(0xFF0284C7),
        icon: Icons.headphones_rounded,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ListeningHubScreen(
                speakingRepo:
                    widget.speakingRepo ?? SpeakingRepository(widget.vocabRepo.db),
                readingRepo: ReadingRepository(widget.vocabRepo.db),
                vocabRepo: widget.vocabRepo,
                settingsRepo: widget.settingsRepo,
              ),
            ),
          );
          _loadData();
        },
      ),
      (
        label: 'Nói & Hội thoại',
        detail: _speakingProgress.completedDialoguesCount > 0 ||
                _speakingProgress.totalShadowingAttempts > 0 ||
                _speakingProgress.totalReflexAttempts > 0
            ? '${_speakingProgress.completedDialoguesCount}/$_dialogueTotalCount hội thoại · ${_speakingProgress.totalShadowingAttempts + _speakingProgress.totalReflexAttempts} lượt nói'
            : 'Chưa luyện',
        ratio: speakingRatio,
        color: const Color(0xFF10B981),
        icon: Icons.record_voice_over_rounded,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SpeakingHubScreen(
                speakingRepo:
                    widget.speakingRepo ?? SpeakingRepository(widget.vocabRepo.db),
                settingsRepo: widget.settingsRepo,
                speakingService: widget.speakingService,
              ),
            ),
          );
          _loadData();
        },
      ),
      (
        label: 'Đọc hiểu',
        detail: '$_readingCompletedCount / $_readingTotalCount bài',
        ratio: readingRatio,
        color: const Color(0xFF6366F1),
        icon: Icons.auto_stories_rounded,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ReadingListScreen(
                readingRepo: ReadingRepository(widget.vocabRepo.db),
                vocabRepo: widget.vocabRepo,
              ),
            ),
          );
          _loadData();
        },
      ),
      (
        label: 'Viết & Nhật ký',
        detail: _writingJournalCount > 0
            ? '$_writingJournalCount bài trong sổ viết'
            : 'Chưa viết bài nào',
        ratio: (_writingJournalCount / 15.0).clamp(0.0, 1.0),
        color: const Color(0xFFEA580C),
        icon: Icons.edit_note_rounded,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WritingStudioScreen(
                writingRepo: WritingRepository(
                  widget.vocabRepo.db,
                  grammarRepo:
                      widget.grammarRepo ??
                      GrammarRepository(widget.vocabRepo.db),
                ),
                settingsRepo: widget.settingsRepo,
              ),
            ),
          );
          _loadData();
        },
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.dashboard_customize_outlined,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Bản đồ tiến độ 6 kỹ năng',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: r.onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(r.icon, size: 16, color: r.color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                r.label,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                r.detail,
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: r.ratio,
                            minHeight: 5,
                            backgroundColor: cs.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                            valueColor: AlwaysStoppedAnimation<Color>(r.color),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyActivityCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final counts = _analytics.past7DaysReviews;
    final total7d = counts.fold<int>(0, (a, b) => a + b);
    final goal = _prefs.dailyGoal > 0 ? _prefs.dailyGoal : 10;
    final maxCount = counts.fold<int>(goal, (a, b) => a > b ? a : b);
    final today = DateTime.now();

    String dayLabel(int idx) {
      if (idx == 6) return 'Nay';
      final dt = today.subtract(Duration(days: 6 - idx));
      return dt.weekday == DateTime.sunday ? 'CN' : 'T${dt.weekday + 1}';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Hoạt động 7 ngày qua',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.greenColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$total7d lượt ôn · Mục tiêu $goal/ngày',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.greenColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 92,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < counts.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${counts[i]}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == 6
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: counts[i] >= goal
                                    ? AppTheme.greenColor
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: counts[i] == 0
                                  ? 4
                                  : (46 * (counts[i] / maxCount))
                                      .clamp(8.0, 46.0),
                              decoration: BoxDecoration(
                                color: counts[i] >= goal
                                    ? AppTheme.greenColor
                                    : (counts[i] > 0
                                          ? AppTheme.primaryColor.withValues(
                                              alpha: 0.65,
                                            )
                                          : cs.surfaceContainerHighest),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              dayLabel(i),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == 6
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: i == 6
                                    ? AppTheme.primaryColor
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForecastCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final counts = _analytics.next7DaysDue;
    final maxCount = counts.fold<int>(1, (a, b) => a > b ? a : b);
    final retention = _analytics.retentionRate30d;
    final retentionPct = retention == null ? null : (retention * 100).round();
    final retentionColor = retentionPct == null
        ? cs.onSurfaceVariant
        : (retentionPct >= 85
              ? AppTheme.greenColor
              : (retentionPct >= 70 ? AppTheme.amberColor : AppTheme.redColor));

    final today = DateTime.now();
    String dayLabel(int offset) {
      if (offset == 0) return 'Nay';
      final dt = today.add(Duration(days: offset));
      return dt.weekday == DateTime.sunday ? 'CN' : 'T${dt.weekday + 1}';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Dự báo ôn tập 7 ngày (FSRS)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: retentionColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    retentionPct == null
                        ? 'Tỷ lệ nhớ: --'
                        : 'Nhớ 30 ngày: $retentionPct%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: retentionColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 92,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < counts.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${counts[i]}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == 0
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: i == 0
                                    ? AppTheme.primaryColor
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: counts[i] == 0
                                  ? 4
                                  : (counts[i] / maxCount * 50).clamp(6, 50),
                              decoration: BoxDecoration(
                                color: i == 0
                                    ? AppTheme.primaryColor
                                    : AppTheme.primaryColor.withValues(
                                        alpha: 0.45,
                                      ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              dayLabel(i),
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotifPermissionBanner(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: AppTheme.amberColor.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.amberColor.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  color: AppTheme.amberColor,
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Chưa cấp quyền thông báo nhắc học',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Cấp quyền 1 chạm để nhận nhắc học & câu hỏi trắc nghiệm A/B/C ngay trên thanh thông báo.',
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.amberColor,
                    foregroundColor: Colors.black87,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _requestingNotifPerm
                      ? null
                      : () async {
                          final notif = widget.notifService;
                          if (notif == null) return;
                          final messenger = ScaffoldMessenger.of(context);
                          setState(() => _requestingNotifPerm = true);
                          try {
                            final granted = await notif.requestPermission();
                            if (granted) {
                              try {
                                await notif.scheduleFromCron(
                                  cronExpression: _prefs.reminderCronExpression,
                                  title: 'Đã đến giờ ôn tập tiếng Anh!',
                                  body:
                                      'Dành vài phút hoàn thành mục tiêu ${_prefs.dailyGoal} lượt hôm nay nhé.',
                                  payload: '/review',
                                  preferredCefr: _prefs.preferredCefr,
                                  preferredGrammarCefr:
                                      _prefs.preferredGrammarCefr,
                                  includeIdioms: _prefs.reminderIncludeIdioms,
                                  includeGrammar: _prefs.reminderIncludeGrammar,
                                  spacedRepetition:
                                      _prefs.reminderSpacedRepetition,
                                );
                              } catch (_) {}
                            }
                            if (!mounted) return;
                            setState(() => _hasNotifPermission = granted);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  granted
                                      ? 'Đã bật thông báo nhắc học & trắc nghiệm A/B/C!'
                                      : 'Bạn chưa cấp quyền thông báo — có thể bật lại trong Cài đặt thiết bị.',
                                ),
                              ),
                            );
                          } finally {
                            if (mounted) {
                              setState(() => _requestingNotifPerm = false);
                            }
                          }
                        },
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: const Text('Cấp quyền ngay'),
                ),
                TextButton(
                  onPressed: () async {
                    final updated = _prefs.copyWith(reminderEnabled: false);
                    await widget.settingsRepo.savePreferences(updated);
                    try {
                      await widget.notifService?.cancelAll();
                    } catch (_) {}
                    if (mounted) _loadData();
                  },
                  child: const Text('Tắt nhắc học'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickOnboardingBanner(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: AppTheme.accentColor.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: AppTheme.accentColor.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.rocket_launch_rounded,
                  color: AppTheme.accentColor,
                  size: 20,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Thiết lập lộ trình 30 giây',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Chọn mục tiêu, trình độ CEFR và thời lượng mỗi ngày để Vien tự tạo checklist 3 việc phù hợp 100% offline.',
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentColor,
                  ),
                  onPressed: _openQuickOnboarding,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Thiết lập ngay (30s)'),
                ),
                TextButton(
                  onPressed: () async {
                    await widget.settingsRepo.savePreferences(
                      _prefs.copyWith(onboardingCompleted: true),
                    );
                    if (mounted) _loadData();
                  },
                  child: const Text('Để sau'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyChecklistCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = buildDailyChecklist(
      learningGoal: _prefs.learningGoal,
      activity: _dailyActivity,
    );
    final doneCount = items.where((i) => i.completed).length;
    final allDone = doneCount == items.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Lộ trình 3 việc hôm nay',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (allDone
                                ? AppTheme.greenColor
                                : AppTheme.primaryColor)
                            .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$doneCount/${items.length} xong',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: allDone
                          ? AppTheme.greenColor
                          : AppTheme.primaryColor,
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _openQuickOnboarding,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      learningGoalLabelVi(_prefs.learningGoal),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < items.length; i++) ...[
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _openChecklistAction(items[i].action),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: items[i].completed
                        ? AppTheme.greenColor.withValues(alpha: 0.08)
                        : cs.surfaceContainerHighest.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: items[i].completed
                          ? AppTheme.greenColor.withValues(alpha: 0.4)
                          : cs.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: items[i].completed
                              ? AppTheme.greenColor
                              : Colors.transparent,
                          border: Border.all(
                            color: items[i].completed
                                ? AppTheme.greenColor
                                : AppTheme.primaryColor,
                            width: 1.6,
                          ),
                        ),
                        child: items[i].completed
                            ? const Icon(
                                Icons.check,
                                size: 15,
                                color: Colors.white,
                              )
                            : Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].titleVi,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                decoration: items[i].completed
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: items[i].completed
                                    ? cs.onSurfaceVariant
                                    : cs.onSurface,
                              ),
                            ),
                            Text(
                              items[i].subtitleVi,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        items[i].completed
                            ? Icons.verified_outlined
                            : Icons.chevron_right_rounded,
                        size: 20,
                        color: items[i].completed
                            ? AppTheme.greenColor
                            : cs.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (i < items.length - 1) const SizedBox(height: 8),
            ],
            if (allDone) ...[
              const SizedBox(height: 10),
              const Text(
                'Tuyệt vời! Bạn đã hoàn thành trọn vẹn lộ trình 3 việc hôm nay.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.greenColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
