import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../reading/data/reading_repository.dart';
import '../../reading/domain/reading_models.dart';
import '../../reading/presentation/reading_detail_screen.dart';
import '../../settings/data/settings_repository.dart';
import '../../speaking/data/dialogue_repository.dart';
import '../../speaking/data/speaking_repository.dart';
import '../../speaking/domain/speech_evaluator.dart';
import '../../vocabulary/data/vocabulary_repository.dart';
import '../domain/listening_cloze_builder.dart';

enum _DictationInputMode { typing, wordBank }

enum _DictationSource { dictionary, fsrsLearning, dialogues }

/// Dedicated Listening skill hub with three high-impact 100% offline modes:
/// 1. **Chép chính tả (Dictation)**: sentence-level listening drawn from
///    Oxford Dictionary, active FSRS words, or 45 real-life dialogues with
///    US/UK accents, slow speed, LCS grading, progressive hints, and weak drill.
/// 2. **Điền từ nghe (Listening Cloze)**: paragraph-level gap-fill generated
///    offline from all 40 graded reading passages (+ custom pasted articles)
///    with optional word bank, first-letter hints, and bilingual review.
/// 3. **Nghe hiểu (Listening Comprehension)**: full passages in hide-text-first
///    mode before revealing the complete transcript.
class ListeningHubScreen extends StatefulWidget {
  final SpeakingRepository speakingRepo;
  final ReadingRepository readingRepo;
  final VocabularyRepository vocabRepo;
  final SettingsRepository? settingsRepo;
  final DialogueRepository? dialogueRepo;

  const ListeningHubScreen({
    super.key,
    required this.speakingRepo,
    required this.readingRepo,
    required this.vocabRepo,
    this.settingsRepo,
    this.dialogueRepo,
  });

  @override
  State<ListeningHubScreen> createState() => _ListeningHubScreenState();
}

class _ListeningHubScreenState extends State<ListeningHubScreen> {
  static const List<String> _cefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];

  late final DialogueRepository _dialogueRepo;

  List<SpeakingPracticeItem> _items = [];
  List<ReadingPassage> _passages = [];
  Map<String, ReadingProgress> _readingProgress = {};
  SpeakingListeningProgress _progress = SpeakingListeningProgress.empty;

  String? _selectedCefr;
  TtsAccent _accent = TtsAccent.us;
  bool _slowAudio = false;
  bool _isLoading = true;
  bool _isWeakDrillMode = false;
  _DictationSource _dictationSource = _DictationSource.dictionary;

  // Dictation session state
  int _index = 0;
  _DictationInputMode _inputMode = _DictationInputMode.typing;
  final TextEditingController _typingController = TextEditingController();
  List<String> _availableWords = [];
  List<String> _chosenWords = [];
  int _hintLevel = 0; // 0 = none, 1 = Vietnamese meaning, 2 = masked initials
  bool _checked = false;
  SpeechEvaluation? _evaluation;

  // Listening Cloze session state
  int _clozePassageIndex = 0;
  int _clozeParagraphIndex = 0;
  ListeningClozeExercise? _clozeExercise;
  List<TextEditingController> _clozeControllers = [];
  int _activeClozeBlankIndex = 0;
  bool _showClozeWordBank = false;
  bool _showClozeLetterHints = false;
  bool _clozeChecked = false;
  ListeningClozeResult? _clozeResult;

  @override
  void initState() {
    super.initState();
    _dialogueRepo = widget.dialogueRepo ?? DialogueRepository();
    _initData();
  }

  @override
  void dispose() {
    _typingController.dispose();
    _disposeClozeControllers();
    try {
      TtsService().stop();
    } catch (_) {}
    super.dispose();
  }

  void _disposeClozeControllers() {
    for (final c in _clozeControllers) {
      c.dispose();
    }
    _clozeControllers = [];
  }

  List<ReadingPassage> get _filteredPassages {
    if (_selectedCefr == null) return _passages;
    return _passages.where((p) => p.cefrLevel == _selectedCefr).toList();
  }

  Future<void> _initData() async {
    if (widget.settingsRepo != null) {
      final prefs = await widget.settingsRepo!.getPreferences();
      if (mounted &&
          prefs.preferredCefr.length == 1 &&
          _cefrOptions.contains(prefs.preferredCefr.first)) {
        _selectedCefr = prefs.preferredCefr.first;
      }
    }
    await _loadAll();
  }

  Future<List<SpeakingPracticeItem>> _loadDialogueDictationItems() async {
    try {
      final dialogues = await _dialogueRepo.getDialogues(
        cefrLevel: _selectedCefr,
      );
      final pool = <SpeakingPracticeItem>[];
      for (final d in dialogues) {
        for (var i = 0; i < d.lines.length; i++) {
          final line = d.lines[i];
          final wordCount = line.en
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length;
          if (wordCount < 4) continue;
          final role = line.speaker == 'A' ? d.roleA : d.roleB;
          pool.add(
            SpeakingPracticeItem(
              id: 'dlg-${d.id}-$i',
              targetWord: d.titleVi,
              sentenceEn: line.en,
              sentenceVi: line.vi,
              meaningVi: '$role · ${d.topic}',
              cefrLevel: d.cefrLevel,
            ),
          );
        }
      }
      pool.shuffle(Random());
      return pool.take(25).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadAll({
    bool weakOnly = false,
    bool randomizeCloze = false,
  }) async {
    setState(() {
      _isLoading = true;
      _isWeakDrillMode = weakOnly;
    });
    final progress = await widget.speakingRepo.getProgress();
    final passages = await widget.readingRepo.getPassages();
    final readingProg = await widget.readingRepo.getProgressMap();

    List<SpeakingPracticeItem> sentences;
    if (weakOnly) {
      sentences = progress
          .missedBySource('dictation')
          .map((m) => m.toPracticeItem())
          .toList();
    } else if (_dictationSource == _DictationSource.dialogues) {
      sentences = await _loadDialogueDictationItems();
    } else {
      sentences = await widget.speakingRepo.getPracticeSentences(
        limit: 20,
        preferredCefr: _selectedCefr == null ? const [] : [_selectedCefr!],
        prioritizeLearning: _dictationSource == _DictationSource.fsrsLearning,
      );
    }

    if (!mounted) return;
    setState(() {
      _progress = progress;
      _passages = passages;
      _readingProgress = readingProg;
      _items = sentences;
      _index = 0;
      _isLoading = false;
      _setupCurrentDictation();
      _setupCurrentCloze(
        resetPassageIndex: !randomizeCloze,
        randomize: randomizeCloze,
      );
    });
  }

  void _setupCurrentDictation() {
    _typingController.clear();
    _chosenWords = [];
    _availableWords = [];
    _hintLevel = 0;
    _checked = false;
    _evaluation = null;

    if (_items.isEmpty || _index >= _items.length) return;
    final words = _tokenizeForBank(_items[_index].sentenceEn);
    final rng = Random();
    _availableWords = List<String>.from(words)..shuffle(rng);
    if (_availableWords.join(' ') == words.join(' ') &&
        _availableWords.length > 1) {
      final first = _availableWords.removeAt(0);
      _availableWords.add(first);
    }
  }

  void _setupCurrentCloze({
    bool resetPassageIndex = false,
    bool randomize = false,
  }) {
    _disposeClozeControllers();
    _clozeChecked = false;
    _clozeResult = null;
    _activeClozeBlankIndex = 0;
    _showClozeLetterHints = false;

    final list = _filteredPassages;
    if (list.isEmpty) {
      _clozeExercise = null;
      return;
    }
    if (randomize && list.length > 1) {
      final rng = Random();
      var next = _clozePassageIndex;
      while (next == _clozePassageIndex) {
        next = rng.nextInt(list.length);
      }
      _clozePassageIndex = next;
      _clozeParagraphIndex = 0;
    } else if (resetPassageIndex || _clozePassageIndex >= list.length) {
      _clozePassageIndex = 0;
      _clozeParagraphIndex = 0;
    }

    final passage = list[_clozePassageIndex];
    final exercise = buildListeningClozeExercise(
      passage: passage,
      paragraphIndex: _clozeParagraphIndex,
    );
    _clozeExercise = exercise;
    if (exercise != null) {
      _clozeParagraphIndex = exercise.paragraphIndex;
      _clozeControllers = List.generate(
        exercise.blanks.length,
        (_) => TextEditingController(),
      );
    }
  }

  List<String> _tokenizeForBank(String sentence) {
    return sentence
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
  }

  String _buildMaskedHint(String sentence) {
    final words = _tokenizeForBank(sentence);
    return words.map((w) {
      final clean = w.replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9]+$'), '');
      if (clean.length <= 1) return w;
      return '${clean[0]}${'_' * (clean.length - 1)}';
    }).join(' ');
  }

  Future<void> _playCurrent({bool forceSlow = false}) async {
    if (_items.isEmpty || _index >= _items.length) return;
    final text = _items[_index].sentenceEn;
    final slow = forceSlow || _slowAudio;
    try {
      await TtsService().speakAndWait(
        text,
        accent: _accent,
        customRate: slow ? 0.36 : 0.48,
      );
    } catch (_) {}
  }

  Future<void> _playClozeAudio({bool forceSlow = false}) async {
    final ex = _clozeExercise;
    if (ex == null) return;
    final slow = forceSlow || _slowAudio;
    try {
      await TtsService().speakAndWait(
        ex.fullTextEn,
        accent: _accent,
        customRate: slow ? 0.36 : 0.47,
      );
    } catch (_) {}
  }

  bool get _canSubmit {
    if (_checked || _items.isEmpty) return false;
    if (_inputMode == _DictationInputMode.typing) {
      return _typingController.text.trim().isNotEmpty;
    }
    return _chosenWords.isNotEmpty;
  }

  Future<void> _checkDictation() async {
    if (!_canSubmit) return;
    final item = _items[_index];
    final userText = _inputMode == _DictationInputMode.typing
        ? _typingController.text
        : _chosenWords.join(' ');
    final eval = evaluateSpeech(
      expectedSentence: item.sentenceEn,
      spokenText: userText,
    );
    final updated = await widget.speakingRepo.recordDictationResult(
      item: item,
      accuracy: eval.accuracy,
    );
    if (!mounted) return;
    setState(() {
      _checked = true;
      _evaluation = eval;
      _progress = updated;
    });
  }

  bool get _canSubmitCloze {
    if (_clozeChecked || _clozeExercise == null || _clozeControllers.isEmpty) {
      return false;
    }
    return _clozeControllers.any((c) => c.text.trim().isNotEmpty);
  }

  Future<void> _checkCloze() async {
    final ex = _clozeExercise;
    if (ex == null || !_canSubmitCloze) return;
    final answers = [for (final c in _clozeControllers) c.text];
    final result = gradeListeningCloze(exercise: ex, userAnswers: answers);
    final updated = await widget.speakingRepo.recordListeningClozeResult(
      accuracy: result.accuracy,
    );
    if (!mounted) return;
    setState(() {
      _clozeChecked = true;
      _clozeResult = result;
      _progress = updated;
    });
  }

  void _fillClozeFromWordBank(String word) {
    if (_clozeChecked || _clozeControllers.isEmpty) return;
    var targetIdx = _activeClozeBlankIndex.clamp(
      0,
      _clozeControllers.length - 1,
    );
    if (_clozeControllers[targetIdx].text.trim().isNotEmpty) {
      final firstEmpty = _clozeControllers.indexWhere(
        (c) => c.text.trim().isEmpty,
      );
      if (firstEmpty >= 0) targetIdx = firstEmpty;
    }
    _clozeControllers[targetIdx].text = word;
    final nextEmpty = _clozeControllers.indexWhere(
      (c) => c.text.trim().isEmpty,
    );
    setState(() {
      _activeClozeBlankIndex = nextEmpty >= 0
          ? nextEmpty
          : (targetIdx + 1) % _clozeControllers.length;
    });
  }

  void _nextSentence() {
    if (_items.isEmpty) return;
    setState(() {
      _index = (_index + 1) % _items.length;
      _setupCurrentDictation();
    });
  }

  void _prevSentence() {
    if (_items.isEmpty) return;
    setState(() {
      _index = (_index - 1 + _items.length) % _items.length;
      _setupCurrentDictation();
    });
  }

  void _nextClozePassage({bool random = false}) {
    final list = _filteredPassages;
    if (list.isEmpty) return;
    setState(() {
      if (random && list.length > 1) {
        final rng = Random();
        var next = _clozePassageIndex;
        while (next == _clozePassageIndex) {
          next = rng.nextInt(list.length);
        }
        _clozePassageIndex = next;
      } else {
        _clozePassageIndex = (_clozePassageIndex + 1) % list.length;
      }
      _clozeParagraphIndex = 0;
      _setupCurrentCloze();
    });
  }

  void _prevClozePassage() {
    final list = _filteredPassages;
    if (list.isEmpty) return;
    setState(() {
      _clozePassageIndex = (_clozePassageIndex - 1 + list.length) % list.length;
      _clozeParagraphIndex = 0;
      _setupCurrentCloze();
    });
  }

  void _nextClozeParagraph() {
    final ex = _clozeExercise;
    if (ex == null || ex.totalParagraphs <= 1) return;
    setState(() {
      _clozeParagraphIndex = (ex.paragraphIndex + 1) % ex.totalParagraphs;
      _setupCurrentCloze();
    });
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Tất cả'),
                    selected: _selectedCefr == null,
                    onSelected: (_) {
                      if (_selectedCefr == null && !_isWeakDrillMode) return;
                      setState(() => _selectedCefr = null);
                      _loadAll();
                    },
                  ),
                  for (final lvl in _cefrOptions) ...[
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: Text(lvl),
                      selected: _selectedCefr == lvl,
                      onSelected: (_) {
                        if (_selectedCefr == lvl && !_isWeakDrillMode) return;
                        setState(() => _selectedCefr = lvl);
                        _loadAll();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SegmentedButton<TtsAccent>(
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: WidgetStateProperty.all(
                const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            segments: const [
              ButtonSegment(value: TtsAccent.us, label: Text('US')),
              ButtonSegment(value: TtsAccent.uk, label: Text('UK')),
            ],
            selected: {_accent},
            onSelectionChanged: (set) => setState(() => _accent = set.first),
          ),
        ],
      ),
    );
  }

  Widget _buildDictationSourceBar() {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.menu_book_outlined, size: 15),
          label: const Text('Từ điển'),
          selected:
              !_isWeakDrillMode &&
              _dictationSource == _DictationSource.dictionary,
          onSelected: (_) {
            if (!_isWeakDrillMode &&
                _dictationSource == _DictationSource.dictionary) {
              return;
            }
            setState(() => _dictationSource = _DictationSource.dictionary);
            _loadAll(weakOnly: false);
          },
        ),
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.auto_awesome_outlined, size: 15),
          label: const Text('Đang học FSRS'),
          selected:
              !_isWeakDrillMode &&
              _dictationSource == _DictationSource.fsrsLearning,
          onSelected: (_) {
            if (!_isWeakDrillMode &&
                _dictationSource == _DictationSource.fsrsLearning) {
              return;
            }
            setState(() => _dictationSource = _DictationSource.fsrsLearning);
            _loadAll(weakOnly: false);
          },
        ),
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.forum_outlined, size: 15),
          label: const Text('Hội thoại (45)'),
          selected:
              !_isWeakDrillMode &&
              _dictationSource == _DictationSource.dialogues,
          onSelected: (_) {
            if (!_isWeakDrillMode &&
                _dictationSource == _DictationSource.dialogues) {
              return;
            }
            setState(() => _dictationSource = _DictationSource.dialogues);
            _loadAll(weakOnly: false);
          },
        ),
      ],
    );
  }

  Widget _buildDictationTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final weakDictation = _progress.missedBySource('dictation');
    final avgPct = (_progress.avgDictationAccuracy * 100).round();

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.headphones_rounded,
                size: 54,
                color: Colors.grey,
              ),
              const SizedBox(height: 12),
              Text(
                _isWeakDrillMode
                    ? 'Không còn câu chép chính tả yếu nào!'
                    : 'Chưa có câu phù hợp cho bộ lọc hoặc nguồn này.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () {
                  setState(() => _dictationSource = _DictationSource.dictionary);
                  _loadAll(weakOnly: false);
                },
                child: const Text('Tải bộ câu luyện nghe'),
              ),
            ],
          ),
        ),
      );
    }

    final item = _items[_index];
    final eval = _evaluation;
    final pct = eval == null ? null : (eval.accuracy * 100).round();
    final passed = pct != null && pct >= 80;

    return SingleChildScrollView(
      child: ResponsiveContainer(
        maxWidth: 740,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Dictation Source Switcher (Dictionary / FSRS Active Words / 45 Dialogues)
            _buildDictationSourceBar(),
            const SizedBox(height: 10),

            // Progress & weak drill strip
            if (_progress.totalDictationAttempts > 0 ||
                weakDictation.isNotEmpty) ...[
              Card(
                color: AppTheme.primaryColor.withValues(alpha: 0.07),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hearing_rounded,
                        size: 20,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isWeakDrillMode
                              ? 'Đang ôn ${weakDictation.length} câu chép hay sai'
                              : 'Đã chép ${_progress.totalDictationAttempts} câu · TB $avgPct%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (weakDictation.isNotEmpty && !_isWeakDrillMode)
                        TextButton(
                          onPressed: () => _loadAll(weakOnly: true),
                          child: Text('Ôn ${weakDictation.length} câu yếu'),
                        )
                      else if (_isWeakDrillMode)
                        TextButton(
                          onPressed: () => _loadAll(weakOnly: false),
                          child: const Text('Về luyện chung'),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Mode toggle: Typing vs Word Bank
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CefrBadge(level: item.cefrLevel),
                    const SizedBox(width: 8),
                    Text(
                      'Câu ${_index + 1}/${_items.length}',
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                SegmentedButton<_DictationInputMode>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const [
                    ButtonSegment(
                      value: _DictationInputMode.typing,
                      label: Text('Gõ phím'),
                    ),
                    ButtonSegment(
                      value: _DictationInputMode.wordBank,
                      label: Text('Ghép từ'),
                    ),
                  ],
                  selected: {_inputMode},
                  onSelectionChanged: _checked
                      ? null
                      : (set) => setState(() => _inputMode = set.first),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Audio Player Card
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _dictationSource == _DictationSource.dialogues
                          ? 'Nghe câu hội thoại thực tế và chép lại:'
                          : 'Nghe kỹ câu tiếng Anh và chép lại chính xác:',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    if (_dictationSource == _DictationSource.dialogues) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Bối cảnh: ${item.targetWord} (${item.meaningVi})',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            onPressed: () => _playCurrent(forceSlow: false),
                            icon: const Icon(Icons.volume_up_rounded),
                            label: const Text('Nghe câu'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                          ),
                          onPressed: () => _playCurrent(forceSlow: true),
                          icon: const Icon(Icons.slow_motion_video),
                          label: const Text('Chậm'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilterChip(
                          label: const Text('Mặc định chậm'),
                          selected: _slowAudio,
                          onSelected: (v) => setState(() => _slowAudio = v),
                        ),
                        if (!_checked && _hintLevel < 2)
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _hintLevel = _hintLevel + 1),
                            icon: const Icon(Icons.lightbulb_outline, size: 17),
                            label: Text(
                              _hintLevel == 0
                                  ? 'Gợi ý 1 (Nghĩa)'
                                  : 'Gợi ý 2 (Chữ đầu)',
                            ),
                          ),
                      ],
                    ),
                    if (_hintLevel >= 1 && item.sentenceVi.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.amberColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Nghĩa tiếng Việt: ${item.sentenceVi}',
                          style: const TextStyle(fontSize: 13.5),
                        ),
                      ),
                    ],
                    if (_hintLevel >= 2) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(
                            alpha: 0.5,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _buildMaskedHint(item.sentenceEn),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Input area (Typing or Word Bank)
            if (_inputMode == _DictationInputMode.typing)
              TextField(
                controller: _typingController,
                enabled: !_checked,
                maxLines: 2,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (_canSubmit) _checkDictation();
                },
                decoration: const InputDecoration(
                  hintText: 'Gõ lại câu bạn nghe được...',
                  prefixIcon: Icon(Icons.keyboard_alt_outlined),
                ),
              )
            else ...[
              Container(
                constraints: const BoxConstraints(minHeight: 72),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: _chosenWords.isEmpty
                    ? Center(
                        child: Text(
                          'Chạm các từ bên dưới theo đúng thứ tự bạn nghe được',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < _chosenWords.length; i++)
                            ActionChip(
                              label: Text(_chosenWords[i]),
                              onPressed: _checked
                                  ? null
                                  : () {
                                      setState(() {
                                        final w = _chosenWords.removeAt(i);
                                        _availableWords.add(w);
                                      });
                                    },
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _availableWords.length; i++)
                    ActionChip(
                      label: Text(_availableWords[i]),
                      onPressed: _checked
                          ? null
                          : () {
                              setState(() {
                                final w = _availableWords.removeAt(i);
                                _chosenWords.add(w);
                              });
                            },
                    ),
                ],
              ),
            ],

            const SizedBox(height: 16),

            if (!_checked)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _canSubmit ? _checkDictation : null,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text(
                  'Kiểm tra chính tả',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              )
            else if (eval != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: (passed ? AppTheme.greenColor : AppTheme.amberColor)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: passed ? AppTheme.greenColor : AppTheme.amberColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          passed
                              ? Icons.check_circle
                              : Icons.info_outline_rounded,
                          color: passed
                              ? AppTheme.greenColor
                              : AppTheme.amberColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            passed
                                ? 'Tuyệt vời! Chính xác $pct%'
                                : 'Đạt $pct% — Chú ý các từ tô đỏ bên dưới',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: passed
                                  ? AppTheme.greenColor
                                  : AppTheme.amberColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 5,
                      runSpacing: 6,
                      children: [
                        for (final tok in eval.tokens)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (tok.matched
                                          ? AppTheme.greenColor
                                          : AppTheme.redColor)
                                      .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              tok.displayWord,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: tok.matched
                                    ? AppTheme.greenColor
                                    : AppTheme.redColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (item.sentenceVi.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Dịch: ${item.sentenceVi}',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      _dictationSource == _DictationSource.dialogues
                          ? 'Hội thoại: ${item.targetWord} · ${item.meaningVi}'
                          : 'Từ khóa: ${item.targetWord} — ${item.meaningVi}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _prevSentence,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Trước'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: _nextSentence,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: const Text(
                        'Câu tiếp theo',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildClozeTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final list = _filteredPassages;
    final ex = _clozeExercise;
    if (list.isEmpty || ex == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Chưa có đoạn văn phù hợp cho bộ lọc CEFR này.'),
        ),
      );
    }

    final avgClozePct = (_progress.avgClozeAccuracy * 100).round();
    final res = _clozeResult;
    final scorePct = res == null ? null : (res.accuracy * 100).round();
    final passed = scorePct != null && scorePct >= 80;

    return SingleChildScrollView(
      child: ResponsiveContainer(
        maxWidth: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_progress.totalClozeAttempts > 0) ...[
              Card(
                color: const Color(0xFF0D9488).withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.space_bar_rounded,
                        size: 20,
                        color: Color(0xFF0D9488),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Đã hoàn thành ${_progress.totalClozeAttempts} bài điền từ nghe · TB $avgClozePct%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Passage header & switcher
            Card(
              color: AppTheme.primaryColor.withValues(alpha: 0.07),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        CefrBadge(level: ex.cefrLevel),
                        Text(
                          'Bài ${_clozePassageIndex + 1}/${list.length}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (ex.totalParagraphs > 1)
                          Text(
                            '· Đoạn ${ex.paragraphIndex + 1}/${ex.totalParagraphs}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ex.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _prevClozePassage,
                          icon: const Icon(Icons.chevron_left, size: 18),
                          label: const Text('Bài trước'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _nextClozePassage(),
                          icon: const Icon(Icons.chevron_right, size: 18),
                          label: const Text('Bài sau'),
                        ),
                        if (ex.totalParagraphs > 1)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _nextClozeParagraph,
                            icon: const Icon(Icons.article_outlined, size: 16),
                            label: const Text('Đổi đoạn'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Audio controls + helper toggles
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () => _playClozeAudio(forceSlow: false),
                            icon: const Icon(Icons.volume_up_rounded),
                            label: const Text('Nghe đoạn văn'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          onPressed: () => _playClozeAudio(forceSlow: true),
                          icon: const Icon(Icons.slow_motion_video),
                          label: const Text('Chậm'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Hộp từ gợi ý'),
                          selected: _showClozeWordBank,
                          onSelected: (v) =>
                              setState(() => _showClozeWordBank = v),
                        ),
                        if (!_clozeChecked)
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Gợi ý chữ đầu'),
                            selected: _showClozeLetterHints,
                            onSelected: (v) =>
                                setState(() => _showClozeLetterHints = v),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Interactive paragraph with inline numbered blanks
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.75,
                      color: cs.onSurface,
                    ),
                    children: [
                      for (final seg in ex.segments)
                        if (!seg.isBlank)
                          TextSpan(text: seg.text)
                        else
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: _buildClozeInlinePill(
                              context,
                              blankIdx: seg.blankIndex!,
                              blank: ex.blanks[seg.blankIndex! - 1],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Optional Word Bank chips
            if (_showClozeWordBank && !_clozeChecked) ...[
              Card(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chạm từ để điền vào ô #${_activeClozeBlankIndex + 1} (có kèm 2 từ nhiễu):',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final word in ex.wordBank)
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(word),
                              onPressed: () => _fillClozeFromWordBank(word),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Numbered input fields
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Điền từ còn thiếu theo thứ tự:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < ex.blanks.length; i++) ...[
                      Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text(
                              '(${ex.blanks[i].index})',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: _activeClozeBlankIndex == i
                                    ? AppTheme.primaryColor
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _clozeControllers[i],
                              enabled: !_clozeChecked,
                              onTap: () =>
                                  setState(() => _activeClozeBlankIndex = i),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                hintText: _showClozeLetterHints
                                    ? ex.blanks[i].firstLetterHint
                                    : 'Từ số ${ex.blanks[i].index}...',
                                suffixIcon: _clozeChecked && res != null
                                    ? Icon(
                                        res.perBlankCorrect[i]
                                            ? Icons.check_circle
                                            : Icons.cancel,
                                        size: 18,
                                        color: res.perBlankCorrect[i]
                                            ? AppTheme.greenColor
                                            : AppTheme.redColor,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (i < ex.blanks.length - 1) const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            if (!_clozeChecked)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _canSubmitCloze ? _checkCloze : null,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text(
                  'Kiểm tra bài điền từ',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              )
            else if (res != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (passed ? AppTheme.greenColor : AppTheme.amberColor)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: passed ? AppTheme.greenColor : AppTheme.amberColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          passed ? Icons.check_circle : Icons.info_outline,
                          color: passed
                              ? AppTheme.greenColor
                              : AppTheme.amberColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Đúng ${res.correctCount}/${res.totalCount} chỗ trống ($scorePct%)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: passed
                                  ? AppTheme.greenColor
                                  : AppTheme.amberColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (ex.translationVi.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Bản dịch: ${ex.translationVi}',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _setupCurrentCloze()),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Làm lại đoạn này'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _nextClozePassage(),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Đoạn tiếp theo'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildClozeInlinePill(
    BuildContext context, {
    required int blankIdx,
    required ListeningClozeBlank blank,
  }) {
    final idx0 = blankIdx - 1;
    final typed = idx0 < _clozeControllers.length
        ? _clozeControllers[idx0].text.trim()
        : '';
    final isActive = !_clozeChecked && _activeClozeBlankIndex == idx0;
    final res = _clozeResult;

    Color bg;
    Color fg;
    String label;
    if (_clozeChecked && res != null) {
      final ok = res.perBlankCorrect[idx0];
      bg = (ok ? AppTheme.greenColor : AppTheme.redColor).withValues(
        alpha: 0.14,
      );
      fg = ok ? AppTheme.greenColor : AppTheme.redColor;
      label = ok
          ? '($blankIdx) ${blank.answer}'
          : (typed.isNotEmpty
                ? '($blankIdx) $typed → ${blank.answer}'
                : '($blankIdx) ${blank.answer}');
    } else {
      bg = isActive
          ? AppTheme.primaryColor.withValues(alpha: 0.18)
          : AppTheme.primaryColor.withValues(alpha: 0.08);
      fg = AppTheme.primaryColor;
      label = typed.isNotEmpty
          ? '($blankIdx) $typed'
          : (_showClozeLetterHints
                ? '($blankIdx) ${blank.firstLetterHint}'
                : '($blankIdx) _____');
    }

    return GestureDetector(
      onTap: _clozeChecked
          ? null
          : () => setState(() => _activeClozeBlankIndex = idx0),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isActive ? AppTheme.primaryColor : fg.withValues(alpha: 0.4),
            width: isActive ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      ),
    );
  }

  Widget _buildComprehensionTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filtered = _filteredPassages;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filtered.isEmpty) {
      return const Center(child: Text('Không có bài nghe hiểu phù hợp.'));
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ResponsiveContainer(
          maxWidth: 780,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                color: const Color(0xFF0D9488).withValues(alpha: 0.09),
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.headphones_rounded,
                        color: Color(0xFF0D9488),
                        size: 26,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Chế độ Nghe trước – Mở chữ sau: Văn bản sẽ được ẩn khi bạn nghe bài và trả lời câu hỏi, sau đó tự mở Transcript để đối chiếu.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final p in filtered)
                Builder(
                  builder: (_) {
                    final prog = _readingProgress[p.id];
                    final bestPct = prog == null
                        ? null
                        : (prog.bestAccuracy * 100).round();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        leading: CefrBadge(level: p.cefrLevel),
                        title: Text(
                          p.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${p.topic} · ${p.questions.length} câu hỏi · ${p.estimatedMinutes} phút',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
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
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReadingDetailScreen(
                                passage: p,
                                readingRepo: widget.readingRepo,
                                vocabRepo: widget.vocabRepo,
                                initialListeningMode: true,
                              ),
                            ),
                          );
                          _loadAll(weakOnly: _isWeakDrillMode);
                        },
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Luyện Nghe (Listening)'),
          actions: [
            IconButton(
              onPressed: () => _loadAll(weakOnly: false, randomizeCloze: true),
              tooltip: 'Trộn bài mới',
              icon: const Icon(Icons.shuffle),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            tabs: [
              const Tab(
                icon: Icon(Icons.edit_note_rounded),
                text: 'Chép chính tả',
              ),
              const Tab(
                icon: Icon(Icons.space_bar_rounded),
                text: 'Điền từ nghe',
              ),
              Tab(
                icon: const Icon(Icons.headphones_rounded),
                text: _passages.isEmpty
                    ? 'Nghe hiểu'
                    : 'Nghe hiểu (${_passages.length} bài)',
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              _buildFilterBar(),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildDictationTab(context),
                    _buildClozeTab(context),
                    _buildComprehensionTab(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
