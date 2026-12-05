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

  const ReadingDetailScreen({
    super.key,
    required this.passage,
    required this.readingRepo,
    required this.vocabRepo,
  });

  @override
  State<ReadingDetailScreen> createState() => _ReadingDetailScreenState();
}

class _ReadingDetailScreenState extends State<ReadingDetailScreen> {
  static final RegExp _tokenPattern = RegExp(r"([A-Za-z]+(?:['’][A-Za-z]+)*|[^A-Za-z]+)");

  Map<String, ReadingWordHighlight> _highlights = const {};
  final List<TapGestureRecognizer> _recognizers = [];

  bool _showVietnamese = false;
  bool _slowAudio = false;
  bool _isSpeakingPassage = false;

  // Comprehension quiz state
  final Map<String, int> _selectedAnswers = {};
  bool _quizSubmitted = false;

  @override
  void initState() {
    super.initState();
    _loadHighlights();
  }

  @override
  void dispose() {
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
    if (!mounted) return;
    setState(() => _highlights = map);
  }

  Future<void> _toggleSpeakPassage() async {
    if (_isSpeakingPassage) {
      await TtsService().stop();
      if (mounted) setState(() => _isSpeakingPassage = false);
      return;
    }
    setState(() => _isSpeakingPassage = true);
    await TtsService().speakAndWait(
      widget.passage.fullEnglishText,
      customRate: _slowAudio ? 0.38 : 0.5,
    );
    if (mounted) setState(() => _isSpeakingPassage = false);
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
    setState(() => _quizSubmitted = true);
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
                ],
              ),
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
              const SizedBox(height: 14),

              // Interactive paragraphs
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < passage.paragraphs.length; i++) ...[
                        Text.rich(
                          _buildInteractiveParagraph(
                            context,
                            passage.paragraphs[i].en,
                          ),
                        ),
                        if (_showVietnamese) ...[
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
                          const SizedBox(height: 16),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),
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
}
