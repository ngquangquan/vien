import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/speak_button.dart';
import '../../../core/tts/tts_service.dart';
import '../../phrases/data/phrases_repository.dart';
import '../../phrases/presentation/phrase_detail_screen.dart';
import '../data/vocabulary_repository.dart';
import '../domain/models/vocabulary_models.dart';
import 'headword_form_screen.dart';

class HeadwordDetailScreen extends StatefulWidget {
  final String headwordId;
  final VocabularyRepository vocabRepo;

  const HeadwordDetailScreen({
    super.key,
    required this.headwordId,
    required this.vocabRepo,
  });

  @override
  State<HeadwordDetailScreen> createState() => _HeadwordDetailScreenState();
}

class _HeadwordDetailScreenState extends State<HeadwordDetailScreen> {
  late Future<
      ({
        HeadwordDetail? detail,
        List<RelatedPhraseSummary> relatedPhrases,
      })>
      _detailFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<
      ({
        HeadwordDetail? detail,
        List<RelatedPhraseSummary> relatedPhrases,
      })>
      _fetchData() async {
    final detail = await widget.vocabRepo.getHeadwordDetail(widget.headwordId);
    if (detail == null) {
      return (detail: null, relatedPhrases: const <RelatedPhraseSummary>[]);
    }
    final related = await widget.vocabRepo.getRelatedPhrasesForWord(
      detail.headword.spelling,
    );
    return (detail: detail, relatedPhrases: related);
  }

  void _load() {
    setState(() {
      _detailFuture = _fetchData();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<
        ({
          HeadwordDetail? detail,
          List<RelatedPhraseSummary> relatedPhrases,
        })>(
      future: _detailFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: SafeArea(
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final detail = snapshot.data?.detail;
        final relatedPhrases =
            snapshot.data?.relatedPhrases ?? const <RelatedPhraseSummary>[];
        if (detail == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Không tìm thấy từ vựng này.')),
          );
        }

        final hw = detail.headword;

        return Scaffold(
          appBar: AppBar(
            title: Text(hw.spelling),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Chỉnh sửa',
                onPressed: () async {
                  final updated = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (ctx) => HeadwordFormScreen(
                        vocabRepo: widget.vocabRepo,
                        initialDetail: detail,
                      ),
                    ),
                  );
                  if (updated == true) _load();
                },
              ),
              PopupMenuButton<String>(
                onSelected: (value) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final navigator = Navigator.of(context);

                  if (value == 'archive') {
                    final shouldArchive = hw.isArchived == 0;
                    await widget.vocabRepo.archiveHeadword(
                      hw.id,
                      shouldArchive,
                    );
                    if (!mounted) return;
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          shouldArchive
                              ? 'Đã lưu trữ từ này.'
                              : 'Đã bỏ lưu trữ.',
                        ),
                      ),
                    );
                    navigator.pop(true);
                  } else if (value == 'delete') {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Xác nhận xóa'),
                        content: Text(
                          'Bạn có chắc chắn muốn xóa "${hw.spelling}" cùng toàn bộ nghĩa và ví dụ?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Hủy'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.red,
                            ),
                            child: const Text('Xóa'),
                          ),
                        ],
                      ),
                    );

                    if (confirmed == true) {
                      await widget.vocabRepo.deleteHeadword(hw.id);
                      if (!mounted) return;
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Đã xóa từ vựng.')),
                      );
                      navigator.pop(true);
                    }
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'archive',
                    child: Row(
                      children: [
                        Icon(
                          hw.isArchived == 1
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(hw.isArchived == 1 ? 'Bỏ lưu trữ' : 'Lưu trữ'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline, color: Colors.red, size: 20),
                        SizedBox(width: 8),
                        Text('Xóa từ', style: TextStyle(color: Colors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              child: ResponsiveContainer(
                maxWidth: 800,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      hw.spelling,
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  CefrBadge(level: hw.cefrLevel, fontSize: 14),
                                  const SizedBox(width: 8),
                                  SpeakButton(
                                    text: hw.spelling,
                                    tooltip: 'Nghe phát âm',
                                    iconSize: 26,
                                  ),
                                ],
                              ),
                              if (detail.pronunciations.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: detail.pronunciations.map((p) {
                                    final isUk = p.accent.toLowerCase() == 'uk' ||
                                        p.accent.toLowerCase() == 'gb';
                                    final accent = isUk ? TtsAccent.uk : TtsAccent.us;

                                    return Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          p.accent.toUpperCase(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          p.ipa ?? '',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        SpeakButton(
                                          text: hw.spelling,
                                          accent: accent,
                                          iconSize: 18,
                                          padding: const EdgeInsets.all(2),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ],
                              if (detail.inflections.isNotEmpty) ...[
                                const Divider(height: 24),
                                const Text(
                                  'Biến thể từ:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  children: detail.inflections.map((inf) {
                                    return Chip(
                                      label: Text(
                                        '${inf.form} (${inf.formType})',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      padding: EdgeInsets.zero,
                                    );
                                  }).toList(),
                                ),
                              ],
                              if (hw.notes != null && hw.notes!.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  hw.notes!,
                                  style: const TextStyle(
                                    color: Colors.grey,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                              if (detail.senses.isNotEmpty) ...[
                                const Divider(height: 24),
                                Builder(
                                  builder: (ctx) {
                                    final firstSense = detail.senses.first;
                                    final prog = firstSense.progress;
                                    final inWorking =
                                        prog?.learningStep != null;
                                    final isMastered =
                                        prog?.status == 'mastered';
                                    final isStarted =
                                        prog != null && prog.status != 'new';
                                    return Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        ElevatedButton.icon(
                                          onPressed: inWorking
                                              ? null
                                              : () async {
                                                  final messenger =
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      );
                                                  await widget.vocabRepo
                                                      .addSenseToWorkingSet(
                                                        firstSense.sense.id,
                                                      );
                                                  if (!mounted) return;
                                                  messenger.showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Đã đưa "${hw.spelling}" vào nhóm học tập trung.',
                                                      ),
                                                    ),
                                                  );
                                                  _load();
                                                },
                                          icon: Icon(
                                            inWorking
                                                ? Icons.check_circle_outline
                                                : Icons.school_outlined,
                                            size: 18,
                                          ),
                                          label: Text(
                                            inWorking
                                                ? 'Đang trong nhóm học'
                                                : 'Đưa vào nhóm học',
                                          ),
                                        ),
                                        if (!isMastered)
                                          OutlinedButton.icon(
                                            onPressed: () async {
                                              final messenger =
                                                  ScaffoldMessenger.of(context);
                                              await widget.vocabRepo
                                                  .markSenseAsMastered(
                                                    firstSense.sense.id,
                                                  );
                                              if (!mounted) return;
                                              messenger.showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Đã đánh dấu "${hw.spelling}" là Thuần thục.',
                                                  ),
                                                ),
                                              );
                                              _load();
                                            },
                                            icon: const Icon(
                                              Icons.done_all,
                                              size: 18,
                                            ),
                                            label: const Text('Đã thuộc'),
                                          ),
                                        if (isStarted)
                                          TextButton.icon(
                                            onPressed: () async {
                                              final messenger =
                                                  ScaffoldMessenger.of(context);
                                              await widget.vocabRepo
                                                  .resetSenseProgress(
                                                    firstSense.sense.id,
                                                  );
                                              if (!mounted) return;
                                              messenger.showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Đã đặt lại tiến độ học của "${hw.spelling}".',
                                                  ),
                                                ),
                                              );
                                              _load();
                                            },
                                            icon: const Icon(
                                              Icons.restart_alt,
                                              size: 18,
                                            ),
                                            label: const Text('Học lại'),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'Các nét nghĩa (Senses)',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${detail.senses.length}',
                              style: const TextStyle(
                                color: AppTheme.primaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      ...detail.senses.map((s) {
                        final isFav = s.progress?.isFavorite == 1;

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).colorScheme.inverseSurface,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        s.sense.partOfSpeech.toUpperCase(),
                                        style: TextStyle(
                                          color: Theme.of(context).colorScheme.onInverseSurface,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    CefrBadge(level: s.sense.cefrLevel),
                                    const Spacer(),
                                    IconButton(
                                      icon: Icon(
                                        isFav ? Icons.favorite : Icons.favorite_border,
                                        color: isFav ? Colors.red : Colors.grey,
                                        size: 20,
                                      ),
                                      onPressed: () async {
                                        await widget.vocabRepo.toggleFavorite(
                                          s.sense.id,
                                        );
                                        _load();
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  s.sense.definitionEn,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (s.sense.meaningVi != null &&
                                    s.sense.meaningVi!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    s.sense.meaningVi!,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      color: AppTheme.accentColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                                if (s.sense.grammarNote != null ||
                                    s.sense.usageNote != null) ...[
                                  const SizedBox(height: 8),
                                  if (s.sense.grammarNote != null)
                                    Text(
                                      'Ngữ pháp: ${s.sense.grammarNote}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  if (s.sense.usageNote != null)
                                    Text(
                                      'Cách dùng: ${s.sense.usageNote}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                ],
                                if (s.tags.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    children: s.tags.map((t) {
                                      return Chip(
                                        label: Text(
                                          t.name,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                                        padding: EdgeInsets.zero,
                                      );
                                    }).toList(),
                                  ),
                                ],
                                if (s.examples.isNotEmpty) ...[
                                  const Divider(height: 20),
                                  const Text(
                                    'Ví dụ minh họa:',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ...s.examples.map((ex) {
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '• ${ex.englishText}',
                                                  style: const TextStyle(
                                                    fontStyle: FontStyle.italic,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ),
                                              SpeakButton(
                                                text: ex.englishText,
                                                iconSize: 18,
                                                tooltip: 'Nghe câu ví dụ',
                                                padding: EdgeInsets.zero,
                                              ),
                                            ],
                                          ),
                                          if (ex.vietnameseText != null)
                                            Padding(
                                              padding: const EdgeInsets.only(left: 12),
                                              child: Text(
                                                ex.vietnameseText!,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.grey,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),

                      if (relatedPhrases.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Cụm từ & Phrasal verbs liên quan',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.accentColor.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${relatedPhrases.length}',
                                style: const TextStyle(
                                  color: AppTheme.accentColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final item in relatedPhrases)
                          Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              title: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    item.phrase.phrase,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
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
                                      item.phrase.phraseType
                                          .replaceAll('_', ' ')
                                          .toUpperCase(),
                                      style: const TextStyle(
                                        color: AppTheme.accentColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ),
                                  if (item.phrase.cefrLevel != null)
                                    CefrBadge(level: item.phrase.cefrLevel),
                                ],
                              ),
                              subtitle:
                                  (item.meaningVi?.trim().isNotEmpty == true ||
                                      item.definitionEn?.trim().isNotEmpty ==
                                          true)
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        item.meaningVi?.trim().isNotEmpty ==
                                                true
                                            ? item.meaningVi!.trim()
                                            : item.definitionEn!.trim(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    )
                                  : null,
                              trailing: const Icon(
                                Icons.chevron_right,
                                color: Colors.grey,
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PhraseDetailScreen(
                                      phraseId: item.phrase.id,
                                      phrasesRepo: PhrasesRepository(
                                        widget.vocabRepo.db,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ],
                  ),
              ),
            ),
          ),
        );
      },
    );
  }
}
