import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../settings/data/settings_repository.dart';
import '../data/writing_repository.dart';

/// Active Writing Studio & Daily Micro-Journal:
/// - Pulls 2–3 recently studied FSRS words + 1 recommended grammar structure.
/// - Live green checkmarks on target words as the learner types (inflection-aware!).
/// - Offline feedback + TTS playback of the user's own sentences + persistent Journal tab.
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

class _WritingStudioScreenState extends State<WritingStudioScreen> {
  final TextEditingController _controller = TextEditingController();
  WritingPrompt? _prompt;
  WritingDraftEvaluation? _lastEval;
  List<WritingJournalEntry> _entries = [];
  bool _isLoading = true;
  bool _savedCurrent = false;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _controller.dispose();
    try {
      TtsService().stop();
    } catch (_) {}
    super.dispose();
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
      _isLoading = false;
    });
  }

  Future<void> _refreshPrompt() async {
    _controller.clear();
    await _loadInitial();
  }

  Future<void> _checkAndSave() async {
    final prompt = _prompt;
    final text = _controller.text.trim();
    if (prompt == null || text.isEmpty) return;

    final eval = widget.writingRepo.evaluateDraft(
      text: text,
      targets: prompt.targets,
    );
    await widget.writingRepo.saveEntry(prompt: prompt, text: text);
    final entries = await widget.writingRepo.getEntries();
    if (!mounted) return;
    setState(() {
      _lastEval = eval;
      _entries = entries;
      _savedCurrent = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã lưu đoạn viết vào Sổ câu tự viết!')),
    );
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
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Luyện Viết & Nhật ký'),
          actions: [
            IconButton(
              onPressed: _refreshPrompt,
              tooltip: 'Đổi bộ từ gợi ý mới',
              icon: const Icon(Icons.shuffle),
            ),
          ],
          bottom: TabBar(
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
                  children: [
                    _buildComposeTab(context),
                    _buildJournalTab(context),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildComposeTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prompt = _prompt;
    if (prompt == null) {
      return const Center(child: Text('Không tạo được đề viết.'));
    }

    final currentText = _controller.text;
    final liveTokens = WritingRepository.extractWordTokens(currentText);
    final liveFullText = WritingRepository.normalizeFullText(currentText);
    final wordCount = currentText
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ResponsiveContainer(
          maxWidth: 740,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                color: AppTheme.primaryColor.withValues(alpha: 0.07),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Thử thách viết 2–4 câu dùng các từ mục tiêu:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Chạm vào từng từ để nghe & xem nghĩa. Hỗ trợ tự nhận cả dạng chia (-s, -ed, -ing, bất quy tắc).',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final target in prompt.targets)
                            Builder(
                              builder: (_) {
                                final used = target.isUsedIn(
                                  liveTokens,
                                  normalizedFullText: liveFullText,
                                );
                                return ActionChip(
                                  avatar: Icon(
                                    used
                                        ? Icons.check_circle
                                        : Icons.volume_up_outlined,
                                    size: 17,
                                    color: used
                                        ? AppTheme.greenColor
                                        : AppTheme.primaryColor,
                                  ),
                                  backgroundColor: used
                                      ? AppTheme.greenColor.withValues(
                                          alpha: 0.14,
                                        )
                                      : null,
                                  side: BorderSide(
                                    color: used
                                        ? AppTheme.greenColor
                                        : cs.outlineVariant,
                                  ),
                                  label: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        target.spelling,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: used
                                              ? AppTheme.greenColor
                                              : cs.onSurface,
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
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _controller,
                maxLines: 6,
                minLines: 4,
                onChanged: (_) => setState(() => _savedCurrent = false),
                decoration: InputDecoration(
                  hintText:
                      'Viết 2–4 câu tiếng Anh tự nhiên sử dụng các từ trên (VD: về ngày hôm nay của bạn)...',
                  alignLabelWithHint: true,
                  counterText: '$wordCount từ',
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
                        _savedCurrent
                            ? 'Đã lưu vào Sổ viết'
                            : 'Kiểm tra & Lưu bài viết',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),

              if (_lastEval != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color:
                        (_lastEval!.allTargetsUsed
                                ? AppTheme.greenColor
                                : AppTheme.amberColor)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _lastEval!.allTargetsUsed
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
                            _lastEval!.allTargetsUsed
                                ? Icons.check_circle
                                : Icons.info_outline,
                            color: _lastEval!.allTargetsUsed
                                ? AppTheme.greenColor
                                : AppTheme.amberColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Đã dùng ${_lastEval!.matchedSpellings.length}/${prompt.targets.length} từ mục tiêu · ${_lastEval!.wordCount} từ',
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
                  label: const Text('Viết bài mới với bộ từ khác'),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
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

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ResponsiveContainer(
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
                            Text(
                              _formatDate(entry.createdAtMs),
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '· ${entry.wordCount} từ',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            SpeakButton(text: entry.text, iconSize: 20),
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
                                setState(() => _entries = updated);
                              },
                            ),
                          ],
                        ),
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
      ],
    );
  }
}
