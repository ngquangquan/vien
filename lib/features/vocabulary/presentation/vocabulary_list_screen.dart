import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/presentation/vocab_placement_screen.dart';
import '../../settings/data/settings_repository.dart';
import '../../tags/data/tags_repository.dart';
import '../data/vocabulary_repository.dart';
import '../domain/models/vocabulary_models.dart';
import 'headword_detail_screen.dart';
import 'headword_form_screen.dart';

class VocabularyListScreen extends StatefulWidget {
  final VocabularyRepository vocabRepo;
  final QuizRepository? quizRepo;
  final SettingsRepository? settingsRepo;

  const VocabularyListScreen({
    super.key,
    required this.vocabRepo,
    this.quizRepo,
    this.settingsRepo,
  });

  @override
  State<VocabularyListScreen> createState() => _VocabularyListScreenState();
}

class _VocabularyListScreenState extends State<VocabularyListScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _selectedCefr;
  String? _selectedPos;
  Tag? _selectedTag;
  bool? _isFavorite;
  bool _onlyArchived = false;
  LearningStatusFilter _statusFilter = LearningStatusFilter.all;
  late final TagsRepository _tagsRepo;

  final List<String> _cefrList = ['A1', 'A2', 'B1', 'B2', 'C1'];
  final List<String> _posList = [
    'noun',
    'verb',
    'adjective',
    'adverb',
    'idiom',
  ];

  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _tagsRepo = TagsRepository(widget.vocabRepo.db);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Re-query once typing pauses, not on every keystroke.
  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 300),
      () => setState(() => _searchQuery = val),
    );
  }

  VocabularyFilter _buildFilter() {
    return VocabularyFilter(
      query: _searchQuery,
      cefrLevels: _selectedCefr != null ? [_selectedCefr!] : const [],
      partsOfSpeech: _selectedPos != null ? [_selectedPos!] : const [],
      tagIds: _selectedTag != null ? [_selectedTag!.id] : const [],
      isFavorite: _isFavorite,
      onlyArchived: _onlyArchived,
      statusFilter: _statusFilter,
    );
  }

  Future<void> _pickTagFilter() async {
    final tags = await _tagsRepo.getAllTags();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Lọc từ vựng theo thẻ chủ đề (Tag)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            if (tags.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Chưa có thẻ chủ đề nào.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.clear_all),
                      title: const Text('Tất cả chủ đề'),
                      selected: _selectedTag == null,
                      onTap: () {
                        setState(() => _selectedTag = null);
                        Navigator.pop(ctx);
                      },
                    ),
                    for (final tag in tags)
                      ListTile(
                        leading: const Icon(Icons.label_outline, size: 20),
                        title: Text(tag.name),
                        subtitle: Text(
                          tag.category.toUpperCase(),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: _selectedTag?.id == tag.id,
                        trailing: _selectedTag?.id == tag.id
                            ? const Icon(
                                Icons.check,
                                color: AppTheme.primaryColor,
                              )
                            : null,
                        onTap: () {
                          setState(() => _selectedTag = tag);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = _buildFilter();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Từ vựng'),
        actions: [
          if (widget.quizRepo != null)
            TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VocabPlacementScreen(
                      quizRepo: widget.quizRepo!,
                      settingsRepo: widget.settingsRepo,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('Xếp loại'),
            ),
          IconButton(
            icon: Icon(
              _onlyArchived ? Icons.archive : Icons.archive_outlined,
              color: _onlyArchived ? AppTheme.primaryColor : null,
            ),
            tooltip: _onlyArchived ? 'Xem từ đang học' : 'Xem mục đã lưu trữ',
            onPressed: () {
              setState(() => _onlyArchived = !_onlyArchived);
            },
          ),
          IconButton(
            icon: Icon(
              _isFavorite == true ? Icons.favorite : Icons.favorite_border,
              color: _isFavorite == true ? Colors.red : null,
            ),
            tooltip: 'Lọc từ yêu thích',
            onPressed: () {
              setState(() {
                _isFavorite = _isFavorite == true ? null : true;
              });
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 1080,
          expand: true,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              // Search Bar
              Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Tìm kiếm theo từ hoặc nghĩa...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
              onChanged: _onSearchChanged,
            ),
          ),

          // Filter Pills
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterChip(
                  label: const Text('Tất cả cấp độ'),
                  selected: _selectedCefr == null,
                  onSelected: (_) => setState(() => _selectedCefr = null),
                ),
                const SizedBox(width: 8),
                ..._cefrList.map((c) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(c),
                      selected: _selectedCefr == c,
                      selectedColor: AppTheme.getCefrColor(c)
                          .withValues(alpha: 0.2),
                      onSelected: (sel) =>
                          setState(() => _selectedCefr = sel ? c : null),
                    ),
                  );
                }),
                const VerticalDivider(width: 16),
                ..._posList.map((p) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(p),
                      selected: _selectedPos == p,
                      onSelected: (sel) =>
                          setState(() => _selectedPos = sel ? p : null),
                    ),
                  );
                }),
              ],
            ),
          ),
          // Learning status filter pills
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final entry in const [
                  (LearningStatusFilter.all, 'Mọi trạng thái', null),
                  (LearningStatusFilter.unstarted, 'Chưa học', Color(0xFF64748B)),
                  (LearningStatusFilter.learning, 'Đang học', AppTheme.amberColor),
                  (LearningStatusFilter.leech, 'Từ khó', AppTheme.redColor),
                  (LearningStatusFilter.mastered, 'Đã thuộc', AppTheme.greenColor),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: _statusFilter == entry.$1,
                      selectedColor: entry.$3?.withValues(alpha: 0.18),
                      onSelected: (_) =>
                          setState(() => _statusFilter = entry.$1),
                    ),
                  ),
                const VerticalDivider(width: 12),
                FilterChip(
                  avatar: const Icon(Icons.label_outline, size: 16),
                  label: Text(
                    _selectedTag == null
                        ? 'Thẻ chủ đề'
                        : 'Thẻ: ${_selectedTag!.name}',
                  ),
                  selected: _selectedTag != null,
                  onSelected: (_) => _pickTagFilter(),
                  onDeleted: _selectedTag != null
                      ? () => setState(() => _selectedTag = null)
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // List of Headwords
          Expanded(
            child: StreamBuilder<List<Headword>>(
              stream: widget.vocabRepo.watchHeadwords(filter),
              builder: (context, snapshot) {
                // Spinner only before the first result: while a changed filter
                // loads, keep showing the previous list instead of flashing.
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final items = snapshot.data ?? [];
                if (items.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.menu_book_outlined,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          filter.hasActiveFilter
                              ? 'Không tìm thấy từ nào phù hợp.'
                              : 'Chưa có từ vựng nào.',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final hw = items[index];

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (ctx) => HeadwordDetailScreen(
                                headwordId: hw.id,
                                vocabRepo: widget.vocabRepo,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            hw.spelling,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (hw.cefrLevel != null) ...[
                                          const SizedBox(width: 8),
                                          CefrBadge(level: hw.cefrLevel),
                                        ],
                                      ],
                                    ),
                                    if (hw.notes != null &&
                                        hw.notes!.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        hw.notes!,
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 13,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: Colors.grey,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  ),
  floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-vocab-list',
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) => HeadwordFormScreen(vocabRepo: widget.vocabRepo),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Thêm từ mới'),
      ),
    );
  }
}
