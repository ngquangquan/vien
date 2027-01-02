import 'package:flutter/material.dart';

import '../core/backup/backup_service.dart';
import '../core/notifications/notification_service.dart';
import '../core/speaking/speaking_service.dart';
import '../core/utils/responsive.dart';
import '../features/grammar/data/grammar_repository.dart';
import '../features/grammar/presentation/grammar_list_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/home/presentation/quick_onboarding_screen.dart';
import '../features/phrases/data/phrases_repository.dart';
import '../features/quiz/data/quiz_repository.dart';
import '../features/review/data/review_repository.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/speaking/data/speaking_repository.dart';
import '../features/speaking/presentation/speaking_hub_screen.dart';
import '../features/tags/data/tags_repository.dart';
import '../features/vocabulary/data/vocabulary_repository.dart';
import '../features/vocabulary/presentation/vocabulary_list_screen.dart';
import 'theme.dart';

class MainScaffold extends StatefulWidget {
  final VocabularyRepository vocabRepo;
  final PhrasesRepository phrasesRepo;
  final ReviewRepository reviewRepo;
  final QuizRepository quizRepo;
  final TagsRepository tagsRepo;
  final SettingsRepository settingsRepo;
  final BackupService backupService;
  final NotificationService notifService;
  final SpeakingRepository? speakingRepo;
  final GrammarRepository? grammarRepo;
  final SpeakingService? speakingService;
  final bool autoOpenOnboarding;

  const MainScaffold({
    super.key,
    required this.vocabRepo,
    required this.phrasesRepo,
    required this.reviewRepo,
    required this.quizRepo,
    required this.tagsRepo,
    required this.settingsRepo,
    required this.backupService,
    required this.notifService,
    this.speakingRepo,
    this.grammarRepo,
    this.speakingService,
    this.autoOpenOnboarding = false,
  });

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

const _tabs = [
  (Icons.home_outlined, Icons.home, 'Trang chủ'),
  (Icons.menu_book_outlined, Icons.menu_book, 'Từ vựng'),
  (Icons.spellcheck_outlined, Icons.spellcheck, 'Ngữ pháp'),
  (Icons.record_voice_over_outlined, Icons.record_voice_over, 'Luyện nói'),
  (Icons.settings_outlined, Icons.settings, 'Cài đặt'),
];

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  final ValueNotifier<int> _homeRefreshTick = ValueNotifier<int>(0);
  final ValueNotifier<int> _settingsRefreshTick = ValueNotifier<int>(0);
  late final SpeakingRepository _speakingRepo;
  late final GrammarRepository _grammarRepo;
  late final SpeakingService _speakingService;

  bool _didPromptOnboarding = false;

  @override
  void initState() {
    super.initState();
    _speakingRepo = widget.speakingRepo ?? SpeakingRepository(widget.vocabRepo.db);
    _grammarRepo = widget.grammarRepo ?? GrammarRepository(widget.vocabRepo.db);
    _speakingService = widget.speakingService ?? SpeakingService();
    if (widget.autoOpenOnboarding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeOpenInitialOnboarding();
      });
    }
  }

  Future<void> _maybeOpenInitialOnboarding() async {
    if (_didPromptOnboarding || !mounted) return;
    _didPromptOnboarding = true;
    final launchPayload = await widget.notifService.getLaunchPayload();
    if (launchPayload != null || !mounted) return;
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
      _homeRefreshTick.value++;
      _settingsRefreshTick.value++;
    }
  }

  @override
  void dispose() {
    _homeRefreshTick.dispose();
    _settingsRefreshTick.dispose();
    super.dispose();
  }

  void _onSelectTab(int idx) {
    final returningHome = idx == 0 && _currentIndex != 0;
    final openingSettings = idx == 4 && _currentIndex != 4;
    setState(() => _currentIndex = idx);
    if (returningHome) {
      _homeRefreshTick.value++;
    } else if (openingSettings) {
      _settingsRefreshTick.value++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        vocabRepo: widget.vocabRepo,
        phrasesRepo: widget.phrasesRepo,
        reviewRepo: widget.reviewRepo,
        quizRepo: widget.quizRepo,
        settingsRepo: widget.settingsRepo,
        notifService: widget.notifService,
        speakingRepo: _speakingRepo,
        grammarRepo: _grammarRepo,
        speakingService: _speakingService,
        refreshListenable: _homeRefreshTick,
      ),
      VocabularyListScreen(
        vocabRepo: widget.vocabRepo,
        quizRepo: widget.quizRepo,
        settingsRepo: widget.settingsRepo,
      ),
      GrammarListScreen(
        grammarRepo: _grammarRepo,
        settingsRepo: widget.settingsRepo,
        speakingService: _speakingService,
      ),
      SpeakingHubScreen(
        speakingRepo: _speakingRepo,
        settingsRepo: widget.settingsRepo,
        speakingService: _speakingService,
      ),
      SettingsScreen(
        settingsRepo: widget.settingsRepo,
        tagsRepo: widget.tagsRepo,
        backupService: widget.backupService,
        notifService: widget.notifService,
        refreshListenable: _settingsRefreshTick,
      ),
    ];

    final isWide = Responsive.isWide(context);

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: _currentIndex,
                onDestinationSelected: _onSelectTab,
                labelType: NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.auto_stories,
                          color: AppTheme.primaryColor,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Vien',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                destinations: [
                  for (final (icon, selectedIcon, label) in _tabs)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selectedIcon),
                      label: Text(label),
                    ),
                ],
              ),
            ),
            const VerticalDivider(thickness: 1, width: 1),
            Expanded(
              child: IndexedStack(index: _currentIndex, children: pages),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onSelectTab,
        destinations: [
          for (final (icon, selectedIcon, label) in _tabs)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selectedIcon),
              label: label,
            ),
        ],
      ),
    );
  }
}
