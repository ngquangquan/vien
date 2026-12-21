import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/quiz_repository.dart';

class _VocabPlacementRecord {
  final QuizQuestionDetail detail;
  final bool isCorrect;

  const _VocabPlacementRecord({required this.detail, required this.isCorrect});
}

/// 15-question CEFR Vocabulary Placement Test (3 questions per level A1–C1)
/// that diagnoses vocabulary level and updates `preferredCefr` in one tap
/// without modifying `preferredGrammarCefr`.
class VocabPlacementScreen extends StatefulWidget {
  final QuizRepository quizRepo;
  final SettingsRepository? settingsRepo;

  const VocabPlacementScreen({
    super.key,
    required this.quizRepo,
    this.settingsRepo,
  });

  @override
  State<VocabPlacementScreen> createState() => _VocabPlacementScreenState();
}

class _VocabPlacementScreenState extends State<VocabPlacementScreen> {
  static const List<String> _cefrOrder = ['A1', 'A2', 'B1', 'B2', 'C1'];

  List<QuizQuestionDetail> _questions = [];
  final List<_VocabPlacementRecord> _records = [];
  bool _isLoading = true;
  int _index = 0;
  String? _selectedOptionId;
  bool _checked = false;
  bool _isCorrect = false;
  bool _finished = false;
  bool _appliedLevel = false;

  @override
  void initState() {
    super.initState();
    _loadTest();
  }

  Future<void> _loadTest() async {
    setState(() {
      _isLoading = true;
      _finished = false;
      _appliedLevel = false;
      _index = 0;
      _selectedOptionId = null;
      _checked = false;
      _records.clear();
    });

    final items = await widget.quizRepo.buildVocabPlacementTest();
    if (!mounted) return;
    setState(() {
      _questions = items;
      _isLoading = false;
    });
  }

  void _selectOption(String optionId) {
    if (_checked) return;
    final detail = _questions[_index];
    final correctId = detail.correctOption?.id;
    final ok = optionId == correctId;

    setState(() {
      _selectedOptionId = optionId;
      _checked = true;
      _isCorrect = ok;
      _records.add(_VocabPlacementRecord(detail: detail, isCorrect: ok));
    });
  }

  void _nextQuestion() {
    if (_index + 1 >= _questions.length) {
      setState(() => _finished = true);
    } else {
      setState(() {
        _index++;
        _selectedOptionId = null;
        _checked = false;
        _isCorrect = false;
      });
    }
  }

  String _computeRecommendedCefr() {
    for (final lvl in _cefrOrder) {
      final lvlRecords = _records
          .where((r) => (r.detail.question.cefrLevel ?? '').toUpperCase() == lvl)
          .toList();
      if (lvlRecords.isEmpty) continue;
      final ok = lvlRecords.where((r) => r.isCorrect).length;
      if (ok / lvlRecords.length < 0.8) {
        return lvl;
      }
    }
    return 'C1';
  }

  Future<void> _applyVocabLevel(String level) async {
    final repo = widget.settingsRepo;
    if (repo == null) return;
    final prefs = await repo.getPreferences();
    await repo.savePreferences(prefs.copyWith(preferredCefr: [level]));
    if (!mounted) return;
    setState(() => _appliedLevel = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã đặt trình độ Từ vựng mục tiêu là $level!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kiểm tra xếp loại Từ vựng')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kiểm tra xếp loại Từ vựng')),
        body: const Center(
          child: Text('Chưa đủ câu hỏi từ vựng để tạo bài xếp loại.'),
        ),
      );
    }

    if (_finished) {
      return _buildResultScaffold(context);
    }

    final current = _questions[_index];
    final correctId = current.correctOption?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text('Xếp loại Từ vựng (${_index + 1}/${_questions.length})'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_index + 1) / _questions.length,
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
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CefrBadge(level: current.question.cefrLevel),
                              const SizedBox(width: 8),
                              const Text(
                                'Đánh giá vốn từ CEFR',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            current.question.prompt,
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.bold,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final opt in current.options)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _checked ? null : () => _selectOption(opt.id),
                        child: Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: _checked
                                ? (opt.id == correctId
                                      ? AppTheme.greenColor.withValues(
                                          alpha: 0.14,
                                        )
                                      : (opt.id == _selectedOptionId
                                            ? AppTheme.redColor.withValues(
                                                alpha: 0.14,
                                              )
                                            : Theme.of(
                                                context,
                                              ).colorScheme.surfaceContainer))
                                : Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _checked
                                  ? (opt.id == correctId
                                        ? AppTheme.greenColor
                                        : (opt.id == _selectedOptionId
                                              ? AppTheme.redColor
                                              : Theme.of(
                                                  context,
                                                ).colorScheme.outlineVariant))
                                  : Theme.of(
                                      context,
                                    ).colorScheme.outlineVariant,
                              width:
                                  _checked &&
                                      (opt.id == correctId ||
                                          opt.id == _selectedOptionId)
                                  ? 2
                                  : 1,
                            ),
                          ),
                          child: Text(
                            opt.optionText,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_checked) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color:
                            (_isCorrect
                                    ? AppTheme.greenColor
                                    : AppTheme.amberColor)
                                .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isCorrect
                              ? AppTheme.greenColor
                              : AppTheme.amberColor,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              current.question.explanation ??
                                  (_isCorrect
                                      ? 'Chính xác!'
                                      : 'Đáp án đúng: ${current.correctOption?.optionText ?? ''}'),
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                          if (current.targetItemTitle != null &&
                              current.targetItemTitle!.isNotEmpty)
                            SpeakButton(
                              text: current.targetItemTitle!,
                              iconSize: 20,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _nextQuestion,
                      icon: Icon(
                        _index + 1 >= _questions.length
                            ? Icons.analytics_outlined
                            : Icons.arrow_forward_rounded,
                      ),
                      label: Text(
                        _index + 1 >= _questions.length
                            ? 'Xem kết quả xếp loại'
                            : 'Câu tiếp theo',
                        style: const TextStyle(fontWeight: FontWeight.bold),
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

  Widget _buildResultScaffold(BuildContext context) {
    final total = _records.length;
    final correct = _records.where((r) => r.isCorrect).length;
    final pct = total == 0 ? 0 : ((correct / total) * 100).round();
    final recommended = _computeRecommendedCefr();

    return Scaffold(
      appBar: AppBar(title: const Text('Kết quả xếp loại Từ vựng')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 680,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.auto_stories_rounded,
                            size: 54,
                            color: AppTheme.primaryColor,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '$correct / $total câu đúng ($pct%)',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Trình độ Từ vựng đề xuất: $recommended',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Độ chính xác theo bậc CEFR',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (final lvl in _cefrOrder)
                            Builder(
                              builder: (_) {
                                final items = _records
                                    .where(
                                      (r) =>
                                          (r.detail.question.cefrLevel ?? '')
                                              .toUpperCase() ==
                                          lvl,
                                    )
                                    .toList();
                                if (items.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                final ok = items
                                    .where((r) => r.isCorrect)
                                    .length;
                                final ratio = ok / items.length;
                                final color = ratio >= 0.8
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
                                                  color,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        '$ok/${items.length}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: color,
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
                  if (widget.settingsRepo != null) ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _appliedLevel
                          ? null
                          : () => _applyVocabLevel(recommended),
                      icon: Icon(
                        _appliedLevel ? Icons.check : Icons.auto_fix_high,
                      ),
                      label: Text(
                        _appliedLevel
                            ? 'Đã áp dụng trình độ $recommended cho Từ vựng'
                            : 'Áp dụng trình độ [$recommended] cho Từ vựng',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _loadTest,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Làm lại'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonal(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Hoàn tất'),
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
