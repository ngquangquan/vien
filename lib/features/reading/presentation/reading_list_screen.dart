import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../vocabulary/data/vocabulary_repository.dart';
import '../data/reading_repository.dart';
import '../domain/reading_models.dart';
import 'reading_detail_screen.dart';

class ReadingListScreen extends StatefulWidget {
  final ReadingRepository readingRepo;
  final VocabularyRepository vocabRepo;

  const ReadingListScreen({
    super.key,
    required this.readingRepo,
    required this.vocabRepo,
  });

  @override
  State<ReadingListScreen> createState() => _ReadingListScreenState();
}

class _ReadingListScreenState extends State<ReadingListScreen> {
  static const List<String> _levels = ['A1', 'A2', 'B1', 'B2', 'C1'];

  List<ReadingPassage> _passages = [];
  Map<String, ReadingProgress> _progressMap = {};
  String? _selectedCefr;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final passages = await widget.readingRepo.getPassages();
    final progress = await widget.readingRepo.getProgressMap();
    if (!mounted) return;
    setState(() {
      _passages = passages;
      _progressMap = progress;
      _isLoading = false;
    });
  }

  List<ReadingPassage> get _filtered => _selectedCefr == null
      ? _passages
      : _passages.where((p) => p.cefrLevel == _selectedCefr).toList();

  Future<void> _openPasteArticleSheet() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    var selectedLevel = 'B1';

    final saved = await showModalBottomSheet<ReadingPassage>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Dán bài tiếng Anh của riêng bạn',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Dán đoạn báo, truyện hoặc email bất kỳ để đọc, chạm từ tra từ điển offline, thêm vào nhóm học FSRS và nghe đọc TTS.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tiêu đề bài đọc',
                        hintText: 'VD: BBC News — Climate Tech',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final lvl in _levels)
                          ChoiceChip(
                            label: Text(lvl),
                            selected: selectedLevel == lvl,
                            onSelected: (_) =>
                                setSheetState(() => selectedLevel = lvl),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bodyCtrl,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        labelText: 'Nội dung tiếng Anh',
                        hintText: 'Dán văn bản tiếng Anh vào đây...',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () async {
                        final text = bodyCtrl.text.trim();
                        if (text.isEmpty) return;
                        final passage = await widget.readingRepo
                            .saveCustomPassage(
                              title: titleCtrl.text.trim(),
                              rawText: text,
                              cefrLevel: selectedLevel,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, passage);
                      },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Lưu & Mở đọc ngay'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    titleCtrl.dispose();
    bodyCtrl.dispose();

    if (saved != null && mounted) {
      await _load();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReadingDetailScreen(
            passage: saved,
            readingRepo: widget.readingRepo,
            vocabRepo: widget.vocabRepo,
          ),
        ),
      );
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final completedCount = _passages
        .where((p) => (_progressMap[p.id]?.completedCount ?? 0) > 0)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Đọc hiểu (A1–C1)'),
        actions: [
          TextButton.icon(
            onPressed: _openPasteArticleSheet,
            icon: const Icon(Icons.post_add_rounded, size: 20),
            label: const Text('Dán bài'),
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ResponsiveContainer(
                maxWidth: 960,
                expand: true,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppTheme.primaryColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.menu_book_rounded,
                              color: AppTheme.primaryColor,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Đã hoàn thành $completedCount / ${_passages.length} bài đọc',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Chạm vào bất kỳ từ nào trong bài để tra từ điển offline & đưa ngay vào nhóm học.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          FilterChip(
                            label: const Text('Tất cả'),
                            selected: _selectedCefr == null,
                            onSelected: (_) =>
                                setState(() => _selectedCefr = null),
                          ),
                          const SizedBox(width: 8),
                          for (final level in _levels)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(level),
                                selected: _selectedCefr == level,
                                selectedColor: AppTheme.getCefrColor(
                                  level,
                                ).withValues(alpha: 0.2),
                                onSelected: (sel) => setState(
                                  () => _selectedCefr = sel ? level : null,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: _filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final passage = _filtered[index];
                          final prog = _progressMap[passage.id];
                          final bestPct = prog == null
                              ? null
                              : (prog.bestAccuracy * 100).round();

                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (ctx) => ReadingDetailScreen(
                                      passage: passage,
                                      readingRepo: widget.readingRepo,
                                      vocabRepo: widget.vocabRepo,
                                    ),
                                  ),
                                );
                                _load();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CefrBadge(level: passage.cefrLevel),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: passage.isCustom
                                                ? AppTheme.accentColor
                                                      .withValues(alpha: 0.14)
                                                : cs.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            passage.isCustom
                                                ? 'Tự nhập'
                                                : passage.topic,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: passage.isCustom
                                                  ? AppTheme.accentColor
                                                  : cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        if (passage.isCustom)
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: 'Xóa bài tự nhập',
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 18,
                                              color: AppTheme.redColor,
                                            ),
                                            onPressed: () async {
                                              await widget.readingRepo
                                                  .deleteCustomPassage(
                                                    passage.id,
                                                  );
                                              _load();
                                            },
                                          ),
                                        Icon(
                                          Icons.schedule,
                                          size: 14,
                                          color: cs.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${passage.estimatedMinutes} phút',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      passage.title,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      passage.paragraphs.first.en,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: cs.onSurfaceVariant,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Text(
                                          passage.questions.isEmpty
                                              ? 'Chạm từ tra offline & Nghe TTS'
                                              : '${passage.questions.length} câu hỏi hiểu bài',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                        const Spacer(),
                                        if (bestPct != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppTheme.greenColor
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.check_circle,
                                                  size: 13,
                                                  color: AppTheme.greenColor,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  'Cao nhất: $bestPct%',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: AppTheme.greenColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        else
                                          const Icon(
                                            Icons.chevron_right,
                                            color: Colors.grey,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
