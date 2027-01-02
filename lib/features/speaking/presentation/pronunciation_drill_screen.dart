import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../data/speaking_repository.dart';
import '../domain/connected_speech_drills.dart';
import '../domain/pronunciation_drills.dart';
import '../domain/speech_evaluator.dart';

enum PronunciationDrillMode {
  minimalPairs,
  endingSounds,
  wordStress,
  connectedSpeech,
}

/// Interactive pronunciation trainer tailored for Vietnamese learners:
/// 1. **Minimal Pairs**: ear training (hear & distinguish A vs B) + optional
///    mic STT check to verify the recognizer hears the intended word.
/// 2. **Ending Sounds (`-ed` & `-s/-es`)**: quick mnemonic rules + audio
///    classification drill across `/t/, /d/, /ɪd/` and `/s/, /z/, /ɪz/`.
/// 3. **Word Stress**: 3-choice primary-stress recognition (`Âm 1 / 2 / 3`).
class PronunciationDrillView extends StatefulWidget {
  final SpeakingService? speakingService;
  final SpeakingRepository? speakingRepo;
  final VoidCallback? onProgressUpdated;
  final TtsAccent accent;
  final PronunciationDrillMode initialMode;

  const PronunciationDrillView({
    super.key,
    this.speakingService,
    this.speakingRepo,
    this.onProgressUpdated,
    this.accent = TtsAccent.us,
    this.initialMode = PronunciationDrillMode.minimalPairs,
  });

  @override
  State<PronunciationDrillView> createState() => _PronunciationDrillViewState();
}

class _PronunciationDrillViewState extends State<PronunciationDrillView> {
  final Random _rng = Random();
  late PronunciationDrillMode _subMode;

  // Minimal pairs state
  int _groupIndex = 0;
  int _pairIndex = 0;
  bool _targetIsA = true;
  String? _selectedWord;
  int _pairCorrect = 0;
  int _pairTotal = 0;

  // Optional STT verification on Minimal Pairs
  bool _canRecognize = false;
  bool _isListening = false;
  String _spokenText = '';
  bool? _spokenMatchedTarget;

  // Ending sounds state
  EndingSoundFamily _endingFamily = EndingSoundFamily.ed;
  int _endingIndex = 0;
  String? _selectedEndingGroup;
  int _endingCorrect = 0;
  int _endingTotal = 0;
  bool _showRuleCard = false;

  // Word stress state
  int _stressIndex = 0;
  int? _selectedStress;
  int _stressCorrect = 0;
  int _stressTotal = 0;

  // Connected speech state
  ConnectedSpeechCategory _csCategory = ConnectedSpeechCategory.linking;
  int _csIndex = 0;
  String? _selectedConnected;
  List<String> _csOptions = const [];
  int _csCorrect = 0;
  int _csTotal = 0;

  // Persisted cumulative stats
  int _savedCorrect = 0;
  int _savedTotal = 0;

  @override
  void initState() {
    super.initState();
    _subMode = widget.initialMode;
    _targetIsA = _rng.nextBool();
    _prepareConnectedOptions();
    _checkCapabilities();
    _loadSavedProgress();
  }

  Future<void> _loadSavedProgress() async {
    final repo = widget.speakingRepo;
    if (repo == null) return;
    final prog = await repo.getProgress();
    if (!mounted) return;
    setState(() {
      _savedCorrect = prog.pronunciationCorrect;
      _savedTotal = prog.pronunciationTotal;
    });
  }

  void _recordPronunciation(bool correct) {
    final repo = widget.speakingRepo;
    if (repo == null) return;
    repo.recordPronunciationResult(correct: correct).then((updated) {
      if (!mounted) return;
      setState(() {
        _savedCorrect = updated.pronunciationCorrect;
        _savedTotal = updated.pronunciationTotal;
      });
      widget.onProgressUpdated?.call();
    });
  }

  @override
  void dispose() {
    if (_isListening) {
      widget.speakingService?.stopListening();
      widget.speakingService?.onSpeechPartial = null;
      widget.speakingService?.onSpeechResult = null;
      widget.speakingService?.onSpeechError = null;
    }
    super.dispose();
  }

  Future<void> _checkCapabilities() async {
    final service = widget.speakingService;
    if (service == null) return;
    final caps = await service.getCapabilities();
    if (!mounted) return;
    setState(() => _canRecognize = caps.canRecognize);
  }

  MinimalPairGroup get _group => MinimalPairGroup.defaults[_groupIndex];
  MinimalPairItem get _pair => _group.pairs[_pairIndex];
  String get _targetWord => _targetIsA ? _pair.wordA : _pair.wordB;

  List<EndingSoundItem> get _endingItems =>
      _endingFamily == EndingSoundFamily.ed
      ? EndingSoundItem.edItems
      : EndingSoundItem.sEsItems;
  EndingSoundItem get _endingItem => _endingItems[_endingIndex];

  void _speak(String text, {bool slow = false}) {
    try {
      TtsService().speak(
        text,
        accent: widget.accent,
        customRate: slow ? 0.35 : 0.48,
      );
    } catch (_) {}
  }

  void _pickMinimalPairAnswer(String chosenWord) {
    if (_selectedWord != null) return;
    final ok = chosenWord == _targetWord;
    setState(() {
      _selectedWord = chosenWord;
      _pairTotal++;
      if (ok) _pairCorrect++;
    });
    _recordPronunciation(ok);
  }

  void _nextMinimalPair() {
    setState(() {
      _pairIndex = (_pairIndex + 1) % _group.pairs.length;
      _targetIsA = _rng.nextBool();
      _selectedWord = null;
      _spokenText = '';
      _spokenMatchedTarget = null;
    });
  }

  Future<void> _toggleSpeakCheck() async {
    final service = widget.speakingService;
    if (service == null || !_canRecognize) return;
    if (_isListening) {
      await service.stopListening();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    TtsService().stop();
    final caps = await service.getCapabilities();
    if (!caps.hasPermission) {
      final ok = await service.requestMicPermission();
      if (!ok) return;
    }
    if (!mounted) return;

    service.onSpeechPartial = (p) {
      if (!mounted || !_isListening) return;
      setState(() => _spokenText = p);
    };
    service.onSpeechResult = (finalText) {
      if (!mounted) return;
      final eval = evaluateSpeech(
        expectedSentence: _targetWord,
        spokenText: finalText,
      );
      setState(() {
        _isListening = false;
        _spokenText = finalText;
        _spokenMatchedTarget = eval.accuracy >= 0.99;
      });
    };
    service.onSpeechError = (_) {
      if (!mounted) return;
      setState(() => _isListening = false);
    };

    setState(() {
      _isListening = true;
      _spokenText = '';
      _spokenMatchedTarget = null;
    });
    final started = await service.startListening(locale: widget.accent.locale);
    if (!started && mounted) {
      setState(() => _isListening = false);
    }
  }

  void _pickEndingGroup(String group) {
    if (_selectedEndingGroup != null) return;
    final ok = group == _endingItem.soundGroup;
    setState(() {
      _selectedEndingGroup = group;
      _endingTotal++;
      if (ok) _endingCorrect++;
    });
    _recordPronunciation(ok);
  }

  void _nextEndingItem() {
    setState(() {
      _endingIndex = (_endingIndex + 1) % _endingItems.length;
      _selectedEndingGroup = null;
    });
  }

  WordStressItem get _stressItem => WordStressItem.items[_stressIndex];

  void _pickStress(int syllable) {
    if (_selectedStress != null) return;
    final ok = syllable == _stressItem.stressSyllable;
    setState(() {
      _selectedStress = syllable;
      _stressTotal++;
      if (ok) _stressCorrect++;
    });
    _recordPronunciation(ok);
  }

  void _nextStressItem() {
    setState(() {
      _stressIndex = (_stressIndex + 1) % WordStressItem.items.length;
      _selectedStress = null;
    });
  }

  List<ConnectedSpeechItem> get _csItems =>
      ConnectedSpeechItem.byCategory(_csCategory);
  ConnectedSpeechItem get _csItem => _csItems[_csIndex];

  void _prepareConnectedOptions() {
    final item = _csItem;
    final list = <String>[item.writtenForm, ...item.distractors];
    list.shuffle(_rng);
    _csOptions = list;
  }

  void _pickConnectedAnswer(String choice) {
    if (_selectedConnected != null) return;
    final ok = choice == _csItem.writtenForm;
    setState(() {
      _selectedConnected = choice;
      _csTotal++;
      if (ok) _csCorrect++;
    });
    _recordPronunciation(ok);
  }

  void _nextConnectedItem() {
    setState(() {
      _csIndex = (_csIndex + 1) % _csItems.length;
      _selectedConnected = null;
      _prepareConnectedOptions();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveContainer(
          maxWidth: 740,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.hearing_rounded, size: 16),
                    label: const Text('Cặp âm'),
                    selected: _subMode == PronunciationDrillMode.minimalPairs,
                    onSelected: (_) => setState(
                      () => _subMode = PronunciationDrillMode.minimalPairs,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(
                      Icons.record_voice_over_outlined,
                      size: 16,
                    ),
                    label: const Text('Đuôi -ed/-s'),
                    selected: _subMode == PronunciationDrillMode.endingSounds,
                    onSelected: (_) => setState(
                      () => _subMode = PronunciationDrillMode.endingSounds,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.graphic_eq_rounded, size: 16),
                    label: const Text('Trọng âm'),
                    selected: _subMode == PronunciationDrillMode.wordStress,
                    onSelected: (_) => setState(
                      () => _subMode = PronunciationDrillMode.wordStress,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.link_rounded, size: 16),
                    label: const Text('Nối âm'),
                    selected:
                        _subMode == PronunciationDrillMode.connectedSpeech,
                    onSelected: (_) => setState(
                      () => _subMode = PronunciationDrillMode.connectedSpeech,
                    ),
                  ),
                ],
              ),
              if (_savedTotal > 0) ...[
                const SizedBox(height: 10),
                Card(
                  color: AppTheme.greenColor.withValues(alpha: 0.08),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_outlined,
                          size: 18,
                          color: AppTheme.greenColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tích lũy phát âm: $_savedCorrect/$_savedTotal đúng (${((_savedCorrect / _savedTotal) * 100).round()}%)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (_subMode == PronunciationDrillMode.minimalPairs)
                _buildMinimalPairsBody(context)
              else if (_subMode == PronunciationDrillMode.endingSounds)
                _buildEndingSoundsBody(context)
              else if (_subMode == PronunciationDrillMode.wordStress)
                _buildWordStressBody(context)
              else
                _buildConnectedSpeechBody(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMinimalPairsBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final answered = _selectedWord != null;
    final isRight = _selectedWord == _targetWord;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 6 sound-contrast group chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < MinimalPairGroup.defaults.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(MinimalPairGroup.defaults[i].label),
                  selected: _groupIndex == i,
                  onSelected: (_) {
                    if (_groupIndex == i) return;
                    setState(() {
                      _groupIndex = i;
                      _pairIndex = 0;
                      _targetIsA = _rng.nextBool();
                      _selectedWord = null;
                      _spokenText = '';
                      _spokenMatchedTarget = null;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Mouth-position guide card
        Card(
          color: AppTheme.primaryColor.withValues(alpha: 0.07),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _group.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                    if (_pairTotal > 0)
                      Text(
                        'Đúng $_pairCorrect/$_pairTotal',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: AppTheme.greenColor,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _group.guideVi,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Ear training quiz card
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Cặp ${_pairIndex + 1}/${_group.pairs.length} · Nghe và chọn đúng từ vừa phát:',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => _speak(_targetWord),
                        icon: const Icon(Icons.volume_up_rounded),
                        label: const Text('Nghe từ bí ẩn'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                      ),
                      onPressed: () => _speak(_targetWord, slow: true),
                      icon: const Icon(Icons.slow_motion_video, size: 18),
                      label: const Text('Chậm'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildPairChoiceTile(
                        context,
                        word: _pair.wordA,
                        ipa: _pair.ipaA,
                        vi: _pair.viA,
                        answered: answered,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildPairChoiceTile(
                        context,
                        word: _pair.wordB,
                        ipa: _pair.ipaB,
                        vi: _pair.viB,
                        answered: answered,
                      ),
                    ),
                  ],
                ),
                if (answered) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          (isRight ? AppTheme.greenColor : AppTheme.redColor)
                              .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isRight
                            ? AppTheme.greenColor
                            : AppTheme.redColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRight
                              ? 'Chính xác! Từ vừa đọc là "$_targetWord".'
                              : 'Chưa đúng — Từ vừa đọc là "$_targetWord".',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isRight
                                ? AppTheme.greenColor
                                : AppTheme.redColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(_pair.tip, style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _speak(_pair.wordA),
                              icon: const Icon(Icons.volume_up, size: 16),
                              label: Text('${_pair.wordA} ${_pair.ipaA}'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _speak(_pair.wordB),
                              icon: const Icon(Icons.volume_up, size: 16),
                              label: Text('${_pair.wordB} ${_pair.ipaB}'),
                            ),
                          ],
                        ),
                        if (_canRecognize) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: _toggleSpeakCheck,
                                icon: Icon(
                                  _isListening
                                      ? Icons.stop_rounded
                                      : Icons.mic_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  _isListening
                                      ? 'Đang nghe...'
                                      : 'Nói thử "$_targetWord"',
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (_spokenText.isNotEmpty)
                                Expanded(
                                  child: Text(
                                    _spokenMatchedTarget == true
                                        ? '✓ Máy nghe ra "$_spokenText"'
                                        : 'Máy nghe ra: "$_spokenText"',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: _spokenMatchedTarget == true
                                          ? AppTheme.greenColor
                                          : AppTheme.amberColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _nextMinimalPair,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Cặp âm tiếp theo'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPairChoiceTile(
    BuildContext context, {
    required String word,
    required String ipa,
    required String vi,
    required bool answered,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isTarget = word == _targetWord;
    final isPicked = word == _selectedWord;

    Color bg = cs.surfaceContainer;
    Color border = cs.outlineVariant;
    if (answered) {
      if (isTarget) {
        bg = AppTheme.greenColor.withValues(alpha: 0.14);
        border = AppTheme.greenColor;
      } else if (isPicked) {
        bg = AppTheme.redColor.withValues(alpha: 0.14);
        border = AppTheme.redColor;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: answered ? () => _speak(word) : () => _pickMinimalPairAnswer(word),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: border,
            width: answered && (isTarget || isPicked) ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              word,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              ipa,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppTheme.primaryColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              vi,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEndingSoundsBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = _endingItem;
    final options = _endingFamily == EndingSoundFamily.ed
        ? const ['/t/', '/d/', '/ɪd/']
        : const ['/s/', '/z/', '/ɪz/'];
    final answered = _selectedEndingGroup != null;
    final isRight = _selectedEndingGroup == item.soundGroup;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Đuôi -ed (/t/ · /d/ · /ɪd/)'),
              selected: _endingFamily == EndingSoundFamily.ed,
              onSelected: (_) {
                if (_endingFamily == EndingSoundFamily.ed) return;
                setState(() {
                  _endingFamily = EndingSoundFamily.ed;
                  _endingIndex = 0;
                  _selectedEndingGroup = null;
                });
              },
            ),
            ChoiceChip(
              label: const Text('Đuôi -s/-es (/s/ · /z/ · /ɪz/)'),
              selected: _endingFamily == EndingSoundFamily.sEs,
              onSelected: (_) {
                if (_endingFamily == EndingSoundFamily.sEs) return;
                setState(() {
                  _endingFamily = EndingSoundFamily.sEs;
                  _endingIndex = 0;
                  _selectedEndingGroup = null;
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Quick mnemonic rules toggle
        Card(
          color: AppTheme.amberColor.withValues(alpha: 0.1),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _showRuleCard = !_showRuleCard),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.lightbulb_outline,
                        size: 18,
                        color: AppTheme.amberColor,
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Mẹo nhớ nhanh quy tắc phát âm đuôi',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (_endingTotal > 0) ...[
                        Text(
                          '$_endingCorrect/$_endingTotal',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.greenColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Icon(
                        _showRuleCard
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                      ),
                    ],
                  ),
                  if (_showRuleCard) ...[
                    const SizedBox(height: 8),
                    Text(
                      _endingFamily == EndingSoundFamily.ed
                          ? '• /ɪd/: từ gốc kết thúc bằng âm /t/, /d/ (wanted, needed)\n• /t/: âm vô thanh /p, k, f, s, ʃ, tʃ/ (stopped, worked, watched)\n• /d/: các âm hữu thanh & nguyên âm còn lại (played, cleaned, loved)'
                          : '• /ɪz/: âm gió /s, z, ʃ, tʃ, dʒ, ks/ (watches, washes, fixes, changes)\n• /s/: âm vô thanh /p, t, k, f, θ/ (stops, writes, books, laughs)\n• /z/: các âm hữu thanh & nguyên âm còn lại (plays, runs, bags, lives)',
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Câu ${_endingIndex + 1}/${_endingItems.length} · Chọn cách phát âm âm cuối đúng:',
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Column(
                    children: [
                      Text(
                        item.inflectedWord,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Từ gốc: ${item.baseWord}',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _speak(item.inflectedWord, slow: true),
                        icon: const Icon(Icons.volume_up_rounded, size: 18),
                        label: const Text('Nghe phát âm'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: answered
                              ? null
                              : () => _pickEndingGroup(options[i]),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            decoration: BoxDecoration(
                              color: answered
                                  ? (options[i] == item.soundGroup
                                        ? AppTheme.greenColor.withValues(
                                            alpha: 0.16,
                                          )
                                        : (options[i] == _selectedEndingGroup
                                              ? AppTheme.redColor.withValues(
                                                  alpha: 0.16,
                                                )
                                              : cs.surfaceContainer))
                                  : cs.surfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: answered
                                    ? (options[i] == item.soundGroup
                                          ? AppTheme.greenColor
                                          : (options[i] == _selectedEndingGroup
                                                ? AppTheme.redColor
                                                : cs.outlineVariant))
                                    : cs.outlineVariant,
                                width:
                                    answered &&
                                        (options[i] == item.soundGroup ||
                                            options[i] == _selectedEndingGroup)
                                    ? 2
                                    : 1,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                options[i],
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (answered) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          (isRight ? AppTheme.greenColor : AppTheme.redColor)
                              .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isRight
                            ? AppTheme.greenColor
                            : AppTheme.redColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${isRight ? 'Chính xác!' : 'Đáp án đúng: ${item.soundGroup}'} · ${item.inflectedWord} ${item.ipa}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isRight
                                ? AppTheme.greenColor
                                : AppTheme.redColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.explanationVi,
                          style: const TextStyle(fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '“${item.example}”',
                                style: const TextStyle(
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => _speak(item.example),
                              icon: const Icon(Icons.volume_up_outlined),
                              tooltip: 'Nghe câu ví dụ',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _nextEndingItem,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Từ tiếp theo'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWordStressBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = _stressItem;
    final answered = _selectedStress != null;
    final isRight = _selectedStress == item.stressSyllable;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Từ ${_stressIndex + 1}/${WordStressItem.items.length}',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (_stressTotal > 0)
                      Text(
                        'Đúng $_stressCorrect/$_stressTotal',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.greenColor,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  item.word,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.syllables}  ·  ${item.meaningVi}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _speak(item.word),
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                      label: const Text('Nghe mẫu'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _speak(item.word, slow: true),
                      icon: const Icon(Icons.slow_motion_video, size: 18),
                      label: const Text('Chậm'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Trọng âm chính rơi vào âm tiết nào?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var syl = 1; syl <= 3; syl++) ...[
                      if (syl > 1) const SizedBox(width: 8),
                      Expanded(
                        child: _buildStressOptionButton(
                          context,
                          syllable: syl,
                          answered: answered,
                          isCorrectOption: syl == item.stressSyllable,
                          isSelected: _selectedStress == syl,
                        ),
                      ),
                    ],
                  ],
                ),
                if (answered) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          (isRight ? AppTheme.greenColor : AppTheme.redColor)
                              .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isRight
                            ? AppTheme.greenColor
                            : AppTheme.redColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${isRight ? 'Chính xác!' : 'Đáp án đúng: Âm ${item.stressSyllable}'} · ${item.word} ${item.ipa}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isRight
                                ? AppTheme.greenColor
                                : AppTheme.redColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.ruleVi,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _nextStressItem,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Từ tiếp theo'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStressOptionButton(
    BuildContext context, {
    required int syllable,
    required bool answered,
    required bool isCorrectOption,
    required bool isSelected,
  }) {
    final cs = Theme.of(context).colorScheme;
    Color bg = cs.surfaceContainerLowest;
    Color border = cs.outlineVariant;
    Color fg = cs.onSurface;
    if (answered) {
      if (isCorrectOption) {
        bg = AppTheme.greenColor.withValues(alpha: 0.14);
        border = AppTheme.greenColor;
        fg = AppTheme.greenColor;
      } else if (isSelected) {
        bg = AppTheme.redColor.withValues(alpha: 0.14);
        border = AppTheme.redColor;
        fg = AppTheme.redColor;
      }
    }
    return InkWell(
      onTap: answered ? null : () => _pickStress(syllable),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: border,
            width: (answered && (isCorrectOption || isSelected)) ? 1.8 : 1,
          ),
        ),
        child: Text(
          'Âm $syllable',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      ),
    );
  }

  Widget _buildConnectedSpeechBody(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = _csItem;
    final answered = _selectedConnected != null;
    final isRight = _selectedConnected == item.writtenForm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final cat in ConnectedSpeechCategory.values)
              ChoiceChip(
                label: Text(cat.label),
                selected: _csCategory == cat,
                onSelected: (_) {
                  if (_csCategory == cat) return;
                  try {
                    TtsService().stop();
                  } catch (_) {}
                  setState(() {
                    _csCategory = cat;
                    _csIndex = 0;
                    _selectedConnected = null;
                    _prepareConnectedOptions();
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Cụm ${_csIndex + 1}/${_csItems.length} · Nghe giọng nói nhanh tự nhiên và chọn đúng cụm:',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    if (_csTotal > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '$_csCorrect/$_csTotal',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: AppTheme.greenColor,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Âm nghe thực tế ngoài đời:',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '“${item.spokenGuide}”',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.ipa,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        try {
                          TtsService().speak(
                            item.ttsNaturalText,
                            accent: widget.accent,
                            customRate: 0.56,
                          );
                        } catch (_) {}
                      },
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                      label: const Text('Nghe tự nhiên'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _speak(item.writtenForm, slow: true),
                      icon: const Icon(Icons.slow_motion_video, size: 18),
                      label: const Text('Nghe tách chậm'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final opt in _csOptions) ...[
                  Builder(
                    builder: (_) {
                      final isTarget = opt == item.writtenForm;
                      final isPicked = opt == _selectedConnected;
                      Color bg = cs.surfaceContainerLowest;
                      Color border = cs.outlineVariant;
                      if (answered) {
                        if (isTarget) {
                          bg = AppTheme.greenColor.withValues(alpha: 0.14);
                          border = AppTheme.greenColor;
                        } else if (isPicked) {
                          bg = AppTheme.redColor.withValues(alpha: 0.14);
                          border = AppTheme.redColor;
                        }
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: answered
                              ? () => _speak(opt)
                              : () => _pickConnectedAnswer(opt),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: border,
                                width: answered && (isTarget || isPicked)
                                    ? 1.8
                                    : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    opt,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (answered && isTarget)
                                  const Icon(
                                    Icons.check_circle,
                                    color: AppTheme.greenColor,
                                    size: 20,
                                  )
                                else if (answered && isPicked)
                                  const Icon(
                                    Icons.cancel,
                                    color: AppTheme.redColor,
                                    size: 20,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                if (answered) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          (isRight ? AppTheme.greenColor : AppTheme.redColor)
                              .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isRight
                            ? AppTheme.greenColor
                            : AppTheme.redColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${isRight ? 'Chính xác!' : 'Đáp án: ${item.writtenForm}'} — ${item.meaningVi}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isRight
                                ? AppTheme.greenColor
                                : AppTheme.redColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(item.tipVi, style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '“${item.exampleEn}”',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    item.exampleVi,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: cs.onSurfaceVariant,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _speak(item.exampleEn),
                              icon: const Icon(Icons.volume_up_outlined),
                              tooltip: 'Nghe câu ví dụ',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _nextConnectedItem,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Cụm nối âm tiếp theo'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
