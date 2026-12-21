import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_detail_screen.dart';

class _AssessmentResultItem {
  final GrammarMistakeEntry entry;
  final bool isCorrect;

  const _AssessmentResultItem({required this.entry, required this.isCorrect});
}

/// Supports two assessment flows:
/// 1. [GrammarAssessmentScreen.placement]: 15-question CEFR A1–C1 placement test
///    that diagnoses gaps and applies `preferredGrammarCefr` in one tap.
/// 2. [GrammarAssessmentScreen.levelExam]: 12-question Level-Up Gate Exam for a
///    specific CEFR level (pass >= 80% to mark the level cleared and upgrade).
class GrammarAssessmentScreen extends StatefulWidget {
  final GrammarRepository grammarRepo;
  final SettingsRepository? settingsRepo;
  final SpeakingService? speakingService;
  final String? targetCefrLevel;

  const GrammarAssessmentScreen.placement({
    super.key,
    required this.grammarRepo,
    this.settingsRepo,
    this.speakingService,
  }) : targetCefrLevel = null;

  const GrammarAssessmentScreen.levelExam({
    super.key,
    required String cefrLevel,
    required this.grammarRepo,
    this.settingsRepo,
    this.speakingService,
  }) : targetCefrLevel = cefrLevel;

  bool get isPlacement => targetCefrLevel == null;

  @override
  State<GrammarAssessmentScreen> createState() =>
      _GrammarAssessmentScreenState();
}

class _GrammarAssessmentScreenState extends State<GrammarAssessmentScreen> {
  static const List<String> _cefrOrder = ['A1', 'A2', 'B1', 'B2', 'C1'];

  List<GrammarMistakeEntry> _questions = [];
  bool _isLoading = true;
  int _index = 0;
  bool _checked = false;
  bool _isCorrect = false;
  bool _finished = false;
  bool _appliedLevel = false;

  // Answer state per question
  String? _selectedOption;
  int? _selectedErrorIdx;
  List<String> _availableWords = [];
  List<String> _chosenWords = [];
  final TextEditingController _textController = TextEditingController();

  final List<_AssessmentResultItem> _results = [];

  @override
  void initState() {
    super.initState();
    _loadQuestions();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _loadQuestions() async {
    setState(() {
      _isLoading = true;
      _finished = false;
      _appliedLevel = false;
      _index = 0;
      _results.clear();
    });

    final items = widget.isPlacement
        ? await widget.grammarRepo.buildPlacementTest()
        : await widget.grammarRepo.buildLevelExam(widget.targetCefrLevel!);
    if (!mounted) return;
    setState(() {
      _questions = items;
      _isLoading = false;
      _setupCurrentQuestion();
    });
  }

  void _setupCurrentQuestion() {
    _checked = false;
    _isCorrect = false;
    _selectedOption = null;
    _selectedErrorIdx = null;
    _chosenWords = [];
    _availableWords = [];
    _textController.clear();

    if (_questions.isEmpty || _index >= _questions.length) return;
    final ex = _questions[_index].exercise;
    if (ex.type == GrammarExerciseType.wordOrder) {
      final rng = Random();
      _availableWords = List<String>.from(ex.words)..shuffle(rng);
      if (_availableWords.join(' ') == ex.words.join(' ') &&
          _availableWords.length > 1) {
        final first = _availableWords.removeAt(0);
        _availableWords.add(first);
      }
    }
  }

  bool get _canSubmit {
    if (_questions.isEmpty || _index >= _questions.length) return false;
    final ex = _questions[_index].exercise;
    switch (ex.type) {
      case GrammarExerciseType.fillBlank:
        return _selectedOption != null;
      case GrammarExerciseType.errorSpot:
        return _selectedErrorIdx != null;
      case GrammarExerciseType.wordOrder:
        return _availableWords.isEmpty && _chosenWords.isNotEmpty;
      case GrammarExerciseType.conjugation:
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
        return _textController.text.trim().isNotEmpty;
    }
  }

  void _checkAnswer() {
    if (_checked || !_canSubmit) return;
    final entry = _questions[_index];
    final ex = entry.exercise;
    bool ok = false;

    switch (ex.type) {
      case GrammarExerciseType.fillBlank:
        ok = _selectedOption == ex.correctAnswer;
      case GrammarExerciseType.errorSpot:
        ok = _selectedErrorIdx == ex.errorIndex;
      case GrammarExerciseType.wordOrder:
        final built = _chosenWords.join(' ').trim();
        final expected = (ex.correctSentence ?? ex.words.join(' ')).trim();
        ok =
            GrammarExercise.normalizeSentence(built) ==
            GrammarExercise.normalizeSentence(expected);
      case GrammarExerciseType.conjugation:
        ok = ex.isConjugationAnswerCorrect(_textController.text);
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
        ok = ex.isSentenceAnswerCorrect(_textController.text);
    }

    setState(() {
      _checked = true;
      _isCorrect = ok;
      _results.add(_AssessmentResultItem(entry: entry, isCorrect: ok));
    });
  }

  Future<void> _nextOrFinish() async {
    if (_index + 1 < _questions.length) {
      setState(() {
        _index++;
        _setupCurrentQuestion();
      });
      return;
    }

    // Record all missed exercises into the mistake bank
    for (final r in _results) {
      if (!r.isCorrect) {
        await widget.grammarRepo.addMistakeExercise(
          lessonId: r.entry.lesson.id,
          exerciseId: r.entry.exercise.id,
        );
      }
    }

    // Mark level passed if level-up exam >= 80%
    if (!widget.isPlacement && _results.isNotEmpty) {
      final correctCount = _results.where((r) => r.isCorrect).length;
      final accuracy = correctCount / _results.length;
      if (accuracy >= 0.8) {
        await widget.grammarRepo.markLevelPassed(widget.targetCefrLevel!);
      }
    }

    if (!mounted) return;
    setState(() => _finished = true);
  }

  String _computeRecommendedPlacementLevel() {
    for (final level in _cefrOrder) {
      final items = _results
          .where((r) => r.entry.lesson.cefrLevel.toUpperCase() == level)
          .toList();
      if (items.isEmpty) continue;
      final correct = items.where((r) => r.isCorrect).length;
      final ratio = correct / items.length;
      if (ratio < 0.8) {
        return level;
      }
    }
    return 'C1';
  }

  String? _nextCefrLevel(String current) {
    final idx = _cefrOrder.indexOf(current.toUpperCase());
    if (idx < 0 || idx + 1 >= _cefrOrder.length) return null;
    return _cefrOrder[idx + 1];
  }

  Future<void> _applyGrammarLevel(String level) async {
    final settingsRepo = widget.settingsRepo;
    if (settingsRepo == null) return;
    final prefs = await settingsRepo.getPreferences();
    await settingsRepo.savePreferences(
      prefs.copyWith(preferredGrammarCefr: [level]),
    );
    if (!mounted) return;
    setState(() => _appliedLevel = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã đặt trình độ Ngữ pháp mục tiêu là $level!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            widget.isPlacement
                ? 'Kiểm tra xếp loại Ngữ pháp'
                : 'Thi vượt mốc ${widget.targetCefrLevel}',
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Đánh giá Ngữ pháp')),
        body: const Center(child: Text('Không tìm thấy câu hỏi phù hợp.')),
      );
    }

    if (_finished) {
      return _buildResultScaffold(context);
    }

    final entry = _questions[_index];
    final ex = entry.exercise;
    final cs = Theme.of(context).colorScheme;
    final progress = (_index + 1) / _questions.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isPlacement
              ? 'Xếp loại (${_index + 1}/${_questions.length})'
              : 'Thi mốc ${widget.targetCefrLevel} (${_index + 1}/${_questions.length})',
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: progress),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 740,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CefrBadge(level: entry.lesson.cefrLevel),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _typeLabel(ex.type),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Chế độ kiểm tra · Không gợi ý',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    ex.prompt,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildExerciseBody(context, ex),
                  const SizedBox(height: 18),
                  if (!_checked)
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _canSubmit ? _checkAnswer : null,
                      child: const Text(
                        'Xác nhận đáp án',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    )
                  else ...[
                    _buildFeedbackCard(context, entry),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _nextOrFinish,
                      icon: Icon(
                        _index + 1 >= _questions.length
                            ? Icons.assessment_outlined
                            : Icons.arrow_forward_rounded,
                      ),
                      label: Text(
                        _index + 1 >= _questions.length
                            ? 'Xem kết quả & Đề xuất trình độ'
                            : 'Câu tiếp theo',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _typeLabel(GrammarExerciseType type) => switch (type) {
    GrammarExerciseType.fillBlank => 'Chọn đáp án',
    GrammarExerciseType.conjugation => 'Chia động từ',
    GrammarExerciseType.errorSpot => 'Tìm lỗi sai',
    GrammarExerciseType.wordOrder => 'Sắp xếp câu',
    GrammarExerciseType.sentenceTransform => 'Chuyển đổi câu',
    GrammarExerciseType.viToEn => 'Dịch Việt → Anh',
  };

  Widget _buildExerciseBody(BuildContext context, GrammarExercise ex) {
    final cs = Theme.of(context).colorScheme;

    switch (ex.type) {
      case GrammarExerciseType.fillBlank:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ex.sentence != null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  ex.sentence!,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            for (final opt in ex.options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _checked
                      ? null
                      : () => setState(() => _selectedOption = opt),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _checked
                          ? (opt == ex.correctAnswer
                                ? AppTheme.greenColor.withValues(alpha: 0.14)
                                : (opt == _selectedOption
                                      ? AppTheme.redColor.withValues(
                                          alpha: 0.14,
                                        )
                                      : cs.surfaceContainer))
                          : (opt == _selectedOption
                                ? AppTheme.primaryColor.withValues(alpha: 0.14)
                                : cs.surfaceContainer),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _checked
                            ? (opt == ex.correctAnswer
                                  ? AppTheme.greenColor
                                  : (opt == _selectedOption
                                        ? AppTheme.redColor
                                        : cs.outlineVariant))
                            : (opt == _selectedOption
                                  ? AppTheme.primaryColor
                                  : cs.outlineVariant),
                        width: opt == _selectedOption ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      opt,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );

      case GrammarExerciseType.errorSpot:
        return Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (var i = 0; i < ex.segments.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _checked
                    ? null
                    : () => setState(() => _selectedErrorIdx = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _checked
                        ? (i == ex.errorIndex
                              ? AppTheme.greenColor.withValues(alpha: 0.16)
                              : (i == _selectedErrorIdx
                                    ? AppTheme.redColor.withValues(alpha: 0.16)
                                    : cs.surfaceContainer))
                        : (i == _selectedErrorIdx
                              ? AppTheme.amberColor.withValues(alpha: 0.2)
                              : cs.surfaceContainer),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _checked
                          ? (i == ex.errorIndex
                                ? AppTheme.greenColor
                                : (i == _selectedErrorIdx
                                      ? AppTheme.redColor
                                      : cs.outlineVariant))
                          : (i == _selectedErrorIdx
                                ? AppTheme.amberColor
                                : cs.outlineVariant),
                      width: i == _selectedErrorIdx ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    ex.segments[i],
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        );

      case GrammarExerciseType.wordOrder:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: _chosenWords.isEmpty
                  ? Center(
                      child: Text(
                        'Chạm các từ bên dưới để ghép thành câu hoàn chỉnh',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    )
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < _chosenWords.length; i++)
                          ActionChip(
                            label: Text(_chosenWords[i]),
                            onPressed: _checked
                                ? null
                                : () {
                                    setState(() {
                                      final w = _chosenWords.removeAt(i);
                                      _availableWords.add(w);
                                    });
                                  },
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _availableWords.length; i++)
                  ActionChip(
                    label: Text(_availableWords[i]),
                    onPressed: _checked
                        ? null
                        : () {
                            setState(() {
                              final w = _availableWords.removeAt(i);
                              _chosenWords.add(w);
                            });
                          },
                  ),
              ],
            ),
          ],
        );

      case GrammarExerciseType.conjugation:
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
        final displayBox = ex.type == GrammarExerciseType.conjugation
            ? ex.sentence
            : ex.sourceSentence;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (displayBox != null && displayBox.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  displayBox,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            if (ex.baseVerb != null && ex.baseVerb!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Động từ gốc: (${ex.baseVerb})',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            if (ex.keywords.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final kw in ex.keywords)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(kw, style: const TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _textController,
              enabled: !_checked,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (_canSubmit && !_checked) _checkAnswer();
              },
              maxLines: ex.isDeepProduction ? 2 : 1,
              decoration: InputDecoration(
                hintText: ex.isDeepProduction
                    ? 'Viết câu tiếng Anh hoàn chỉnh...'
                    : 'Nhập dạng chia đúng...',
                prefixIcon: const Icon(Icons.edit_outlined),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildFeedbackCard(BuildContext context, GrammarMistakeEntry entry) {
    final ex = entry.exercise;
    final color = _isCorrect ? AppTheme.greenColor : AppTheme.redColor;
    final spoken = ex.spokenReference;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isCorrect ? Icons.check_circle : Icons.cancel_outlined,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isCorrect ? 'Chính xác!' : 'Chưa chính xác',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: color,
                  ),
                ),
              ),
              if (spoken != null && spoken.isNotEmpty)
                SpeakButton(text: spoken, iconSize: 20),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Chủ điểm: ${entry.lesson.title} (${entry.lesson.cefrLevel})',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          if (!_isCorrect) ...[
            const SizedBox(height: 4),
            Text(
              'Đáp án đúng: ${ex.canonicalAnswer}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.greenColor,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(ex.explanation, style: const TextStyle(fontSize: 13.5)),
        ],
      ),
    );
  }

  Widget _buildResultScaffold(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = _results.length;
    final correct = _results.where((r) => r.isCorrect).length;
    final pct = total == 0 ? 0 : ((correct / total) * 100).round();
    final passedLevel = !widget.isPlacement && total > 0 && correct / total >= 0.8;

    final missedByLesson = <String, GrammarLesson>{};
    for (final r in _results) {
      if (!r.isCorrect) {
        missedByLesson[r.entry.lesson.id] = r.entry.lesson;
      }
    }

    final recommended = widget.isPlacement
        ? _computeRecommendedPlacementLevel()
        : null;
    final nextLevel = widget.isPlacement
        ? null
        : _nextCefrLevel(widget.targetCefrLevel!);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isPlacement
              ? 'Kết quả Xếp loại Ngữ pháp'
              : 'Kết quả Thi mốc ${widget.targetCefrLevel}',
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
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(
                            widget.isPlacement
                                ? Icons.analytics_rounded
                                : (passedLevel
                                      ? Icons.emoji_events_rounded
                                      : Icons.refresh_rounded),
                            size: 56,
                            color: widget.isPlacement
                                ? AppTheme.primaryColor
                                : (passedLevel
                                      ? AppTheme.amberColor
                                      : AppTheme.redColor),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '$correct / $total câu đúng ($pct%)',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (widget.isPlacement)
                            Text(
                              'Trình độ Ngữ pháp đề xuất cho bạn: $recommended',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryColor,
                              ),
                              textAlign: TextAlign.center,
                            )
                          else if (passedLevel)
                            Text(
                              'Chúc mừng! Bạn đã vượt mốc Ngữ pháp ${widget.targetCefrLevel} (≥ 80%).',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.greenColor,
                              ),
                              textAlign: TextAlign.center,
                            )
                          else
                            Text(
                              'Cần đạt từ 80% trở lên để vượt mốc ${widget.targetCefrLevel}. Các câu sai đã được lưu vào Ngân hàng lỗi sai để bạn ôn lại!',
                              style: TextStyle(
                                fontSize: 14,
                                color: cs.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Per-CEFR breakdown for Placement Test
                  if (widget.isPlacement) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Độ chính xác theo từng bậc CEFR',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final lvl in _cefrOrder)
                              Builder(
                                builder: (_) {
                                  final lvlItems = _results
                                      .where(
                                        (r) =>
                                            r.entry.lesson.cefrLevel
                                                .toUpperCase() ==
                                            lvl,
                                      )
                                      .toList();
                                  if (lvlItems.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  final okCount = lvlItems
                                      .where((r) => r.isCorrect)
                                      .length;
                                  final ratio = okCount / lvlItems.length;
                                  final barColor = ratio >= 0.8
                                      ? AppTheme.greenColor
                                      : (ratio >= 0.5
                                            ? AppTheme.amberColor
                                            : AppTheme.redColor);
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 34,
                                          child: CefrBadge(level: lvl),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            child: LinearProgressIndicator(
                                              value: ratio,
                                              minHeight: 8,
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                    barColor,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          '$okCount/${lvlItems.length}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: barColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Primary action: Apply recommended level or Upgrade to next level
                  if (widget.isPlacement &&
                      widget.settingsRepo != null &&
                      recommended != null) ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _appliedLevel
                          ? null
                          : () => _applyGrammarLevel(recommended),
                      icon: Icon(
                        _appliedLevel ? Icons.check : Icons.auto_fix_high,
                      ),
                      label: Text(
                        _appliedLevel
                            ? 'Đã áp dụng trình độ $recommended cho Ngữ pháp'
                            : 'Áp dụng trình độ [$recommended] cho Ngữ pháp',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ] else if (!widget.isPlacement &&
                      passedLevel &&
                      nextLevel != null &&
                      widget.settingsRepo != null) ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _appliedLevel
                          ? null
                          : () => _applyGrammarLevel(nextLevel),
                      icon: Icon(
                        _appliedLevel ? Icons.check : Icons.upgrade_rounded,
                      ),
                      label: Text(
                        _appliedLevel
                            ? 'Đã nâng trình độ Ngữ pháp lên $nextLevel'
                            : 'Nâng trình độ Ngữ pháp lên [$nextLevel]',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // Weak lessons to review
                  if (missedByLesson.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Chủ điểm cần ôn lại (${missedByLesson.length} bài):',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final lesson in missedByLesson.values)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CefrBadge(level: lesson.cefrLevel),
                          title: Text(
                            lesson.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(lesson.subtitle),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => GrammarDetailScreen(
                                  lesson: lesson,
                                  grammarRepo: widget.grammarRepo,
                                  speakingService: widget.speakingService,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _loadQuestions,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Làm lại bài thi'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonal(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Quay lại Lộ trình'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
