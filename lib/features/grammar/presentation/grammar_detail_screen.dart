import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../data/grammar_repository.dart';
import '../domain/grammar_models.dart';
import 'grammar_formula_sheet.dart';
import 'grammar_guided_lesson_screen.dart';
import 'grammar_practice_screen.dart';
import 'grammar_visual_widgets.dart';

class GrammarDetailScreen extends StatefulWidget {
  final GrammarLesson lesson;
  final GrammarRepository grammarRepo;
  final SpeakingService? speakingService;

  const GrammarDetailScreen({
    super.key,
    required this.lesson,
    required this.grammarRepo,
    this.speakingService,
  });

  @override
  State<GrammarDetailScreen> createState() => _GrammarDetailScreenState();
}

class _GrammarDetailScreenState extends State<GrammarDetailScreen> {
  GrammarLessonProgress? _progress;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final map = await widget.grammarRepo.getProgressMap();
    if (!mounted) return;
    setState(() => _progress = map[widget.lesson.id]);
  }

  Future<void> _openGuidedLesson() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarGuidedLessonScreen(
          lesson: widget.lesson,
          grammarRepo: widget.grammarRepo,
          speakingService: widget.speakingService,
        ),
      ),
    );
    _loadProgress();
  }

  Future<void> _openPractice({List<String>? onlyIds}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GrammarPracticeScreen(
          lesson: widget.lesson,
          grammarRepo: widget.grammarRepo,
          onlyExerciseIds: onlyIds,
          priorityExerciseIds: _progress?.missedExerciseIds ?? const [],
          speakingService: widget.speakingService,
        ),
      ),
    );
    _loadProgress();
  }

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final cs = Theme.of(context).colorScheme;
    final prog = _progress;
    final learnedTheory = prog?.lessonCompleted == true;
    final missedIds = prog?.missedExerciseIds ?? const <String>[];

    return Scaffold(
      appBar: AppBar(title: Text(lesson.title)),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 820,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header & Progress Summary Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              CefrBadge(level: lesson.cefrLevel),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  lesson.categoryInfo.shortTitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (learnedTheory)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.greenColor.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    '✓ Đã học lý thuyết',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.greenColor,
                                    ),
                                  ),
                                ),
                              GrammarMasteryStars(
                                stars: prog?.masteryStars ?? 0,
                                size: 17,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            lesson.subtitle,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            lesson.summary,
                            style: const TextStyle(fontSize: 15, height: 1.45),
                          ),
                          if (lesson.timelineKey != null &&
                              lesson.timelineKey!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            TenseTimelineWidget(
                              timelineKey: lesson.timelineKey!,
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
                                for (final sw in lesson.signalWords)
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
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Primary Guided Lesson CTA Card when theory hasn't been learned yet
                  Card(
                    color: AppTheme.primaryColor.withValues(alpha: 0.08),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: AppTheme.primaryColor.withValues(
                              alpha: 0.16,
                            ),
                            child: const Icon(
                              Icons.school_rounded,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  learnedTheory
                                      ? 'Ôn lại bài giảng tương tác'
                                      : 'Học bài tương tác từng bước',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${lesson.effectiveTeachingSteps.length} bước giảng giải dễ hiểu + kiểm tra nhanh trước khi làm bài',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _openGuidedLesson,
                            child: Text(learnedTheory ? 'Xem lại' : 'Học bài'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (missedIds.isNotEmpty) ...[
                    Card(
                      color: AppTheme.redColor.withValues(alpha: 0.1),
                      child: ListTile(
                        leading: const Icon(
                          Icons.error_outline_rounded,
                          color: AppTheme.redColor,
                        ),
                        title: Text(
                          '${missedIds.length} câu làm sai trong bài này',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.redColor,
                          ),
                        ),
                        subtitle: const Text(
                          'Ôn tập trung các câu sai kèm gợi ý quy tắc',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () => _openPractice(onlyIds: missedIds),
                          child: const Text('Sửa ngay'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (lesson.formulas.isNotEmpty) ...[
                    Card(
                      color: AppTheme.primaryColor.withValues(alpha: 0.06),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Công thức trọng tâm',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final f in lesson.formulas)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '• $f',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (lesson.conjugationTable.isNotEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Bảng chia theo chủ ngữ & dạng động từ',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GrammarConjugationTableWidget(
                              rows: lesson.conjugationTable,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (lesson.usages.isNotEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Cách dùng & Lưu ý',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final u in lesson.usages)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('• '),
                                    Expanded(child: Text(u)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (lesson.commonMistakes.isNotEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Lỗi người học hay mắc',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final m in lesson.commonMistakes) ...[
                              Text(
                                '❌ ${m.wrong}',
                                style: const TextStyle(
                                  color: AppTheme.redColor,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '✅ ${m.right}',
                                style: const TextStyle(
                                  color: AppTheme.greenColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m.explanation,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (lesson.examples.isNotEmpty) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Ví dụ minh họa (Nghe để nhớ mẫu câu)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final ex in lesson.examples)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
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
                                              fontSize: 15,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            ex.vi,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                          if (ex.breakdown.isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            SentenceBreakdownWidget(
                                              tokens: ex.breakdown,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    SpeakButton(text: ex.en, iconSize: 20),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: lesson.exercises.isEmpty ? null : _openPractice,
                    icon: const Icon(Icons.edit_note),
                    label: Text(
                      lesson.exercises.length > 5
                          ? 'Luyện tập ngay (5 câu ưu tiên câu sai / ${lesson.exercises.length} câu)'
                          : 'Luyện tập ngay (${lesson.exercises.length} bài tập)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (lesson.hasDeepExercises) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () {
                        final deepIds = lesson.exercises
                            .where((e) => e.isDeepProduction)
                            .map((e) => e.id)
                            .toList();
                        _openPractice(onlyIds: deepIds);
                      },
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text(
                        'Luyện chuyên sâu (Chuyển đổi & Đặt câu ⭐)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
