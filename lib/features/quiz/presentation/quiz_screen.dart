import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/ipa_pronunciation_bar.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/quiz_repository.dart';
import 'vocab_placement_screen.dart';

class QuizScreen extends StatefulWidget {
  final QuizRepository quizRepo;
  final SettingsRepository? settingsRepo;
  final QuizMode initialMode;

  const QuizScreen({
    super.key,
    required this.quizRepo,
    this.settingsRepo,
    this.initialMode = QuizMode.allVocab,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static const List<String> _cefrLevels = ['A1', 'A2', 'B1', 'B2', 'C1'];

  List<QuizQuestionDetail> _questions = [];
  final List<QuizQuestionDetail> _missedQuestions = [];
  bool _isRetryRound = false;
  bool _isLoading = true;
  int _currentIndex = 0;
  String? _selectedOptionId;
  QuizAnswerResult? _lastResult;
  int _score = 0;
  int _primaryTotal = 0;
  bool _isFinished = false;
  String? _selectedCefr;
  late QuizMode _selectedMode;
  int _sessionRequestId = 0;
  final stopwatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    _selectedMode = widget.initialMode;
    _initAndStart();
  }

  Future<void> _initAndStart() async {
    if (widget.settingsRepo != null) {
      final prefs = await widget.settingsRepo!.getPreferences();
      if (!mounted) return;
      if (prefs.preferredCefr.length == 1 &&
          _cefrLevels.contains(prefs.preferredCefr.first)) {
        _selectedCefr = prefs.preferredCefr.first;
      }
    }
    await _startSession();
  }

  void _speakListeningPromptIfNeeded() {
    if (_questions.isEmpty || _currentIndex >= _questions.length) return;
    final audio = _questions[_currentIndex].audioText;
    if (audio == null || audio.trim().isEmpty) return;
    try {
      TtsService().speak(audio);
    } catch (_) {
      // Ignore in test environments where platform TTS plugin isn't bound
    }
  }

  Future<void> _startSession() async {
    if (!mounted) return;
    final requestId = ++_sessionRequestId;
    setState(() {
      _isLoading = true;
      _isFinished = false;
      _isRetryRound = false;
      _missedQuestions.clear();
      _score = 0;
      _primaryTotal = 0;
      _currentIndex = 0;
      _selectedOptionId = null;
      _lastResult = null;
    });

    final list = await widget.quizRepo.getQuizSession(
      cefrLevel: _selectedCefr,
      mode: _selectedMode,
      limit: 10,
    );
    if (!mounted || requestId != _sessionRequestId) return;
    setState(() {
      _questions = list;
      _primaryTotal = list.length;
      _isLoading = false;
      stopwatch.reset();
      stopwatch.start();
    });
    _speakListeningPromptIfNeeded();
  }

  void _startRetryMissedRound() {
    if (_missedQuestions.isEmpty) return;
    final toRetry = List<QuizQuestionDetail>.from(_missedQuestions);
    setState(() {
      _questions = toRetry;
      _missedQuestions.clear();
      _isRetryRound = true;
      _isFinished = false;
      _currentIndex = 0;
      _selectedOptionId = null;
      _lastResult = null;
      stopwatch.reset();
      stopwatch.start();
    });
    _speakListeningPromptIfNeeded();
  }

  Widget _buildModeSelectorBar() {
    const modes = [
      (QuizMode.allVocab, 'Từ vựng', Icons.menu_book_outlined),
      (QuizMode.learningWeak, 'Từ đang học / Yếu', Icons.track_changes_rounded),
      (QuizMode.listening, 'Nghe chọn', Icons.headphones_rounded),
      (QuizMode.clozeOnly, 'Điền vào câu', Icons.short_text_rounded),
      (QuizMode.phrases, 'Cụm từ & Idioms', Icons.format_quote_rounded),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          for (var i = 0; i < modes.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              avatar: Icon(modes[i].$3, size: 16),
              label: Text(modes[i].$2),
              selected: _selectedMode == modes[i].$1,
              onSelected: (_) {
                if (_selectedMode == modes[i].$1) return;
                setState(() => _selectedMode = modes[i].$1);
                _startSession();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCefrFilterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('Tất cả'),
            selected: _selectedCefr == null,
            onSelected: (_) {
              if (_selectedCefr == null) return;
              setState(() => _selectedCefr = null);
              _startSession();
            },
          ),
          for (final level in _cefrLevels) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(level),
              selected: _selectedCefr == level,
              onSelected: (_) {
                if (_selectedCefr == level) return;
                setState(() => _selectedCefr = level);
                _startSession();
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _selectOption(String optionId) async {
    if (_selectedOptionId != null) return; // Prevent multiple selection

    final elapsed = stopwatch.elapsedMilliseconds;
    setState(() => _selectedOptionId = optionId);

    final currentQ = _questions[_currentIndex];
    try {
      final result = await widget.quizRepo.submitQuizDetailAnswer(
        detail: currentQ,
        selectedOptionId: optionId,
        elapsedMs: elapsed,
      );
      if (!mounted) return;

      setState(() {
        _lastResult = result;
        if (result.isCorrect) {
          if (!_isRetryRound) _score++;
        } else {
          if (!_missedQuestions.any((q) => q.question.id == currentQ.question.id)) {
            _missedQuestions.add(currentQ);
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _selectedOptionId = null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể gửi đáp án: $e')));
    }
  }

  void _nextQuestion() {
    if (_currentIndex + 1 >= _questions.length) {
      setState(() => _isFinished = true);
    } else {
      setState(() {
        _currentIndex++;
        _selectedOptionId = null;
        _lastResult = null;
        stopwatch.reset();
        stopwatch.start();
      });
      _speakListeningPromptIfNeeded();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Luyện tập trắc nghiệm')),
        body: const SafeArea(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Luyện tập trắc nghiệm')),
        body: SafeArea(
          child: ResponsiveContainer(
            maxWidth: 600,
            expand: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildModeSelectorBar(),
                _buildCefrFilterBar(),
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.quiz_outlined,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _selectedMode == QuizMode.learningWeak
                              ? 'Chưa có từ đang học hoặc từ hay sai nào khớp bộ lọc này. Hãy học vài từ hoặc bỏ lọc CEFR nhé!'
                              : 'Chưa có câu hỏi trắc nghiệm nào khớp bộ lọc này.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _startSession,
                          child: const Text('Tải lại'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isFinished) {
      final total = _primaryTotal > 0 ? _primaryTotal : _questions.length;
      final percentage = total == 0 ? 0 : ((_score / total) * 100).round();
      final hasMissed = _missedQuestions.isNotEmpty;

      return Scaffold(
        appBar: AppBar(title: const Text('Kết quả trắc nghiệm')),
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              ResponsiveContainer(
                maxWidth: 540,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: percentage >= 70
                                ? AppTheme.greenColor.withValues(alpha: 0.12)
                                : AppTheme.amberColor.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            percentage >= 70
                                ? Icons.emoji_events_outlined
                                : Icons.lightbulb_outline,
                            size: 68,
                            color: percentage >= 70
                                ? AppTheme.greenColor
                                : AppTheme.amberColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _isRetryRound && !hasMissed
                            ? 'Đã sửa sạch toàn bộ câu sai!'
                            : (percentage >= 70
                                  ? 'Xuất sắc!'
                                  : 'Hãy cố gắng hơn!'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Điểm vòng chính: $_score / $total câu ($percentage%)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16.5,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (hasMissed) ...[
                        Card(
                          color: AppTheme.redColor.withValues(alpha: 0.08),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: AppTheme.redColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Còn ${_missedQuestions.length} câu vừa làm sai:',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.redColor,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final m in _missedQuestions)
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(
                                          m.targetItemTitle ??
                                              m.correctOption?.optionText ??
                                              'Câu sai',
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.redColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: _startRetryMissedRound,
                          icon: const Icon(Icons.build_circle_outlined),
                          label: Text(
                            'Sửa lại ${_missedQuestions.length} câu vừa sai',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _startSession,
                        icon: const Icon(Icons.replay),
                        label: const Text('Làm bài mới'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currentQ = _questions[_currentIndex];
    final isListening = currentQ.audioText != null && currentQ.audioText!.isNotEmpty;
    final badgeText = currentQ.badgeLabel ??
        currentQ.question.questionType.replaceAll('_', ' ').toUpperCase();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isRetryRound
              ? 'Vòng sửa lỗi (${_currentIndex + 1}/${_questions.length})'
              : 'Câu ${_currentIndex + 1}/${_questions.length}',
        ),
        actions: [
          if (!_isRetryRound)
            TextButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VocabPlacementScreen(
                      quizRepo: widget.quizRepo,
                      settingsRepo: widget.settingsRepo,
                    ),
                  ),
                );
                _initAndStart();
              },
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('Xếp loại'),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_currentIndex + 1) / _questions.length,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(
              _isRetryRound ? AppTheme.amberColor : AppTheme.primaryColor,
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 720,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_isRetryRound) ...[
                    _buildModeSelectorBar(),
                    _buildCefrFilterBar(),
                  ] else ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.amberColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.refresh_rounded,
                            size: 18,
                            color: AppTheme.amberColor,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Vòng sửa lỗi — Chọn đúng lại các câu vừa làm sai để ghi nhớ chắc chắn!',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.secondaryColor.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  badgeText,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.secondaryColor,
                                  ),
                                ),
                              ),
                              if (currentQ.question.cefrLevel != null) ...[
                                const SizedBox(width: 8),
                                CefrBadge(level: currentQ.question.cefrLevel),
                              ],
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            currentQ.question.prompt,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              height: 1.4,
                            ),
                          ),
                          if (isListening) ...[
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () {
                                      try {
                                        TtsService().speak(currentQ.audioText!);
                                      } catch (_) {}
                                    },
                                    icon: const Icon(Icons.volume_up_rounded),
                                    label: const Text('Nghe lại'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    try {
                                      TtsService().speakAndWait(
                                        currentQ.audioText!,
                                        customRate: 0.35,
                                      );
                                    } catch (_) {}
                                  },
                                  icon: const Icon(Icons.slow_motion_video),
                                  label: const Text('Chậm'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Options list
                  ...currentQ.options.map((opt) {
                    Color? bgColor;
                    Color? borderColor;

                    if (_lastResult != null) {
                      if (opt.id == _lastResult!.correctOptionId) {
                        bgColor = AppTheme.greenColor.withValues(alpha: 0.15);
                        borderColor = AppTheme.greenColor;
                      } else if (opt.id == _selectedOptionId &&
                          !_lastResult!.isCorrect) {
                        bgColor = AppTheme.redColor.withValues(alpha: 0.15);
                        borderColor = AppTheme.redColor;
                      }
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _selectedOptionId == null
                            ? () => _selectOption(opt.id)
                            : null,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color:
                                bgColor ??
                                Theme.of(context).colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  borderColor ??
                                  Theme.of(context).colorScheme.outlineVariant,
                              width: borderColor != null ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  opt.optionText,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    color:
                                        borderColor ??
                                        Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              if (_lastResult != null &&
                                  opt.id == _lastResult!.correctOptionId)
                                const Icon(
                                  Icons.check_circle,
                                  color: AppTheme.greenColor,
                                )
                              else if (_lastResult != null &&
                                  opt.id == _selectedOptionId &&
                                  !_lastResult!.isCorrect)
                                const Icon(
                                  Icons.cancel,
                                  color: AppTheme.redColor,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),

                  // Feedback & Explanation Banner
                  if (_lastResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _lastResult!.isCorrect
                            ? AppTheme.greenColor.withValues(alpha: 0.1)
                            : AppTheme.amberColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _lastResult!.isCorrect
                              ? AppTheme.greenColor
                              : AppTheme.amberColor,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _lastResult!.isCorrect
                                    ? Icons.check_circle
                                    : Icons.info_outline,
                                color: _lastResult!.isCorrect
                                    ? AppTheme.greenColor
                                    : AppTheme.amberColor,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _lastResult!.isCorrect
                                    ? 'Chính xác!'
                                    : 'Giải thích đáp án:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _lastResult!.isCorrect
                                      ? AppTheme.greenColor
                                      : AppTheme.amberColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _lastResult!.explanation,
                            style: const TextStyle(fontSize: 14),
                          ),
                          if (currentQ.targetItemTitle != null &&
                              currentQ.targetItemTitle!.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            if (currentQ.targetPronunciations.any(
                              (p) => (p.ipa?.trim().isNotEmpty ?? false),
                            )) ...[
                              Text(
                                'Phát âm "${currentQ.targetItemTitle}":',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              IpaPronunciationBar(
                                text: currentQ.targetItemTitle!,
                                pronunciations: currentQ.targetPronunciations,
                                alignment: WrapAlignment.start,
                                fontSize: 14,
                                iconSize: 20,
                              ),
                            ] else
                              Row(
                                children: [
                                  Text(
                                    'Phát âm "${currentQ.targetItemTitle}":',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  SpeakButton(
                                    text: currentQ.targetItemTitle!,
                                    iconSize: 20,
                                  ),
                                ],
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _nextQuestion,
                      child: Text(
                        _currentIndex + 1 >= _questions.length
                            ? 'Xem kết quả'
                            : 'Câu tiếp theo',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
