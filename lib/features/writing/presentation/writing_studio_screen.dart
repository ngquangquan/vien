import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/writing_repository.dart';
import '../domain/writing_linter.dart';
import '../domain/writing_templates.dart';

enum _WritingComposeMode { fsrsWords, templates }

/// Active Writing Studio & Daily Micro-Journal (100% offline):
/// 1. **FSRS Words Mode**: pulls 2–3 recently studied words + 1 recommended
///    grammar structure with live inflection-aware checkmarks.
/// 2. **Real-Life Templates Mode**: 12 curated templates (emails, messages,
///    reviews, proposals) with checklists, clickable starter frames, and
///    collapsible model answers.
/// 3. **Offline Grammar Linter**: detects 13+ common Vietnamese-learner writing
///    mistakes with explanations and 1-tap auto-fix.
/// 4. **Editable Journal**: listen via TTS, re-open & edit saved entries, or delete.
class WritingStudioScreen extends StatefulWidget {
  final WritingRepository writingRepo;
  final SettingsRepository? settingsRepo;

  const WritingStudioScreen({
    super.key,
    required this.writingRepo,
    this.settingsRepo,
  });

  @override
  State<WritingStudioScreen> createState() => _WritingStudioScreenState();
}

class _WritingStudioScreenState extends State<WritingStudioScreen>
    with SingleTickerProviderStateMixin {
  static const List<String> _cefrFilters = ['A1', 'A2', 'B1', 'B2', 'C1'];

  late final TabController _tabController;
  final TextEditingController _controller = TextEditingController();

  _WritingComposeMode _composeMode = _WritingComposeMode.fsrsWords;
  String? _templateCefrFilter;
  int _templateIndex = 0;
  bool _showTemplateSample = false;

  WritingPrompt? _prompt;
  WritingDraftEvaluation? _lastEval;
  List<WritingJournalEntry> _entries = [];
  WritingJournalEntry? _editingEntry;
  bool _isLoading = true;
  bool _savedCurrent = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadInitial();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _controller.dispose();
    try {
      TtsService().stop();
    } catch (_) {}
    super.dispose();
  }

  List<WritingTemplate> get _filteredTemplates {
    final list = WritingTemplate.byCefr(_templateCefrFilter);
    return list.isEmpty ? WritingTemplate.templates : list;
  }

  WritingTemplate get _activeTemplate {
    final list = _filteredTemplates;
    return list[_templateIndex % list.length];
  }

  List<WritingTargetWord> get _activeTargets {
    if (_editingEntry != null) {
      return [
        for (final w in _editingEntry!.targetWords)
          WritingTargetWord(
            spelling: w,
            meaningVi: '',
            partOfSpeech: '',
            acceptedForms: WritingRepository.buildAcceptedForms(w),
          ),
      ];
    }
    if (_composeMode == _WritingComposeMode.templates) {
      return _activeTemplate.targetKeywords;
    }
    return _prompt?.targets ?? const [];
  }

  Future<void> _loadInitial() async {
    setState(() => _isLoading = true);
    List<String> vocabCefr = const [];
    List<String> grammarCefr = const [];
    if (widget.settingsRepo != null) {
      final prefs = await widget.settingsRepo!.getPreferences();
      vocabCefr = prefs.preferredCefr;
      grammarCefr = prefs.preferredGrammarCefr;
    }
    final prompt = await widget.writingRepo.generatePrompt(
      preferredCefr: vocabCefr,
      preferredGrammarCefr: grammarCefr,
    );
    final entries = await widget.writingRepo.getEntries();
    if (!mounted) return;
    setState(() {
      _prompt = prompt;
      _entries = entries;
      _lastEval = null;
      _savedCurrent = false;
      _editingEntry = null;
      _isLoading = false;
    });
  }

  Future<void> _refreshPrompt() async {
    _controller.clear();
    if (_composeMode == _WritingComposeMode.templates) {
      setState(() {
        _templateIndex = (_templateIndex + 1) % _filteredTemplates.length;
        _showTemplateSample = false;
        _lastEval = null;
        _savedCurrent = false;
        _editingEntry = null;
      });
      return;
    }
    await _loadInitial();
  }

  void _insertStarterFrame(String frame) {
    final clean = frame.replaceAll('...', '').trim();
    final current = _controller.text.trimRight();
    final nextText = current.isEmpty ? '$clean ' : '$current\n$clean ';
    _controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
    setState(() => _savedCurrent = false);
  }

  void _applyQuickFix(WritingLintIssue issue) {
    final fixed = applyLintFix(_controller.text, issue);
    if (fixed == _controller.text) return;
    _controller.value = TextEditingValue(
      text: fixed,
      selection: TextSelection.collapsed(offset: fixed.length),
    );
    setState(() {
      _savedCurrent = false;
      if (_lastEval != null) {
        _lastEval = widget.writingRepo.evaluateDraft(
          text: fixed,
          targets: _activeTargets,
        );
      }
    });
  }

  Future<void> _checkAndSave() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final targets = _activeTargets;
    final eval = widget.writingRepo.evaluateDraft(text: text, targets: targets);

    if (_editingEntry != null) {
      await widget.writingRepo.updateEntry(
        id: _editingEntry!.id,
        text: text,
        targets: targets,
      );
    } else {
      final effectivePrompt = _composeMode == _WritingComposeMode.templates
          ? WritingPrompt(
              targets: _activeTemplate.targetKeywords,
              grammarTitle:
                  '${_activeTemplate.category} · ${_activeTemplate.cefrLevel}',
            )
          : (_prompt ?? WritingPrompt(targets: targets));
      await widget.writingRepo.saveEntry(
        prompt: effectivePrompt,
        text: text,
        templateTitle: _composeMode == _WritingComposeMode.templates
            ? _activeTemplate.titleVi
            : null,
      );
    }

    final entries = await widget.writingRepo.getEntries();
    if (!mounted) return;
    final wasEditing = _editingEntry != null;
    setState(() {
      _lastEval = eval;
      _entries = entries;
      _savedCurrent = true;
      _editingEntry = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wasEditing
              ? 'Đã cập nhật bài viết trong Sổ viết!'
              : 'Đã lưu đoạn viết vào Sổ câu tự viết!',
        ),
      ),
    );
  }

  void _startEditingEntry(WritingJournalEntry entry) {
    _controller.value = TextEditingValue(
      text: entry.text,
      selection: TextSelection.collapsed(offset: entry.text.length),
    );
    final entryTargets = [
      for (final w in entry.targetWords)
        WritingTargetWord(
          spelling: w,
          meaningVi: '',
          partOfSpeech: '',
          acceptedForms: WritingRepository.buildAcceptedForms(w),
        ),
    ];
    setState(() {
      _editingEntry = entry;
      _savedCurrent = false;
      _lastEval = widget.writingRepo.evaluateDraft(
        text: entry.text,
        targets: entryTargets,
      );
    });
    _tabController.animateTo(0);
  }

  void _showWordMeaning(WritingTargetWord word) {
    try {
      TtsService().speak(word.spelling);
    } catch (_) {}
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(
          '${word.spelling} (${word.partOfSpeech}): ${word.meaningVi}',
        ),
      ),
    );
  }

  String _formatDate(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm · $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Luyện Viết & Nhật ký'),
        actions: [
          IconButton(
            onPressed: _refreshPrompt,
            tooltip: _composeMode == _WritingComposeMode.templates
                ? 'Chuyển mẫu viết khác'
                : 'Đổi bộ từ gợi ý mới',
            icon: const Icon(Icons.shuffle),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            const Tab(icon: Icon(Icons.edit_note_rounded), text: 'Viết bài'),
            Tab(
              icon: const Icon(Icons.book_outlined),
              text: 'Sổ viết (${_entries.length})',
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildComposeTab(context),
                  _buildJournalTab(context),
                ],
              ),
      ),
    );
  }

  Widget _buildComposeTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prompt = _prompt;
    if (prompt == null && _composeMode == _WritingComposeMode.fsrsWords) {
      return const Center(child: Text('Không tạo được đề viết.'));
    }

    final currentText = _controller.text;
    final liveTokens = WritingRepository.extractWordTokens(currentText);
    final liveFullText = WritingRepository.normalizeFullText(currentText);
    final liveIssues = lintEnglishWriting(currentText);
    final wordCount = currentText
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;

    return SingleChildScrollView(
      child: ResponsiveContainer(
        maxWidth: 740,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editingEntry != null) ...[
                Card(
                  color: AppTheme.amberColor.withValues(alpha: 0.12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: AppTheme.amberColor,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Đang chỉnh sửa bài viết từ Sổ viết',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                _controller.clear();
                                setState(() {
                                  _editingEntry = null;
                                  _lastEval = null;
                                });
                              },
                              child: const Text('Hủy sửa'),
                            ),
                          ],
                        ),
                        if (_editingEntry!.templateTitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _editingEntry!.templateTitle!,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                        if (_activeTargets.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          _buildTargetWordChips(
                            context,
                            targets: _activeTargets,
                            liveTokens: liveTokens,
                            liveFullText: liveFullText,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ] else ...[
                // Mode switcher: FSRS Words vs Real-Life Templates
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.auto_awesome_outlined, size: 16),
                      label: const Text('Từ vựng FSRS'),
                      selected: _composeMode == _WritingComposeMode.fsrsWords,
                      onSelected: (_) {
                        if (_composeMode == _WritingComposeMode.fsrsWords) {
                          return;
                        }
                        setState(() {
                          _composeMode = _WritingComposeMode.fsrsWords;
                          _lastEval = null;
                          _savedCurrent = false;
                        });
                      },
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.description_outlined, size: 16),
                      label: Text(
                        'Mẫu viết thực tế (${WritingTemplate.templates.length})',
                      ),
                      selected: _composeMode == _WritingComposeMode.templates,
                      onSelected: (_) {
                        if (_composeMode == _WritingComposeMode.templates) {
                          return;
                        }
                        setState(() {
                          _composeMode = _WritingComposeMode.templates;
                          _showTemplateSample = false;
                          _lastEval = null;
                          _savedCurrent = false;
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (_composeMode == _WritingComposeMode.fsrsWords)
                  _buildFsrsPromptCard(
                    context,
                    prompt: prompt!,
                    liveTokens: liveTokens,
                    liveFullText: liveFullText,
                  )
                else
                  _buildTemplatePromptCard(
                    context,
                    liveTokens: liveTokens,
                    liveFullText: liveFullText,
                  ),
              ],

              const SizedBox(height: 12),

              TextField(
                controller: _controller,
                maxLines: 6,
                minLines: 4,
                onChanged: (_) => setState(() => _savedCurrent = false),
                decoration: InputDecoration(
                  hintText: _composeMode == _WritingComposeMode.templates
                      ? 'Viết đoạn tiếng Anh theo mẫu trên (chạm khung câu để chèn nhanh)...'
                      : 'Viết 2–4 câu tiếng Anh tự nhiên sử dụng các từ trên (VD: về ngày hôm nay của bạn)...',
                  alignLabelWithHint: true,
                  counterText:
                      '$wordCount từ${liveIssues.isNotEmpty ? ' · ${liveIssues.length} gợi ý sửa' : ''}',
                ),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: currentText.trim().isEmpty
                        ? null
                        : () {
                            try {
                              TtsService().speak(currentText.trim());
                            } catch (_) {}
                          },
                    icon: const Icon(Icons.volume_up_outlined, size: 18),
                    label: const Text('Nghe lại'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: currentText.trim().isEmpty
                          ? null
                          : _checkAndSave,
                      icon: Icon(
                        _savedCurrent ? Icons.check : Icons.save_outlined,
                      ),
                      label: Text(
                        _editingEntry != null
                            ? 'Lưu thay đổi bài viết'
                            : (_savedCurrent
                                  ? 'Đã lưu vào Sổ viết'
                                  : 'Kiểm tra & Lưu bài viết'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),

              // Offline Rule-Based Grammar Linter Panel
              if (liveIssues.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  color: AppTheme.redColor.withValues(alpha: 0.06),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: AppTheme.redColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.spellcheck_rounded,
                              size: 18,
                              color: AppTheme.redColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Kiểm tra lỗi viết offline (${liveIssues.length} gợi ý)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                  color: AppTheme.redColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final issue in liveIssues.take(6))
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: cs.outlineVariant),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.redColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        issue.snippet,
                                        style: const TextStyle(
                                          color: AppTheme.redColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    if (issue.suggestion.isNotEmpty) ...[
                                      const Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 14,
                                        color: Colors.grey,
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.greenColor.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          issue.suggestion,
                                          style: const TextStyle(
                                            color: AppTheme.greenColor,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (issue.canAutoFix)
                                      ActionChip(
                                        visualDensity: VisualDensity.compact,
                                        avatar: const Icon(
                                          Icons.auto_fix_high,
                                          size: 14,
                                          color: AppTheme.primaryColor,
                                        ),
                                        label: const Text(
                                          'Sửa nhanh',
                                          style: TextStyle(fontSize: 11.5),
                                        ),
                                        onPressed: () => _applyQuickFix(issue),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  issue.explanationVi,
                                  style: TextStyle(
                                    fontSize: 12.5,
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
              ],

              if (_lastEval != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color:
                        (_lastEval!.allTargetsUsed &&
                                    _lastEval!.errorCount == 0
                                ? AppTheme.greenColor
                                : AppTheme.amberColor)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color:
                          _lastEval!.allTargetsUsed &&
                              _lastEval!.errorCount == 0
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
                            _lastEval!.allTargetsUsed &&
                                    _lastEval!.errorCount == 0
                                ? Icons.check_circle
                                : Icons.info_outline,
                            color:
                                _lastEval!.allTargetsUsed &&
                                    _lastEval!.errorCount == 0
                                ? AppTheme.greenColor
                                : AppTheme.amberColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Đã dùng ${_lastEval!.matchedSpellings.length}/${_lastEval!.matchedSpellings.length + _lastEval!.missingSpellings.length} từ mục tiêu · ${_lastEval!.wordCount} từ (${_lastEval!.sentenceCount} câu)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _lastEval!.feedbackVi,
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _refreshPrompt,
                  icon: const Icon(Icons.add_circle_outline),
                  label: Text(
                    _composeMode == _WritingComposeMode.templates
                        ? 'Thử mẫu viết thực tế tiếp theo'
                        : 'Viết bài mới với bộ từ khác',
                  ),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
      ),
    );
  }

  Widget _buildFsrsPromptCard(
    BuildContext context, {
    required WritingPrompt prompt,
    required Set<String> liveTokens,
    required String liveFullText,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: AppTheme.primaryColor.withValues(alpha: 0.07),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Thử thách viết 2–4 câu dùng các từ mục tiêu:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
            ),
            const SizedBox(height: 4),
            Text(
              'Chạm vào từng từ để nghe & xem nghĩa. Hỗ trợ tự nhận cả dạng chia (-s, -ed, -ing, bất quy tắc).',
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            _buildTargetWordChips(
              context,
              targets: prompt.targets,
              liveTokens: liveTokens,
              liveFullText: liveFullText,
            ),
            if (prompt.grammarTitle != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surface.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ngữ pháp gợi ý: ${prompt.grammarTitle}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: Color(0xFFBE185D),
                      ),
                    ),
                    if (prompt.grammarFormula != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        prompt.grammarFormula!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTemplatePromptCard(
    BuildContext context, {
    required Set<String> liveTokens,
    required String liveFullText,
  }) {
    final cs = Theme.of(context).colorScheme;
    final list = _filteredTemplates;
    final tpl = _activeTemplate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Tất cả'),
                selected: _templateCefrFilter == null,
                onSelected: (_) {
                  if (_templateCefrFilter == null) return;
                  setState(() {
                    _templateCefrFilter = null;
                    _templateIndex = 0;
                    _showTemplateSample = false;
                  });
                },
              ),
              for (final lvl in _cefrFilters) ...[
                const SizedBox(width: 6),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(lvl),
                  selected: _templateCefrFilter == lvl,
                  onSelected: (_) {
                    if (_templateCefrFilter == lvl) return;
                    setState(() {
                      _templateCefrFilter = lvl;
                      _templateIndex = 0;
                      _showTemplateSample = false;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: AppTheme.primaryColor.withValues(alpha: 0.07),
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
                    CefrBadge(level: tpl.cefrLevel),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        tpl.category,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    Text(
                      'Mẫu ${(_templateIndex % list.length) + 1}/${list.length}',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  tpl.titleVi,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tpl.taskVi,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Ý cần có:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                const SizedBox(height: 4),
                for (final item in tpl.checklistVi)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text('• $item', style: const TextStyle(fontSize: 12.5)),
                  ),
                const SizedBox(height: 10),
                const Text(
                  'Từ khóa nên dùng:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                _buildTargetWordChips(
                  context,
                  targets: tpl.targetKeywords,
                  liveTokens: liveTokens,
                  liveFullText: liveFullText,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Khung câu gợi ý (chạm để chèn vào bài viết):',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                for (final frame in tpl.starterFrames)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _insertStarterFrame(frame),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.add_circle_outline,
                              size: 16,
                              color: AppTheme.primaryColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                frame,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(
                        () => _showTemplateSample = !_showTemplateSample,
                      ),
                      icon: Icon(
                        _showTemplateSample
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 17,
                      ),
                      label: Text(
                        _showTemplateSample
                            ? 'Ẩn bài mẫu'
                            : 'Xem bài mẫu tham khảo',
                      ),
                    ),
                    if (list.length > 1)
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _templateIndex = (_templateIndex + 1) % list.length;
                          _showTemplateSample = false;
                        }),
                        icon: const Icon(Icons.skip_next_rounded, size: 18),
                        label: const Text('Mẫu khác'),
                      ),
                  ],
                ),
                if (_showTemplateSample) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cs.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Bài mẫu tham khảo:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                            SpeakButton(text: tpl.sampleEn, iconSize: 19),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tpl.sampleEn,
                          style: const TextStyle(fontSize: 13.5, height: 1.45),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tpl.sampleVi,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTargetWordChips(
    BuildContext context, {
    required List<WritingTargetWord> targets,
    required Set<String> liveTokens,
    required String liveFullText,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final target in targets)
          Builder(
            builder: (_) {
              final used = target.isUsedIn(
                liveTokens,
                normalizedFullText: liveFullText,
              );
              return ActionChip(
                avatar: Icon(
                  used ? Icons.check_circle : Icons.volume_up_outlined,
                  size: 17,
                  color: used ? AppTheme.greenColor : AppTheme.primaryColor,
                ),
                backgroundColor: used
                    ? AppTheme.greenColor.withValues(alpha: 0.14)
                    : null,
                side: BorderSide(
                  color: used ? AppTheme.greenColor : cs.outlineVariant,
                ),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      target.spelling,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: used ? AppTheme.greenColor : cs.onSurface,
                      ),
                    ),
                    if (target.cefrLevel != null) ...[
                      const SizedBox(width: 6),
                      CefrBadge(level: target.cefrLevel),
                    ],
                  ],
                ),
                onPressed: () => _showWordMeaning(target),
              );
            },
          ),
      ],
    );
  }

  Widget _buildJournalTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.book_outlined, size: 54, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              const Text(
                'Sổ viết của bạn đang trống.\nHãy viết 2–3 câu đầu tiên ở tab "Viết bài" nhé!',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: ResponsiveContainer(
        maxWidth: 740,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in _entries)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_formatDate(entry.createdAtMs)} · ${entry.wordCount} từ',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            SpeakButton(text: entry.text, iconSize: 20),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Chỉnh sửa bài viết',
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: AppTheme.primaryColor,
                              ),
                              onPressed: () => _startEditingEntry(entry),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Xóa bài viết',
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: AppTheme.redColor,
                              ),
                              onPressed: () async {
                                await widget.writingRepo.deleteEntry(entry.id);
                                final updated = await widget.writingRepo
                                    .getEntries();
                                if (!mounted) return;
                                setState(() {
                                  _entries = updated;
                                  if (_editingEntry?.id == entry.id) {
                                    _editingEntry = null;
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                        if (entry.templateTitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            entry.templateTitle!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          entry.text,
                          style: const TextStyle(fontSize: 15, height: 1.5),
                        ),
                        if (entry.targetWords.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final w in entry.targetWords)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        (entry.matchedWords.contains(w)
                                                ? AppTheme.greenColor
                                                : Colors.grey)
                                            .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    entry.matchedWords.contains(w)
                                        ? '✓ $w'
                                        : w,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: entry.matchedWords.contains(w)
                                          ? AppTheme.greenColor
                                          : cs.onSurfaceVariant,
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
            ],
          ),
      ),
    );
  }
}
