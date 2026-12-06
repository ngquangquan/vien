import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../grammar/domain/grammar_models.dart';
import '../domain/cloze_helper.dart';

/// Compact grammar exercise card embedded directly inside the unified Daily
/// Review session ([ReviewScreen]).
class InlineGrammarCard extends StatefulWidget {
  final GrammarLesson lesson;
  final GrammarExercise exercise;
  final int index;
  final int total;
  final bool allowListening;
  final void Function(bool isCorrect) onCompleted;

  const InlineGrammarCard({
    super.key,
    required this.lesson,
    required this.exercise,
    required this.index,
    required this.total,
    required this.allowListening,
    required this.onCompleted,
  });

  @override
  State<InlineGrammarCard> createState() => _InlineGrammarCardState();
}

class _InlineGrammarCardState extends State<InlineGrammarCard> {
  static const Color _grammarColor = Color(0xFFEC4899);

  bool _checked = false;
  bool _isCorrect = false;
  String? _selectedOption;
  int? _selectedSegmentIndex;
  List<String> _availableWords = [];
  List<String> _placedWords = [];

  @override
  void initState() {
    super.initState();
    _prepareExercise();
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
    _selectedOption = null;
    _selectedSegmentIndex = null;
    _placedWords = [];
    if (widget.exercise.type == GrammarExerciseType.wordOrder) {
      _availableWords = List<String>.from(widget.exercise.words)..shuffle();
      if (_availableWords.length >= 3 &&
          _availableWords.join(' ') == widget.exercise.words.join(' ')) {
        final first = _availableWords.removeAt(0);
        _availableWords.add(first);
      }
    } else {
      _availableWords = [];
    }
  }

  bool get _canSubmit {
    switch (widget.exercise.type) {
      case GrammarExerciseType.wordOrder:
        return _placedWords.isNotEmpty;
      case GrammarExerciseType.fillBlank:
        return _selectedOption != null;
      case GrammarExerciseType.errorSpot:
        return _selectedSegmentIndex != null;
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
    }
  }

  String? _correctSentenceForSpeech() {
    final ex = widget.exercise;
    if (ex.correctSentence != null && ex.correctSentence!.trim().isNotEmpty) {
      return ex.correctSentence!.trim();
    }
    if (ex.type == GrammarExerciseType.fillBlank &&
        ex.sentence != null &&
        ex.correctAnswer != null) {
      return ex.sentence!.replaceAll(RegExp(r'_{2,}'), ex.correctAnswer!);
    }
    return null;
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
              onPressed: () => setState(_prepareExercise),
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
          _buildOptionTile(
            context: context,
            label: opt,
            isSelected: _selectedOption == opt,
            isCorrectChoice: opt == ex.correctAnswer,
            onTap: _checked
                ? null
                : () => setState(() => _selectedOption = opt),
          ),
          const SizedBox(height: 8),
        ],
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
    final speechText = _correctSentenceForSpeech();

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
                            color: _grammarColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.spellcheck,
                                size: 13,
                                color: _grammarColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Ngữ pháp (${widget.index}/${widget.total})',
                                style: const TextStyle(
                                  color: _grammarColor,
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
                    const SizedBox(height: 10),
                    Text(
                      widget.lesson.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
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
                    },
                    if (_checked) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color:
                              (_isCorrect
                                      ? AppTheme.greenColor
                                      : AppTheme.amberColor)
                                  .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isCorrect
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
                                  _isCorrect
                                      ? Icons.check_circle
                                      : Icons.info_outline,
                                  color: _isCorrect
                                      ? AppTheme.greenColor
                                      : AppTheme.amberColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _isCorrect ? 'Chính xác!' : 'Giải thích:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _isCorrect
                                        ? AppTheme.greenColor
                                        : AppTheme.amberColor,
                                  ),
                                ),
                                const Spacer(),
                                if (widget.allowListening && speechText != null)
                                  SpeakButton(text: speechText, iconSize: 20),
                              ],
                            ),
                            if (ex.correction != null &&
                                ex.correction!.trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Sửa đúng: ${ex.correction}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ] else if (ex.correctSentence != null &&
                                ex.type == GrammarExerciseType.wordOrder) ...[
                              const SizedBox(height: 6),
                              Text(
                                ex.correctSentence!,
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
