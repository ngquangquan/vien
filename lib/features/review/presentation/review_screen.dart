import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/review_repository.dart';
import '../domain/cloze_helper.dart';

enum ReviewSessionMode { smartMix, dueReview, learnNew }

enum ReviewExerciseFilter { mixed, flashcard, cloze, dictation }

enum ReviewCardKind { flashcardEnToVi, flashcardViToEn, cloze, dictation }

/// Assigns an exercise kind to each card in [items]. When [filter] is
/// [ReviewExerciseFilter.mixed], eligible kinds are picked randomly per card
/// while avoiding 3 identical kinds in a row when multiple options exist.
List<ReviewCardKind> assignRandomExerciseKinds(
  List<ReviewItemCandidate> items, {
  ReviewExerciseFilter filter = ReviewExerciseFilter.mixed,
  Random? random,
}) {
  final rng = random ?? Random();
  final result = <ReviewCardKind>[];

  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final hasMaskableExample =
        item.exampleTexts.isNotEmpty &&
        maskTargetWordInSentence(item.exampleTexts.first, item.title) != null;

    ReviewCardKind chosen;
    switch (filter) {
      case ReviewExerciseFilter.flashcard:
        chosen = i.isEven
            ? ReviewCardKind.flashcardEnToVi
            : ReviewCardKind.flashcardViToEn;
      case ReviewExerciseFilter.cloze:
        chosen = hasMaskableExample
            ? ReviewCardKind.cloze
            : ReviewCardKind.flashcardViToEn;
      case ReviewExerciseFilter.dictation:
        chosen = ReviewCardKind.dictation;
      case ReviewExerciseFilter.mixed:
        final eligible = <ReviewCardKind>[
          ReviewCardKind.flashcardEnToVi,
          ReviewCardKind.flashcardViToEn,
          ReviewCardKind.dictation,
          if (hasMaskableExample) ReviewCardKind.cloze,
        ];
        if (result.length >= 2 &&
            result[result.length - 1] == result[result.length - 2] &&
            eligible.length > 1) {
          eligible.remove(result.last);
        }
        chosen = eligible[rng.nextInt(eligible.length)];
    }
    result.add(chosen);
  }
  return result;
}

class ReviewScreen extends StatefulWidget {
  final ReviewRepository reviewRepo;
  final SettingsRepository settingsRepo;
  final ReviewSessionMode initialMode;

  const ReviewScreen({
    super.key,
    required this.reviewRepo,
    required this.settingsRepo,
    this.initialMode = ReviewSessionMode.smartMix,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  List<ReviewItemCandidate> _items = [];
  List<ReviewCardKind> _cardKinds = [];
  bool _isLoading = true;
  int _currentIndex = 0;
  bool _isAnswerRevealed = false;
  int _sessionReviewedCount = 0;

  late ReviewSessionMode _sessionMode;
  ReviewExerciseFilter _exerciseFilter = ReviewExerciseFilter.mixed;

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

  ReviewCardKind get _currentKind => _currentIndex < _cardKinds.length
      ? _cardKinds[_currentIndex]
      : ReviewCardKind.flashcardEnToVi;

  Future<void> _loadItems() async {
    await TtsService().stop();
    if (!mounted) return;
    setState(() => _isLoading = true);

    final prefs = await widget.settingsRepo.getPreferences();
    final goal = prefs.dailyGoal > 0 ? prefs.dailyGoal : 10;

    final List<ReviewItemCandidate> items;
    switch (_sessionMode) {
      case ReviewSessionMode.smartMix:
        items = await widget.reviewRepo.getSmartMixedSession(
          totalLimit: goal.clamp(10, 20),
          newWordsQuota: (goal ~/ 2).clamp(3, 10),
          preferredCefr: prefs.preferredCefr,
          preferredTags: prefs.preferredTags,
        );
      case ReviewSessionMode.learnNew:
        items = await widget.reviewRepo.getNewWordsToLearn(
          limit: goal,
          preferredCefr: prefs.preferredCefr,
          preferredTags: prefs.preferredTags,
        );
      case ReviewSessionMode.dueReview:
        items = await widget.reviewRepo.getStartedDueReviewItems(
          limit: 20,
          preferredCefr: prefs.preferredCefr,
          preferredTags: prefs.preferredTags,
        );
    }

    if (!mounted) return;
    _answerController.clear();
    final kinds = assignRandomExerciseKinds(items, filter: _exerciseFilter);
    setState(() {
      _items = items;
      _cardKinds = kinds;
      _isLoading = false;
      _currentIndex = 0;
      _isAnswerRevealed = false;
      _typedCorrect = null;
    });
    _speakDictationIfNeeded();
  }

  void _speakDictationIfNeeded() {
    if (_currentKind == ReviewCardKind.dictation &&
        _currentIndex < _items.length &&
        !_isAnswerRevealed) {
      TtsService().speak(_items[_currentIndex].title);
    }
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
    await TtsService().stop();

    final item = _items[_currentIndex];
    await widget.reviewRepo.submitReviewResult(
      studyItemId: item.studyItem.id,
      quality: quality,
      studyMode: item.progress.status == 'new' ? 'learn_new' : 'review',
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
    await TtsService().stop();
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

  Future<void> _openTuneSheet() async {
    var tempMode = _sessionMode;
    var tempFilter = _exerciseFilter;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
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
                    'Tùy chỉnh phiên học',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Nguồn từ vựng',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Tự động trộn (Khuyên dùng)'),
                        selected: tempMode == ReviewSessionMode.smartMix,
                        onSelected: (_) => setSheetState(
                          () => tempMode = ReviewSessionMode.smartMix,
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
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Dạng bài tập',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Trộn ngẫu nhiên'),
                        selected: tempFilter == ReviewExerciseFilter.mixed,
                        onSelected: (_) => setSheetState(
                          () => tempFilter = ReviewExerciseFilter.mixed,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Thẻ lật'),
                        selected: tempFilter == ReviewExerciseFilter.flashcard,
                        onSelected: (_) => setSheetState(
                          () => tempFilter = ReviewExerciseFilter.flashcard,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Điền từ'),
                        selected: tempFilter == ReviewExerciseFilter.cloze,
                        onSelected: (_) => setSheetState(
                          () => tempFilter = ReviewExerciseFilter.cloze,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Nghe & Gõ'),
                        selected: tempFilter == ReviewExerciseFilter.dictation,
                        onSelected: (_) => setSheetState(
                          () => tempFilter = ReviewExerciseFilter.dictation,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Áp dụng'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (applied != true || !mounted) return;
    final modeChanged = tempMode != _sessionMode;
    final filterChanged = tempFilter != _exerciseFilter;
    if (!modeChanged && !filterChanged) return;

    setState(() {
      _sessionMode = tempMode;
      _exerciseFilter = tempFilter;
    });

    if (modeChanged) {
      _sessionReviewedCount = 0;
      await _loadItems();
    } else {
      await TtsService().stop();
      if (!mounted) return;
      _answerController.clear();
      setState(() {
        _cardKinds = assignRandomExerciseKinds(_items, filter: _exerciseFilter);
        _isAnswerRevealed = false;
        _typedCorrect = null;
      });
      _speakDictationIfNeeded();
    }
  }

  String _kindLabel(ReviewCardKind kind) {
    return switch (kind) {
      ReviewCardKind.flashcardEnToVi => 'Thẻ Anh → Việt',
      ReviewCardKind.flashcardViToEn => 'Thẻ Việt → Anh',
      ReviewCardKind.cloze => 'Điền từ',
      ReviewCardKind.dictation => 'Nghe & Gõ',
    };
  }

  Widget _buildCardPrompt(BuildContext context, ReviewItemCandidate current) {
    final cs = Theme.of(context).colorScheme;
    final kind = _currentKind;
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

    if (kind == ReviewCardKind.cloze) {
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
            firstViExample ?? current.meaningVi ?? current.definitionEn,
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

    if (kind == ReviewCardKind.dictation) {
      return Column(
        children: [
          const Text(
            'Nghe và gõ lại từ tiếng Anh',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          if (current.progress.status == 'new' && current.meaningVi != null) ...[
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

    if (kind == ReviewCardKind.flashcardViToEn) {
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

    // Default: flashcardEnToVi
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
    final kind = _currentKind;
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
        if (kind != ReviewCardKind.flashcardEnToVi) ...[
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
    final titleText = switch (_sessionMode) {
      ReviewSessionMode.smartMix => 'Học & Ôn tập',
      ReviewSessionMode.learnNew => 'Học từ mới',
      ReviewSessionMode.dueReview => 'Ôn tập (SM-2)',
    };

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(titleText)),
        body: const SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    if (_items.isEmpty || _currentIndex >= _items.length) {
      return Scaffold(
        appBar: AppBar(
          title: Text(titleText),
          actions: [
            IconButton(
              onPressed: _openTuneSheet,
              tooltip: 'Tùy chỉnh chế độ học',
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        body: SafeArea(
          child: ResponsiveContainer(
            maxWidth: 600,
            expand: true,
            child: Center(
              child: Padding(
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
                          : 'Hiện không có mục nào cần học trong chế độ này.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () {
                        _sessionReviewedCount = 0;
                        _loadItems();
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Học tiếp lượt mới'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final current = _items[_currentIndex];
    final isNewWord = current.progress.status == 'new';
    final kind = _currentKind;
    final progressVal = (_currentIndex + 1) / _items.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('$titleText (${_currentIndex + 1}/${_items.length})'),
        actions: [
          IconButton(
            onPressed: _openTuneSheet,
            tooltip: 'Tùy chỉnh chế độ học',
            icon: const Icon(Icons.tune),
          ),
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
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (isNewWord
                                              ? AppTheme.accentColor
                                              : AppTheme.primaryColor)
                                          .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isNewWord ? 'Từ mới' : 'Ôn tập',
                                  style: TextStyle(
                                    color: isNewWord
                                        ? AppTheme.accentColor
                                        : AppTheme.primaryColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              if (current.fromNotification)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.amberColor.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.notifications_active_outlined,
                                        size: 12,
                                        color: AppTheme.amberColor,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Vừa thông báo',
                                        style: TextStyle(
                                          color: AppTheme.amberColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _kindLabel(kind),
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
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
                              if (current.cefrLevel != null)
                                CefrBadge(level: current.cefrLevel),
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
