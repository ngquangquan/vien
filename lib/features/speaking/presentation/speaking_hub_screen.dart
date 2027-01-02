import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/ipa_pronunciation_bar.dart';
import '../../../shared/widgets/mic_level_meter.dart';
import '../../../shared/widgets/rhythm_sentence_text.dart';
import '../../settings/data/settings_repository.dart';
import '../data/dialogue_repository.dart';
import '../data/speaking_repository.dart';
import '../domain/branching_scenarios.dart';
import '../domain/dialogue_models.dart';
import '../domain/speech_evaluator.dart';
import 'branching_scenario_screen.dart';
import 'dialogue_practice_screen.dart';
import 'pronunciation_drill_screen.dart';
import 'qa_reflex_view.dart';

enum _ReflexSubMode { qaRapidFire, translation, survivalChunks }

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

class _SpeakingHubScreenState extends State<SpeakingHubScreen>
    with SingleTickerProviderStateMixin {
  static const List<String> _cefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];

  late final TabController _tabController;
  late final SpeakingService _speakingService;
  late final DialogueRepository _dialogueRepo;
  SpeakingCapabilities _capabilities = SpeakingCapabilities.unsupported;

  List<SpeakingPracticeItem> _items = [];
  List<SpeakingDialogue> _dialogues = [];
  int _totalDialoguesCount = 45;
  SpeakingListeningProgress _progress = SpeakingListeningProgress.empty;
  String? _weakSourceFilter; // null | 'shadowing' | 'reflex'
  bool _prioritizeLearning = false;
  bool _isLoading = true;
  bool _isDialoguesLoading = true;
  String? _selectedCefr;
  String? _selectedTopicCategory;
  TtsAccent _accent = TtsAccent.us;
  int _index = 0;

  // Shadowing state
  bool _showViInShadowing = true;
  bool _showRhythmInShadowing = true;
  bool _isRecording = false;
  bool _hasRecording = false;
  bool _isPlayingRecording = false;
  bool _isComparingAB = false;
  int _compareRunId = 0;
  bool _isListeningStt = false;
  double _micLevel = 0.0;
  String _sttText = '';
  String? _sttError;
  SpeechEvaluation? _evaluation;

  // Reflex state
  _ReflexSubMode _reflexSubMode = _ReflexSubMode.qaRapidFire;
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
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        _stopAllAudio();
        if (mounted) setState(() {});
      }
    });
    _speakingService = widget.speakingService ?? SpeakingService();
    _dialogueRepo = widget.dialogueRepo ?? DialogueRepository();
    _bindSpeakingCallbacks();
    _initData();
  }

  void _bindSpeakingCallbacks() {
    _speakingService.onMicLevel = (lvl) {
      if (!mounted || _isDisposed) return;
      setState(() => _micLevel = lvl);
    };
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
        _micLevel = 0.0;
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
        _micLevel = 0.0;
        _sttError = switch (code) {
          '6' => 'Chưa nghe thấy giọng nói. Hãy bấm lại và nói rõ vào micro.',
          '7' =>
            'Chưa nhận diện khớp câu. Bạn có thể nói chậm hơn hoặc dùng Ghi âm & So sánh A/B.',
          '2' || '12' || '13' =>
            'STT offline chưa sẵn sàng (mã $code). Hãy tải gói tiếng Anh offline trong cài đặt máy hoặc dùng Ghi âm 100% offline.',
          _ =>
            'Không nhận diện được giọng nói (mã $code). Bạn vẫn có thể dùng Ghi âm để tự đối chiếu offline.',
        };
      });
    };
    _speakingService.onPlaybackComplete = () {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isPlayingRecording = false;
        _isComparingAB = false;
      });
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

  Future<void> _loadSentences({String? weakSource}) async {
    _stopAllAudio();
    setState(() {
      _isLoading = true;
      _isDialoguesLoading = true;
      _weakSourceFilter = weakSource;
    });
    final cefrFilter = _selectedCefr != null
        ? <String>[_selectedCefr!]
        : const <String>[];
    final progress = await widget.speakingRepo.getProgress();
    final items = weakSource != null
        ? progress
              .missedBySource(weakSource)
              .map((m) => m.toPracticeItem())
              .toList()
        : await widget.speakingRepo.getPracticeSentences(
            limit: 25,
            preferredCefr: cefrFilter,
            prioritizeLearning: _prioritizeLearning,
          );
    final totalDlgs = await _dialogueRepo.getTotalCount();
    final dialogues = await _dialogueRepo.getDialogues(
      cefrLevel: _selectedCefr,
      topicCategory: _selectedTopicCategory,
    );
    if (!mounted || _isDisposed) return;
    setState(() {
      _progress = progress;
      _items = items;
      _totalDialoguesCount = totalDlgs;
      _dialogues = dialogues;
      _index = 0;
      _isLoading = false;
      _isDialoguesLoading = false;
      _resetCardStates();
    });
  }

  Future<void> _reloadDialoguesOnly() async {
    setState(() => _isDialoguesLoading = true);
    final dialogues = await _dialogueRepo.getDialogues(
      cefrLevel: _selectedCefr,
      topicCategory: _selectedTopicCategory,
    );
    if (!mounted || _isDisposed) return;
    setState(() {
      _dialogues = dialogues;
      _isDialoguesLoading = false;
    });
  }

  void _resetCardStates() {
    _hasRecording = false;
    _isRecording = false;
    _isPlayingRecording = false;
    _isComparingAB = false;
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
    _compareRunId++;
    _isLoopRunning = false;
    _isComparingAB = false;
    _reflexTimer?.cancel();
    try {
      TtsService().stop();
    } catch (_) {}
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
    _micLevel = 0.0;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _tabController.dispose();
    _stopAllAudio();
    _speakingService.onSpeechPartial = null;
    _speakingService.onSpeechResult = null;
    _speakingService.onSpeechError = null;
    _speakingService.onMicLevel = null;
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
        _micLevel = 0.0;
        _hasRecording = ok;
      });
      return;
    }

    if (!await _ensureMicPermission()) return;
    try {
      TtsService().stop();
    } catch (_) {}
    _bindSpeakingCallbacks();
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

  Future<void> _compareModelAndRecording(String sentenceEn) async {
    if (_isComparingAB) {
      _stopAllAudio();
      if (mounted) setState(() {});
      return;
    }
    final runId = ++_compareRunId;
    setState(() => _isComparingAB = true);
    await TtsService().speakAndWait(
      sentenceEn,
      accent: _accent,
      customRate: 0.5,
    );
    if (!mounted || _isDisposed || _compareRunId != runId) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted || _isDisposed || _compareRunId != runId) return;
    _bindSpeakingCallbacks();
    final started = await _speakingService.playRecording();
    if (!mounted || _isDisposed || _compareRunId != runId) return;
    setState(() {
      _isPlayingRecording = started;
      if (!started) _isComparingAB = false;
    });
  }

  Future<void> _recordReflexAndNext(
    SpeakingPracticeItem item, {
    required bool fluent,
  }) async {
    final updated = await widget.speakingRepo.recordReflexResult(
      item: item,
      fluent: fluent,
    );
    if (!mounted || _isDisposed) return;
    setState(() {
      _progress = updated;
      if (fluent) _reflexFluentCount++;
    });
    _goNext();
  }

  Future<void> _toggleStt() async {
    if (_isListeningStt) {
      await _speakingService.stopListening();
      if (!mounted || _isDisposed) return;
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
      });
      return;
    }
    if (!await _ensureMicPermission()) return;
    try {
      TtsService().stop();
    } catch (_) {}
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
                  const SizedBox(width: 6),
                  FilterChip(
                    avatar: const Icon(Icons.school_outlined, size: 16),
                    label: const Text('Từ đang học'),
                    selected: _prioritizeLearning,
                    onSelected: (v) {
                      setState(() => _prioritizeLearning = v);
                      _loadSentences();
                    },
                  ),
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
    final isWeakShadowMode = _weakSourceFilter == 'shadowing';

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
                            isWeakShadowMode
                                ? 'Đang luyện lại ${weakShadow.length} câu đọc chưa đạt'
                                : 'Đã luyện ${_progress.totalShadowingAttempts} lượt · Điểm TB $avgPct%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        if (weakShadow.isNotEmpty && !isWeakShadowMode)
                          TextButton(
                            onPressed: () =>
                                _loadSentences(weakSource: 'shadowing'),
                            child: Text('Ôn ${weakShadow.length} câu yếu'),
                          )
                        else if (isWeakShadowMode)
                          TextButton(
                            onPressed: () => _loadSentences(),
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
                      if (_showRhythmInShadowing)
                        RhythmSentenceText(
                          sentence: item.sentenceEn,
                          highlightWord: item.targetWord,
                          fontSize: 19.5,
                          textAlign: TextAlign.center,
                        )
                      else
                        _buildHighlightedSentence(item),
                      if (_showRhythmInShadowing) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Chữ đậm: nhấn giọng · Dấu | : ngắt nhịp thở',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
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
                      Wrap(
                        spacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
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
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Nhịp câu'),
                            selected: _showRhythmInShadowing,
                            onSelected: (v) =>
                                setState(() => _showRhythmInShadowing = v),
                          ),
                        ],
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
                          'Tính năng ghi âm và nhận diện giọng nói offline khả dụng trên thiết bị di động có Micro.',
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
                            if (_hasRecording) ...[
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
                              FilledButton.tonalIcon(
                                onPressed: () =>
                                    _compareModelAndRecording(item.sentenceEn),
                                icon: Icon(
                                  _isComparingAB
                                      ? Icons.stop
                                      : Icons.compare_arrows_rounded,
                                ),
                                label: Text(
                                  _isComparingAB
                                      ? 'Đang so sánh...'
                                      : 'So sánh A/B',
                                ),
                              ),
                            ],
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
                        if (_isRecording || _isListeningStt) ...[
                          const SizedBox(height: 10),
                          MicLevelMeter(
                            isActive: true,
                            level: _micLevel,
                            color: _isRecording
                                ? AppTheme.redColor
                                : AppTheme.primaryColor,
                            label: _isRecording
                                ? 'Đang ghi âm giọng mình...'
                                : 'Đang nghe giọng bạn...',
                          ),
                        ],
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
                            'Độ khớp: ${(_evaluation!.accuracy * 100).round()}% · '
                            'Ý chính: ${(_evaluation!.contentWordAccuracy * 100).round()}% '
                            '(${_evaluation!.matchedCount}/${_evaluation!.totalCount} từ)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _evaluation!.isCommunicativePass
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

  Widget _buildReflexTab(SpeakingPracticeItem? item) {
    final promptText = item == null
        ? ''
        : (item.sentenceVi.isNotEmpty ? item.sentenceVi : item.meaningVi);
    final weakReflex = _progress.missedBySource('reflex');
    final isWeakReflexMode = _weakSourceFilter == 'reflex';
    final fluencyPct = (_progress.reflexFluencyRate * 100).round();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResponsiveContainer(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.question_answer_outlined, size: 16),
                    label: const Text('Hỏi–Đáp nhanh'),
                    selected: _reflexSubMode == _ReflexSubMode.qaRapidFire,
                    onSelected: (_) => setState(
                      () => _reflexSubMode = _ReflexSubMode.qaRapidFire,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.translate_rounded, size: 16),
                    label: const Text('Dịch phản xạ'),
                    selected: _reflexSubMode == _ReflexSubMode.translation,
                    onSelected: (_) => setState(
                      () => _reflexSubMode = _ReflexSubMode.translation,
                    ),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.shield_outlined, size: 16),
                    label: const Text('Cụm chữa cháy'),
                    selected: _reflexSubMode == _ReflexSubMode.survivalChunks,
                    onSelected: (_) => setState(
                      () => _reflexSubMode = _ReflexSubMode.survivalChunks,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_progress.totalReflexAttempts > 0 ||
                  weakReflex.isNotEmpty) ...[
                Card(
                  color: AppTheme.amberColor.withValues(alpha: 0.09),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bolt_rounded,
                          size: 18,
                          color: AppTheme.amberColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isWeakReflexMode
                                ? 'Đang ôn ${weakReflex.length} câu phản xạ chưa trôi chảy'
                                : 'Tích lũy phản xạ: ${_progress.reflexFluentCount}/${_progress.totalReflexAttempts} trôi chảy ($fluencyPct%)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        if (weakReflex.isNotEmpty && !isWeakReflexMode)
                          TextButton(
                            onPressed: () {
                              setState(
                                () => _reflexSubMode = _ReflexSubMode.translation,
                              );
                              _loadSentences(weakSource: 'reflex');
                            },
                            child: Text('Ôn ${weakReflex.length} câu yếu'),
                          )
                        else if (isWeakReflexMode)
                          TextButton(
                            onPressed: () => _loadSentences(),
                            child: const Text('Luyện chung'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_reflexSubMode == _ReflexSubMode.qaRapidFire)
                QaRapidFireView(
                  speakingRepo: widget.speakingRepo,
                  speakingService: _speakingService,
                  accent: _accent,
                  selectedCefr: _selectedCefr,
                  onProgressUpdated: () {
                    widget.speakingRepo.getProgress().then((refreshed) {
                      if (mounted && !_isDisposed) {
                        setState(() => _progress = refreshed);
                      }
                    });
                  },
                )
              else if (_reflexSubMode == _ReflexSubMode.survivalChunks)
                SurvivalChunksView(
                  speakingRepo: widget.speakingRepo,
                  accent: _accent,
                )
              else if (item == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: _buildEmptySentencesView(),
                )
              else ...[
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
                        if (_evaluation != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Độ khớp: ${(_evaluation!.accuracy * 100).round()}% · '
                            'Ý chính: ${(_evaluation!.contentWordAccuracy * 100).round()}%',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _evaluation!.isCommunicativePass
                                  ? AppTheme.greenColor
                                  : AppTheme.amberColor,
                            ),
                          ),
                        ],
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
                          runSpacing: 8,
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
                              onPressed: () =>
                                  _recordReflexAndNext(item, fluent: true),
                              icon: const Icon(Icons.check),
                              label: const Text('Nói trôi chảy'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _recordReflexAndNext(item, fluent: false),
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
                          _progress.completedBranchingCount > 0
                              ? 'Đã hoàn thành ${_progress.completedDialoguesCount}/$_totalDialoguesCount hội thoại · ${_progress.completedBranchingCount}/${BranchingScenario.scenarios.length} rẽ nhánh'
                              : 'Đã đóng vai hoàn thành ${_progress.completedDialoguesCount} / $_totalDialoguesCount hội thoại',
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
              // Consolidated 7 real-life topic category filters
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Tất cả chủ đề'),
                      selected: _selectedTopicCategory == null,
                      onSelected: (_) {
                        if (_selectedTopicCategory == null) return;
                        setState(() => _selectedTopicCategory = null);
                        _reloadDialoguesOnly();
                      },
                    ),
                    for (final cat in DialogueTopicCategories.all) ...[
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(cat),
                        selected: _selectedTopicCategory == cat,
                        onSelected: (_) {
                          if (_selectedTopicCategory == cat) return;
                          setState(() => _selectedTopicCategory = cat);
                          _reloadDialoguesOnly();
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Branching interactive scenarios (unexpected twists, 100% offline)
              Builder(
                builder: (_) {
                  final branchingList = BranchingScenario.filtered(
                    cefrLevel: _selectedCefr,
                    topicCategory: _selectedTopicCategory,
                  );
                  if (branchingList.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.alt_route_rounded,
                            size: 18,
                            color: AppTheme.primaryColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Tình huống rẽ nhánh (${branchingList.length} kịch bản mở)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 148,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: branchingList.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, idx) {
                            final sc = branchingList[idx];
                            final scRec = _progress.dialogueProgress[sc.id];
                            return SizedBox(
                              width: 260,
                              child: Card(
                                color: AppTheme.primaryColor.withValues(
                                  alpha: 0.06,
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () async {
                                    _stopAllAudio();
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BranchingScenarioScreen(
                                          scenario: sc,
                                          speakingService: _speakingService,
                                          speakingRepo: widget.speakingRepo,
                                          initialAccent: _accent,
                                        ),
                                      ),
                                    );
                                    if (mounted) {
                                      _bindSpeakingCallbacks();
                                      final refreshed = await widget
                                          .speakingRepo
                                          .getProgress();
                                      if (mounted) {
                                        setState(() => _progress = refreshed);
                                      }
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            CefrBadge(level: sc.cefrLevel),
                                            const SizedBox(width: 6),
                                            Text(
                                              '${sc.totalEndings} kết cục',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.primaryColor,
                                              ),
                                            ),
                                            const Spacer(),
                                            if (scRec != null)
                                              Text(
                                                '✓ ${(scRec.bestAccuracy * 100).round()}%',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.greenColor,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          sc.titleVi,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Expanded(
                                          child: Text(
                                            sc.situationVi,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Hội thoại đóng vai theo cấp độ',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  );
                },
              ),
              if (_dialogues.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text('Không có hội thoại phù hợp bộ lọc này.'),
                  ),
                ),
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
                                      dlg.topicCategory,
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
                                        '✓ Cấp ${rec!.highestLevelCompleted} · $bestPct%',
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Luyện nói & Phản xạ'),
        actions: [
          IconButton(
            onPressed: _loadSentences,
            tooltip: 'Trộn câu mới',
            icon: const Icon(Icons.shuffle),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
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
                controller: _tabController,
                children: [
                  if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else if (_items.isEmpty)
                    _buildEmptySentencesView()
                  else
                    _buildShadowingTab(_items[_index]),
                  if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else
                    _buildReflexTab(_items.isEmpty ? null : _items[_index]),
                  if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else if (_items.isEmpty)
                    _buildEmptySentencesView()
                  else
                    _buildAudioLoopTab(_items[_index]),
                  _buildDialoguesTab(),
                  PronunciationDrillView(
                    speakingService: _speakingService,
                    speakingRepo: widget.speakingRepo,
                    onProgressUpdated: () {
                      widget.speakingRepo.getProgress().then((refreshed) {
                        if (mounted && !_isDisposed) {
                          setState(() => _progress = refreshed);
                        }
                      });
                    },
                    accent: _accent,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
