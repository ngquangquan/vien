import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../vocabulary/data/vocabulary_repository.dart';
import '../../vocabulary/presentation/headword_detail_screen.dart';
import '../data/reading_repository.dart';
import '../domain/reading_models.dart';

class ReadingDetailScreen extends StatefulWidget {
  final ReadingPassage passage;
  final ReadingRepository readingRepo;
  final VocabularyRepository vocabRepo;
  final bool initialListeningMode;

  const ReadingDetailScreen({
    super.key,
    required this.passage,
    required this.readingRepo,
    required this.vocabRepo,
    this.initialListeningMode = false,
  });

  @override
  State<ReadingDetailScreen> createState() => _ReadingDetailScreenState();
}

class _ReadingDetailScreenState extends State<ReadingDetailScreen> {
  static final RegExp _tokenPattern = RegExp(r"([A-Za-z]+(?:['’][A-Za-z]+)*|[^A-Za-z]+)");

  Map<String, ReadingWordHighlight> _highlights = const {};
  PassageVocabCoverage? _vocabCoverage;
  final List<TapGestureRecognizer> _recognizers = [];

  bool _showVietnamese = false;
  bool _slowAudio = false;
  bool _isSpeakingPassage = false;
  int? _speakingParagraphIndex;
  int _speakRunId = 0;
  late bool _hideTextForListening;
  TtsAccent _accent = TtsAccent.us;

  // Comprehension quiz state
  final Map<String, int> _selectedAnswers = {};
  bool _quizSubmitted = false;

  @override
  void initState() {
    super.initState();
    _hideTextForListening = widget.initialListeningMode;
    _loadHighlights();
  }

  @override
  void dispose() {
    _speakRunId++;
    _disposeRecognizers();
    TtsService().stop();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  Future<void> _loadHighlights() async {
    final map = await widget.readingRepo.getTrackedWordHighlights();
    PassageVocabCoverage? coverage = _vocabCoverage;
    if (!_hideTextForListening) {
      coverage = await widget.readingRepo.analyzePassageVocabulary(
        widget.passage,
      );
    }
    if (!mounted) return;
    setState(() {
      _highlights = map;
      _vocabCoverage = coverage;
    });
  }

  Future<void> _setHideTextForListening(bool hide) async {
    setState(() => _hideTextForListening = hide);
    if (!hide && _vocabCoverage == null) {
      final coverage = await widget.readingRepo.analyzePassageVocabulary(
        widget.passage,
      );
      if (!mounted) return;
      setState(() => _vocabCoverage = coverage);
    }
  }

  List<({int paragraphIndex, String text})> _buildSpeakableChunks() {
    final chunks = <({int paragraphIndex, String text})>[];
    for (var pIdx = 0; pIdx < widget.passage.paragraphs.length; pIdx++) {
      final text = widget.passage.paragraphs[pIdx].en.trim();
      if (text.isEmpty) continue;
      if (text.length <= 1200) {
        chunks.add((paragraphIndex: pIdx, text: text));
        continue;
      }
      // Split very long pasted paragraphs by sentence so Android TTS buffer
      // limits (~4000 chars) are never hit and Stop responds quickly.
      final sentences = text.split(RegExp(r'(?<=[.!?])\s+'));
      final buf = StringBuffer();
      for (final s in sentences) {
        if (buf.length + s.length > 900 && buf.isNotEmpty) {
          chunks.add((paragraphIndex: pIdx, text: buf.toString().trim()));
          buf.clear();
        }
        buf.write(s);
        buf.write(' ');
      }
      if (buf.isNotEmpty) {
        chunks.add((paragraphIndex: pIdx, text: buf.toString().trim()));
      }
    }
    return chunks;
  }

  Future<void> _toggleSpeakPassage() async {
    if (_isSpeakingPassage) {
      _speakRunId++;
      await TtsService().stop();
      if (mounted) {
        setState(() {
          _isSpeakingPassage = false;
          _speakingParagraphIndex = null;
        });
      }
      return;
    }
    final runId = ++_speakRunId;
    final chunks = _buildSpeakableChunks();
    if (chunks.isEmpty) return;

    setState(() {
      _isSpeakingPassage = true;
      _speakingParagraphIndex = chunks.first.paragraphIndex;
    });
    for (var i = 0; i < chunks.length; i++) {
      if (!mounted || _speakRunId != runId) return;
      if (_speakingParagraphIndex != chunks[i].paragraphIndex) {
        setState(() => _speakingParagraphIndex = chunks[i].paragraphIndex);
      }
      await TtsService().speakAndWait(
        chunks[i].text,
        accent: _accent,
        customRate: _slowAudio ? 0.38 : 0.5,
      );
      if (!mounted || _speakRunId != runId) return;
      if (i + 1 < chunks.length) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }
    if (mounted && _speakRunId == runId) {
      setState(() {
        _isSpeakingPassage = false;
        _speakingParagraphIndex = null;
      });
    }
  }

  Future<void> _speakSingleParagraph(int paragraphIndex) async {
    if (paragraphIndex < 0 || paragraphIndex >= widget.passage.paragraphs.length) {
      return;
    }
    if (_isSpeakingPassage && _speakingParagraphIndex == paragraphIndex) {
      await _toggleSpeakPassage();
      return;
    }
    final text = widget.passage.paragraphs[paragraphIndex].en.trim();
    if (text.isEmpty) return;
    final runId = ++_speakRunId;
    await TtsService().stop();
    if (!mounted || _speakRunId != runId) return;
    setState(() {
      _isSpeakingPassage = true;
      _speakingParagraphIndex = paragraphIndex;
    });
    await TtsService().speakAndWait(
      text,
      accent: _accent,
      customRate: _slowAudio ? 0.38 : 0.5,
    );
    if (mounted && _speakRunId == runId) {
      setState(() {
        _isSpeakingPassage = false;
        _speakingParagraphIndex = null;
      });
    }
  }

  Future<void> _batchAddNewWords(List<WordLookupResult> words) async {
    final batch = words.take(3).toList();
    if (batch.isEmpty) return;
    final count = await widget.readingRepo.addManyToWorkingSet(
      batch.map((w) => w.primaryStudyItemId),
    );
    if (!mounted) return;
    await _loadHighlights();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Đã thêm $count từ mới (${batch.map((w) => w.spelling).join(', ')}) vào nhóm học FSRS!',
        ),
      ),
    );
  }

  Future<void> _onTapWord(String token) async {
    final lookup = await widget.readingRepo.lookupWord(token);
    if (!mounted) return;

    if (lookup == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không tìm thấy "$token" trong từ điển offline.'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    var addedToWorking = lookup.inWorkingSet;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final cs = Theme.of(ctx).colorScheme;
          final statusText = switch (lookup.status) {
            'mastered' => 'Thuần thục',
            'review' => 'Đang ôn tập',
            'learning' => 'Đang học',
            _ => 'Từ mới',
          };
          final statusColor = switch (lookup.status) {
            'mastered' => AppTheme.greenColor,
            'review' => AppTheme.primaryColor,
            'learning' => AppTheme.amberColor,
            _ => Colors.grey,
          };

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    lookup.spelling,
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SpeakButton(text: lookup.spelling, iconSize: 24),
                              ],
                            ),
                            if (lookup.ipa != null && lookup.ipa!.isNotEmpty)
                              Text(
                                lookup.ipa!,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (lookup.cefrLevel != null)
                        CefrBadge(level: lookup.cefrLevel),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Chip(
                        label: Text(lookup.partOfSpeech.toUpperCase()),
                        visualDensity: VisualDensity.compact,
                      ),
                      Chip(
                        label: Text(statusText),
                        backgroundColor: statusColor.withValues(alpha: 0.14),
                        labelStyle: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      if (lookup.isLeech)
                        Chip(
                          label: const Text('Từ khó'),
                          backgroundColor: AppTheme.redColor.withValues(
                            alpha: 0.14,
                          ),
                          labelStyle: const TextStyle(
                            color: AppTheme.redColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (lookup.meaningVi?.trim().isNotEmpty == true) ...[
                    Text(
                      lookup.meaningVi!.trim(),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.accentColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    lookup.definitionEn,
                    style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: addedToWorking
                              ? null
                              : () async {
                                  await widget.readingRepo.addToWorkingSet(
                                    lookup.primaryStudyItemId,
                                  );
                                  if (ctx.mounted) {
                                    setSheetState(() => addedToWorking = true);
                                  }
                                  if (mounted) {
                                    _loadHighlights();
                                  }
                                },
                          icon: Icon(
                            addedToWorking
                                ? Icons.check_circle_outline
                                : Icons.add_circle_outline,
                          ),
                          label: Text(
                            addedToWorking
                                ? 'Đã ở trong nhóm học'
                                : 'Đưa vào nhóm học ngay',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => HeadwordDetailScreen(
                                headwordId: lookup.headwordId,
                                vocabRepo: widget.vocabRepo,
                              ),
                            ),
                          ).then((_) => _loadHighlights());
                        },
                        child: const Text('Chi tiết'),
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
  }

  TextSpan _buildInteractiveParagraph(BuildContext context, String text) {
    final cs = Theme.of(context).colorScheme;
    final keySet = widget.passage.keyWords.map((w) => w.toLowerCase()).toSet();
    final spans = <InlineSpan>[];

    for (final match in _tokenPattern.allMatches(text)) {
      final token = match.group(0)!;
      final isWord = RegExp(r'^[A-Za-z]').hasMatch(token);
      if (!isWord) {
        spans.add(TextSpan(text: token));
        continue;
      }

      final lower = token.toLowerCase().replaceAll('\u2019', "'");
      final highlight = _highlights[lower] ?? ReadingWordHighlight.none;
      final isKey = keySet.contains(lower);

      Color? bgColor;
      Color? textColor;
      TextDecoration? decoration;
      Color? decorationColor;

      switch (highlight) {
        case ReadingWordHighlight.leech:
          bgColor = AppTheme.redColor.withValues(alpha: 0.16);
          textColor = AppTheme.redColor;
          decoration = TextDecoration.underline;
          decorationColor = AppTheme.redColor;
        case ReadingWordHighlight.learning:
          bgColor = AppTheme.primaryColor.withValues(alpha: 0.12);
          textColor = AppTheme.primaryColor;
          decoration = TextDecoration.underline;
          decorationColor = AppTheme.primaryColor;
        case ReadingWordHighlight.mastered:
          decoration = TextDecoration.underline;
          decorationColor = AppTheme.greenColor.withValues(alpha: 0.45);
        case ReadingWordHighlight.none:
          if (isKey) {
            decoration = TextDecoration.underline;
            decorationColor = AppTheme.amberColor.withValues(alpha: 0.6);
          }
      }

      final recognizer = TapGestureRecognizer()
        ..onTap = () => _onTapWord(token);
      _recognizers.add(recognizer);

      spans.add(
        TextSpan(
          text: token,
          recognizer: recognizer,
          style: TextStyle(
            color: textColor ?? cs.onSurface,
            backgroundColor: bgColor,
            decoration: decoration,
            decorationColor: decorationColor,
            decorationStyle: highlight == ReadingWordHighlight.none && isKey
                ? TextDecorationStyle.dotted
                : TextDecorationStyle.solid,
          ),
        ),
      );
    }

    return TextSpan(
      style: TextStyle(fontSize: 16.5, height: 1.65, color: cs.onSurface),
      children: spans,
    );
  }

  Future<void> _submitQuiz() async {
    final questions = widget.passage.questions;
    var correct = 0;
    for (final q in questions) {
      if (_selectedAnswers[q.id] == q.correctIndex) correct++;
    }
    await widget.readingRepo.savePassageResult(
      passageId: widget.passage.id,
      correctCount: correct,
      totalCount: questions.length,
    );
    if (!mounted) return;
    setState(() {
      _quizSubmitted = true;
    });
    if (_hideTextForListening) {
      _setHideTextForListening(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final cs = Theme.of(context).colorScheme;
    final passage = widget.passage;
    final answeredAll =
        passage.questions.isNotEmpty &&
        passage.questions.every((q) => _selectedAnswers.containsKey(q.id));
    final correctCount = passage.questions
        .where((q) => _selectedAnswers[q.id] == q.correctIndex)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text(passage.topic),
        actions: [
          IconButton(
            onPressed: () => _setHideTextForListening(!_hideTextForListening),
            tooltip: _hideTextForListening
                ? 'Hiện văn bản (Transcript)'
                : 'Chế độ Nghe hiểu (Ẩn chữ)',
            icon: Icon(
              _hideTextForListening
                  ? Icons.visibility_outlined
                  : Icons.headphones_rounded,
              color: _hideTextForListening ? AppTheme.primaryColor : null,
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _showVietnamese = !_showVietnamese),
            tooltip: _showVietnamese ? 'Ẩn bản dịch' : 'Hiện bản dịch tiếng Việt',
            icon: Icon(
              _showVietnamese ? Icons.translate : Icons.translate_outlined,
              color: _showVietnamese ? AppTheme.primaryColor : null,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 760,
          expand: true,
          padding: EdgeInsets.zero,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(
                children: [
                  CefrBadge(level: passage.cefrLevel),
                  const SizedBox(width: 8),
                  Text(
                    '${passage.estimatedMinutes} phút đọc',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                passage.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              // Audio & Legend bar
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _toggleSpeakPassage,
                    icon: Icon(
                      _isSpeakingPassage
                          ? Icons.stop_rounded
                          : Icons.volume_up_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _isSpeakingPassage ? 'Dừng đọc' : 'Nghe toàn bài',
                    ),
                  ),
                  FilterChip(
                    label: Text(_slowAudio ? 'Tốc độ chậm' : 'Tốc độ chuẩn'),
                    selected: _slowAudio,
                    onSelected: (v) => setState(() => _slowAudio = v),
                  ),
                  FilterChip(
                    label: Text(_accent == TtsAccent.us ? 'Giọng US' : 'Giọng UK'),
                    selected: _accent == TtsAccent.uk,
                    onSelected: (v) => setState(
                      () => _accent = v ? TtsAccent.uk : TtsAccent.us,
                    ),
                  ),
                  FilterChip(
                    label: Text(
                      _hideTextForListening ? 'Đang ẩn chữ' : 'Nghe ẩn chữ',
                    ),
                    selected: _hideTextForListening,
                    onSelected: _setHideTextForListening,
                  ),
                ],
              ),
              if (!_hideTextForListening) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _legendDot(AppTheme.primaryColor, 'Từ đang học'),
                    _legendDot(AppTheme.redColor, 'Từ khó'),
                    _legendDot(AppTheme.greenColor, 'Đã thuộc'),
                    _legendDot(AppTheme.amberColor, 'Từ khóa bài'),
                  ],
                ),
                if (_vocabCoverage != null &&
                    _vocabCoverage!.totalDictionaryWords > 0) ...[
                  const SizedBox(height: 12),
                  _buildVocabCoverageCard(context, _vocabCoverage!),
                ],
              ],
              const SizedBox(height: 14),

              // Interactive paragraphs OR Listening-first hidden transcript card
              if (_hideTextForListening)
                Card(
                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: AppTheme.primaryColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.headphones_rounded,
                          size: 46,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Chế độ Nghe hiểu · Văn bản đang ẩn',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Hãy bấm "Nghe toàn bài" ở trên và trả lời các câu hỏi bên dưới. Sau khi nộp bài, toàn bộ văn bản (Transcript) sẽ tự mở để bạn đối chiếu!',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: cs.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () => _setHideTextForListening(false),
                          icon: const Icon(Icons.visibility_outlined),
                          label: const Text('Mở văn bản (Transcript) ngay'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < passage.paragraphs.length; i++) ...[
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                            decoration: BoxDecoration(
                              color: _speakingParagraphIndex == i
                                  ? AppTheme.primaryColor.withValues(
                                      alpha: 0.08,
                                    )
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border(
                                left: BorderSide(
                                  color: _speakingParagraphIndex == i
                                      ? AppTheme.primaryColor
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text.rich(
                                        _buildInteractiveParagraph(
                                          context,
                                          passage.paragraphs[i].en,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      tooltip: _speakingParagraphIndex == i
                                          ? 'Dừng đoạn này'
                                          : 'Nghe đoạn ${i + 1}',
                                      icon: Icon(
                                        _speakingParagraphIndex == i
                                            ? Icons.stop_circle_outlined
                                            : Icons.volume_up_outlined,
                                        size: 19,
                                        color: _speakingParagraphIndex == i
                                            ? AppTheme.primaryColor
                                            : cs.onSurfaceVariant,
                                      ),
                                      onPressed: () => _speakSingleParagraph(i),
                                    ),
                                  ],
                                ),
                                if (_speakingParagraphIndex == i) ...[
                                  const SizedBox(height: 4),
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.graphic_eq_rounded,
                                        size: 14,
                                        color: AppTheme.primaryColor,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Đang đọc đoạn này...',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.primaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_showVietnamese &&
                              passage.paragraphs[i].vi.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(
                                  alpha: 0.45,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                passage.paragraphs[i].vi,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: cs.onSurfaceVariant,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                          if (i < passage.paragraphs.length - 1)
                            const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 24),
              if (passage.questions.isEmpty) ...[
                if (_quizSubmitted)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.greenColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.greenColor),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          color: AppTheme.greenColor,
                          size: 26,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Đã ghi nhận hoàn thành bài đọc tự nhập!',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        await widget.readingRepo.savePassageResult(
                          passageId: passage.id,
                          correctCount: 1,
                          totalCount: 1,
                        );
                        if (!mounted) return;
                        setState(() {
                          _quizSubmitted = true;
                          _hideTextForListening = false;
                        });
                      },
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Đánh dấu đã đọc xong bài này'),
                    ),
                  ),
              ] else ...[
                const Text(
                  'Câu hỏi đọc hiểu',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),

                for (var qi = 0; qi < passage.questions.length; qi++) ...[
                  _buildQuestionCard(context, qi, passage.questions[qi]),
                  const SizedBox(height: 12),
                ],

                if (_quizSubmitted) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.greenColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.greenColor),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.emoji_events_outlined,
                          color: AppTheme.greenColor,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Kết quả: $correctCount/${passage.questions.length} câu đúng (${((correctCount / passage.questions.length) * 100).round()}%)',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _selectedAnswers.clear();
                            _quizSubmitted = false;
                          }),
                          child: const Text('Làm lại'),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: answeredAll ? _submitQuiz : null,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Nộp bài & Xem giải thích'),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      ],
    );
  }

  Widget _buildQuestionCard(
    BuildContext context,
    int index,
    ReadingQuestion q,
  ) {
    final cs = Theme.of(context).colorScheme;
    final selected = _selectedAnswers[q.id];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Câu ${index + 1}: ${q.question}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 10),
            for (var oi = 0; oi < q.options.length; oi++) ...[
              Builder(
                builder: (ctx) {
                  final isPicked = selected == oi;
                  final isRight = oi == q.correctIndex;
                  Color border = cs.outlineVariant;
                  Color bg = cs.surface;
                  if (_quizSubmitted) {
                    if (isRight) {
                      border = AppTheme.greenColor;
                      bg = AppTheme.greenColor.withValues(alpha: 0.12);
                    } else if (isPicked) {
                      border = AppTheme.redColor;
                      bg = AppTheme.redColor.withValues(alpha: 0.12);
                    }
                  } else if (isPicked) {
                    border = AppTheme.primaryColor;
                    bg = AppTheme.primaryColor.withValues(alpha: 0.1);
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _quizSubmitted
                          ? null
                          : () => setState(() => _selectedAnswers[q.id] = oi),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: border,
                            width: isPicked || (_quizSubmitted && isRight)
                                ? 1.6
                                : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${String.fromCharCode(65 + oi)}.',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(q.options[oi])),
                            if (_quizSubmitted && isRight)
                              const Icon(
                                Icons.check_circle,
                                size: 18,
                                color: AppTheme.greenColor,
                              )
                            else if (_quizSubmitted && isPicked)
                              const Icon(
                                Icons.cancel,
                                size: 18,
                                color: AppTheme.redColor,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
            if (_quizSubmitted && q.explanation.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Giải thích: ${q.explanation}',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVocabCoverageCard(
    BuildContext context,
    PassageVocabCoverage coverage,
  ) {
    final cs = Theme.of(context).colorScheme;
    final pct = (coverage.knownRatio * 100).round();
    final batchCount = coverage.topNewWords.length >= 3
        ? 3
        : coverage.topNewWords.length;

    return Card(
      color: AppTheme.primaryColor.withValues(alpha: 0.06),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.pie_chart_outline_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Phủ từ vựng bài đọc: $pct% (${coverage.knownOrLearningCount}/${coverage.totalDictionaryWords} từ)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: coverage.knownRatio,
                minHeight: 7,
                backgroundColor: cs.outlineVariant.withValues(alpha: 0.4),
                color: pct >= 80 ? AppTheme.greenColor : AppTheme.primaryColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Đã thuộc: ${coverage.masteredCount} · Đang học: ${coverage.learningCount} · Từ mới: ${coverage.newCount}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            if (coverage.topNewWords.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Từ mới nổi bật (chạm để xem nghĩa):',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final w in coverage.topNewWords)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            w.spelling,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          if (w.cefrLevel != null) ...[
                            const SizedBox(width: 4),
                            CefrBadge(level: w.cefrLevel),
                          ],
                        ],
                      ),
                      onPressed: () => _onTapWord(w.spelling),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _batchAddNewWords(coverage.topNewWords),
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: Text('Thêm nhanh $batchCount từ mới vào FSRS'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
