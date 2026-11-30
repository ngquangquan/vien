import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/review_repository.dart';
import '../domain/cloze_helper.dart';

enum ReviewSessionMode { dueReview, learnNew }

enum ReviewExerciseType { flashcard, cloze, dictation }

class ReviewScreen extends StatefulWidget {
  final ReviewRepository reviewRepo;
  final SettingsRepository settingsRepo;
  final ReviewSessionMode initialMode;

  const ReviewScreen({
    super.key,
    required this.reviewRepo,
    required this.settingsRepo,
    this.initialMode = ReviewSessionMode.dueReview,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  List<ReviewItemCandidate> _items = [];
  UserPreferences _prefs = const UserPreferences();
  bool _isLoading = true;
  int _currentIndex = 0;
  bool _isAnswerRevealed = false;
  int _sessionReviewedCount = 0;

  late ReviewSessionMode _sessionMode;
  ReviewExerciseType _exerciseType = ReviewExerciseType.flashcard;
  bool _reverseDirection = false;

  final TextEditingController _answerController = TextEditingController();
  bool? _typedCorrect;

  @override
  void initState() {
    super.initState();
    _sessionMode = widget.initialMode;
    _loadItems();
  }

  @override
  void dispose() {
    _answerController.dispose();
    TtsService().stop();
    super.dispose();
  }

  Future<void> _loadItems() async {
    setState(() => _isLoading = true);
    final prefs = await widget.settingsRepo.getPreferences();
    final items = _sessionMode == ReviewSessionMode.learnNew
        ? await widget.reviewRepo.getNewWordsToLearn(
            limit: prefs.dailyGoal > 0 ? prefs.dailyGoal : 10,
            preferredCefr: prefs.preferredCefr,
            preferredTags: prefs.preferredTags,
          )
        : await widget.reviewRepo.getStartedDueReviewItems(
            limit: 20,
            preferredCefr: prefs.preferredCefr,
            preferredTags: prefs.preferredTags,
          );
    if (!mounted) return;
    _answerController.clear();
    setState(() {
      _prefs = prefs;
      _items = items;
      _isLoading = false;
      _currentIndex = 0;
      _isAnswerRevealed = false;
      _typedCorrect = null;
    });
    _speakDictationIfNeeded();
  }

  void _speakDictationIfNeeded() {
    if (_exerciseType == ReviewExerciseType.dictation &&
        _currentIndex < _items.length &&
        !_isAnswerRevealed) {
      TtsService().speak(_items[_currentIndex].title);
    }
  }

  void _switchSessionMode(ReviewSessionMode mode) {
    if (_sessionMode == mode) return;
    setState(() {
      _sessionMode = mode;
      _sessionReviewedCount = 0;
    });
    _loadItems();
  }

  void _switchExerciseType(ReviewExerciseType type) {
    if (_exerciseType == type) return;
    _answerController.clear();
    setState(() {
      _exerciseType = type;
      _isAnswerRevealed = false;
      _typedCorrect = null;
    });
    _speakDictationIfNeeded();
  }

  void _checkTypedAnswer(ReviewItemCandidate current) {
    final correct = isTypedAnswerCorrect(_answerController.text, current.title);
    setState(() {
      _typedCorrect = correct;
      _isAnswerRevealed = true;
    });
  }

  Future<void> _answerQuality(int quality) async {
    if (_currentIndex >= _items.length) return;

    final item = _items[_currentIndex];
    await widget.reviewRepo.submitReviewResult(
      studyItemId: item.studyItem.id,
      quality: quality,
      studyMode: _sessionMode == ReviewSessionMode.learnNew
          ? 'learn_new'
          : 'review',
      isCorrect: quality >= 3 ? 1 : 0,
    );
    if (!mounted) return;

    _answerController.clear();
    setState(() {
      _sessionReviewedCount++;
      _currentIndex++;
      _isAnswerRevealed = false;
      _typedCorrect = null;
    });
    _speakDictationIfNeeded();
  }

  Future<void> _markMastered() async {
    if (_currentIndex >= _items.length) return;
    final item = _items[_currentIndex];
    await widget.reviewRepo.markAsMastered(item.studyItem.id);
    if (!mounted) return;

    _answerController.clear();
    setState(() {
      _sessionReviewedCount++;
      _currentIndex++;
      _isAnswerRevealed = false;
      _typedCorrect = null;
    });
    _speakDictationIfNeeded();
  }

  Widget _buildModeHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ChoiceChip(
              label: const Text('Ôn đến hạn'),
              selected: _sessionMode == ReviewSessionMode.dueReview,
              onSelected: (_) =>
                  _switchSessionMode(ReviewSessionMode.dueReview),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Học từ mới'),
              selected: _sessionMode == ReviewSessionMode.learnNew,
              onSelected: (_) => _switchSessionMode(ReviewSessionMode.learnNew),
            ),
            const Spacer(),
            if (_exerciseType == ReviewExerciseType.flashcard)
              FilterChip(
                label: Text(_reverseDirection ? 'Việt → Anh' : 'Anh → Việt'),
                selected: _reverseDirection,
                onSelected: (val) => setState(() {
                  _reverseDirection = val;
                  _isAnswerRevealed = false;
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SegmentedButton<ReviewExerciseType>(
          segments: const [
            ButtonSegment(
              value: ReviewExerciseType.flashcard,
              label: Text('Thẻ lật'),
              icon: Icon(Icons.style_outlined, size: 18),
            ),
            ButtonSegment(
              value: ReviewExerciseType.cloze,
              label: Text('Điền từ'),
              icon: Icon(Icons.edit_note, size: 18),
            ),
            ButtonSegment(
              value: ReviewExerciseType.dictation,
              label: Text('Nghe & Gõ'),
              icon: Icon(Icons.hearing_outlined, size: 18),
            ),
          ],
          selected: {_exerciseType},
          onSelectionChanged: (selected) => _switchExerciseType(selected.first),
        ),
      ],
    );
  }

  Widget _buildCardPrompt(BuildContext context, ReviewItemCandidate current) {
    final cs = Theme.of(context).colorScheme;
    final hasExample = current.exampleTexts.isNotEmpty;
    final firstExample = hasExample ? current.exampleTexts.first : null;
    final firstViExample =
        current.exampleTranslations.isNotEmpty &&
            current.exampleTranslations.first.trim().isNotEmpty
        ? current.exampleTranslations.first.trim()
        : null;
    final maskedSentence = firstExample != null
        ? maskTargetWordInSentence(firstExample, current.title)
        : null;

    if (_exerciseType == ReviewExerciseType.cloze) {
      return Column(
        children: [
          if (maskedSentence != null) ...[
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
          ],
          Text(
            firstViExample ??
                current.meaningVi ??
                current.definitionEn,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: cs.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
          if (maskedSentence != null && current.meaningVi != null) ...[
            const SizedBox(height: 6),
            Text(
              'Gợi ý nghĩa: ${current.meaningVi!}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.accentColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (!_isAnswerRevealed) ...[
            TextField(
              controller: _answerController,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _checkTypedAnswer(current),
              decoration: const InputDecoration(
                hintText: 'Nhập từ tiếng Anh còn thiếu...',
                prefixIcon: Icon(Icons.keyboard_alt_outlined),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _checkTypedAnswer(current),
                icon: const Icon(Icons.check),
                label: const Text('Kiểm tra đáp án'),
              ),
            ),
          ],
        ],
      );
    }

    if (_exerciseType == ReviewExerciseType.dictation) {
      return Column(
        children: [
          const Text(
            'Nghe và gõ lại từ tiếng Anh',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () => TtsService().speak(current.title),
                icon: const Icon(Icons.volume_up),
                label: const Text('Nghe phát âm'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    TtsService().speak(current.title, customRate: 0.3),
                icon: const Icon(Icons.slow_motion_video),
                label: const Text('Nghe chậm'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (!_isAnswerRevealed) ...[
            TextField(
              controller: _answerController,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _checkTypedAnswer(current),
              decoration: const InputDecoration(
                hintText: 'Gõ từ bạn nghe được...',
                prefixIcon: Icon(Icons.hearing),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _checkTypedAnswer(current),
                icon: const Icon(Icons.check),
                label: const Text('Kiểm tra chính tả'),
              ),
            ),
          ],
        ],
      );
    }

    // Flashcard mode
    if (_reverseDirection) {
      return Column(
        children: [
          Text(
            current.meaningVi?.trim().isNotEmpty == true
                ? current.meaningVi!
                : current.definitionEn,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppTheme.accentColor,
            ),
          ),
          if (maskedSentence != null) ...[
            const SizedBox(height: 14),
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
          const SizedBox(height: 24),
          if (!_isAnswerRevealed)
            OutlinedButton.icon(
              onPressed: () => setState(() => _isAnswerRevealed = true),
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('Hiện từ tiếng Anh & phát âm'),
            ),
        ],
      );
    }

    // Default Anh -> Việt flashcard
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                current.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SpeakButton(
              text: current.title,
              iconSize: 28,
              tooltip: 'Nghe phát âm',
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (firstExample != null) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  'Ví dụ: "$firstExample"',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontStyle: FontStyle.italic,
                    fontSize: 15,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              SpeakButton(
                text: firstExample,
                iconSize: 18,
                tooltip: 'Nghe câu ví dụ',
              ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        if (!_isAnswerRevealed)
          OutlinedButton.icon(
            onPressed: () => setState(() => _isAnswerRevealed = true),
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Xem định nghĩa & nghĩa tiếng Việt'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildRevealedDetails(
    BuildContext context,
    ReviewItemCandidate current,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 28),
        if (_typedCorrect != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: (_typedCorrect! ? AppTheme.greenColor : AppTheme.redColor)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _typedCorrect! ? AppTheme.greenColor : AppTheme.redColor,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _typedCorrect! ? Icons.check_circle : Icons.cancel,
                  color: _typedCorrect!
                      ? AppTheme.greenColor
                      : AppTheme.redColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _typedCorrect!
                        ? 'Chính xác: ${current.title}'
                        : 'Bạn gõ "${_answerController.text.trim()}" — Đáp án đúng: ${current.title}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_exerciseType != ReviewExerciseType.flashcard ||
            _reverseDirection) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  current.title,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SpeakButton(text: current.title, iconSize: 24),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Định nghĩa (Learner Definition):',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                current.definitionEn,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
              if (current.meaningVi != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Nghĩa tiếng Việt:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  current.meaningVi!,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accentColor,
                  ),
                ),
              ],
              if (current.exampleTexts.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '"${current.exampleTexts.first}"',
                        style: TextStyle(
                          fontStyle: FontStyle.italic,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    SpeakButton(text: current.exampleTexts.first, iconSize: 18),
                  ],
                ),
                if (current.exampleTranslations.isNotEmpty &&
                    current.exampleTranslations.first.trim().isNotEmpty)
                  Text(
                    current.exampleTranslations.first,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleText = _sessionMode == ReviewSessionMode.learnNew
        ? 'Học từ mới'
        : 'Ôn tập thích ứng (SM-2)';

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(titleText)),
        body: const SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    if (_items.isEmpty || _currentIndex >= _items.length) {
      final goalCount = _prefs.dailyGoal > 0 ? _prefs.dailyGoal : 10;
      return Scaffold(
        appBar: AppBar(title: Text(titleText)),
        body: SafeArea(
          child: ResponsiveContainer(
            maxWidth: 600,
            expand: true,
            child: Column(
              children: [
                _buildModeHeader(),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppTheme.greenColor.withValues(
                                alpha: 0.12,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_circle_outline,
                              size: 72,
                              color: AppTheme.greenColor,
                            ),
                          ),
                          const SizedBox(height: 24),
                          const Text(
                            'Tuyệt vời!',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _sessionReviewedCount > 0
                                ? 'Bạn đã hoàn thành phiên học với $_sessionReviewedCount mục!'
                                : (_sessionMode == ReviewSessionMode.dueReview
                                      ? 'Hiện chưa có từ đã học nào đến hạn ôn tập.'
                                      : 'Không còn từ mới phù hợp để học thêm.'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            alignment: WrapAlignment.center,
                            children: [
                              if (_sessionMode == ReviewSessionMode.dueReview)
                                ElevatedButton.icon(
                                  onPressed: () => _switchSessionMode(
                                    ReviewSessionMode.learnNew,
                                  ),
                                  icon: const Icon(Icons.auto_awesome),
                                  label: Text('Học $goalCount từ mới hôm nay'),
                                ),
                              OutlinedButton.icon(
                                onPressed: _loadItems,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Kiểm tra lại'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final current = _items[_currentIndex];
    final progressVal = (_currentIndex + 1) / _items.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('$titleText (${_currentIndex + 1}/${_items.length})'),
        actions: [
          TextButton.icon(
            onPressed: _markMastered,
            icon: const Icon(Icons.done_all, size: 18),
            label: const Text('Đã biết'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: progressVal,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest,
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
              _buildModeHeader(),
              const SizedBox(height: 12),
              Expanded(
                child: Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: AppTheme.primaryColor.withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.inverseSurface,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  current.posOrType.toUpperCase(),
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onInverseSurface,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              if (current.cefrLevel != null) ...[
                                const SizedBox(width: 8),
                                CefrBadge(level: current.cefrLevel),
                              ],
                            ],
                          ),
                          const SizedBox(height: 20),
                          _buildCardPrompt(context, current),
                          if (_isAnswerRevealed)
                            _buildRevealedDetails(context, current),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_isAnswerRevealed) ...[
                const Text(
                  'Mức độ ghi nhớ (SM-2):',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildRatingButton(
                      quality: 1,
                      label: 'Quên',
                      sub: '1 ngày',
                      color: AppTheme.redColor,
                      suggested: _typedCorrect == false,
                    ),
                    const SizedBox(width: 8),
                    _buildRatingButton(
                      quality: 3,
                      label: 'Khó',
                      sub: 'vừa sức',
                      color: AppTheme.amberColor,
                    ),
                    const SizedBox(width: 8),
                    _buildRatingButton(
                      quality: 4,
                      label: 'Tốt',
                      sub: 'nhớ rõ',
                      color: AppTheme.primaryColor,
                      suggested: _typedCorrect == true,
                    ),
                    const SizedBox(width: 8),
                    _buildRatingButton(
                      quality: 5,
                      label: 'Dễ',
                      sub: 'nhuần nhuyễn',
                      color: AppTheme.greenColor,
                    ),
                  ],
                ),
              ] else ...[
                TextButton.icon(
                  onPressed: _markMastered,
                  icon: const Icon(Icons.skip_next_outlined),
                  label: const Text('Đã biết từ này (Bỏ qua)'),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRatingButton({
    required int quality,
    required String label,
    required String sub,
    required Color color,
    bool suggested = false,
  }) {
    return Expanded(
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          padding: const EdgeInsets.symmetric(vertical: 12),
          side: suggested
              ? const BorderSide(color: Colors.white, width: 2.5)
              : null,
        ),
        onPressed: () => _answerQuality(quality),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(
              sub,
              style: const TextStyle(fontSize: 10, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
