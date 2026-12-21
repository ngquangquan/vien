import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_formula_sheet.dart';
import 'grammar_practice_screen.dart';
import 'grammar_visual_widgets.dart';

/// Interactive step-by-step teaching walkthrough for a [GrammarLesson].
/// Teaches concepts in bite-sized slides (with formulas, signal words,
/// conjugation table, and TTS examples), followed by a guided mini check-in
/// before unlocking full practice.
class GrammarGuidedLessonScreen extends StatefulWidget {
  final GrammarLesson lesson;
  final GrammarRepository grammarRepo;
  final SpeakingService? speakingService;

  const GrammarGuidedLessonScreen({
    super.key,
    required this.lesson,
    required this.grammarRepo,
    this.speakingService,
  });

  @override
  State<GrammarGuidedLessonScreen> createState() =>
      _GrammarGuidedLessonScreenState();
}

class _GrammarGuidedLessonScreenState extends State<GrammarGuidedLessonScreen> {
  late final List<GrammarTeachingStep> _steps;
  late final List<GrammarExercise> _checkInExercises;
  int _stepIndex = 0;
  bool _completed = false;

  // Mini check-in state (supports fill_blank & conjugation warm-up)
  int _checkIdx = 0;
  String? _selectedOption;
  final TextEditingController _conjController = TextEditingController();
  bool _checkChecked = false;
  bool _checkCorrect = false;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    _steps = widget.lesson.effectiveTeachingSteps;
    _checkInExercises = _pickWarmupExercises(widget.lesson.exercises);
  }

  @override
  void dispose() {
    _conjController.dispose();
    super.dispose();
  }

  List<GrammarExercise> _pickWarmupExercises(List<GrammarExercise> all) {
    final picked = <GrammarExercise>[];
    final fill = all.where((e) => e.type == GrammarExerciseType.fillBlank);
    final conj = all.where((e) => e.type == GrammarExerciseType.conjugation);
    if (fill.isNotEmpty) picked.add(fill.first);
    if (conj.isNotEmpty) {
      picked.add(conj.first);
    } else if (fill.length > 1) {
      picked.add(fill.elementAt(1));
    }
    return picked;
  }

  int get _totalPages => _steps.length + (_checkInExercises.isEmpty ? 0 : 1);

  bool get _isOnCheckIn =>
      _checkInExercises.isNotEmpty && _stepIndex >= _steps.length;

  GrammarExercise get _activeCheck => _checkInExercises[_checkIdx];

  void _resetCheckState() {
    _selectedOption = null;
    _conjController.clear();
    _checkChecked = false;
    _checkCorrect = false;
    _showHint = false;
  }

  void _verifyCheckIn() {
    final ex = _activeCheck;
    bool ok = false;
    if (ex.type == GrammarExerciseType.conjugation) {
      ok = ex.isConjugationAnswerCorrect(_conjController.text);
    } else {
      ok = _selectedOption == ex.correctAnswer;
    }
    setState(() {
      _checkChecked = true;
      _checkCorrect = ok;
      if (!ok) _showHint = true;
    });
  }

  Future<void> _finishLesson() async {
    await widget.grammarRepo.markLessonCompleted(widget.lesson.id);
    if (!mounted) return;
    setState(() => _completed = true);
  }

  Future<void> _advanceFromCheckIn() async {
    if (!_checkCorrect) {
      // Require learner to fix the answer right here so teaching actually sticks!
      setState(() {
        _checkChecked = false;
        _selectedOption = null;
        _conjController.clear();
        _showHint = true;
      });
      return;
    }
    if (_checkIdx + 1 < _checkInExercises.length) {
      setState(() {
        _checkIdx++;
        _resetCheckState();
      });
      return;
    }
    await _finishLesson();
  }

  Future<void> _nextTeachingStep() async {
    if (_stepIndex + 1 < _totalPages) {
      setState(() {
        _stepIndex++;
        _resetCheckState();
      });
    } else {
      await _finishLesson();
    }
  }

  void _previousStep() {
    if (_stepIndex > 0) {
      setState(() {
        _stepIndex--;
        _checkIdx = 0;
        _resetCheckState();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (_completed) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hoàn thành bài giảng')),
        body: SafeArea(
          child: ResponsiveContainer(
            maxWidth: 540,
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
                        color: AppTheme.greenColor.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.school_rounded,
                        size: 56,
                        color: AppTheme.greenColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Bạn đã nắm xong lý thuyết!',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.lesson.title,
                      style: TextStyle(
                        fontSize: 15,
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Hãy làm ngay bài tập củng cố để ghi nhớ sâu và kích hoạt lịch ôn thông minh FSRS.',
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => GrammarPracticeScreen(
                                lesson: widget.lesson,
                                grammarRepo: widget.grammarRepo,
                                speakingService: widget.speakingService,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.edit_note_rounded),
                        label: const Text(
                          'Làm bài tập củng cố ngay',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Quay lại bài học'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final progressValue = _totalPages == 0
        ? 1.0
        : (_stepIndex + 1) / _totalPages;

    return Scaffold(
      appBar: AppBar(
        title: Text('Học bài (${_stepIndex + 1}/$_totalPages)'),
        actions: [
          TextButton.icon(
            onPressed: () => showGrammarFormulaSheet(context, widget.lesson),
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('Tóm tắt'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: progressValue),
        ),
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
                      CefrBadge(level: widget.lesson.cefrLevel),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.lesson.title,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_isOnCheckIn)
                    _buildCheckInCard(context)
                  else
                    _buildTeachingStepCard(context, _steps[_stepIndex]),
                  const SizedBox(height: 20),
                  if (!_isOnCheckIn)
                    Row(
                      children: [
                        if (_stepIndex > 0) ...[
                          OutlinedButton.icon(
                            onPressed: _previousStep,
                            icon: const Icon(Icons.arrow_back_rounded),
                            label: const Text('Trước'),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: _nextTeachingStep,
                            icon: Icon(
                              _stepIndex + 1 >= _totalPages
                                  ? Icons.check_circle_outline
                                  : Icons.arrow_forward_rounded,
                            ),
                            label: Text(
                              _stepIndex == _steps.length - 1 &&
                                      _checkInExercises.isNotEmpty
                                  ? 'Kiểm tra hiểu bài nhanh'
                                  : (_stepIndex + 1 >= _totalPages
                                        ? 'Hoàn thành bài giảng'
                                        : 'Hiểu rồi, bước tiếp theo'),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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

  Widget _buildTeachingStepCard(BuildContext context, GrammarTeachingStep step) {
    final cs = Theme.of(context).colorScheme;
    final showConjugationHere =
        _stepIndex == 1 && widget.lesson.conjugationTable.isNotEmpty;
    final showSignalWordsHere =
        _stepIndex == 0 && widget.lesson.signalWords.isNotEmpty;

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              step.title,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              step.body,
              style: const TextStyle(fontSize: 15.5, height: 1.55),
            ),
            if (step.highlight != null && step.highlight!.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  step.highlight!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                  ),
                ),
              ),
            ],
            if (showSignalWordsHere) ...[
              if (widget.lesson.timelineKey != null &&
                  widget.lesson.timelineKey!.isNotEmpty) ...[
                const SizedBox(height: 14),
                TenseTimelineWidget(timelineKey: widget.lesson.timelineKey!),
              ],
              const SizedBox(height: 16),
              const Text(
                'Dấu hiệu nhận biết cần nhớ:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final sw in widget.lesson.signalWords)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.amberColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        sw,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (showConjugationHere) ...[
              const SizedBox(height: 16),
              const Text(
                'Bảng chia chi tiết:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              GrammarConjugationTableWidget(
                rows: widget.lesson.conjugationTable,
              ),
            ],
            if (step.exampleEn != null && step.exampleEn!.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ví dụ minh họa',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            step.exampleEn!,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (step.exampleVi != null &&
                              step.exampleVi!.trim().isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              step.exampleVi!,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SpeakButton(text: step.exampleEn!, iconSize: 22),
                  ],
                ),
              ),
              if (_stepIndex == 2 &&
                  widget.lesson.examples.isNotEmpty &&
                  widget.lesson.examples.first.breakdown.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Phân tích cấu trúc câu:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                SentenceBreakdownWidget(
                  tokens: widget.lesson.examples.first.breakdown,
                ),
              ],
            ],
            if (step.tip != null && step.tip!.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: AppTheme.amberColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      step.tip!,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: cs.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCheckInCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ex = _activeCheck;
    final canSubmit = ex.type == GrammarExerciseType.conjugation
        ? _conjController.text.trim().isNotEmpty
        : _selectedOption != null;

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(20),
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
                    color: AppTheme.greenColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Kiểm tra hiểu bài (${_checkIdx + 1}/${_checkInExercises.length})',
                    style: const TextStyle(
                      color: AppTheme.greenColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() => _showHint = true),
                  icon: const Icon(Icons.lightbulb_outline, size: 17),
                  label: const Text('Gợi ý'),
                ),
              ],
            ),
            if (widget.lesson.formulas.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Công thức gợi nhớ: ${widget.lesson.formulas.first}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              ex.prompt,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                ex.sentence ?? '',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_showHint) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.amberColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.amberColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb,
                      size: 18,
                      color: AppTheme.amberColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ex.buildRuleHint(widget.lesson),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (ex.type == GrammarExerciseType.conjugation) ...[
              if (ex.baseVerb != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Động từ gốc cần chia: (${ex.baseVerb})',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              TextField(
                controller: _conjController,
                enabled: !_checkChecked,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (canSubmit && !_checkChecked) _verifyCheckIn();
                },
                decoration: const InputDecoration(
                  hintText: 'Nhập dạng chia đúng của động từ...',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
              ),
            ] else ...[
              for (final opt in ex.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _checkChecked
                        ? null
                        : () => setState(() => _selectedOption = opt),
                    child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: _checkChecked
                            ? (opt == ex.correctAnswer
                                  ? AppTheme.greenColor.withValues(alpha: 0.14)
                                  : (opt == _selectedOption
                                        ? AppTheme.redColor.withValues(
                                            alpha: 0.14,
                                          )
                                        : cs.surfaceContainer))
                            : (opt == _selectedOption
                                  ? AppTheme.primaryColor.withValues(
                                      alpha: 0.14,
                                    )
                                  : cs.surfaceContainer),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _checkChecked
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
            const SizedBox(height: 14),
            if (!_checkChecked)
              ElevatedButton(
                onPressed: canSubmit ? _verifyCheckIn : null,
                child: const Text('Kiểm tra hiểu bài'),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      (_checkCorrect ? AppTheme.greenColor : AppTheme.redColor)
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _checkCorrect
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
                          _checkCorrect
                              ? Icons.check_circle
                              : Icons.error_outline,
                          color: _checkCorrect
                              ? AppTheme.greenColor
                              : AppTheme.redColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _checkCorrect
                                ? 'Tuyệt vời! Bạn đã hiểu đúng quy tắc.'
                                : 'Chưa đúng — xem giải thích rồi thử chọn lại nhé!',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _checkCorrect
                                  ? AppTheme.greenColor
                                  : AppTheme.redColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(ex.explanation, style: const TextStyle(fontSize: 13.5)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _advanceFromCheckIn,
                icon: Icon(
                  _checkCorrect ? Icons.arrow_forward_rounded : Icons.refresh,
                ),
                label: Text(
                  _checkCorrect
                      ? (_checkIdx + 1 >= _checkInExercises.length
                            ? 'Hoàn thành bài giảng'
                            : 'Câu kiểm tra tiếp theo')
                      : 'Thử sửa lại câu này',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
