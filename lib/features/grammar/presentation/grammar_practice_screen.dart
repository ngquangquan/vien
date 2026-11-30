import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../review/domain/cloze_helper.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';

/// Picks up to [sessionSize] random exercises while guaranteeing at least one
/// exercise from each available [GrammarExerciseType] in [all].
List<GrammarExercise> pickSessionExercises(
  List<GrammarExercise> all, {
  int sessionSize = 5,
  Random? random,
}) {
  if (all.length <= sessionSize) {
    return List<GrammarExercise>.from(all)..shuffle(random);
  }

  final rng = random ?? Random();
  final picked = <GrammarExercise>[];
  final pickedIds = <String>{};

  for (final type in GrammarExerciseType.values) {
    final ofType = all.where((e) => e.type == type).toList();
    if (ofType.isEmpty) continue;
    final chosen = ofType[rng.nextInt(ofType.length)];
    if (pickedIds.add(chosen.id)) {
      picked.add(chosen);
    }
  }

  final remaining = all.where((e) => !pickedIds.contains(e.id)).toList()
    ..shuffle(rng);
  for (final ex in remaining) {
    if (picked.length >= sessionSize) break;
    picked.add(ex);
  }

  picked.shuffle(rng);
  return picked;
}

class GrammarPracticeScreen extends StatefulWidget {
  final GrammarLesson lesson;
  final GrammarRepository grammarRepo;

  const GrammarPracticeScreen({
    super.key,
    required this.lesson,
    required this.grammarRepo,
  });

  @override
  State<GrammarPracticeScreen> createState() => _GrammarPracticeScreenState();
}

class _GrammarPracticeScreenState extends State<GrammarPracticeScreen> {
  late List<GrammarExercise> _sessionExercises;
  int _index = 0;
  int _correctCount = 0;
  bool _checked = false;
  bool _isCorrect = false;
  bool _isFinished = false;
  GrammarLessonProgress? _savedProgress;

  // word_order state
  List<String> _availableWords = [];
  List<String> _placedWords = [];

  // fill_blank state
  String? _selectedOption;

  // error_spot state
  int? _selectedSegmentIndex;

  @override
  void initState() {
    super.initState();
    _startNewSession();
  }

  void _startNewSession() {
    _sessionExercises = pickSessionExercises(widget.lesson.exercises);
    _index = 0;
    _correctCount = 0;
    _isFinished = false;
    _savedProgress = null;
    _prepareExercise();
  }

  GrammarExercise get _current => _sessionExercises[_index];

  void _prepareExercise() {
    _checked = false;
    _isCorrect = false;
    _selectedOption = null;
    _selectedSegmentIndex = null;
    _placedWords = [];
    if (_current.type == GrammarExerciseType.wordOrder) {
      _availableWords = List<String>.from(_current.words)..shuffle();
      // Avoid trivially starting in exact solved order when >= 3 words
      if (_availableWords.length >= 3 &&
          _availableWords.join(' ') == _current.words.join(' ')) {
        final first = _availableWords.removeAt(0);
        _availableWords.add(first);
      }
    } else {
      _availableWords = [];
    }
  }

  void _checkAnswer() {
    if (_checked) return;
    bool ok = false;
    switch (_current.type) {
      case GrammarExerciseType.wordOrder:
        final built = _placedWords.join(' ');
        final target = _current.correctSentence ?? _current.words.join(' ');
        ok = isTypedAnswerCorrect(built, target);
      case GrammarExerciseType.fillBlank:
        ok = _selectedOption == _current.correctAnswer;
      case GrammarExerciseType.errorSpot:
        ok = _selectedSegmentIndex == _current.errorIndex;
    }

    setState(() {
      _checked = true;
      _isCorrect = ok;
      if (ok) _correctCount++;
    });
  }

  Future<void> _next() async {
    if (_index + 1 < _sessionExercises.length) {
      setState(() {
        _index++;
        _prepareExercise();
      });
      return;
    }

    final prog = await widget.grammarRepo.submitPracticeResult(
      lessonId: widget.lesson.id,
      correctCount: _correctCount,
      totalCount: _sessionExercises.length,
    );
    if (!mounted) return;
    setState(() {
      _isFinished = true;
      _savedProgress = prog;
    });
  }

  bool get _canSubmit {
    switch (_current.type) {
      case GrammarExerciseType.wordOrder:
        return _placedWords.isNotEmpty;
      case GrammarExerciseType.fillBlank:
        return _selectedOption != null;
      case GrammarExerciseType.errorSpot:
        return _selectedSegmentIndex != null;
    }
  }

  Widget _buildWordOrderBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 76),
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
                                  final word = _placedWords.removeAt(i);
                                  _availableWords.add(word);
                                });
                              },
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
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
                          final word = _availableWords.removeAt(i);
                          _placedWords.add(word);
                        });
                      },
              ),
          ],
        ),
        if (!_checked && _placedWords.isNotEmpty) ...[
          const SizedBox(height: 8),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _current.sentence ?? '',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final opt in _current.options) ...[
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
                      ? (opt == _current.correctAnswer
                            ? AppTheme.greenColor.withValues(alpha: 0.14)
                            : (opt == _selectedOption
                                  ? AppTheme.redColor.withValues(alpha: 0.14)
                                  : cs.surfaceContainer))
                      : (opt == _selectedOption
                            ? AppTheme.primaryColor.withValues(alpha: 0.14)
                            : cs.surfaceContainer),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _checked
                        ? (opt == _current.correctAnswer
                              ? AppTheme.greenColor
                              : (opt == _selectedOption
                                    ? AppTheme.redColor
                                    : cs.outlineVariant))
                        : (opt == _selectedOption
                              ? AppTheme.primaryColor
                              : cs.outlineVariant),
                    width: opt == _selectedOption ||
                            (_checked && opt == _current.correctAnswer)
                        ? 2
                        : 1,
                  ),
                ),
                child: Text(
                  opt,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildErrorSpotBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (var i = 0; i < _current.segments.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _checked
                    ? null
                    : () => setState(() => _selectedSegmentIndex = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _checked
                        ? (i == _current.errorIndex
                              ? AppTheme.greenColor.withValues(alpha: 0.14)
                              : (i == _selectedSegmentIndex
                                    ? AppTheme.redColor.withValues(alpha: 0.14)
                                    : cs.surfaceContainer))
                        : (i == _selectedSegmentIndex
                              ? AppTheme.primaryColor.withValues(alpha: 0.14)
                              : cs.surfaceContainer),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _checked
                          ? (i == _current.errorIndex
                                ? AppTheme.greenColor
                                : (i == _selectedSegmentIndex
                                      ? AppTheme.redColor
                                      : cs.outlineVariant))
                          : (i == _selectedSegmentIndex
                                ? AppTheme.primaryColor
                                : cs.outlineVariant),
                      width: i == _selectedSegmentIndex ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    _current.segments[i],
                    style: const TextStyle(
                      fontSize: 16,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_checked && _current.correction != null) ...[
          const SizedBox(height: 12),
          Text(
            'Sửa đúng: ${_current.correction}',
            style: const TextStyle(
              color: AppTheme.greenColor,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isFinished) {
      final total = _sessionExercises.length;
      final pct = total == 0 ? 0 : ((_correctCount / total) * 100).round();
      final days = _savedProgress?.intervalDays.round() ?? 1;

      return Scaffold(
        appBar: AppBar(title: const Text('Hoàn thành bài tập')),
        body: SafeArea(
          child: ResponsiveContainer(
            maxWidth: 520,
            expand: true,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      pct >= 75
                          ? Icons.emoji_events_outlined
                          : Icons.school_outlined,
                      size: 72,
                      color: pct >= 75
                          ? AppTheme.greenColor
                          : AppTheme.amberColor,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Đúng $_correctCount / $total câu ($pct%)',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Lịch ôn SM-2 tiếp theo: sau $days ngày',
                      style: const TextStyle(fontSize: 15, color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        if (widget.lesson.exercises.length > total)
                          ElevatedButton.icon(
                            onPressed: () => setState(_startNewSession),
                            icon: const Icon(Icons.shuffle),
                            label: Text('Luyện tiếp $total câu khác'),
                          ),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Quay lại'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final total = _sessionExercises.length;
    final spokenRef = _current.spokenReference;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.lesson.title} (${_index + 1}/$total)'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: (_index + 1) / total),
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
                  Text(
                    _current.prompt,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  switch (_current.type) {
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
                  const SizedBox(height: 20),
                  if (!_checked)
                    ElevatedButton(
                      onPressed: _canSubmit ? _checkAnswer : null,
                      child: const Text('Kiểm tra'),
                    )
                  else ...[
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
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isCorrect ? 'Chính xác!' : 'Giải thích:',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Spacer(),
                              if (spokenRef != null)
                                SpeakButton(text: spokenRef, iconSize: 20),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (spokenRef != null) ...[
                            Text(
                              spokenRef,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(_current.explanation),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: _next,
                      child: Text(
                        _index + 1 >= total ? 'Xem kết quả' : 'Câu tiếp theo',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
