import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../grammar/domain/grammar_models.dart';
import '../../grammar/presentation/grammar_formula_sheet.dart';
import '../../grammar/presentation/grammar_visual_widgets.dart';
import '../domain/cloze_helper.dart';

/// Quick-teach grammar intro card shown inside [ReviewScreen] right before the
/// first exercise of a new or weak grammar topic so learners actually understand
/// the rule before being quizzed.
class InlineGrammarIntroCard extends StatelessWidget {
  static const Color _grammarColor = Color(0xFFEC4899);

  final GrammarLesson lesson;
  final bool allowListening;
  final bool isRemediation;
  final VoidCallback onContinue;
  final VoidCallback onOpenGuidedLesson;

  const InlineGrammarIntroCard({
    super.key,
    required this.lesson,
    required this.allowListening,
    this.isRemediation = false,
    required this.onContinue,
    required this.onOpenGuidedLesson,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        Expanded(
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: _grammarColor.withValues(alpha: 0.45),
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _grammarColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.school_rounded,
                                size: 14,
                                color: _grammarColor,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                isRemediation
                                    ? 'Ôn nhanh lý thuyết'
                                    : 'Học nhanh Ngữ pháp',
                                style: const TextStyle(
                                  color: _grammarColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        CefrBadge(level: lesson.cefrLevel),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            lesson.categoryInfo.shortTitle,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      lesson.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (lesson.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        lesson.subtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      lesson.summary,
                      style: const TextStyle(fontSize: 14.5, height: 1.5),
                    ),
                    if (lesson.timelineKey != null &&
                        lesson.timelineKey!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      TenseTimelineWidget(
                        timelineKey: lesson.timelineKey!,
                        compact: true,
                      ),
                    ],
                    if (lesson.formulas.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.primaryColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Công thức trọng tâm',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final f in lesson.formulas)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  '• $f',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (lesson.signalWords.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Dấu hiệu nhận biết:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final sw in lesson.signalWords.take(6))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.amberColor.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                sw,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (lesson.conjugationTable.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Bảng chia nhanh:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      GrammarConjugationTableWidget(
                        rows: lesson.conjugationTable.take(3).toList(),
                      ),
                    ],
                    if (lesson.examples.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Ví dụ mẫu',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final ex in lesson.examples.take(2))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            ex.en,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                            ),
                                          ),
                                          Text(
                                            ex.vi,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (allowListening)
                                      SpeakButton(text: ex.en, iconSize: 18),
                                  ],
                                ),
                              ),
                            if (lesson.examples.first.breakdown.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              SentenceBreakdownWidget(
                                tokens: lesson.examples.first.breakdown,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (lesson.commonMistakes.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.redColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tránh lỗi hay sai:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: AppTheme.redColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '❌ ${lesson.commonMistakes.first.wrong}',
                              style: const TextStyle(
                                color: AppTheme.redColor,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '✅ ${lesson.commonMistakes.first.right}',
                              style: const TextStyle(
                                color: AppTheme.greenColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: onContinue,
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text(
              'Đã hiểu, bắt đầu làm bài',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onOpenGuidedLesson,
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('Học kỹ từng bước trước'),
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Compact grammar exercise card embedded directly inside the unified Daily
/// Review session ([ReviewScreen]), with progressive hints, formula cheat-sheet,
/// conjugation support, and clear wrong-answer feedback.
class InlineGrammarCard extends StatefulWidget {
  final GrammarLesson lesson;
  final GrammarExercise exercise;
  final int index;
  final int total;
  final bool allowListening;
  final bool allowSpeaking;
  final SpeakingService? speakingService;
  final bool isRetry;
  final bool hideLessonTitle;
  final String? contrastivePackTitle;
  final void Function(bool isCorrect) onCompleted;

  const InlineGrammarCard({
    super.key,
    required this.lesson,
    required this.exercise,
    required this.index,
    required this.total,
    required this.allowListening,
    this.allowSpeaking = true,
    this.speakingService,
    this.isRetry = false,
    this.hideLessonTitle = false,
    this.contrastivePackTitle,
    required this.onCompleted,
  });

  @override
  State<InlineGrammarCard> createState() => _InlineGrammarCardState();
}

class _InlineGrammarCardState extends State<InlineGrammarCard> {
  static const Color _grammarColor = Color(0xFFEC4899);
  final Random _rng = Random();

  bool _checked = false;
  bool _isCorrect = false;
  bool _showHint = false;
  Set<String> _eliminatedOptions = {};
  String? _selectedOption;
  int? _selectedSegmentIndex;
  List<String> _availableWords = [];
  List<String> _placedWords = [];
  final TextEditingController _conjugationController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _prepareExercise();
  }

  @override
  void dispose() {
    _conjugationController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant InlineGrammarCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id) {
      _prepareExercise();
    }
  }

  void _prepareExercise() {
    _checked = false;
    _isCorrect = false;
    _showHint = false;
    _eliminatedOptions = {};
    _selectedOption = null;
    _selectedSegmentIndex = null;
    _placedWords = [];
    _conjugationController.clear();
    if (widget.exercise.type == GrammarExerciseType.wordOrder) {
      _availableWords = List<String>.from(widget.exercise.words)..shuffle(_rng);
      if (_availableWords.length >= 3 &&
          _availableWords.join(' ') == widget.exercise.words.join(' ')) {
        final first = _availableWords.removeAt(0);
        _availableWords.add(first);
      }
    } else {
      _availableWords = [];
    }
  }

  void _activateHint() {
    if (_checked || _showHint) return;
    setState(() {
      _showHint = true;
      final ex = widget.exercise;
      if (ex.type == GrammarExerciseType.fillBlank && ex.options.length >= 3) {
        final wrongs = ex.options
            .where((o) => o != ex.correctAnswer)
            .toList()
          ..shuffle(_rng);
        _eliminatedOptions = wrongs.take(2).toSet();
        if (_eliminatedOptions.contains(_selectedOption)) {
          _selectedOption = null;
        }
      }
    });
  }

  bool get _canSubmit {
    switch (widget.exercise.type) {
      case GrammarExerciseType.wordOrder:
        return _placedWords.isNotEmpty;
      case GrammarExerciseType.fillBlank:
        return _selectedOption != null;
      case GrammarExerciseType.errorSpot:
        return _selectedSegmentIndex != null;
      case GrammarExerciseType.conjugation:
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
        return _conjugationController.text.trim().isNotEmpty;
    }
  }

  String _userAnswerDisplay() {
    switch (widget.exercise.type) {
      case GrammarExerciseType.wordOrder:
        return _placedWords.join(' ');
      case GrammarExerciseType.fillBlank:
        return _selectedOption ?? '';
      case GrammarExerciseType.conjugation:
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
        return _conjugationController.text.trim();
      case GrammarExerciseType.errorSpot:
        final idx = _selectedSegmentIndex;
        if (idx != null &&
            idx >= 0 &&
            idx < widget.exercise.segments.length) {
          return widget.exercise.segments[idx];
        }
        return '';
    }
  }

  void _checkAnswer() {
    if (_checked || !_canSubmit) return;
    bool ok = false;
    switch (widget.exercise.type) {
      case GrammarExerciseType.wordOrder:
        final built = _placedWords.join(' ');
        final target =
            widget.exercise.correctSentence ?? widget.exercise.words.join(' ');
        ok = isTypedAnswerCorrect(built, target);
      case GrammarExerciseType.fillBlank:
        ok = _selectedOption == widget.exercise.correctAnswer;
      case GrammarExerciseType.errorSpot:
        ok = _selectedSegmentIndex == widget.exercise.errorIndex;
      case GrammarExerciseType.conjugation:
        ok = widget.exercise.isConjugationAnswerCorrect(
          _conjugationController.text,
        );
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
        ok = widget.exercise.isSentenceAnswerCorrect(
          _conjugationController.text,
        );
    }
    setState(() {
      _checked = true;
      _isCorrect = ok;
    });
  }

  String _typeLabel(GrammarExerciseType type) {
    switch (type) {
      case GrammarExerciseType.wordOrder:
        return 'Sắp xếp câu';
      case GrammarExerciseType.fillBlank:
        return 'Điền chỗ trống';
      case GrammarExerciseType.errorSpot:
        return 'Tìm lỗi sai';
      case GrammarExerciseType.conjugation:
        return 'Chia động từ';
      case GrammarExerciseType.sentenceTransform:
        return 'Chuyển đổi câu';
      case GrammarExerciseType.viToEn:
        return 'Đặt câu Việt → Anh';
    }
  }

  Widget _buildWordOrderBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: _placedWords.isEmpty
              ? Center(
                  child: Text(
                    'Chạm vào các từ bên dưới để ghép thành câu đúng',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _placedWords.length; i++)
                      InputChip(
                        label: Text(
                          _placedWords[i],
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onPressed: _checked
                            ? null
                            : () {
                                setState(() {
                                  final w = _placedWords.removeAt(i);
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
                label: Text(
                  _availableWords[i],
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onPressed: _checked
                    ? null
                    : () {
                        setState(() {
                          final w = _availableWords.removeAt(i);
                          _placedWords.add(w);
                        });
                      },
              ),
          ],
        ),
        if (!_checked && _placedWords.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() {
                _availableWords.addAll(_placedWords);
                _placedWords.clear();
              }),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Xếp lại'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFillBlankBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ex = widget.exercise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ex.sentence != null && ex.sentence!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              ex.sentence!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        for (final opt in ex.options) ...[
          Opacity(
            opacity: (!_checked && _eliminatedOptions.contains(opt)) ? 0.35 : 1,
            child: _buildOptionTile(
              context: context,
              label: opt,
              isSelected: _selectedOption == opt,
              isCorrectChoice: opt == ex.correctAnswer,
              onTap: (_checked || _eliminatedOptions.contains(opt))
                  ? null
                  : () => setState(() => _selectedOption = opt),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildConjugationBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ex = widget.exercise;
    final maskedHint = ex.buildMaskedConjugationHint();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ex.sentence != null && ex.sentence!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  ex.sentence!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
                if (ex.baseVerb != null && ex.baseVerb!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Động từ gốc: (${ex.baseVerb})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _conjugationController,
          enabled: !_checked,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (_canSubmit && !_checked) _checkAnswer();
          },
          decoration: InputDecoration(
            hintText: 'Nhập dạng chia đúng...',
            prefixIcon: const Icon(Icons.edit_outlined),
            helperText: (_showHint && maskedHint != null)
                ? 'Khung chữ cái: $maskedHint'
                : null,
          ),
        ),
      ],
    );
  }

  Widget _buildDeepSentenceBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ex = widget.exercise;
    final isViToEn = ex.type == GrammarExerciseType.viToEn;
    final starter = ex.buildSentenceStarterHint();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ex.sourceSentence != null && ex.sourceSentence!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  ex.sourceSentence!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
                if (ex.keywords.isNotEmpty && (isViToEn || _showHint)) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final kw in ex.keywords)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Text(
                            kw,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _conjugationController,
          enabled: !_checked,
          autocorrect: false,
          minLines: 2,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (_canSubmit && !_checked) _checkAnswer();
          },
          decoration: InputDecoration(
            hintText: isViToEn
                ? 'Viết câu tiếng Anh hoàn chỉnh...'
                : 'Viết lại câu đã chuyển đổi...',
            prefixIcon: const Icon(Icons.translate_rounded),
            helperText: (_showHint && starter != null)
                ? 'Gợi ý mở đầu: $starter'
                : null,
          ),
        ),
      ],
    );
  }

  Widget _buildErrorSpotBody(BuildContext context) {
    final ex = widget.exercise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < ex.segments.length; i++) ...[
          _buildOptionTile(
            context: context,
            label: ex.segments[i],
            isSelected: _selectedSegmentIndex == i,
            isCorrectChoice: i == ex.errorIndex,
            onTap: _checked
                ? null
                : () => setState(() => _selectedSegmentIndex = i),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required bool isCorrectChoice,
    required VoidCallback? onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    Color bg = cs.surfaceContainer;
    Color border = cs.outlineVariant;
    IconData? trailingIcon;
    Color? trailingColor;

    if (_checked) {
      if (isCorrectChoice) {
        bg = AppTheme.greenColor.withValues(alpha: 0.14);
        border = AppTheme.greenColor;
        trailingIcon = Icons.check_circle;
        trailingColor = AppTheme.greenColor;
      } else if (isSelected && !isCorrectChoice) {
        bg = AppTheme.redColor.withValues(alpha: 0.14);
        border = AppTheme.redColor;
        trailingIcon = Icons.cancel;
        trailingColor = AppTheme.redColor;
      }
    } else if (isSelected) {
      bg = _grammarColor.withValues(alpha: 0.12);
      border = _grammarColor;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: border,
            width: isSelected || (_checked && isCorrectChoice) ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (trailingIcon != null)
              Icon(trailingIcon, color: trailingColor, size: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ex = widget.exercise;
    final speechText = ex.spokenReference;

    return Column(
      children: [
        Expanded(
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: _grammarColor.withValues(alpha: 0.4),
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (widget.isRetry
                                        ? AppTheme.amberColor
                                        : _grammarColor)
                                    .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.isRetry
                                    ? Icons.replay_rounded
                                    : Icons.spellcheck,
                                size: 13,
                                color: widget.isRetry
                                    ? AppTheme.amberColor
                                    : _grammarColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                widget.isRetry
                                    ? 'Sửa lại câu sai'
                                    : 'Ngữ pháp (${widget.index.clamp(1, widget.total)}/${widget.total})',
                                style: TextStyle(
                                  color: widget.isRetry
                                      ? AppTheme.amberColor
                                      : _grammarColor,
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
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _typeLabel(ex.type),
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        CefrBadge(level: widget.lesson.cefrLevel),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      (widget.hideLessonTitle && !_checked)
                          ? 'Phân biệt: ${widget.contrastivePackTitle ?? 'Chọn đúng thì & cấu trúc'}'
                          : widget.lesson.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: (widget.hideLessonTitle && !_checked)
                            ? const Color(0xFF7C3AED)
                            : cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Learner assistance row: Hint + Formula sheet
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (!_checked)
                          TextButton.icon(
                            onPressed: _showHint ? null : _activateHint,
                            icon: const Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 16,
                            ),
                            label: Text(_showHint ? 'Đã hiện gợi ý' : 'Gợi ý'),
                          ),
                        if (!widget.hideLessonTitle || _checked)
                          TextButton.icon(
                            onPressed: () => showGrammarFormulaSheet(
                              context,
                              widget.lesson,
                              allowAudio: widget.allowListening,
                            ),
                            icon: const Icon(
                              Icons.menu_book_outlined,
                              size: 16,
                            ),
                            label: const Text('Xem công thức'),
                          ),
                      ],
                    ),
                    if (_showHint && !_checked) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.amberColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppTheme.amberColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.lightbulb_rounded,
                              size: 16,
                              color: AppTheme.amberColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                ex.buildRuleHint(widget.lesson),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      ex.prompt,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    switch (ex.type) {
                      GrammarExerciseType.wordOrder => _buildWordOrderBody(
                        context,
                      ),
                      GrammarExerciseType.fillBlank => _buildFillBlankBody(
                        context,
                      ),
                      GrammarExerciseType.errorSpot => _buildErrorSpotBody(
                        context,
                      ),
                      GrammarExerciseType.conjugation => _buildConjugationBody(
                        context,
                      ),
                      GrammarExerciseType.sentenceTransform ||
                      GrammarExerciseType.viToEn => _buildDeepSentenceBody(
                        context,
                      ),
                    },
                    if (_checked) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color:
                              (_isCorrect
                                      ? AppTheme.greenColor
                                      : AppTheme.redColor)
                                  .withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isCorrect
                                ? AppTheme.greenColor
                                : AppTheme.redColor,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _isCorrect
                                      ? Icons.check_circle
                                      : Icons.cancel_outlined,
                                  color: _isCorrect
                                      ? AppTheme.greenColor
                                      : AppTheme.redColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _isCorrect
                                      ? 'Chính xác!'
                                      : 'Chưa chính xác!',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _isCorrect
                                        ? AppTheme.greenColor
                                        : AppTheme.redColor,
                                  ),
                                ),
                                const Spacer(),
                                if (widget.allowListening && speechText != null)
                                  SpeakButton(text: speechText, iconSize: 20),
                              ],
                            ),
                            if (!_isCorrect) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Bạn trả lời: ${_userAnswerDisplay()}',
                                style: const TextStyle(
                                  color: AppTheme.redColor,
                                  decoration: TextDecoration.lineThrough,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                'Đáp án đúng: ${ex.canonicalAnswer}',
                                style: const TextStyle(
                                  color: AppTheme.greenColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                            if (speechText != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                speechText,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                            if (ex.explanation.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                ex.explanation,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ],
                            if (widget.hideLessonTitle) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Chủ điểm áp dụng: ${widget.lesson.title}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ],
                            if (widget.allowSpeaking &&
                                widget.speakingService != null &&
                                speechText != null)
                              GrammarSpeakPracticeBar(
                                expectedSentence: speechText,
                                speakingService: widget.speakingService,
                                focusTarget: ex.correctAnswer,
                              ),
                            if (!_isCorrect) ...[
                              const SizedBox(height: 6),
                              const Text(
                                '🔄 Câu này đã được đưa lại vào hàng chờ ôn để bạn sửa đúng.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.redColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: !_checked
              ? ElevatedButton.icon(
                  onPressed: _canSubmit ? _checkAnswer : null,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Kiểm tra'),
                )
              : ElevatedButton.icon(
                  onPressed: () => widget.onCompleted(_isCorrect),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Tiếp tục'),
                ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
