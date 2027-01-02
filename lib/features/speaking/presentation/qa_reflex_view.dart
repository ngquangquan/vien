import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/mic_level_meter.dart';
import '../../../shared/widgets/rhythm_sentence_text.dart';
import '../data/speaking_repository.dart';
import '../domain/qa_rapid_fire.dart';

/// 100% offline Rapid-Fire Q&A practice widget:
/// - Machine asks a real-life question (optional hide-text blind listening)
/// - Learner speaks freely within a countdown with progressive idea & frame hints
/// - Supports Recording + A/B compare, live MicLevelMeter, optional STT keyword
///   coverage + latency/WPM feedback, and persistent progress tracking.
class QaRapidFireView extends StatefulWidget {
  final SpeakingRepository speakingRepo;
  final SpeakingService speakingService;
  final TtsAccent accent;
  final String? selectedCefr;
  final VoidCallback? onProgressUpdated;

  const QaRapidFireView({
    super.key,
    required this.speakingRepo,
    required this.speakingService,
    required this.accent,
    this.selectedCefr,
    this.onProgressUpdated,
  });

  @override
  State<QaRapidFireView> createState() => _QaRapidFireViewState();
}

class _QaRapidFireViewState extends State<QaRapidFireView> {
  late List<QaRapidFireItem> _questions;
  int _index = 0;
  bool _hideQuestionText = false;
  bool _showIdeas = false;
  bool _showFrames = false;
  bool _showSample = false;

  int _timerTotal = 12;
  int _timerLeft = 12;
  Timer? _timer;
  int _promptRunId = 0;
  DateTime? _promptStartedAt;
  DateTime? _speechStartedAt;
  double? _latencySeconds;
  int? _estimatedWpm;

  SpeakingCapabilities _capabilities = SpeakingCapabilities.unsupported;
  bool _isRecording = false;
  bool _hasRecording = false;
  bool _isPlayingRecording = false;
  bool _isListeningStt = false;
  double _micLevel = 0.0;
  String _spokenText = '';
  String? _sttError;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _questions = QaRapidFireItem.filtered(cefrLevel: widget.selectedCefr);
    _initCapabilities();
  }

  @override
  void didUpdateWidget(covariant QaRapidFireView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCefr != widget.selectedCefr) {
      _stopAudioAndTimer();
      setState(() {
        _questions = QaRapidFireItem.filtered(cefrLevel: widget.selectedCefr);
        _index = 0;
        _resetItemState();
      });
    }
  }

  Future<void> _initCapabilities() async {
    final caps = await widget.speakingService.getCapabilities();
    if (!mounted || _isDisposed) return;
    setState(() => _capabilities = caps);
  }

  void _bindCallbacks() {
    widget.speakingService.onMicLevel = (lvl) {
      if (!mounted || _isDisposed) return;
      setState(() => _micLevel = lvl);
    };
    widget.speakingService.onSpeechPartial = (partial) {
      if (!mounted || _isDisposed) return;
      if (_speechStartedAt == null && partial.trim().isNotEmpty) {
        _speechStartedAt = DateTime.now();
        if (_promptStartedAt != null) {
          _latencySeconds =
              _speechStartedAt!.difference(_promptStartedAt!).inMilliseconds /
              1000.0;
        }
      }
      setState(() {
        _spokenText = partial;
        _sttError = null;
      });
    };
    widget.speakingService.onSpeechResult = (finalText) {
      if (!mounted || _isDisposed) return;
      final now = DateTime.now();
      final wordCount = finalText
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .length;
      final startRef = _speechStartedAt ?? _promptStartedAt;
      int? wpm;
      if (startRef != null && wordCount >= 2) {
        final elapsedSec = math.max(
          1.5,
          now.difference(startRef).inMilliseconds / 1000.0,
        );
        wpm = ((wordCount / elapsedSec) * 60).round().clamp(30, 260);
      }
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
        _spokenText = finalText;
        _sttError = null;
        _estimatedWpm = wpm;
      });
    };
    widget.speakingService.onSpeechError = (code) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
        _sttError =
            'Không nhận diện được giọng nói (mã $code). Bạn vẫn có thể Ghi âm và tự đối chiếu offline.';
      });
    };
    widget.speakingService.onPlaybackComplete = () {
      if (!mounted || _isDisposed) return;
      setState(() => _isPlayingRecording = false);
    };
  }

  void _stopAudioAndTimer() {
    _promptRunId++;
    _timer?.cancel();
    _timer = null;
    try {
      TtsService().stop();
    } catch (_) {}
    if (_isRecording) {
      widget.speakingService.stopRecording();
      _isRecording = false;
    }
    if (_isPlayingRecording) {
      widget.speakingService.stopPlayback();
      _isPlayingRecording = false;
    }
    if (_isListeningStt) {
      widget.speakingService.stopListening();
      _isListeningStt = false;
    }
    _micLevel = 0.0;
  }

  void _resetItemState() {
    _showIdeas = false;
    _showFrames = false;
    _showSample = false;
    _timerLeft = _timerTotal;
    _promptStartedAt = null;
    _speechStartedAt = null;
    _latencySeconds = null;
    _estimatedWpm = null;
    _hasRecording = false;
    _spokenText = '';
    _sttError = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopAudioAndTimer();
    super.dispose();
  }

  QaRapidFireItem get _item => _questions[_index];

  void _speak(String text, {bool slow = false}) {
    try {
      TtsService().speak(
        text,
        accent: widget.accent,
        customRate: slow ? 0.36 : 0.50,
      );
    } catch (_) {}
  }

  Future<void> _startPromptAndCountdown() async {
    _stopAudioAndTimer();
    final runId = ++_promptRunId;
    setState(() {
      _timerLeft = _timerTotal;
      _promptStartedAt = DateTime.now();
      _speechStartedAt = null;
      _latencySeconds = null;
      _estimatedWpm = null;
    });
    try {
      await TtsService().speakAndWait(
        _item.questionEn,
        accent: widget.accent,
        customRate: 0.50,
      );
    } catch (_) {}
    if (!mounted || _isDisposed || _promptRunId != runId) return;
    _promptStartedAt = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _isDisposed || _promptRunId != runId) {
        t.cancel();
        return;
      }
      if (_timerLeft <= 1) {
        t.cancel();
        setState(() {
          _timerLeft = 0;
          _showSample = true;
        });
      } else {
        setState(() => _timerLeft--);
      }
    });
  }

  Future<bool> _ensureMicPermission() async {
    if (_capabilities.hasPermission) return true;
    final granted = await widget.speakingService.requestMicPermission();
    if (!mounted || _isDisposed) return false;
    setState(() {
      _capabilities = SpeakingCapabilities(
        canRecord: _capabilities.canRecord,
        canRecognize: _capabilities.canRecognize,
        hasPermission: granted,
      );
    });
    return granted;
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      final ok = await widget.speakingService.stopRecording();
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
    _bindCallbacks();
    if (_promptStartedAt != null && _speechStartedAt == null) {
      _speechStartedAt = DateTime.now();
      _latencySeconds =
          _speechStartedAt!.difference(_promptStartedAt!).inMilliseconds /
          1000.0;
    }
    final started = await widget.speakingService.startRecording();
    if (!mounted || _isDisposed) return;
    setState(() {
      _isRecording = started;
      if (started) _hasRecording = false;
    });
  }

  Future<void> _togglePlayback() async {
    if (_isPlayingRecording) {
      await widget.speakingService.stopPlayback();
      if (!mounted || _isDisposed) return;
      setState(() => _isPlayingRecording = false);
      return;
    }
    _bindCallbacks();
    final started = await widget.speakingService.playRecording();
    if (!mounted || _isDisposed) return;
    setState(() => _isPlayingRecording = started);
  }

  Future<void> _toggleStt() async {
    if (_isListeningStt) {
      await widget.speakingService.stopListening();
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
    _bindCallbacks();
    setState(() {
      _spokenText = '';
      _sttError = null;
      _estimatedWpm = null;
    });
    final ok = await widget.speakingService.startListening(
      locale: widget.accent.locale,
    );
    if (!mounted || _isDisposed) return;
    setState(() {
      _isListeningStt = ok;
      if (!ok) {
        _sttError =
            'Thiết bị chưa hỗ trợ nhận diện giọng nói offline. Bạn vẫn có thể Ghi âm hoàn toàn offline.';
      }
    });
  }

  Future<void> _finishAndRate({required bool fluent}) async {
    final practiceItem = SpeakingPracticeItem(
      id: _item.id,
      targetWord: _item.category,
      sentenceEn: _item.sampleAnswerEn,
      sentenceVi: _item.questionVi,
      meaningVi: _item.sampleAnswerVi,
      cefrLevel: _item.cefrLevel,
    );
    await widget.speakingRepo.recordReflexResult(
      item: practiceItem,
      fluent: fluent,
    );
    widget.onProgressUpdated?.call();
    if (!mounted || _isDisposed) return;
    _stopAudioAndTimer();
    setState(() {
      _index = (_index + 1) % _questions.length;
      _resetItemState();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = _item;
    final spokenLower = _spokenText.toLowerCase();
    final matchedKeywords = [
      for (final kw in item.usefulKeywords)
        if (spokenLower.contains(kw.toLowerCase())) kw,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CefrBadge(level: item.cefrLevel),
                        const SizedBox(width: 8),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            item.category,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.timer_outlined, size: 16),
                          label: Text('${_timerLeft}s'),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${_index + 1}/${_questions.length}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_hideQuestionText)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.hearing_rounded,
                          color: AppTheme.primaryColor,
                          size: 30,
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Chế độ Nghe–Đáp ẩn chữ: Bấm Nghe câu hỏi rồi trả lời tự do!',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text(
                    item.questionEn,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.questionVi,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: cs.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _startPromptAndCountdown,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Hỏi & Đếm ngược'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _speak(item.questionEn, slow: true),
                      icon: const Icon(Icons.slow_motion_video, size: 18),
                      label: const Text('Nghe chậm'),
                    ),
                    FilterChip(
                      label: const Text('Ẩn chữ'),
                      selected: _hideQuestionText,
                      onSelected: (v) => setState(() => _hideQuestionText = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final sec in const [8, 12, 15])
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${sec}s'),
                        selected: _timerTotal == sec,
                        onSelected: (_) => setState(() {
                          _timerTotal = sec;
                          _timerLeft = sec;
                        }),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.tips_and_updates_outlined, size: 16),
                      label: Text(_showIdeas ? 'Ẩn ý tưởng' : 'Gợi ý ý tưởng'),
                      onPressed: () => setState(() => _showIdeas = !_showIdeas),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.short_text_rounded, size: 16),
                      label: Text(_showFrames ? 'Ẩn khung câu' : 'Khung câu'),
                      onPressed: () =>
                          setState(() => _showFrames = !_showFrames),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.visibility_outlined, size: 16),
                      label: Text(_showSample ? 'Ẩn mẫu' : 'Xem mẫu'),
                      onPressed: () =>
                          setState(() => _showSample = !_showSample),
                    ),
                  ],
                ),
                if (_showIdeas) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.amberColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Gợi ý hướng trả lời nhanh:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final idea in item.suggestedIdeasVi)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text('• $idea', style: const TextStyle(fontSize: 13)),
                          ),
                      ],
                    ),
                  ),
                ],
                if (_showFrames) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Khung câu mở lời tự nhiên (chạm để nghe):',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final frame in item.sentenceFrames)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: InkWell(
                              onTap: () => _speak(
                                frame.replaceAll('...', '').trim(),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.volume_up,
                                    size: 15,
                                    color: AppTheme.primaryColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      frame,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (_capabilities.canRecord || _capabilities.canRecognize) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_capabilities.canRecognize)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isListeningStt
                                ? AppTheme.amberColor
                                : AppTheme.secondaryColor,
                          ),
                          onPressed: _toggleStt,
                          icon: Icon(_isListeningStt ? Icons.stop : Icons.mic),
                          label: Text(
                            _isListeningStt
                                ? 'Đang nghe... (Dừng)'
                                : 'Trả lời vào Micro',
                          ),
                        ),
                      if (_capabilities.canRecord)
                        OutlinedButton.icon(
                          onPressed: _toggleRecord,
                          icon: Icon(
                            _isRecording
                                ? Icons.stop
                                : Icons.fiber_manual_record,
                            size: 18,
                            color: _isRecording ? AppTheme.redColor : null,
                          ),
                          label: Text(_isRecording ? 'Dừng ghi âm' : 'Ghi âm'),
                        ),
                      if (_hasRecording)
                        OutlinedButton.icon(
                          onPressed: _togglePlayback,
                          icon: Icon(
                            _isPlayingRecording
                                ? Icons.stop
                                : Icons.play_arrow,
                            size: 18,
                          ),
                          label: Text(
                            _isPlayingRecording ? 'Dừng phát' : 'Nghe lại',
                          ),
                        ),
                    ],
                  ),
                ],
                if (_isRecording || _isListeningStt) ...[
                  const SizedBox(height: 10),
                  MicLevelMeter(
                    isActive: true,
                    level: _micLevel,
                    color: _isRecording
                        ? AppTheme.redColor
                        : AppTheme.primaryColor,
                    label: _isRecording
                        ? 'Đang ghi âm giọng trả lời...'
                        : 'Đang nhận diện giọng nói...',
                  ),
                ],
                if (_spokenText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Bạn đã trả lời: "$_spokenText"',
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                  if (_latencySeconds != null || _estimatedWpm != null) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_latencySeconds != null)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              'Phản xạ: ${_latencySeconds!.toStringAsFixed(1)}s',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        if (_estimatedWpm != null)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              'Tốc độ: ~$_estimatedWpm từ/phút',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        if (matchedKeywords.isNotEmpty)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: AppTheme.greenColor.withValues(
                              alpha: 0.14,
                            ),
                            label: Text(
                              'Từ khóa hay đã dùng: ${matchedKeywords.join(', ')}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.greenColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
                if (_sttError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _sttError!,
                    style: const TextStyle(
                      color: AppTheme.redColor,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                if (_showSample) ...[
                  const Divider(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Gợi ý câu trả lời tự nhiên (đánh dấu nhấn & nhịp ngắt |):',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _speak(item.sampleAnswerEn),
                        icon: const Icon(Icons.volume_up_rounded, size: 20),
                        tooltip: 'Nghe câu trả lời mẫu',
                      ),
                    ],
                  ),
                  RhythmSentenceText(
                    sentence: item.sampleAnswerEn,
                    fontSize: 15.5,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.sampleAnswerVi,
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.greenColor,
                      ),
                      onPressed: () => _finishAndRate(fluent: true),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Trả lời trôi chảy'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _finishAndRate(fluent: false),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Cần luyện thêm'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                _stopAudioAndTimer();
                setState(() {
                  _index = (_index - 1 + _questions.length) % _questions.length;
                  _resetItemState();
                });
              },
              icon: const Icon(Icons.chevron_left),
              label: const Text('Câu trước'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                _stopAudioAndTimer();
                setState(() {
                  _index = (_index + 1) % _questions.length;
                  _resetItemState();
                });
              },
              icon: const Icon(Icons.chevron_right),
              label: const Text('Câu tiếp'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Browsable 100% offline deck of essential Survival Chunks (repair phrases,
/// conversation fillers, polite refusals, and small-talk openers) with TTS
/// playback and 1-tap saving into FSRS.
class SurvivalChunksView extends StatefulWidget {
  final SpeakingRepository speakingRepo;
  final TtsAccent accent;

  const SurvivalChunksView({
    super.key,
    required this.speakingRepo,
    required this.accent,
  });

  @override
  State<SurvivalChunksView> createState() => _SurvivalChunksViewState();
}

class _SurvivalChunksViewState extends State<SurvivalChunksView> {
  Set<String> _saved = {};

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final set = await widget.speakingRepo.getSavedExpressionSet();
    if (!mounted) return;
    setState(() => _saved = set);
  }

  Future<void> _saveChunk(SurvivalChunk chunk, String groupTitle) async {
    await widget.speakingRepo.saveExpressionToFsrs(
      expression: chunk.en,
      cefrLevel: chunk.cefrLevel,
      exampleEn: chunk.exampleEn,
      exampleVi: chunk.vi,
      dialogueTitleVi: groupTitle,
    );
    if (!mounted) return;
    setState(
      () => _saved.add(SpeakingRepository.normalizeExpressionKey(chunk.en)),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã lưu "${chunk.en}" vào kho ôn tập FSRS!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in SurvivalChunkGroup.groups) ...[
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    group.subtitle,
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  for (final chunk in group.chunks)
                    Builder(
                      builder: (_) {
                        final isSaved = _saved.contains(
                          SpeakingRepository.normalizeExpressionKey(chunk.en),
                        );
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      chunk.en,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      try {
                                        TtsService().speak(
                                          chunk.en
                                              .replaceAll('...', '')
                                              .trim(),
                                          accent: widget.accent,
                                        );
                                      } catch (_) {}
                                    },
                                    icon: const Icon(
                                      Icons.volume_up_rounded,
                                      size: 19,
                                      color: AppTheme.primaryColor,
                                    ),
                                    tooltip: 'Nghe cụm câu',
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: isSaved
                                        ? null
                                        : () => _saveChunk(chunk, group.title),
                                    icon: Icon(
                                      isSaved
                                          ? Icons.check_circle
                                          : Icons.bookmark_add_outlined,
                                      size: 19,
                                      color: isSaved
                                          ? AppTheme.greenColor
                                          : cs.onSurfaceVariant,
                                    ),
                                    tooltip: isSaved
                                        ? 'Đã lưu FSRS'
                                        : 'Lưu vào ôn tập FSRS',
                                  ),
                                ],
                              ),
                              Text(
                                chunk.vi,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: () {
                                  try {
                                    TtsService().speak(
                                      chunk.exampleEn,
                                      accent: widget.accent,
                                    );
                                  } catch (_) {}
                                },
                                child: Text(
                                  '🔊 ${chunk.exampleEn}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontStyle: FontStyle.italic,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
