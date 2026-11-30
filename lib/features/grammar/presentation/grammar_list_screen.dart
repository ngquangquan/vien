import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_detail_screen.dart';
import 'grammar_practice_screen.dart';

class GrammarListScreen extends StatefulWidget {
  final GrammarRepository grammarRepo;

  const GrammarListScreen({super.key, required this.grammarRepo});

  @override
  State<GrammarListScreen> createState() => _GrammarListScreenState();
}

class _GrammarListScreenState extends State<GrammarListScreen> {
  static const List<String> _cefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];

  List<GrammarLesson> _lessons = [];
  Map<String, GrammarLessonProgress> _progressMap = {};
  List<GrammarLesson> _dueLessons = [];
  String? _selectedCefr;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final lessons = await widget.grammarRepo.getLessons(
      cefrLevel: _selectedCefr,
    );
    final progressMap = await widget.grammarRepo.getProgressMap();
    final due = await widget.grammarRepo.getDueLessons();
    if (!mounted) return;
    setState(() {
      _lessons = lessons;
      _progressMap = progressMap;
      _dueLessons = due;
      _isLoading = false;
    });
  }

  ({String label, Color color}) _statusInfo(
    GrammarLessonProgress? prog,
    int nowMs,
  ) {
    if (prog == null) {
      return (label: 'Chưa học', color: Colors.grey);
    }
    if (prog.isDueAt(nowMs)) {
      return (label: 'Cần ôn (SM-2)', color: AppTheme.amberColor);
    }
    if (prog.status == 'mastered') {
      return (label: 'Thành thạo', color: AppTheme.greenColor);
    }
    return (label: 'Đang nhớ', color: AppTheme.primaryColor);
  }

  Future<void> _openLesson(GrammarLesson lesson) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarDetailScreen(
          lesson: lesson,
          progress: _progressMap[lesson.id],
          grammarRepo: widget.grammarRepo,
        ),
      ),
    );
    _loadData();
  }

  Future<void> _openPractice(GrammarLesson lesson) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarPracticeScreen(
          lesson: lesson,
          grammarRepo: widget.grammarRepo,
        ),
      ),
    );
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    return Scaffold(
      appBar: AppBar(title: const Text('Ngữ pháp (A1 – C1)')),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả'),
                    selected: _selectedCefr == null,
                    onSelected: (_) {
                      if (_selectedCefr == null) return;
                      setState(() => _selectedCefr = null);
                      _loadData();
                    },
                  ),
                  for (final level in _cefrOptions) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(level),
                      selected: _selectedCefr == level,
                      onSelected: (_) {
                        if (_selectedCefr == level) return;
                        setState(() => _selectedCefr = level);
                        _loadData();
                      },
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _loadData,
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          ResponsiveContainer(
                            maxWidth: 860,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_dueLessons.isNotEmpty) ...[
                                  Card(
                                    color: AppTheme.amberColor.withValues(
                                      alpha: 0.12,
                                    ),
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.history_edu,
                                        color: AppTheme.amberColor,
                                      ),
                                      title: Text(
                                        '${_dueLessons.length} chủ điểm ngữ pháp đến hạn ôn (SM-2)',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      subtitle: Text(
                                        'Ôn ngay: ${_dueLessons.first.title}',
                                      ),
                                      trailing: ElevatedButton(
                                        onPressed: () =>
                                            _openPractice(_dueLessons.first),
                                        child: const Text('Ôn ngay'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                for (final lesson in _lessons) ...[
                                  Builder(
                                    builder: (context) {
                                      final prog = _progressMap[lesson.id];
                                      final status = _statusInfo(prog, nowMs);
                                      return Card(
                                        margin: const EdgeInsets.only(
                                          bottom: 10,
                                        ),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          onTap: () => _openLesson(lesson),
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    CefrBadge(
                                                      level: lesson.cefrLevel,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 3,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: status.color
                                                            .withValues(
                                                              alpha: 0.14,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              6,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        status.label,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: status.color,
                                                        ),
                                                      ),
                                                    ),
                                                    const Spacer(),
                                                    if (prog != null)
                                                      Text(
                                                        'Cao nhất ${(prog.bestAccuracy * 100).round()}%',
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          color: Colors.grey,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 10),
                                                Text(
                                                  lesson.title,
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  lesson.subtitle,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                                if (lesson
                                                    .formulas
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    lesson.formulas.first,
                                                    style: const TextStyle(
                                                      fontFamily: 'monospace',
                                                      fontSize: 12,
                                                      color:
                                                          AppTheme.primaryColor,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
