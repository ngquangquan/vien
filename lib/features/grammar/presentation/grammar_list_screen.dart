import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../settings/data/settings_repository.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_assessment_screen.dart';
import 'grammar_detail_screen.dart';
import 'grammar_guided_lesson_screen.dart';
import 'grammar_passage_screen.dart';
import 'grammar_practice_screen.dart';
import 'grammar_reference_screen.dart';
import 'grammar_visual_widgets.dart';

class GrammarListScreen extends StatefulWidget {
  final GrammarRepository grammarRepo;
  final SettingsRepository? settingsRepo;
  final SpeakingService? speakingService;

  const GrammarListScreen({
    super.key,
    required this.grammarRepo,
    this.settingsRepo,
    this.speakingService,
  });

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
  List<GrammarCategoryStats> _categoryStats = [];
  Set<String> _passedLevels = {};
  List<GrammarPassage> _passages = [];
  Map<String, double> _passageScores = {};
  List<String> _preferredGrammarCefr = [];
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
    var grammarCefr = _preferredGrammarCefr;
    if (widget.settingsRepo != null) {
      final prefs = await widget.settingsRepo!.getPreferences();
      grammarCefr = prefs.preferredGrammarCefr;
    }
    final allLessons = await widget.grammarRepo.getLessons();
    final lessons = await widget.grammarRepo.getLessons(
      cefrLevel: _selectedCefr,
      category: _selectedCategory,
    );
    final progressMap = await widget.grammarRepo.getProgressMap();
    final due = await widget.grammarRepo.getDueLessons();
    final mistakes = await widget.grammarRepo.getMistakeEntries();
    final categoryStats = await widget.grammarRepo.getCategoryMasteryStats();
    final passedLevels = await widget.grammarRepo.getPassedLevels();
    List<GrammarPassage> passages = const [];
    try {
      passages = await widget.grammarRepo.getPassages();
    } catch (_) {
      passages = const [];
    }
    final passageScores = await widget.grammarRepo.getPassageBestScores();
    final recommended = await widget.grammarRepo.getRecommendedNextLesson(
      preferredCefr: grammarCefr,
    );
    if (!mounted) return;
    setState(() {
      _preferredGrammarCefr = grammarCefr;
      _allLessons = allLessons;
      _lessons = lessons;
      _progressMap = progressMap;
      _dueLessons = due;
      _mistakeEntries = mistakes;
      _categoryStats = categoryStats;
      _passedLevels = passedLevels;
      _passages = passages;
      _passageScores = passageScores;
      _recommendedLesson = recommended;
      _isLoading = false;
    });
  }

  Future<void> _openGrammarLevelPicker() async {
    final settingsRepo = widget.settingsRepo;
    if (settingsRepo == null) return;
    final prefs = await settingsRepo.getPreferences();
    if (!mounted) return;
    final tempSelected = List<String>.from(prefs.preferredGrammarCefr);

    final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Trình độ Ngữ pháp mục tiêu (tách riêng từ vựng)',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Chọn cấp độ ngữ pháp muốn ưu tiên cho lộ trình, "Ôn tập hôm nay" và thông báo ngữ pháp. Để trống để học tuần tự từ A1 → C1.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final lvl in _cefrOptions)
                        FilterChip(
                          label: Text(lvl),
                          selected: tempSelected.contains(lvl),
                          onSelected: (_) {
                            setSheetState(() {
                              if (tempSelected.contains(lvl)) {
                                tempSelected.remove(lvl);
                              } else {
                                tempSelected.add(lvl);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setSheetState(() => tempSelected.clear());
                        },
                        child: const Text('Học tuần tự A1→C1'),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Lưu trình độ'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (saved == true) {
      await settingsRepo.savePreferences(
        prefs.copyWith(preferredGrammarCefr: tempSelected),
      );
      _loadData();
    }
  }

  Future<void> _openContrastiveSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (ctx, controller) {
            return SafeArea(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  const Text(
                    'Luyện phân biệt cặp dễ nhầm (Mixed)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Trộn câu giữa các chủ điểm hay nhầm và ẨN tên thì trước khi trả lời — giúp bạn thực sự làm chủ ngữ cảnh!',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final pack in GrammarContrastivePack.defaults)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: const Color(
                            0xFF7C3AED,
                          ).withValues(alpha: 0.14),
                          child: Text(
                            pack.cefrLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF7C3AED),
                            ),
                          ),
                        ),
                        title: Text(
                          pack.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            pack.subtitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        trailing: const Icon(Icons.play_circle_outline_rounded),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await _startContrastivePack(pack);
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _startContrastivePack(GrammarContrastivePack pack) async {
    final entries = await widget.grammarRepo.getContrastiveEntries(
      pack,
      limit: 8,
    );
    if (!mounted || entries.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarPracticeScreen.contrastive(
          pack: pack,
          entries: entries,
          grammarRepo: widget.grammarRepo,
          speakingService: widget.speakingService,
        ),
      ),
    );
    _loadData();
  }

  Future<void> _openAssessmentSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (ctx, controller) {
            return SafeArea(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  const Text(
                    'Đánh giá & Thi lên cấp Ngữ pháp',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Kiểm tra xếp loại A1→C1 để chọn đúng trình độ ngữ pháp, hoặc thi vượt mốc (≥ 80%) từng cấp CEFR.',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: AppTheme.primaryColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      leading: const CircleAvatar(
                        backgroundColor: AppTheme.primaryColor,
                        child: Icon(Icons.analytics_rounded, color: Colors.white),
                      ),
                      title: const Text(
                        'Kiểm tra xếp loại nhanh (15 câu · A1→C1)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                        'Chẩn đoán lỗ hổng & áp dụng trình độ Ngữ pháp phù hợp chỉ trong 1 chạm',
                      ),
                      trailing: const Icon(Icons.play_arrow_rounded),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => GrammarAssessmentScreen.placement(
                              grammarRepo: widget.grammarRepo,
                              settingsRepo: widget.settingsRepo,
                              speakingService: widget.speakingService,
                            ),
                          ),
                        );
                        _loadData();
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Thi vượt mốc từng cấp CEFR (12 câu · Đạt ≥ 80%)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  for (final lvl in _cefrOptions)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CefrBadge(level: lvl),
                        title: Text(
                          'Bài thi vượt mốc Ngữ pháp $lvl',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          _passedLevels.contains(lvl)
                              ? 'Đã vượt qua mốc $lvl — có thể thi lại để giữ phong độ'
                              : 'Tổng hợp 12 câu trộn mọi chủ điểm cấp $lvl',
                        ),
                        trailing: _passedLevels.contains(lvl)
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.greenColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  '✓ Đã đạt',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.greenColor,
                                  ),
                                ),
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => GrammarAssessmentScreen.levelExam(
                                cefrLevel: lvl,
                                grammarRepo: widget.grammarRepo,
                                settingsRepo: widget.settingsRepo,
                                speakingService: widget.speakingService,
                              ),
                            ),
                          );
                          _loadData();
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openPassagesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (ctx, controller) {
            return SafeArea(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  const Text(
                    'Đoạn văn ngữ cảnh (Context Cloze)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Điền 5 ô trống liên hoàn trong cùng câu chuyện/hội thoại để rèn kỹ năng phối hợp thì & cấu trúc thực tế.',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  for (final p in _passages)
                    Builder(
                      builder: (_) {
                        final best = _passageScores[p.id];
                        final bestPct =
                            best == null ? null : (best * 100).round();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            leading: CefrBadge(level: p.cefrLevel),
                            title: Text(
                              p.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                p.subtitle,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                            trailing: bestPct != null
                                ? Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (bestPct >= 80
                                                  ? AppTheme.greenColor
                                                  : AppTheme.amberColor)
                                              .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '$bestPct%',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: bestPct >= 80
                                            ? AppTheme.greenColor
                                            : AppTheme.amberColor,
                                      ),
                                    ),
                                  )
                                : const Icon(Icons.play_circle_outline_rounded),
                            onTap: () async {
                              Navigator.pop(ctx);
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => GrammarPassageScreen(
                                    passage: p,
                                    grammarRepo: widget.grammarRepo,
                                    speakingService: widget.speakingService,
                                  ),
                                ),
                              );
                              _loadData();
                            },
                          ),
                        );
                      },
                    ),
                ],
              ),
            );
          },
        );
      },
    );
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
    if (prog.status == 'mastered' || prog.masteryStars >= 3) {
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
          speakingService: widget.speakingService,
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
          speakingService: widget.speakingService,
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
          speakingService: widget.speakingService,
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
          speakingService: widget.speakingService,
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
    final levelBadgeText = _preferredGrammarCefr.isEmpty
        ? 'A1→C1'
        : _preferredGrammarCefr.join(',');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lộ trình Ngữ pháp'),
        actions: [
          if (widget.settingsRepo != null)
            TextButton.icon(
              onPressed: _openGrammarLevelPicker,
              icon: const Icon(Icons.tune_rounded, size: 17),
              label: Text(levelBadgeText),
            ),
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

                                // Grammar Arena Quick Hub (Placement/Gate · Passages · Contrastive)
                                _buildGrammarArenaStrip(context),
                                const SizedBox(height: 12),

                                // 6-Track Skill Mastery Map
                                if (_categoryStats.isNotEmpty) ...[
                                  GrammarSkillMapWidget(
                                    stats: _categoryStats,
                                    selectedCategoryId: _selectedCategory,
                                    onSelectCategory: (catId) {
                                      setState(() {
                                        _selectedCategory =
                                            _selectedCategory == catId
                                            ? null
                                            : catId;
                                      });
                                      _loadData();
                                    },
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

  Widget _buildGrammarArenaStrip(BuildContext context) {
    final completedPassages = _passageScores.values
        .where((s) => s >= 0.8)
        .length;

    Widget buildTile({
      required String title,
      required String subtitle,
      required IconData icon,
      required Color color,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Card(
          margin: EdgeInsets.zero,
          color: color.withValues(alpha: 0.09),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: color.withValues(alpha: 0.3)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: color,
                    child: Icon(icon, color: Colors.white, size: 17),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildTile(
          title: 'Xếp loại & Thi lên cấp',
          subtitle: _passedLevels.isEmpty
              ? 'Test A1→C1'
              : 'Đã đạt ${_passedLevels.length}/5 mốc',
          icon: Icons.workspace_premium_rounded,
          color: AppTheme.primaryColor,
          onTap: _openAssessmentSheet,
        ),
        const SizedBox(width: 8),
        buildTile(
          title: 'Đoạn văn ngữ cảnh',
          subtitle: _passages.isEmpty
              ? 'Bài đọc Cloze'
              : '$completedPassages/${_passages.length} bài ≥80%',
          icon: Icons.article_outlined,
          color: const Color(0xFF0D9488),
          onTap: _openPassagesSheet,
        ),
        const SizedBox(width: 8),
        buildTile(
          title: 'Phân biệt dễ nhầm',
          subtitle: '${GrammarContrastivePack.defaults.length} bộ trộn câu',
          icon: Icons.compare_arrows_rounded,
          color: const Color(0xFF7C3AED),
          onTap: _openContrastiveSheet,
        ),
      ],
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
                  Flexible(
                    child: Container(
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
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GrammarMasteryStars(stars: prog?.masteryStars ?? 0, size: 15),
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
