import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_detail_screen.dart';
import 'grammar_guided_lesson_screen.dart';
import 'grammar_practice_screen.dart';
import 'grammar_reference_screen.dart';

class GrammarListScreen extends StatefulWidget {
  final GrammarRepository grammarRepo;

  const GrammarListScreen({super.key, required this.grammarRepo});

  @override
  State<GrammarListScreen> createState() => _GrammarListScreenState();
}

class _GrammarListScreenState extends State<GrammarListScreen> {
  static const List<String> _cefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];

  List<GrammarLesson> _allLessons = [];
  List<GrammarLesson> _lessons = [];
  Map<String, GrammarLessonProgress> _progressMap = {};
  List<GrammarLesson> _dueLessons = [];
  List<GrammarMistakeEntry> _mistakeEntries = [];
  GrammarLesson? _recommendedLesson;
  String? _selectedCefr;
  String? _selectedCategory;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final allLessons = await widget.grammarRepo.getLessons();
    final lessons = await widget.grammarRepo.getLessons(
      cefrLevel: _selectedCefr,
      category: _selectedCategory,
    );
    final progressMap = await widget.grammarRepo.getProgressMap();
    final due = await widget.grammarRepo.getDueLessons();
    final mistakes = await widget.grammarRepo.getMistakeEntries();
    final recommended = await widget.grammarRepo.getRecommendedNextLesson();
    if (!mounted) return;
    setState(() {
      _allLessons = allLessons;
      _lessons = lessons;
      _progressMap = progressMap;
      _dueLessons = due;
      _mistakeEntries = mistakes;
      _recommendedLesson = recommended;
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
    if (prog.missedExerciseIds.isNotEmpty) {
      return (
        label: 'Còn ${prog.missedExerciseIds.length} lỗi sai',
        color: AppTheme.redColor,
      );
    }
    if (prog.isDueAt(nowMs)) {
      return (label: 'Cần ôn (FSRS)', color: AppTheme.amberColor);
    }
    if (prog.lastPracticedAtMs == null && prog.lessonCompleted) {
      return (label: 'Đã học lý thuyết', color: AppTheme.accentColor);
    }
    if (prog.status == 'mastered') {
      return (label: 'Thành thạo', color: AppTheme.greenColor);
    }
    if (prog.lastAccuracy < 0.75) {
      return (label: 'Cần củng cố', color: AppTheme.amberColor);
    }
    return (label: 'Đang nhớ', color: AppTheme.primaryColor);
  }

  Future<void> _openLesson(GrammarLesson lesson) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarDetailScreen(
          lesson: lesson,
          grammarRepo: widget.grammarRepo,
        ),
      ),
    );
    _loadData();
  }

  Future<void> _openGuidedLesson(GrammarLesson lesson) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarGuidedLessonScreen(
          lesson: lesson,
          grammarRepo: widget.grammarRepo,
        ),
      ),
    );
    _loadData();
  }

  Future<void> _openPractice(GrammarLesson lesson) async {
    final prog = _progressMap[lesson.id];
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarPracticeScreen(
          lesson: lesson,
          grammarRepo: widget.grammarRepo,
          priorityExerciseIds: prog?.missedExerciseIds ?? const [],
        ),
      ),
    );
    _loadData();
  }

  Future<void> _openMistakeDrill() async {
    if (_mistakeEntries.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarPracticeScreen.mistakes(
          entries: _mistakeEntries,
          grammarRepo: widget.grammarRepo,
        ),
      ),
    );
    _loadData();
  }

  Future<void> _openReference() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarReferenceScreen(grammarRepo: widget.grammarRepo),
      ),
    );
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cs = Theme.of(context).colorScheme;
    final totalCount = _allLessons.length;
    final completedCount = _allLessons.where((l) {
      final p = _progressMap[l.id];
      return p != null && (p.lessonCompleted || p.bestAccuracy >= 0.8);
    }).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lộ trình Ngữ pháp (Dễ → Khó)'),
        actions: [
          TextButton.icon(
            onPressed: _openReference,
            icon: const Icon(Icons.menu_book_outlined, size: 19),
            label: const Text('Sổ tay'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Category (Learning Track) filter row
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả chủ đề'),
                    selected: _selectedCategory == null,
                    onSelected: (_) {
                      if (_selectedCategory == null) return;
                      setState(() => _selectedCategory = null);
                      _loadData();
                    },
                  ),
                  for (final cat in GrammarCategoryInfo.all) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(cat.shortTitle),
                      selected: _selectedCategory == cat.id,
                      onSelected: (_) {
                        if (_selectedCategory == cat.id) return;
                        setState(() => _selectedCategory = cat.id);
                        _loadData();
                      },
                    ),
                  ],
                ],
              ),
            ),
            // CEFR filter row
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('Mọi trình độ'),
                    selected: _selectedCefr == null,
                    onSelected: (_) {
                      if (_selectedCefr == null) return;
                      setState(() => _selectedCefr = null);
                      _loadData();
                    },
                  ),
                  for (final level in _cefrOptions) ...[
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(level),
                      selected: _selectedCefr == level,
                      onSelected: (_) {
                        setState(() {
                          _selectedCefr = _selectedCefr == level ? null : level;
                        });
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
                                // Roadmap Progress & Next Recommended Lesson Banner
                                if (_recommendedLesson != null) ...[
                                  _buildRoadmapBanner(
                                    context,
                                    recommended: _recommendedLesson!,
                                    completedCount: completedCount,
                                    totalCount: totalCount,
                                  ),
                                  const SizedBox(height: 12),
                                ],

                                // Mistake Bank Remediation Card
                                if (_mistakeEntries.isNotEmpty) ...[
                                  Card(
                                    color: AppTheme.redColor.withValues(
                                      alpha: 0.1,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: BorderSide(
                                        color: AppTheme.redColor.withValues(
                                          alpha: 0.35,
                                        ),
                                      ),
                                    ),
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.build_circle_outlined,
                                        color: AppTheme.redColor,
                                        size: 28,
                                      ),
                                      title: Text(
                                        '${_mistakeEntries.length} câu ngữ pháp từng làm sai',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.redColor,
                                        ),
                                      ),
                                      subtitle: const Text(
                                        'Luyện lại ngay để xóa sạch lỗi sai & củng cố quy tắc',
                                      ),
                                      trailing: FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppTheme.redColor,
                                        ),
                                        onPressed: _openMistakeDrill,
                                        child: const Text('Sửa lỗi'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],

                                // FSRS Due Lessons Banner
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
                                        '${_dueLessons.length} chủ điểm ngữ pháp đến hạn ôn (FSRS)',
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

                                if (_lessons.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 40,
                                    ),
                                    child: Center(
                                      child: Text(
                                        'Không có bài học nào khớp bộ lọc hiện tại.',
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  for (final lesson in _lessons) ...[
                                    _buildLessonCard(
                                      context,
                                      lesson: lesson,
                                      prog: _progressMap[lesson.id],
                                      nowMs: nowMs,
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

  Widget _buildRoadmapBanner(
    BuildContext context, {
    required GrammarLesson recommended,
    required int completedCount,
    required int totalCount,
  }) {
    final prog = _progressMap[recommended.id];
    final needsTeaching = prog == null || !prog.lessonCompleted;
    final ratio = totalCount == 0 ? 0.0 : completedCount / totalCount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFBE185D), Color(0xFFEC4899)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.route_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              const Text(
                'Bài tiếp theo trong lộ trình',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$completedCount / $totalCount bài',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Bài ${recommended.order}: ${recommended.title}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            recommended.subtitle,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFFBE185D),
                  ),
                  onPressed: () => needsTeaching
                      ? _openGuidedLesson(recommended)
                      : _openPractice(recommended),
                  icon: Icon(
                    needsTeaching ? Icons.school_rounded : Icons.edit_note,
                  ),
                  label: Text(
                    needsTeaching ? 'Học bài giảng ngay' : 'Luyện bài này',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.65)),
                ),
                onPressed: _openReference,
                icon: const Icon(Icons.table_chart_outlined, size: 18),
                label: const Text('12 Thì'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLessonCard(
    BuildContext context, {
    required GrammarLesson lesson,
    required GrammarLessonProgress? prog,
    required int nowMs,
  }) {
    final cs = Theme.of(context).colorScheme;
    final status = _statusInfo(prog, nowMs);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openLesson(lesson),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '#${lesson.order}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CefrBadge(level: lesson.cefrLevel),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      lesson.categoryInfo.shortTitle,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: status.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      status.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: status.color,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (prog != null && prog.lastPracticedAtMs != null)
                    Text(
                      '${(prog.bestAccuracy * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                        fontWeight: FontWeight.w700,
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
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              if (lesson.formulas.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  lesson.formulas.first,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: AppTheme.primaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
