import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../review/domain/cloze_helper.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_formula_sheet.dart';
import 'grammar_guided_lesson_screen.dart';

/// Picks up to [sessionSize] exercises while prioritizing previously missed
/// exercises ([priorityIds]) and guaranteeing at least one exercise from each
/// available [GrammarExerciseType] in [all] whenever [sessionSize] allows.
List<GrammarExercise> pickSessionExercises(
  List<GrammarExercise> all, {
  int sessionSize = 5,
  Random? random,
  Set<String> priorityIds = const {},
}) {
  if (all.length <= sessionSize) {
    return List<GrammarExercise>.from(all)..shuffle(random);
  }

  final rng = random ?? Random();
  final picked = <GrammarExercise>[];
  final pickedIds = <String>{};

  // 1. Guarantee coverage of each available exercise type, preferring priority
  //    (previously missed) exercises within each type first.
  for (final type in GrammarExerciseType.values) {
    if (picked.length >= sessionSize) break;
    final ofType = all.where((e) => e.type == type).toList();
    if (ofType.isEmpty) continue;
    final priorityOfType = ofType
        .where((e) => priorityIds.contains(e.id))
        .toList();
    final pool = priorityOfType.isNotEmpty ? priorityOfType : ofType;
    final chosen = pool[rng.nextInt(pool.length)];
    if (pickedIds.add(chosen.id)) {
      picked.add(chosen);
    }
  }

  // 2. Add remaining priority (previously missed) exercises next.
  final remainingPriority = all
      .where((e) => priorityIds.contains(e.id) && !pickedIds.contains(e.id))
      .toList()
    ..shuffle(rng);
  for (final ex in remainingPriority) {
    if (picked.length >= sessionSize) break;
    if (pickedIds.add(ex.id)) {
      picked.add(ex);
    }
  }

  // 3. Fill remaining slots randomly.
  final remaining = all.where((e) => !pickedIds.contains(e.id)).toList()
    ..shuffle(rng);
  for (final ex in remaining) {
    if (picked.length >= sessionSize) break;
    picked.add(ex);
  }

  picked.shuffle(rng);
  return picked;
}

class _PracticeItem {
  final GrammarLesson lesson;
  final GrammarExercise exercise;

  const _PracticeItem({required this.lesson, required this.exercise});
}

class GrammarPracticeScreen extends StatefulWidget {
  final GrammarLesson? lesson;
  final GrammarRepository grammarRepo;

  /// Optional list of specific exercise IDs to drill (e.g. missed exercises
  /// inside a single lesson).
  final List<String>? onlyExerciseIds;

  /// Optional priority exercise IDs (e.g. previously missed or from notification).
  final List<String> priorityExerciseIds;

  /// Optional cross-lesson mistake entries for global "Ôn câu hay sai" mode.
  final List<GrammarMistakeEntry>? mistakeEntries;

  const GrammarPracticeScreen({
    super.key,
    required GrammarLesson this.lesson,
    required this.grammarRepo,
    this.onlyExerciseIds,
    this.priorityExerciseIds = const [],
  }) : mistakeEntries = null;

  const GrammarPracticeScreen.mistakes({
    super.key,
    required List<GrammarMistakeEntry> entries,
    required this.grammarRepo,
  }) : lesson = null,
       onlyExerciseIds = null,
       priorityExerciseIds = const [],
       mistakeEntries = entries;

  bool get isGlobalMistakeMode => mistakeEntries != null;

  @override
  State<GrammarPracticeScreen> createState() => _GrammarPracticeScreenState();
}

class _GrammarPracticeScreenState extends State<GrammarPracticeScreen> {
  final Random _rng = Random();
  late List<_PracticeItem> _queue;
  final List<_PracticeItem> _retryQueue = [];

  int _index = 0;
  int _roundOneTotal = 0;
  int _firstTryCorrectCount = 0;
  int _hintsUsedCount = 0;
  final Set<String> _wrongExerciseIds = {};
  final Set<String> _clearedExerciseIds = {};
  final Set<String> _hintedExerciseIds = {};

  bool _isRetryRound = false;
  bool _checked = false;
  bool _isCorrect = false;
  bool _isFinished = false;
  GrammarLessonProgress? _savedProgress;

  // Hint state per exercise
  int _hintLevel = 0;
  Set<String> _eliminatedOptions = {};
  Set<int> _eliminatedSegments = {};

  // word_order state
  List<String> _availableWords = [];
  List<String> _placedWords = [];

  // fill_blank state
  String? _selectedOption;

  // error_spot state
  int? _selectedSegmentIndex;

  // conjugation state
  final TextEditingController _conjugationController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _startNewSession();
  }

  @override
  void dispose() {
    _conjugationController.dispose();
    super.dispose();
  }

  void _startNewSession() {
    _retryQueue.clear();
    _wrongExerciseIds.clear();
    _clearedExerciseIds.clear();
    _hintedExerciseIds.clear();
    _index = 0;
    _firstTryCorrectCount = 0;
    _hintsUsedCount = 0;
    _isRetryRound = false;
    _isFinished = false;
    _savedProgress = null;

    if (widget.isGlobalMistakeMode) {
      final entries = List<GrammarMistakeEntry>.from(widget.mistakeEntries!)
        ..shuffle(_rng);
      _queue = [
        for (final e in entries.take(10))
          _PracticeItem(lesson: e.lesson, exercise: e.exercise),
      ];
    } else {
      final lesson = widget.lesson!;
      List<GrammarExercise> chosen;
      if (widget.onlyExerciseIds != null &&
          widget.onlyExerciseIds!.isNotEmpty) {
        final allowed = widget.onlyExerciseIds!.toSet();
        chosen = lesson.exercises
            .where((e) => allowed.contains(e.id))
            .toList()
          ..shuffle(_rng);
        if (chosen.isEmpty) {
          chosen = pickSessionExercises(
            lesson.exercises,
            priorityIds: widget.priorityExerciseIds.toSet(),
            random: _rng,
          );
        }
      } else {
        chosen = pickSessionExercises(
          lesson.exercises,
          priorityIds: widget.priorityExerciseIds.toSet(),
          random: _rng,
        );
      }
      _queue = [
        for (final ex in chosen) _PracticeItem(lesson: lesson, exercise: ex),
      ];
    }

    _roundOneTotal = _queue.length;
    if (_queue.isNotEmpty) {
      _prepareExercise();
    } else {
      _isFinished = true;
    }
  }

  _PracticeItem get _currentItem => _queue[_index];
  GrammarExercise get _current => _currentItem.exercise;
  GrammarLesson get _currentLesson => _currentItem.lesson;

  void _prepareExercise({bool autoShowHint = false}) {
    _checked = false;
    _isCorrect = false;
    _selectedOption = null;
    _selectedSegmentIndex = null;
    _placedWords = [];
    _conjugationController.clear();
    _hintLevel = autoShowHint ? 1 : 0;
    _eliminatedOptions = {};
    _eliminatedSegments = {};

    if (_current.type == GrammarExerciseType.wordOrder) {
      _availableWords = List<String>.from(_current.words)..shuffle(_rng);
      if (_availableWords.length >= 3 &&
          _availableWords.join(' ') == _current.words.join(' ')) {
        final first = _availableWords.removeAt(0);
        _availableWords.add(first);
      }
    } else {
      _availableWords = [];
    }
  }

  void _useHint() {
    if (_checked) return;
    setState(() {
      if (_hintedExerciseIds.add(_current.id)) {
        _hintsUsedCount++;
      }
      if (_hintLevel == 0) {
        _hintLevel = 1;
        // 50/50 elimination for fillBlank
        if (_current.type == GrammarExerciseType.fillBlank &&
            _current.options.length >= 3) {
          final wrongs = _current.options
              .where((o) => o != _current.correctAnswer)
              .toList()
            ..shuffle(_rng);
          final toEliminate = wrongs.take(wrongs.length ~/ 2 + 1).take(2);
          _eliminatedOptions = toEliminate.toSet();
          if (_eliminatedOptions.contains(_selectedOption)) {
            _selectedOption = null;
          }
        }
        // Narrow down segments for errorSpot
        if (_current.type == GrammarExerciseType.errorSpot &&
            _current.segments.length >= 4 &&
            _current.errorIndex != null) {
          final safeIndices = [
            for (var i = 0; i < _current.segments.length; i++)
              if (i != _current.errorIndex) i,
          ]..shuffle(_rng);
          _eliminatedSegments = safeIndices.take(1).toSet();
          if (_eliminatedSegments.contains(_selectedSegmentIndex)) {
            _selectedSegmentIndex = null;
          }
        }
      } else if (_hintLevel == 1) {
        _hintLevel = 2;
        // Level 2 for wordOrder: auto-place the next expected word!
        if (_current.type == GrammarExerciseType.wordOrder) {
          final expected = _current.words;
          // Find first index where _placedWords diverges or ends
          var matchCount = 0;
          while (matchCount < _placedWords.length &&
              matchCount < expected.length &&
              _placedWords[matchCount] == expected[matchCount]) {
            matchCount++;
          }
          // Return divergent placed words back to available pool
          while (_placedWords.length > matchCount) {
            _availableWords.add(_placedWords.removeLast());
          }
          if (matchCount < expected.length) {
            final nextWord = expected[matchCount];
            final availIdx = _availableWords.indexOf(nextWord);
            if (availIdx != -1) {
              _placedWords.add(_availableWords.removeAt(availIdx));
            }
          }
        }
      }
    });
  }

  String _userAnswerDisplay() {
    switch (_current.type) {
      case GrammarExerciseType.wordOrder:
        return _placedWords.join(' ');
      case GrammarExerciseType.fillBlank:
        return _selectedOption ?? '';
      case GrammarExerciseType.conjugation:
        return _conjugationController.text.trim();
      case GrammarExerciseType.errorSpot:
        final idx = _selectedSegmentIndex;
        if (idx != null && idx >= 0 && idx < _current.segments.length) {
          return _current.segments[idx];
        }
        return '';
    }
  }

  void _checkAnswer() {
    if (_checked || !_canSubmit) return;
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
      case GrammarExerciseType.conjugation:
        ok = _current.isConjugationAnswerCorrect(_conjugationController.text);
    }

    setState(() {
      _checked = true;
      _isCorrect = ok;
      if (!_isRetryRound) {
        if (ok) {
          _firstTryCorrectCount++;
          if (!_hintedExerciseIds.contains(_current.id)) {
            _clearedExerciseIds.add(_current.id);
          }
        } else {
          _wrongExerciseIds.add(_current.id);
          _retryQueue.add(_currentItem);
        }
      } else if (!ok) {
        // Still wrong during retry round → must retry again until correct!
        _retryQueue.add(_currentItem);
      }
    });
  }

  Future<void> _next() async {
    if (_index + 1 < _queue.length) {
      setState(() {
        _index++;
        _prepareExercise(autoShowHint: _isRetryRound);
      });
      return;
    }

    // If there are missed questions waiting to be fixed, enter / continue retry round!
    if (_retryQueue.isNotEmpty) {
      final nextBatch = List<_PracticeItem>.from(_retryQueue);
      _retryQueue.clear();
      setState(() {
        _isRetryRound = true;
        _queue = nextBatch;
        _index = 0;
        _prepareExercise(autoShowHint: true);
      });
      return;
    }

    // Persist outcomes
    if (widget.isGlobalMistakeMode) {
      final processed = <String>{};
      for (final entry in widget.mistakeEntries!) {
        final exId = entry.exercise.id;
        if (!processed.add(exId)) continue;
        final wasWrong = _wrongExerciseIds.contains(exId);
        final wasCleared = _clearedExerciseIds.contains(exId);
        if (wasWrong || wasCleared) {
          await widget.grammarRepo.recordSingleExerciseOutcome(
            lessonId: entry.lesson.id,
            exerciseId: exId,
            isCorrect: wasCleared && !wasWrong,
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _isFinished = true;
      });
      return;
    }

    final prog = await widget.grammarRepo.submitPracticeResult(
      lessonId: widget.lesson!.id,
      correctCount: _firstTryCorrectCount,
      totalCount: _roundOneTotal,
      wrongExerciseIds: _wrongExerciseIds.toList(),
      clearedExerciseIds: _clearedExerciseIds.toList(),
      hintsUsed: _hintsUsedCount,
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
      case GrammarExerciseType.conjugation:
        return _conjugationController.text.trim().isNotEmpty;
    }
  }

  String _exerciseTypeBadge(GrammarExerciseType type) {
    return switch (type) {
      GrammarExerciseType.wordOrder => 'Sắp xếp câu',
      GrammarExerciseType.fillBlank => 'Điền chỗ trống',
      GrammarExerciseType.errorSpot => 'Tìm lỗi sai',
      GrammarExerciseType.conjugation => 'Chia động từ',
    };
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
          Builder(
            builder: (context) {
              final eliminated = !_checked && _eliminatedOptions.contains(opt);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Opacity(
                  opacity: eliminated ? 0.38 : 1.0,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: (_checked || eliminated)
                        ? null
                        : () => setState(() => _selectedOption = opt),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _checked
                            ? (opt == _current.correctAnswer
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
                          color: _checked
                              ? (opt == _current.correctAnswer
                                    ? AppTheme.greenColor
                                    : (opt == _selectedOption
                                          ? AppTheme.redColor
                                          : cs.outlineVariant))
                              : (opt == _selectedOption
                                    ? AppTheme.primaryColor
                                    : cs.outlineVariant),
                          width:
                              opt == _selectedOption ||
                                  (_checked && opt == _current.correctAnswer)
                              ? 2
                              : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              opt,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                decoration: eliminated
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (eliminated)
                            const Text(
                              'Đã loại',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildConjugationBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final typed = _conjugationController.text.trim();
    final previewSentence = (_current.sentence ?? '').replaceAll(
      RegExp(r'_{2,}'),
      typed.isEmpty ? '_____' : '[ $typed ]',
    );
    final maskedHint = _current.buildMaskedConjugationHint();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  previewSentence,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
                if (_current.baseVerb != null &&
                    _current.baseVerb!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Động từ gốc: (${_current.baseVerb})',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _conjugationController,
          enabled: !_checked,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (_canSubmit && !_checked) _checkAnswer();
          },
          decoration: InputDecoration(
            hintText: 'Nhập dạng chia đúng của động từ...',
            prefixIcon: const Icon(Icons.edit_outlined),
            helperText: (_hintLevel >= 1 && maskedHint != null)
                ? 'Khung chữ cái: $maskedHint'
                : 'Hỗ trợ cả dạng đầy đủ hoặc viết tắt (vd: doesn\'t / does not)',
            helperStyle: TextStyle(
              color: _hintLevel >= 1
                  ? AppTheme.amberColor
                  : cs.onSurfaceVariant,
              fontWeight: _hintLevel >= 1
                  ? FontWeight.bold
                  : FontWeight.normal,
            ),
          ),
        ),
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
              Builder(
                builder: (context) {
                  final eliminated =
                      !_checked && _eliminatedSegments.contains(i);
                  return Opacity(
                    opacity: eliminated ? 0.38 : 1.0,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: (_checked || eliminated)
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
                                    ? AppTheme.greenColor.withValues(
                                        alpha: 0.14,
                                      )
                                    : (i == _selectedSegmentIndex
                                          ? AppTheme.redColor.withValues(
                                              alpha: 0.14,
                                            )
                                          : cs.surfaceContainer))
                              : (i == _selectedSegmentIndex
                                    ? AppTheme.primaryColor.withValues(
                                        alpha: 0.14,
                                      )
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
                          style: TextStyle(
                            fontSize: 16,
                            decoration: eliminated
                                ? TextDecoration.none
                                : TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  );
                },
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

  Widget _buildFinishScreen(BuildContext context) {
    final total = _roundOneTotal;
    final pct = total == 0
        ? 100
        : ((_firstTryCorrectCount / total) * 100).round();
    final passed = pct >= 80;
    final failed = pct < 60;
    final intervalDays = _savedProgress?.intervalDays ?? 1.0;
    final scheduleLabel = intervalDays < 1.0
        ? 'Cần ôn lại sau 6 giờ (đã lưu câu sai để củng cố)'
        : 'Lịch ôn FSRS tiếp theo: sau ${intervalDays.round()} ngày';

    final Color verdictColor = failed
        ? AppTheme.redColor
        : (passed ? AppTheme.greenColor : AppTheme.amberColor);
    final String verdictTitle = failed
        ? 'Chưa đạt — Cần xem lại lý thuyết!'
        : (passed
              ? 'Đạt yêu cầu! Nắm bài rất tốt'
              : 'Cần củng cố thêm (Mục tiêu ≥ 80%)');

    return Scaffold(
      appBar: AppBar(title: const Text('Kết quả luyện tập')),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 540,
          expand: true,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: verdictColor.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      failed
                          ? Icons.warning_amber_rounded
                          : (passed
                                ? Icons.emoji_events_outlined
                                : Icons.school_outlined),
                      size: 64,
                      color: verdictColor,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    verdictTitle,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: verdictColor,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đúng ngay lần đầu: $_firstTryCorrectCount / $total câu ($pct%)',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_wrongExerciseIds.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Đã sửa thành công ${_wrongExerciseIds.length} câu sai ở cuối buổi (vẫn lưu để ôn lại lần tới).',
                      style: const TextStyle(fontSize: 13.5, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_hintsUsedCount > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.isGlobalMistakeMode
                          ? 'Số câu có dùng gợi ý: $_hintsUsedCount (giữ lại để bạn tự làm lại không cần gợi ý).'
                          : 'Số câu có dùng gợi ý: $_hintsUsedCount',
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (!widget.isGlobalMistakeMode) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: verdictColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        scheduleLabel,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: verdictColor,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      if (failed && widget.lesson != null)
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => GrammarGuidedLessonScreen(
                                  lesson: widget.lesson!,
                                  grammarRepo: widget.grammarRepo,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.menu_book_rounded),
                          label: const Text('Học lại bài giảng'),
                        ),
                      if (!widget.isGlobalMistakeMode &&
                          widget.lesson != null &&
                          widget.lesson!.exercises.length > total)
                        ElevatedButton.icon(
                          onPressed: () => setState(_startNewSession),
                          icon: const Icon(Icons.shuffle),
                          label: Text(
                            passed ? 'Luyện tiếp $total câu khác' : 'Luyện lại ngay',
                          ),
                        ),
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context, true),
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

  @override
  Widget build(BuildContext context) {
    if (_isFinished) {
      return _buildFinishScreen(context);
    }

    final total = _queue.length;
    final spokenRef = _current.spokenReference;
    final cs = Theme.of(context).colorScheme;
    final canUpgradeHint =
        _hintLevel == 0 ||
        (_hintLevel == 1 && _current.type == GrammarExerciseType.wordOrder);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isRetryRound
              ? 'Sửa lại câu sai (${_index + 1}/$total)'
              : (widget.isGlobalMistakeMode
                    ? 'Ôn câu hay sai (${_index + 1}/$total)'
                    : '${_currentLesson.title} (${_index + 1}/$total)'),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => showGrammarFormulaSheet(context, _currentLesson),
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('Công thức'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_index + 1) / total,
            color: _isRetryRound ? AppTheme.amberColor : null,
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
                  if (_isRetryRound) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.amberColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.amberColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.replay_rounded,
                            size: 18,
                            color: AppTheme.amberColor,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Vòng sửa lỗi: Hãy trả lời đúng câu bạn vừa làm sai để ghi nhớ quy tắc.',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _exerciseTypeBadge(_current.type),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (widget.isGlobalMistakeMode) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _currentLesson.title,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ] else
                        const Spacer(),
                      if (!_checked)
                        TextButton.icon(
                          onPressed: canUpgradeHint ? _useHint : null,
                          icon: const Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _hintLevel == 0
                                ? 'Gợi ý'
                                : (_current.type ==
                                          GrammarExerciseType.wordOrder
                                      ? 'Gợi ý thêm từ'
                                      : 'Đã hiện gợi ý'),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _current.prompt,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (_hintLevel >= 1 && !_checked) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.amberColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.amberColor.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.lightbulb_rounded,
                            size: 18,
                            color: AppTheme.amberColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _current.buildRuleHint(_currentLesson),
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
                    GrammarExerciseType.conjugation => _buildConjugationBody(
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
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _isCorrect
                                      ? (_isRetryRound
                                            ? 'Đã sửa đúng!'
                                            : 'Chính xác!')
                                      : 'Chưa chính xác!',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _isCorrect
                                        ? AppTheme.greenColor
                                        : AppTheme.redColor,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              if (spokenRef != null)
                                SpeakButton(text: spokenRef, iconSize: 20),
                            ],
                          ),
                          if (!_isCorrect) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Bạn trả lời: ${_userAnswerDisplay()}',
                              style: const TextStyle(
                                color: AppTheme.redColor,
                                decoration: TextDecoration.lineThrough,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Đáp án đúng: ${_current.canonicalAnswer}',
                              style: const TextStyle(
                                color: AppTheme.greenColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                          ],
                          if (spokenRef != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              spokenRef,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            _current.explanation,
                            style: const TextStyle(height: 1.4),
                          ),
                          if (!_isCorrect) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.replay_rounded,
                                  size: 15,
                                  color: AppTheme.redColor,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Câu này sẽ xuất hiện lại để bạn sửa đúng trước khi kết thúc.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.redColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => showGrammarFormulaSheet(
                                  context,
                                  _currentLesson,
                                ),
                                icon: const Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                ),
                                label: const Text('Xem lại công thức bài này'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: _next,
                      child: Text(
                        _index + 1 < total
                            ? 'Câu tiếp theo'
                            : (_retryQueue.isNotEmpty
                                  ? 'Sửa lại ${_retryQueue.length} câu vừa sai'
                                  : 'Xem kết quả'),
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
}
