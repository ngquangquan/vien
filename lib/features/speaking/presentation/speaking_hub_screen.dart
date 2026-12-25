import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/ipa_pronunciation_bar.dart';
import '../../settings/data/settings_repository.dart';
import '../data/dialogue_repository.dart';
import '../data/speaking_repository.dart';
import '../domain/dialogue_models.dart';
import '../domain/speech_evaluator.dart';
import 'dialogue_practice_screen.dart';
import 'pronunciation_drill_screen.dart';

class SpeakingHubScreen extends StatefulWidget {
  final SpeakingRepository speakingRepo;
  final SettingsRepository settingsRepo;
  final SpeakingService? speakingService;
  final DialogueRepository? dialogueRepo;

  const SpeakingHubScreen({
    super.key,
    required this.speakingRepo,
    required this.settingsRepo,
    this.speakingService,
    this.dialogueRepo,
  });

  @override
  State<SpeakingHubScreen> createState() => _SpeakingHubScreenState();
}

class _SpeakingHubScreenState extends State<SpeakingHubScreen> {
  static const List<String> _cefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];

  late final SpeakingService _speakingService;
  late final DialogueRepository _dialogueRepo;
  SpeakingCapabilities _capabilities = SpeakingCapabilities.unsupported;

  List<SpeakingPracticeItem> _items = [];
  List<SpeakingDialogue> _dialogues = [];
  SpeakingListeningProgress _progress = SpeakingListeningProgress.empty;
  bool _isWeakShadowingMode = false;
  bool _isLoading = true;
  bool _isDialoguesLoading = true;
  String? _selectedCefr;
  TtsAccent _accent = TtsAccent.us;
  int _index = 0;

  // Shadowing state
  bool _showViInShadowing = true;
  bool _isRecording = false;
  bool _hasRecording = false;
  bool _isPlayingRecording = false;
  bool _isListeningStt = false;
  String _sttText = '';
  String? _sttError;
  SpeechEvaluation? _evaluation;

  // Reflex state
  int _reflexSecondsTotal = 15;
  int _reflexSecondsLeft = 15;
  Timer? _reflexTimer;
  bool _reflexRevealed = false;
  bool _showKeywordHint = false;
  int _reflexFluentCount = 0;

  // Audio loop state
  bool _isLoopRunning = false;
  int _loopSessionId = 0;
  double _loopRate = 0.45;
  int _loopPauseSeconds = 4;
  bool _loopSpeakVietnamese = true;
  String _loopStepLabel = 'Sẵn sàng phát rảnh tay';

  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _speakingService = widget.speakingService ?? SpeakingService();
    _dialogueRepo = widget.dialogueRepo ?? DialogueRepository();
    _bindSpeakingCallbacks();
    _initData();
  }

  void _bindSpeakingCallbacks() {
    _speakingService.onSpeechPartial = (partial) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _sttText = partial;
        _sttError = null;
        if (_items.isNotEmpty) {
          _evaluation = evaluateSpeech(
            expectedSentence: _items[_index].sentenceEn,
            spokenText: partial,
          );
        }
      });
    };
    _speakingService.onSpeechResult = (finalText) {
      if (!mounted || _isDisposed) return;
      SpeechEvaluation? eval;
      SpeakingPracticeItem? currentItem;
      if (_items.isNotEmpty) {
        currentItem = _items[_index];
        eval = evaluateSpeech(
          expectedSentence: currentItem.sentenceEn,
          spokenText: finalText,
        );
      }
      setState(() {
        _isListeningStt = false;
        _sttText = finalText;
        _sttError = null;
        _evaluation = eval;
      });
      if (currentItem != null && eval != null) {
        widget.speakingRepo
            .recordShadowingResult(item: currentItem, accuracy: eval.accuracy)
            .then((updated) {
              if (!mounted || _isDisposed) return;
              setState(() => _progress = updated);
            });
      }
    };
    _speakingService.onSpeechError = (code) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isListeningStt = false;
        _sttError = 'Không nhận diện được giọng nói (mã $code). Hãy thử nói rõ hơn.';
      });
    };
    _speakingService.onPlaybackComplete = () {
      if (!mounted || _isDisposed) return;
      setState(() => _isPlayingRecording = false);
    };
  }

  Future<void> _initData() async {
    final caps = await _speakingService.getCapabilities();
    final prefs = await widget.settingsRepo.getPreferences();
    if (!mounted || _isDisposed) return;
    _capabilities = caps;
    if (prefs.preferredCefr.length == 1 &&
        _cefrOptions.contains(prefs.preferredCefr.first)) {
      _selectedCefr = prefs.preferredCefr.first;
    }
    await _loadSentences();
  }

  Future<void> _loadSentences({bool weakOnly = false}) async {
    _stopAllAudio();
    setState(() {
      _isLoading = true;
      _isDialoguesLoading = true;
      _isWeakShadowingMode = weakOnly;
    });
    final cefrFilter = _selectedCefr != null
        ? <String>[_selectedCefr!]
        : const <String>[];
    final progress = await widget.speakingRepo.getProgress();
    final items = weakOnly
        ? progress
              .missedBySource('shadowing')
              .map((m) => m.toPracticeItem())
              .toList()
        : await widget.speakingRepo.getPracticeSentences(
            limit: 25,
            preferredCefr: cefrFilter,
          );
    final dialogues = await _dialogueRepo.getDialogues(
      cefrLevel: _selectedCefr,
    );
    if (!mounted || _isDisposed) return;
    setState(() {
      _progress = progress;
      _items = items;
      _dialogues = dialogues;
      _index = 0;
      _isLoading = false;
      _isDialoguesLoading = false;
      _resetCardStates();
    });
  }

  void _resetCardStates() {
    _hasRecording = false;
    _isRecording = false;
    _isPlayingRecording = false;
    _isListeningStt = false;
    _sttText = '';
    _sttError = null;
    _evaluation = null;
    _reflexTimer?.cancel();
    _reflexSecondsLeft = _reflexSecondsTotal;
    _reflexRevealed = false;
    _showKeywordHint = false;
  }

  void _stopAllAudio() {
    _loopSessionId++;
    _isLoopRunning = false;
    _reflexTimer?.cancel();
    TtsService().stop();
    if (_isRecording) {
      _speakingService.stopRecording();
      _isRecording = false;
    }
    if (_isPlayingRecording) {
      _speakingService.stopPlayback();
      _isPlayingRecording = false;
    }
    if (_isListeningStt) {
      _speakingService.stopListening();
      _isListeningStt = false;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopAllAudio();
    _speakingService.onSpeechPartial = null;
    _speakingService.onSpeechResult = null;
    _speakingService.onSpeechError = null;
    _speakingService.onPlaybackComplete = null;
    super.dispose();
  }

  void _goNext() {
    if (_items.isEmpty) return;
    _stopAllAudio();
    setState(() {
      _index = (_index + 1) % _items.length;
      _resetCardStates();
    });
  }

  void _goPrevious() {
    if (_items.isEmpty) return;
    _stopAllAudio();
    setState(() {
      _index = (_index - 1 + _items.length) % _items.length;
      _resetCardStates();
    });
  }

  Future<bool> _ensureMicPermission() async {
    if (_capabilities.hasPermission) return true;
    final granted = await _speakingService.requestMicPermission();
    if (!mounted || _isDisposed) return false;
    setState(() {
      _capabilities = SpeakingCapabilities(
        canRecord: _capabilities.canRecord,
        canRecognize: _capabilities.canRecognize,
        hasPermission: granted,
      );
    });
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cần cấp quyền Micro để ghi âm và kiểm tra phát âm.'),
        ),
      );
    }
    return granted;
  }

  Future<void> _speakSlowThenNormal(String text) async {
    await TtsService().speakAndWait(text, accent: _accent, customRate: 0.35);
    if (!mounted || _isDisposed) return;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted || _isDisposed) return;
    await TtsService().speakAndWait(text, accent: _accent, customRate: 0.5);
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      final ok = await _speakingService.stopRecording();
      if (!mounted || _isDisposed) return;
      setState(() {
        _isRecording = false;
        _hasRecording = ok;
      });
      return;
    }

    if (!await _ensureMicPermission()) return;
    final started = await _speakingService.startRecording();
    if (!mounted || _isDisposed) return;
    setState(() {
      _isRecording = started;
      if (started) _hasRecording = false;
    });
  }

  Future<void> _togglePlayback() async {
    if (_isPlayingRecording) {
      await _speakingService.stopPlayback();
      if (!mounted || _isDisposed) return;
      setState(() => _isPlayingRecording = false);
      return;
    }
    _bindSpeakingCallbacks();
    final started = await _speakingService.playRecording();
    if (!mounted || _isDisposed) return;
    setState(() => _isPlayingRecording = started);
  }

  Future<void> _toggleStt() async {
    if (_isListeningStt) {
      await _speakingService.stopListening();
      if (!mounted || _isDisposed) return;
      setState(() => _isListeningStt = false);
      return;
    }
    if (!await _ensureMicPermission()) return;
    _bindSpeakingCallbacks();
    setState(() {
      _sttError = null;
      _sttText = '';
      _evaluation = null;
    });
    final ok = await _speakingService.startListening(locale: _accent.locale);
    if (!mounted || _isDisposed) return;
    setState(() {
      _isListeningStt = ok;
      if (!ok) {
        _sttError =
            'Thiết bị hiện tại chưa hỗ trợ nhận diện giọng nói offline.';
      }
    });
  }

  void _startReflexTimer() {
    _reflexTimer?.cancel();
    setState(() {
      _reflexSecondsLeft = _reflexSecondsTotal;
      _reflexRevealed = false;
    });
    _reflexTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isDisposed) {
        timer.cancel();
        return;
      }
      if (_reflexSecondsLeft <= 1) {
        timer.cancel();
        setState(() {
          _reflexSecondsLeft = 0;
          _reflexRevealed = true;
        });
      } else {
        setState(() => _reflexSecondsLeft--);
      }
    });
  }

  Future<void> _toggleAudioLoop() async {
    if (_isLoopRunning) {
      _loopSessionId++;
      await TtsService().stop();
      if (!mounted || _isDisposed) return;
      setState(() {
        _isLoopRunning = false;
        _loopStepLabel = 'Đã tạm dừng';
      });
      return;
    }

    if (_items.isEmpty) return;
    final sessionId = ++_loopSessionId;
    setState(() => _isLoopRunning = true);

    while (mounted && !_isDisposed && _loopSessionId == sessionId) {
      final item = _items[_index];
      setState(() => _loopStepLabel = 'Đang đọc từ: ${item.targetWord}');
      await TtsService().speakAndWait(
        item.targetWord,
        accent: _accent,
        customRate: _loopRate,
      );
      if (!_stillRunningLoop(sessionId)) break;

      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!_stillRunningLoop(sessionId)) break;

      if (_loopSpeakVietnamese && item.meaningVi.isNotEmpty) {
        setState(() => _loopStepLabel = 'Đang đọc nghĩa tiếng Việt...');
        await TtsService().speakAndWait(
          item.meaningVi,
          languageOverride: 'vi-VN',
          customRate: 0.5,
        );
        if (!_stillRunningLoop(sessionId)) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!_stillRunningLoop(sessionId)) break;
      }

      setState(() => _loopStepLabel = 'Đang đọc câu mẫu...');
      await TtsService().speakAndWait(
        item.sentenceEn,
        accent: _accent,
        customRate: _loopRate,
      );
      if (!_stillRunningLoop(sessionId)) break;

      setState(
        () => _loopStepLabel =
            'Nghỉ $_loopPauseSeconds giây để bạn nhẩm theo...',
      );
      await Future<void>.delayed(Duration(seconds: _loopPauseSeconds));
      if (!_stillRunningLoop(sessionId)) break;

      setState(() {
        _index = (_index + 1) % _items.length;
      });
    }
  }

  bool _stillRunningLoop(int sessionId) =>
      mounted && !_isDisposed && _isLoopRunning && _loopSessionId == sessionId;

  Widget _buildCefrAndAccentBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
                      if (_selectedCefr == null) return;
                      setState(() => _selectedCefr = null);
                      _loadSentences();
                    },
                  ),
                  for (final lvl in _cefrOptions) ...[
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: Text(lvl),
                      selected: _selectedCefr == lvl,
                      onSelected: (_) {
                        if (_selectedCefr == lvl) return;
                        setState(() => _selectedCefr = lvl);
                        _loadSentences();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SegmentedButton<TtsAccent>(
            segments: const [
              ButtonSegment(value: TtsAccent.us, label: Text('US')),
              ButtonSegment(value: TtsAccent.uk, label: Text('UK')),
            ],
            selected: {_accent},
            onSelectionChanged: (s) => setState(() => _accent = s.first),
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightedSentence(SpeakingPracticeItem item) {
    final sentence = item.sentenceEn;
    final match = RegExp(
      '\\b${RegExp.escape(item.targetWord)}\\w*',
      caseSensitive: false,
    ).firstMatch(sentence);

    if (match == null) {
      return Text(
        sentence,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          height: 1.45,
        ),
      );
    }

    return Text.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          height: 1.45,
        ),
        children: [
          TextSpan(text: sentence.substring(0, match.start)),
          TextSpan(
            text: sentence.substring(match.start, match.end),
            style: const TextStyle(
              color: AppTheme.primaryColor,
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.underline,
            ),
          ),
          TextSpan(text: sentence.substring(match.end)),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildNavigationBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        OutlinedButton.icon(
          onPressed: _goPrevious,
          icon: const Icon(Icons.chevron_left),
          label: const Text('Câu trước'),
        ),
        Text(
          '${_index + 1} / ${_items.length}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        OutlinedButton.icon(
          onPressed: _goNext,
          icon: const Icon(Icons.chevron_right),
          label: const Text('Câu tiếp'),
        ),
      ],
    );
  }

  Widget _buildShadowingTab(SpeakingPracticeItem item) {
    final cs = Theme.of(context).colorScheme;
    final weakShadow = _progress.missedBySource('shadowing');
    final avgPct = (_progress.avgShadowingAccuracy * 100).round();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveContainer(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_progress.totalShadowingAttempts > 0 ||
                  weakShadow.isNotEmpty) ...[
                Card(
                  color: AppTheme.primaryColor.withValues(alpha: 0.07),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.insights_rounded,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _isWeakShadowingMode
                                ? 'Đang luyện lại ${weakShadow.length} câu đọc chưa đạt'
                                : 'Đã luyện ${_progress.totalShadowingAttempts} lượt · Điểm TB $avgPct%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        if (weakShadow.isNotEmpty && !_isWeakShadowingMode)
                          TextButton(
                            onPressed: () => _loadSentences(weakOnly: true),
                            child: Text('Ôn ${weakShadow.length} câu yếu'),
                          )
                        else if (_isWeakShadowingMode)
                          TextButton(
                            onPressed: () => _loadSentences(weakOnly: false),
                            child: const Text('Luyện chung'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Chip(
                            label: Text(
                              item.targetWord,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (item.cefrLevel != null) ...[
                            const SizedBox(width: 8),
                            CefrBadge(level: item.cefrLevel),
                          ],
                        ],
                      ),
                      if (item.pronunciations.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        IpaPronunciationBar(
                          text: item.targetWord,
                          pronunciations: item.pronunciations,
                          fontSize: 14,
                        ),
                      ],
                      const SizedBox(height: 14),
                      _buildHighlightedSentence(item),
                      const SizedBox(height: 10),
                      if (_showViInShadowing && item.sentenceVi.isNotEmpty)
                        Text(
                          item.sentenceVi,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      TextButton(
                        onPressed: () => setState(
                          () => _showViInShadowing = !_showViInShadowing,
                        ),
                        child: Text(
                          _showViInShadowing
                              ? 'Ẩn nghĩa tiếng Việt'
                              : 'Hiện nghĩa tiếng Việt',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => TtsService().speak(
                              item.sentenceEn,
                              accent: _accent,
                              customRate: 0.35,
                            ),
                            icon: const Icon(Icons.slow_motion_video, size: 18),
                            label: const Text('Nghe chậm'),
                          ),
                          ElevatedButton.icon(
                            onPressed: () => TtsService().speak(
                              item.sentenceEn,
                              accent: _accent,
                              customRate: 0.5,
                            ),
                            icon: const Icon(Icons.volume_up, size: 18),
                            label: const Text('Nghe chuẩn'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _speakSlowThenNormal(item.sentenceEn),
                            icon: const Icon(Icons.repeat_one, size: 18),
                            label: const Text('Chậm → Chuẩn'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Tự ghi âm & Kiểm tra phát âm',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!_capabilities.canRecord &&
                          !_capabilities.canRecognize)
                        Text(
                          // App Store rejects text naming other platforms.
                          Theme.of(context).platform == TargetPlatform.iOS
                              ? 'Tính năng ghi âm và nhận diện giọng nói chưa khả dụng trên thiết bị này.'
                              : 'Tính năng ghi âm và nhận diện giọng nói offline khả dụng trên thiết bị Android có Micro.',
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        )
                      else ...[
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (_capabilities.canRecord)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isRecording
                                      ? AppTheme.redColor
                                      : AppTheme.primaryColor,
                                ),
                                onPressed: _toggleRecord,
                                icon: Icon(
                                  _isRecording ? Icons.stop : Icons.mic,
                                ),
                                label: Text(
                                  _isRecording
                                      ? 'Dừng ghi âm'
                                      : 'Ghi âm giọng mình',
                                ),
                              ),
                            if (_hasRecording)
                              OutlinedButton.icon(
                                onPressed: _togglePlayback,
                                icon: Icon(
                                  _isPlayingRecording
                                      ? Icons.stop
                                      : Icons.play_arrow,
                                ),
                                label: Text(
                                  _isPlayingRecording
                                      ? 'Dừng phát'
                                      : 'Nghe lại giọng mình',
                                ),
                              ),
                            if (_capabilities.canRecognize)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isListeningStt
                                      ? AppTheme.amberColor
                                      : AppTheme.secondaryColor,
                                ),
                                onPressed: _toggleStt,
                                icon: Icon(
                                  _isListeningStt
                                      ? Icons.hearing
                                      : Icons.record_voice_over,
                                ),
                                label: Text(
                                  _isListeningStt
                                      ? 'Đang nghe... (Dừng)'
                                      : 'Nói kiểm tra (STT)',
                                ),
                              ),
                          ],
                        ),
                        if (_sttText.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Bạn đã nói: "$_sttText"',
                            style: const TextStyle(fontStyle: FontStyle.italic),
                          ),
                        ],
                        if (_sttError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _sttError!,
                            style: const TextStyle(
                              color: AppTheme.redColor,
                              fontSize: 13,
                            ),
                          ),
                        ],
                        if (_evaluation != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Độ khớp: ${(_evaluation!.accuracy * 100).round()}% '
                            '(${_evaluation!.matchedCount}/${_evaluation!.totalCount} từ)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _evaluation!.accuracy >= 0.75
                                  ? AppTheme.greenColor
                                  : AppTheme.amberColor,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _evaluation!.tokens.map((t) {
                              final color = t.matched
                                  ? AppTheme.greenColor
                                  : AppTheme.redColor;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: color),
                                ),
                                child: Text(
                                  t.displayWord,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _buildNavigationBar(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReflexTab(SpeakingPracticeItem item) {
    final promptText = item.sentenceVi.isNotEmpty
        ? item.sentenceVi
        : item.meaningVi;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveContainer(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Hãy nói thành câu tiếng Anh:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.grey,
                            ),
                          ),
                          Chip(
                            avatar: const Icon(Icons.timer_outlined, size: 18),
                            label: Text('${_reflexSecondsLeft}s'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        promptText,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_showKeywordHint)
                        Chip(
                          label: Text('Từ khóa gợi ý: ${item.targetWord}'),
                        )
                      else
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _showKeywordHint = true),
                          icon: const Icon(Icons.lightbulb_outline, size: 18),
                          label: const Text('Gợi ý từ khóa'),
                        ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final sec in const [10, 15, 20])
                            ChoiceChip(
                              label: Text('${sec}s'),
                              selected: _reflexSecondsTotal == sec,
                              onSelected: (_) {
                                setState(() {
                                  _reflexSecondsTotal = sec;
                                  _reflexSecondsLeft = sec;
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _startReflexTimer,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Bắt đầu đếm ngược'),
                          ),
                          if (_capabilities.canRecognize)
                            OutlinedButton.icon(
                              onPressed: _toggleStt,
                              icon: Icon(
                                _isListeningStt ? Icons.stop : Icons.mic,
                              ),
                              label: Text(
                                _isListeningStt ? 'Dừng nói' : 'Nói vào Micro',
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: () {
                              _reflexTimer?.cancel();
                              setState(() => _reflexRevealed = true);
                              TtsService().speak(
                                item.sentenceEn,
                                accent: _accent,
                              );
                            },
                            icon: const Icon(Icons.visibility),
                            label: const Text('Xem câu mẫu'),
                          ),
                        ],
                      ),
                      if (_sttText.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Bạn nói: "$_sttText"',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontStyle: FontStyle.italic),
                        ),
                      ],
                      if (_reflexRevealed) ...[
                        const Divider(height: 28),
                        _buildHighlightedSentence(item),
                        if (item.pronunciations.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          IpaPronunciationBar(
                            text: item.targetWord,
                            pronunciations: item.pronunciations,
                            fontSize: 14,
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => TtsService().speak(
                                item.sentenceEn,
                                accent: _accent,
                              ),
                              icon: const Icon(Icons.volume_up),
                              label: const Text('Nghe lại mẫu'),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.greenColor,
                              ),
                              onPressed: () {
                                setState(() => _reflexFluentCount++);
                                _goNext();
                              },
                              icon: const Icon(Icons.check),
                              label: const Text('Nói trôi chảy'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _goNext,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Cần luyện thêm'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Đã phản xạ trôi chảy phiên này: $_reflexFluentCount câu',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 12),
              _buildNavigationBar(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAudioLoopTab(SpeakingPracticeItem item) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveContainer(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        _loopStepLabel,
                        style: const TextStyle(
                          color: AppTheme.primaryColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        item.targetWord,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (item.pronunciations.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        IpaPronunciationBar(
                          text: item.targetWord,
                          pronunciations: item.pronunciations,
                          fontSize: 14,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        item.meaningVi,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppTheme.accentColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        item.sentenceEn,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, height: 1.4),
                      ),
                      if (item.sentenceVi.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.sentenceVi,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isLoopRunning
                              ? AppTheme.redColor
                              : AppTheme.primaryColor,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                        ),
                        onPressed: _toggleAudioLoop,
                        icon: Icon(
                          _isLoopRunning ? Icons.pause : Icons.play_arrow,
                        ),
                        label: Text(
                          _isLoopRunning
                              ? 'Dừng phát rảnh tay'
                              : 'Bắt đầu nghe & nhẩm theo',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tốc độ đọc tiếng Anh: ${(_loopRate * 100).round()}%',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Slider(
                        value: _loopRate,
                        min: 0.25,
                        max: 0.85,
                        divisions: 6,
                        onChanged: (val) => setState(() => _loopRate = val),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Thời gian nghỉ để nhẩm theo:',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final sec in const [2, 4, 6])
                            ChoiceChip(
                              label: Text('$sec giây'),
                              selected: _loopPauseSeconds == sec,
                              onSelected: (_) =>
                                  setState(() => _loopPauseSeconds = sec),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Đọc nghĩa tiếng Việt xen kẽ'),
                        value: _loopSpeakVietnamese,
                        onChanged: (val) =>
                            setState(() => _loopSpeakVietnamese = val),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildNavigationBar(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDialoguesTab() {
    if (_isDialoguesLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_dialogues.isEmpty) {
      return const Center(child: Text('Không có hội thoại phù hợp.'));
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveContainer(
          maxWidth: 780,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                color: const Color(0xFF10B981).withValues(alpha: 0.09),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.forum_rounded,
                        color: Color(0xFF10B981),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Đã đóng vai hoàn thành ${_progress.completedDialoguesCount} / ${_dialogues.length} hội thoại',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              for (final dlg in _dialogues)
                Builder(
                  builder: (_) {
                    final rec = _progress.dialogueProgress[dlg.id];
                    final bestPct = rec == null
                        ? null
                        : (rec.bestAccuracy * 100).round();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          _stopAllAudio();
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DialoguePracticeScreen(
                                dialogue: dlg,
                                speakingService: _speakingService,
                                speakingRepo: widget.speakingRepo,
                                initialAccent: _accent,
                              ),
                            ),
                          );
                          if (mounted) {
                            _bindSpeakingCallbacks();
                            final refreshed = await widget.speakingRepo
                                .getProgress();
                            if (mounted) {
                              setState(() => _progress = refreshed);
                            }
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CefrBadge(level: dlg.cefrLevel),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryColor.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      dlg.topic,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (bestPct != null) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.greenColor.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '✓ $bestPct%',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.greenColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    '${dlg.lines.length} lượt',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                dlg.titleVi,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dlg.title,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (dlg.keyExpressions.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: dlg.keyExpressions
                                      .map(
                                        (e) => Chip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(
                                            e,
                                            style: const TextStyle(
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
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

  Widget _buildEmptySentencesView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('Chưa có câu ví dụ nào để luyện nói.'),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _loadSentences,
            child: const Text('Tải lại'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Luyện nói & Phản xạ'),
          actions: [
            IconButton(
              onPressed: _loadSentences,
              tooltip: 'Trộn câu mới',
              icon: const Icon(Icons.shuffle),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.record_voice_over), text: 'Shadowing'),
              Tab(icon: Icon(Icons.bolt), text: 'Phản xạ nói'),
              Tab(icon: Icon(Icons.headphones), text: 'Nghe rảnh tay'),
              Tab(icon: Icon(Icons.forum_outlined), text: 'Hội thoại'),
              Tab(icon: Icon(Icons.hearing_rounded), text: 'Phát âm'),
            ],
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              _buildCefrAndAccentBar(),
              Expanded(
                child: TabBarView(
                  children: [
                    if (_isLoading)
                      const Center(child: CircularProgressIndicator())
                    else if (_items.isEmpty)
                      _buildEmptySentencesView()
                    else
                      _buildShadowingTab(_items[_index]),
                    if (_isLoading)
                      const Center(child: CircularProgressIndicator())
                    else if (_items.isEmpty)
                      _buildEmptySentencesView()
                    else
                      _buildReflexTab(_items[_index]),
                    if (_isLoading)
                      const Center(child: CircularProgressIndicator())
                    else if (_items.isEmpty)
                      _buildEmptySentencesView()
                    else
                      _buildAudioLoopTab(_items[_index]),
                    _buildDialoguesTab(),
                    PronunciationDrillView(
                      speakingService: _speakingService,
                      accent: _accent,
                    ),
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
