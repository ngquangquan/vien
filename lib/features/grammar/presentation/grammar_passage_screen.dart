import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_visual_widgets.dart';

/// Interactive Context Cloze Passage screen where the learner fills 5 connected
/// blanks inside a mini-story or dialogue, then receives full-passage grading,
/// Vietnamese translation, TTS audio, optional speaking reflex, and per-blank
/// grammar explanations.
class GrammarPassageScreen extends StatefulWidget {
  final GrammarPassage passage;
  final GrammarRepository grammarRepo;
  final SpeakingService? speakingService;

  const GrammarPassageScreen({
    super.key,
    required this.passage,
    required this.grammarRepo,
    this.speakingService,
  });

  @override
  State<GrammarPassageScreen> createState() => _GrammarPassageScreenState();
}

class _GrammarPassageScreenState extends State<GrammarPassageScreen> {
  final Map<int, String> _selectedAnswers = {};
  late int _activeBlankIndex;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _activeBlankIndex = widget.passage.blanks.isNotEmpty
        ? widget.passage.blanks.first.index
        : 1;
  }

  GrammarPassageBlank? _blankByIndex(int idx) {
    for (final b in widget.passage.blanks) {
      if (b.index == idx) return b;
    }
    return null;
  }

  void _selectOptionForActive(String option) {
    if (_submitted) return;
    setState(() {
      _selectedAnswers[_activeBlankIndex] = option;
      // Auto-advance to the next unanswered blank for smooth UX
      final blanks = widget.passage.blanks;
      final curPos = blanks.indexWhere((b) => b.index == _activeBlankIndex);
      for (var step = 1; step <= blanks.length; step++) {
        final candidate = blanks[(curPos + step) % blanks.length];
        if (!_selectedAnswers.containsKey(candidate.index)) {
          _activeBlankIndex = candidate.index;
          break;
        }
      }
    });
  }

  Future<void> _submitPassage() async {
    if (_submitted || widget.passage.blanks.isEmpty) return;
    var correct = 0;
    for (final b in widget.passage.blanks) {
      if (_selectedAnswers[b.index] == b.correctAnswer) {
        correct++;
      }
    }
    final accuracy = correct / widget.passage.blanks.length;
    await widget.grammarRepo.savePassageScore(widget.passage.id, accuracy);
    if (!mounted) return;
    setState(() => _submitted = true);
  }

  void _resetPassage() {
    setState(() {
      _selectedAnswers.clear();
      _submitted = false;
      _activeBlankIndex = widget.passage.blanks.isNotEmpty
          ? widget.passage.blanks.first.index
          : 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final blanks = widget.passage.blanks;
    final filledCount = _selectedAnswers.length;
    final allFilled = blanks.isNotEmpty && filledCount == blanks.length;
    final activeBlank = _blankByIndex(_activeBlankIndex);

    var correctCount = 0;
    if (_submitted) {
      for (final b in blanks) {
        if (_selectedAnswers[b.index] == b.correctAnswer) correctCount++;
      }
    }
    final pct = blanks.isEmpty ? 0 : ((correctCount / blanks.length) * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.passage.title),
        actions: [
          if (_submitted)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: SpeakButton(
                text: widget.passage.completedEnglishText,
                iconSize: 22,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CefrBadge(level: widget.passage.cefrLevel),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.passage.subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Connected passage card with interactive inline blank chips
                  Card(
                    elevation: 1,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.article_outlined,
                                size: 18,
                                color: AppTheme.primaryColor,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _submitted
                                    ? 'Đoạn văn hoàn chỉnh'
                                    : 'Chạm vào ô trống (1–${blanks.length}) để chọn đáp án',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildPassageRichText(context),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (!_submitted && activeBlank != null) ...[
                    _buildBlankOptionPicker(context, activeBlank),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: allFilled ? _submitPassage : null,
                      icon: const Icon(Icons.fact_check_outlined),
                      label: Text(
                        allFilled
                            ? 'Kiểm tra toàn đoạn (${blanks.length}/${blanks.length})'
                            : 'Đã điền $filledCount / ${blanks.length} ô trống',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ] else if (_submitted) ...[
                    // Score Summary + Full TTS + Speaking Reflex
                    Card(
                      color:
                          (pct >= 80 ? AppTheme.greenColor : AppTheme.amberColor)
                              .withValues(alpha: 0.1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: pct >= 80
                              ? AppTheme.greenColor
                              : AppTheme.amberColor,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  pct >= 80
                                      ? Icons.emoji_events_rounded
                                      : Icons.auto_stories_rounded,
                                  color: pct >= 80
                                      ? AppTheme.greenColor
                                      : AppTheme.amberColor,
                                  size: 28,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Đạt $correctCount / ${blanks.length} ô trống ($pct%)',
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        pct >= 80
                                            ? 'Rất tốt! Bạn phối hợp ngữ pháp trong ngữ cảnh rất mạch lạc.'
                                            : 'Xem kỹ giải thích từng ô bên dưới rồi làm lại để đạt ≥ 80% nhé.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SpeakButton(
                                  text: widget.passage.completedEnglishText,
                                  iconSize: 22,
                                ),
                              ],
                            ),
                            if (widget.speakingService != null)
                              GrammarSpeakPracticeBar(
                                expectedSentence:
                                    widget.passage.completedEnglishText,
                                speakingService: widget.speakingService,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Vietnamese Translation Card
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Bản dịch tiếng Việt',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.passage.translationVi,
                              style: const TextStyle(fontSize: 14.5, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Detailed per-blank explanations
                    const Text(
                      'Giải thích từng ô trống',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final b in blanks) _buildExplanationTile(context, b),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _resetPassage,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Làm lại đoạn này'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Hoàn thành'),
                          ),
                        ),
                      ],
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

  Widget _buildPassageRichText(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = widget.passage.text;
    final regex = RegExp(r'___(\d+)___');
    final spans = <InlineSpan>[];
    var lastEnd = 0;

    for (final match in regex.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start)));
      }
      final idx = int.tryParse(match.group(1) ?? '') ?? 1;
      final blank = _blankByIndex(idx);
      final chosen = _selectedAnswers[idx];
      final isActive = !_submitted && _activeBlankIndex == idx;

      Color bgColor;
      Color borderColor;
      Color textColor;
      String label;

      if (_submitted && blank != null) {
        final ok = chosen == blank.correctAnswer;
        bgColor = (ok ? AppTheme.greenColor : AppTheme.redColor).withValues(
          alpha: 0.14,
        );
        borderColor = ok ? AppTheme.greenColor : AppTheme.redColor;
        textColor = ok ? AppTheme.greenColor : AppTheme.redColor;
        label = ok
            ? '($idx) ${blank.correctAnswer}'
            : '($idx) ${chosen ?? '—'} → ${blank.correctAnswer}';
      } else {
        bgColor = isActive
            ? AppTheme.primaryColor.withValues(alpha: 0.18)
            : (chosen != null
                  ? AppTheme.primaryColor.withValues(alpha: 0.08)
                  : cs.surfaceContainerHighest);
        borderColor = isActive
            ? AppTheme.primaryColor
            : (chosen != null
                  ? AppTheme.primaryColor.withValues(alpha: 0.5)
                  : cs.outlineVariant);
        textColor = isActive || chosen != null
            ? AppTheme.primaryColor
            : cs.onSurfaceVariant;
        label = chosen != null ? '($idx) $chosen' : '($idx) ____';
      }

      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: GestureDetector(
            onTap: _submitted
                ? null
                : () => setState(() => _activeBlankIndex = idx),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: borderColor,
                  width: isActive ? 2 : 1.2,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
            ),
          ),
        ),
      );

      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd)));
    }

    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: 16,
          height: 1.85,
          color: cs.onSurface,
        ),
        children: spans,
      ),
    );
  }

  Widget _buildBlankOptionPicker(
    BuildContext context,
    GrammarPassageBlank blank,
  ) {
    final cs = Theme.of(context).colorScheme;
    final blanks = widget.passage.blanks;
    final curPos = blanks.indexWhere((b) => b.index == blank.index);
    final chosen = _selectedAnswers[blank.index];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Ô trống (${blank.index})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Ô trước',
                  onPressed: curPos > 0
                      ? () => setState(
                          () => _activeBlankIndex = blanks[curPos - 1].index,
                        )
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Ô tiếp theo',
                  onPressed: curPos + 1 < blanks.length
                      ? () => setState(
                          () => _activeBlankIndex = blanks[curPos + 1].index,
                        )
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final opt in blank.options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _selectOptionForActive(opt),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: opt == chosen
                          ? AppTheme.primaryColor.withValues(alpha: 0.14)
                          : cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: opt == chosen
                            ? AppTheme.primaryColor
                            : cs.outlineVariant,
                        width: opt == chosen ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            opt,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (opt == chosen)
                          const Icon(
                            Icons.check_circle,
                            size: 18,
                            color: AppTheme.primaryColor,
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

  Widget _buildExplanationTile(
    BuildContext context,
    GrammarPassageBlank blank,
  ) {
    final cs = Theme.of(context).colorScheme;
    final chosen = _selectedAnswers[blank.index];
    final ok = chosen == blank.correctAnswer;
    final color = ok ? AppTheme.greenColor : AppTheme.redColor;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                    Icon(
                      ok ? Icons.check_circle : Icons.cancel_outlined,
                      size: 18,
                      color: color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Ô (${blank.index}): ${blank.correctAnswer}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ],
                ),
                if (blank.grammarFocus.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      blank.grammarFocus,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
              ],
            ),
            if (!ok && chosen != null) ...[
              const SizedBox(height: 4),
              Text(
                'Bạn chọn: $chosen',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.redColor,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              blank.explanation,
              style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
