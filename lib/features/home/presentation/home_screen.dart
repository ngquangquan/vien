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

class HomeScreen extends StatefulWidget {
  final VocabularyRepository vocabRepo;
  final PhrasesRepository phrasesRepo;
  final ReviewRepository reviewRepo;
  final QuizRepository quizRepo;
  final SettingsRepository settingsRepo;
  final NotificationService? notifService;
  final SpeakingRepository? speakingRepo;
  final GrammarRepository? grammarRepo;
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
    this.speakingService,
    this.refreshListenable,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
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
  bool _isLoading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    widget.refreshListenable?.addListener(_onExternalRefresh);
    _loadData();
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
    final readingRepo = ReadingRepository(widget.vocabRepo.db);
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
      dialogueTotal = await DialogueRepository().getTotalCount();
    } catch (_) {
      dialogueTotal = 45;
    }
    final writingRepo = WritingRepository(
      widget.vocabRepo.db,
      grammarRepo: grammarRepo,
    );
    final writingEntries = await writingRepo.getEntries();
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
        _isLoading = false;
      });
    }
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
            Text('English Learning'),
          ],
        ),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Mục tiêu hàng ngày',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Row(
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
                  childAspectRatio = 2.4;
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
                      title: 'Luyện Nghe (Dictation)',
                      subtitle: _speakingProgress.totalDictationAttempts > 0
                          ? 'Đã chép ${_speakingProgress.totalDictationAttempts} câu · TB ${(_speakingProgress.avgDictationAccuracy * 100).round()}%'
                          : 'Chép chính tả & Nghe hiểu $_readingTotalCount bài',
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
                          : 'Đặt câu từ vựng vừa học',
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
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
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
    final listeningRatio = (_speakingProgress.totalDictationAttempts / 30.0)
        .clamp(0.0, 1.0);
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
        label: 'Nghe (Dictation)',
        detail: _speakingProgress.totalDictationAttempts > 0
            ? '${_speakingProgress.totalDictationAttempts} câu · TB ${(_speakingProgress.avgDictationAccuracy * 100).round()}%'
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
                Text(
                  'Bản đồ tiến độ 6 kỹ năng',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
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
                            Text(
                              r.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              r.detail,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
}
