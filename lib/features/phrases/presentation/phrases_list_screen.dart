import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../data/phrases_repository.dart';
import '../domain/models/phrase_models.dart';
import 'phrase_detail_screen.dart';
import 'phrase_form_screen.dart';

class PhrasesListScreen extends StatefulWidget {
  final PhrasesRepository phrasesRepo;

  const PhrasesListScreen({super.key, required this.phrasesRepo});

  @override
  State<PhrasesListScreen> createState() => _PhrasesListScreenState();
}

class _PhrasesListScreenState extends State<PhrasesListScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _selectedType;
  String? _selectedCefr;
  bool _onlyArchived = false;
  LearningStatusFilter _statusFilter = LearningStatusFilter.all;

  final List<String> _cefrList = ['A1', 'A2', 'B1', 'B2', 'C1'];
  final List<String> _types = [
    'idiom',
    'collocation',
    'phrasal_verb',
    'slang',
    'expression',
  ];

  Timer? _searchDebounce;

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

  PhraseFilter _buildFilter() {
    return PhraseFilter(
      query: _searchQuery,
      phraseTypes: _selectedType != null ? [_selectedType!] : const [],
      cefrLevels: _selectedCefr != null ? [_selectedCefr!] : const [],
      onlyArchived: _onlyArchived,
      statusFilter: _statusFilter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = _buildFilter();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thành ngữ & Cụm từ'),
        actions: [
          IconButton(
            icon: Icon(
              _onlyArchived ? Icons.archive : Icons.archive_outlined,
              color: _onlyArchived ? AppTheme.primaryColor : null,
            ),
            tooltip: _onlyArchived
                ? 'Xem cụm từ đang học'
                : 'Xem mục đã lưu trữ',
            onPressed: () => setState(() => _onlyArchived = !_onlyArchived),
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
              Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Tìm kiếm thành ngữ, phrasal verb...',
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

          // Types & CEFR Filter Pills
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterChip(
                  label: const Text('Tất cả'),
                  selected: _selectedType == null,
                  onSelected: (_) => setState(() => _selectedType = null),
                ),
                const SizedBox(width: 8),
                ..._types.map((t) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(t.replaceAll('_', ' ').toUpperCase()),
                      selected: _selectedType == t,
                      onSelected: (sel) =>
                          setState(() => _selectedType = sel ? t : null),
                    ),
                  );
                }),
                const VerticalDivider(width: 16),
                FilterChip(
                  label: const Text('Mọi CEFR'),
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
                      selectedColor: AppTheme.getCefrColor(
                        c,
                      ).withValues(alpha: 0.2),
                      onSelected: (sel) =>
                          setState(() => _selectedCefr = sel ? c : null),
                    ),
                  );
                }),
              ],
            ),
          ),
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
              ],
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: StreamBuilder<List<Phrase>>(
              stream: widget.phrasesRepo.watchPhrases(filter),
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
                          Icons.format_quote_outlined,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          filter.hasActiveFilter
                              ? 'Không tìm thấy cụm từ nào phù hợp.'
                              : 'Chưa có thành ngữ nào.',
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
                    final phr = items[index];

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (ctx) => PhraseDetailScreen(
                                phraseId: phr.id,
                                phrasesRepo: widget.phrasesRepo,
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
                                            phr.phrase,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (phr.cefrLevel != null) ...[
                                          const SizedBox(width: 8),
                                          CefrBadge(level: phr.cefrLevel),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.accentColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        phr.phraseType.toUpperCase(),
                                        style: const TextStyle(
                                          color: AppTheme.accentColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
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
        heroTag: 'fab-phrases-list',
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (ctx) =>
                  PhraseFormScreen(phrasesRepo: widget.phrasesRepo),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Thêm cụm từ'),
      ),
    );
  }
}
