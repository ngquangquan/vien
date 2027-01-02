import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../../shared/widgets/mic_level_meter.dart';
import '../../../shared/widgets/rhythm_sentence_text.dart';
import '../data/speaking_repository.dart';
import '../domain/dialogue_models.dart';
import '../domain/expression_drill_helper.dart';
import '../domain/speech_evaluator.dart';

enum _DialogueMode { shadowAll, roleplay }

enum _RoleplayLevel {
  guided(1, 'Cấp 1 · Đọc theo', 'Hiện đủ câu mẫu để tập phát âm & nhịp điệu'),
  semiGuided(
    2,
    'Cấp 2 · Từ khóa',
    'Ẩn câu mẫu của bạn, chỉ gợi ý từ khóa chính',
  ),
  blind(
    3,
    'Cấp 3 · Thực chiến',
    'Ẩn chữ lượt đối phương — nghe hiểu & phản xạ thật',
  );

  final int number;
  final String label;
  final String description;
  const _RoleplayLevel(this.number, this.label, this.description);
}

enum _TtsSpeed {
  slow(0.36, '0.75x'),
  normal(0.50, '1.0x'),
  fast(0.62, '1.15x');

  final double rate;
  final String label;
  const _TtsSpeed(this.rate, this.label);
}

class DialoguePracticeScreen extends StatefulWidget {
  final SpeakingDialogue dialogue;
  final SpeakingService speakingService;
  final SpeakingRepository? speakingRepo;
  final TtsAccent initialAccent;

  const DialoguePracticeScreen({
    super.key,
    required this.dialogue,
    required this.speakingService,
    this.speakingRepo,
    this.initialAccent = TtsAccent.us,
  });

  @override
  State<DialoguePracticeScreen> createState() => _DialoguePracticeScreenState();
}

class _DialoguePracticeScreenState extends State<DialoguePracticeScreen> {
  _DialogueMode _mode = _DialogueMode.shadowAll;
  _RoleplayLevel _level = _RoleplayLevel.semiGuided;
  _TtsSpeed _ttsSpeed = _TtsSpeed.normal;
  bool _showVi = true;
  bool _showRhythmGuide = true;
  bool _autoTurnTaking = false;

  // Full-dialogue playback state
  bool _isPlayingAll = false;
  int? _activePlayIndex;
  int _playbackRunId = 0;

  // Roleplay state
  String _userRole = 'B';
  int _roleplayIndex = 0;
  bool _roleplayFinished = false;
  bool _showRoleplayHint = false;
  bool _showKeywordHints = false;
  bool _revealBlindPartnerLine = false;
  final Set<int> _revealedHistoryIndices = {};
  bool _isAppSpeaking = false;
  bool _isRecording = false;
  bool _hasRecording = false;
  bool _isPlayingRecording = false;
  bool _isComparingAB = false;
  bool _isListeningStt = false;
  double _micLevel = 0.0;
  String _sttText = '';
  String? _sttError;
  SpeechEvaluation? _evaluation;
  final List<double> _turnAccuracies = [];
  final Map<int, String> _userSpokenHistory = {};

  // Timed pacing fallback (100% offline auto turn-taking even without STT)
  Timer? _autoPaceTimer;
  int _autoPaceSecondsLeft = 0;
  int _autoPaceSecondsTotal = 0;

  // Saved FSRS key expressions
  Set<String> _savedExpressions = {};

  SpeakingCapabilities _capabilities = SpeakingCapabilities.unsupported;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _initCapabilities();
    _loadSavedExpressions();
    _bindCallbacks();
  }

  Future<void> _initCapabilities() async {
    final caps = await widget.speakingService.getCapabilities();
    if (!mounted || _isDisposed) return;
    setState(() => _capabilities = caps);
  }

  Future<void> _loadSavedExpressions() async {
    final repo = widget.speakingRepo;
    if (repo == null) return;
    final saved = await repo.getSavedExpressionSet();
    if (!mounted || _isDisposed) return;
    setState(() => _savedExpressions = saved);
  }

  void _bindCallbacks() {
    widget.speakingService.onMicLevel = (lvl) {
      if (!mounted || _isDisposed) return;
      setState(() => _micLevel = lvl);
    };
    widget.speakingService.onSpeechPartial = (partial) {
      if (!mounted || _isDisposed) return;
      final line = _currentRoleplayLine;
      setState(() {
        _sttText = partial;
        _sttError = null;
        if (line != null) {
          _evaluation = evaluateSpeech(
            expectedSentence: line.en,
            spokenText: partial,
            alternatives: line.alternatives,
            requiredKeywords: line.keywords,
          );
        }
      });
    };
    widget.speakingService.onSpeechResult = (finalText) {
      if (!mounted || _isDisposed) return;
      final line = _currentRoleplayLine;
      SpeechEvaluation? eval;
      if (line != null) {
        eval = evaluateSpeech(
          expectedSentence: line.en,
          spokenText: finalText,
          alternatives: line.alternatives,
          requiredKeywords: line.keywords,
        );
      }
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
        _sttText = finalText;
        _sttError = null;
        _evaluation = eval;
      });
      if (_autoTurnTaking && eval != null && eval.isCommunicativePass) {
        final runId = _playbackRunId;
        Future<void>.delayed(const Duration(milliseconds: 1100), () {
          if (!mounted || _isDisposed || _playbackRunId != runId) return;
          if (_autoTurnTaking && !_roleplayFinished) {
            _advanceRoleplay();
          }
        });
      }
    };
    widget.speakingService.onSpeechError = (code) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
        _sttError = _friendlySttError(code);
      });
      // Gracefully fall back to 100% offline Timed Pacing if auto turn-taking
      // is active and on-device STT isn't available on this device.
      final line = _currentRoleplayLine;
      if (_autoTurnTaking &&
          line != null &&
          line.speaker == _userRole &&
          (code == '2' || code == '12' || code == '13')) {
        _startTimedPacingForLine(line, _playbackRunId);
      }
    };
    widget.speakingService.onPlaybackComplete = () {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isPlayingRecording = false;
        _isComparingAB = false;
      });
    };
  }

  String _friendlySttError(String code) {
    switch (code) {
      case '6':
        return 'Chưa nghe thấy giọng nói. Hãy bấm lại và nói rõ vào micro.';
      case '7':
        return 'Chưa nhận diện khớp câu. Bạn có thể nói chậm hơn hoặc dùng Ghi âm để tự đối chiếu.';
      case '2':
      case '12':
      case '13':
        return 'STT offline chưa sẵn sàng (mã $code). Hãy tải gói tiếng Anh offline trong Cài đặt Google Speech hoặc dùng nút Ghi âm 100% offline.';
      default:
        return 'Không nhận diện được giọng nói (mã $code). Bạn vẫn có thể dùng Ghi âm & So sánh A/B hoàn toàn offline.';
    }
  }

  DialogueLine? get _currentRoleplayLine {
    if (_roleplayIndex < 0 || _roleplayIndex >= widget.dialogue.lines.length) {
      return null;
    }
    return widget.dialogue.lines[_roleplayIndex];
  }

  void _cancelAutoPace() {
    _autoPaceTimer?.cancel();
    _autoPaceTimer = null;
    _autoPaceSecondsLeft = 0;
    _autoPaceSecondsTotal = 0;
  }

  void _stopAllAudio() {
    _playbackRunId++;
    _cancelAutoPace();
    _isPlayingAll = false;
    _activePlayIndex = null;
    _isAppSpeaking = false;
    _isComparingAB = false;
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

  @override
  void dispose() {
    _isDisposed = true;
    _stopAllAudio();
    widget.speakingService.onSpeechPartial = null;
    widget.speakingService.onSpeechResult = null;
    widget.speakingService.onSpeechError = null;
    widget.speakingService.onMicLevel = null;
    widget.speakingService.onPlaybackComplete = null;
    super.dispose();
  }

  TtsAccent _accentForSpeaker(String speaker) {
    if (speaker == 'A') return widget.initialAccent;
    return widget.initialAccent == TtsAccent.us ? TtsAccent.uk : TtsAccent.us;
  }

  /// Subtle pitch separation ensures A and B remain clearly distinguishable
  /// even on offline devices that only have a single English TTS voice pack.
  double _pitchForSpeaker(String speaker) => speaker == 'A' ? 0.95 : 1.12;

  Future<void> _speakLine(
    DialogueLine line, {
    bool wait = false,
    bool forceSlow = false,
  }) async {
    final rate = forceSlow ? _TtsSpeed.slow.rate : _ttsSpeed.rate;
    final accent = _accentForSpeaker(line.speaker);
    final pitch = _pitchForSpeaker(line.speaker);
    try {
      if (wait) {
        await TtsService().speakAndWait(
          line.en,
          accent: accent,
          customRate: rate,
          pitch: pitch,
        );
      } else {
        await TtsService().speak(
          line.en,
          accent: accent,
          customRate: rate,
          pitch: pitch,
        );
      }
    } catch (_) {}
  }

  Future<void> _playAllDialogue() async {
    if (_isPlayingAll) {
      _stopAllAudio();
      if (mounted) setState(() {});
      return;
    }

    final runId = ++_playbackRunId;
    setState(() {
      _isPlayingAll = true;
      _activePlayIndex = 0;
    });

    for (var i = 0; i < widget.dialogue.lines.length; i++) {
      if (!mounted || _isDisposed || _playbackRunId != runId) return;
      final line = widget.dialogue.lines[i];
      setState(() => _activePlayIndex = i);
      await _speakLine(line, wait: true);
      if (!mounted || _isDisposed || _playbackRunId != runId) return;
      await Future<void>.delayed(const Duration(milliseconds: 550));
    }

    if (!mounted || _isDisposed || _playbackRunId != runId) return;
    setState(() {
      _isPlayingAll = false;
      _activePlayIndex = null;
    });
  }

  Future<void> _startRoleplay({String? role, _RoleplayLevel? level}) async {
    _stopAllAudio();
    setState(() {
      if (role != null) _userRole = role;
      if (level != null) _level = level;
      _roleplayIndex = 0;
      _roleplayFinished = false;
      _showRoleplayHint = false;
      _showKeywordHints = false;
      _revealBlindPartnerLine = false;
      _revealedHistoryIndices.clear();
      _userSpokenHistory.clear();
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
      _turnAccuracies.clear();
    });
    await _runCurrentTurnLifecycle();
  }

  Future<void> _runCurrentTurnLifecycle() async {
    final line = _currentRoleplayLine;
    if (line == null) return;
    final runId = ++_playbackRunId;

    if (line.speaker != _userRole) {
      setState(() => _isAppSpeaking = true);
      await _speakLine(line, wait: true);
      if (!mounted || _isDisposed || _playbackRunId != runId) return;
      setState(() => _isAppSpeaking = false);

      if (_autoTurnTaking) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (!mounted || _isDisposed || _playbackRunId != runId) return;
        if (_autoTurnTaking) {
          await _advanceRoleplay();
        }
      }
      return;
    }

    // User turn: start hands-free flow if enabled.
    if (_autoTurnTaking) {
      if (_capabilities.canRecognize && _capabilities.hasPermission) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (!mounted || _isDisposed || _playbackRunId != runId) return;
        await _toggleStt();
      } else {
        _startTimedPacingForLine(line, runId);
      }
    }
  }

  void _startTimedPacingForLine(DialogueLine line, int runId) {
    _cancelAutoPace();
    final wordCount = line.en.trim().split(RegExp(r'\s+')).length;
    final seconds = math.max(5, (wordCount * 0.75).ceil()).clamp(5, 16);
    setState(() {
      _autoPaceSecondsTotal = seconds;
      _autoPaceSecondsLeft = seconds;
    });
    _autoPaceTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isDisposed || _playbackRunId != runId || !_autoTurnTaking) {
        timer.cancel();
        return;
      }
      if (_autoPaceSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _autoPaceSecondsLeft = 0);
        _advanceRoleplay(manualSelfScore: 0.85);
      } else {
        setState(() => _autoPaceSecondsLeft--);
      }
    });
  }

  Future<void> _advanceRoleplay({double? manualSelfScore}) async {
    final currentLine = _currentRoleplayLine;
    if (currentLine != null && currentLine.speaker == _userRole) {
      if (_evaluation != null) {
        final score = math.max(
          _evaluation!.accuracy,
          _evaluation!.isCommunicativePass
              ? math.max(_evaluation!.contentWordAccuracy, 0.8)
              : _evaluation!.accuracy,
        );
        _turnAccuracies.add(score);
      } else if (manualSelfScore != null) {
        _turnAccuracies.add(manualSelfScore);
      }
      if (_sttText.trim().isNotEmpty) {
        _userSpokenHistory[_roleplayIndex] = _sttText.trim();
      }
    }

    _stopAllAudio();
    if (_roleplayIndex + 1 >= widget.dialogue.lines.length) {
      final avg = _turnAccuracies.isEmpty
          ? 1.0
          : _turnAccuracies.reduce((a, b) => a + b) / _turnAccuracies.length;
      if (widget.speakingRepo != null) {
        await widget.speakingRepo!.recordDialogueResult(
          dialogueId: widget.dialogue.id,
          accuracy: avg,
          level: _level.number,
        );
      }
      if (!mounted || _isDisposed) return;
      setState(() => _roleplayFinished = true);
      return;
    }

    setState(() {
      _roleplayIndex++;
      _showRoleplayHint = false;
      _showKeywordHints = false;
      _revealBlindPartnerLine = false;
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
    });
    await _runCurrentTurnLifecycle();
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
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cần cấp quyền Micro để ghi âm và kiểm tra nói.'),
        ),
      );
    }
    return granted;
  }

  Future<void> _toggleRecord() async {
    _cancelAutoPace();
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

  /// Plays the reference TTS voice followed immediately by the learner's own
  /// recorded audio for direct 100% offline A/B self-comparison.
  Future<void> _compareModelAndRecording(DialogueLine line) async {
    if (_isComparingAB) {
      _stopAllAudio();
      if (mounted) setState(() {});
      return;
    }
    final runId = ++_playbackRunId;
    setState(() => _isComparingAB = true);
    await _speakLine(line, wait: true);
    if (!mounted || _isDisposed || _playbackRunId != runId) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted || _isDisposed || _playbackRunId != runId) return;
    _bindCallbacks();
    final started = await widget.speakingService.playRecording();
    if (!mounted || _isDisposed) return;
    setState(() {
      _isPlayingRecording = started;
      if (!started) _isComparingAB = false;
    });
  }

  Future<void> _toggleStt() async {
    _cancelAutoPace();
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
      _sttError = null;
      _sttText = '';
      _evaluation = null;
    });
    final line = _currentRoleplayLine;
    final accent = line != null
        ? _accentForSpeaker(line.speaker)
        : widget.initialAccent;
    final ok = await widget.speakingService.startListening(locale: accent.locale);
    if (!mounted || _isDisposed) return;
    setState(() {
      _isListeningStt = ok;
      if (!ok) {
        _sttError =
            'Thiết bị chưa hỗ trợ nhận diện giọng nói offline. Bạn vẫn có thể Ghi âm & So sánh A/B hoàn toàn offline.';
      }
    });
    if (!ok && _autoTurnTaking && line != null && line.speaker == _userRole) {
      _startTimedPacingForLine(line, _playbackRunId);
    }
  }

  String _speakerLabel(String speaker) =>
      speaker == 'A' ? widget.dialogue.roleA : widget.dialogue.roleB;

  Future<void> _openExpressionSheet(String expression) async {
    final info = inspectDialogueExpression(expression, widget.dialogue);
    final customController = TextEditingController();
    final normalized = SpeakingRepository.normalizeExpressionKey(expression);
    var isSaved = _savedExpressions.contains(normalized);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        final cs = Theme.of(sheetCtx).colorScheme;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            info.expression,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ),
                        IconButton.filledTonal(
                          onPressed: () {
                            final spoken = info.expression
                                .replaceAll('...', '')
                                .replaceAll('…', '')
                                .trim();
                            TtsService().speak(
                              spoken,
                              accent: widget.initialAccent,
                              customRate: _ttsSpeed.rate,
                            );
                          },
                          icon: const Icon(Icons.volume_up_rounded),
                          tooltip: 'Nghe mẫu câu',
                        ),
                      ],
                    ),
                    if (info.matchedLine != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Trong hội thoại này:',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _speakLine(info.matchedLine!),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.volume_up,
                                        size: 16,
                                        color: AppTheme.primaryColor,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Nghe cả câu',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.primaryColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              info.matchedLine!.en,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (info.matchedLine!.vi.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                info.matchedLine!.vi,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (info.sampleSentences.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Luyện thay thế từ (Chạm để nghe & nói theo):',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final sample in info.sampleSentences)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => TtsService().speak(
                              sample,
                              accent: widget.initialAccent,
                              customRate: _ttsSpeed.rate,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: cs.outlineVariant),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.play_circle_outline,
                                    size: 18,
                                    color: AppTheme.primaryColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      sample,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (info.isFrame) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: customController,
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'Tự ghép câu với "${info.framePrefix}..."',
                                hintText: 'Nhập phần tiếp theo bằng tiếng Anh',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: () {
                              final tail = customController.text.trim();
                              if (tail.isEmpty) return;
                              final full = '${info.framePrefix} $tail';
                              TtsService().speak(
                                full,
                                accent: widget.initialAccent,
                                customRate: _ttsSpeed.rate,
                              );
                            },
                            icon: const Icon(Icons.volume_up_rounded),
                            tooltip: 'Nghe câu vừa ghép',
                          ),
                        ],
                      ),
                    ],
                    if (widget.speakingRepo != null) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: isSaved
                              ? AppTheme.greenColor
                              : AppTheme.primaryColor,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: isSaved
                            ? null
                            : () async {
                                await widget.speakingRepo!.saveExpressionToFsrs(
                                  expression: info.expression,
                                  cefrLevel: widget.dialogue.cefrLevel,
                                  exampleEn: info.matchedLine?.en,
                                  exampleVi: info.matchedLine?.vi,
                                  dialogueTitleVi: widget.dialogue.titleVi,
                                );
                                if (!mounted) return;
                                setState(() => _savedExpressions.add(normalized));
                                if (ctx.mounted) {
                                  setSheetState(() => isSaved = true);
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Đã thêm "${info.expression}" vào kho ôn tập FSRS!',
                                    ),
                                  ),
                                );
                              },
                        icon: Icon(
                          isSaved ? Icons.check_circle : Icons.bookmark_add,
                        ),
                        label: Text(
                          isSaved
                              ? 'Đã có trong kho ôn tập FSRS'
                              : 'Lưu vào kho ôn tập FSRS',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    customController.dispose();
  }

  Widget _buildShadowAllView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isPlayingAll
                    ? AppTheme.redColor
                    : AppTheme.primaryColor,
              ),
              onPressed: _playAllDialogue,
              icon: Icon(_isPlayingAll ? Icons.stop : Icons.play_arrow),
              label: Text(
                _isPlayingAll ? 'Dừng phát hội thoại' : 'Phát toàn hội thoại',
              ),
            ),
            FilterChip(
              label: const Text('Hiện dịch Việt'),
              selected: _showVi,
              onSelected: (v) => setState(() => _showVi = v),
            ),
            FilterChip(
              label: const Text('Nhịp & trọng âm'),
              selected: _showRhythmGuide,
              onSelected: (v) => setState(() => _showRhythmGuide = v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < widget.dialogue.lines.length; i++) ...[
          Builder(
            builder: (context) {
              final line = widget.dialogue.lines[i];
              final isA = line.speaker == 'A';
              final isActive = _activePlayIndex == i;
              return Align(
                alignment: isA ? Alignment.centerLeft : Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Card(
                    color: isActive
                        ? AppTheme.primaryColor.withValues(alpha: 0.14)
                        : (isA
                              ? cs.surfaceContainer
                              : AppTheme.accentColor.withValues(alpha: 0.08)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: isActive
                          ? const BorderSide(
                              color: AppTheme.primaryColor,
                              width: 1.8,
                            )
                          : BorderSide(color: cs.outlineVariant),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _speakLine(line),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    '${line.speaker} • ${_speakerLabel(line.speaker)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isA
                                          ? AppTheme.primaryColor
                                          : AppTheme.accentColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.volume_up,
                                  size: 16,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => _speakLine(line, forceSlow: true),
                                  child: Icon(
                                    Icons.slow_motion_video,
                                    size: 16,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (_showRhythmGuide)
                              RhythmSentenceText(
                                sentence: line.en,
                                fontSize: 15,
                              )
                            else
                              Text(
                                line.en,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            if (_showVi && line.vi.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                line.vi,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildConversationTimeline(BuildContext context) {
    if (_roleplayIndex <= 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final historyLines = widget.dialogue.lines.sublist(0, _roleplayIndex);

    return Card(
      color: cs.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 16,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Diễn biến hội thoại (${historyLines.length} lượt trước)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < historyLines.length; i++)
              Builder(
                builder: (_) {
                  final item = historyLines[i];
                  final isMine = item.speaker == _userRole;
                  final hideBlindText =
                      _level == _RoleplayLevel.blind &&
                      !isMine &&
                      !_revealedHistoryIndices.contains(i);
                  final userSaid = _userSpokenHistory[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Align(
                      alignment: isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            if (hideBlindText) {
                              setState(() => _revealedHistoryIndices.add(i));
                            }
                            _speakLine(item);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? AppTheme.primaryColor.withValues(alpha: 0.1)
                                  : cs.surfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isMine
                                    ? AppTheme.primaryColor.withValues(
                                        alpha: 0.25,
                                      )
                                    : cs.outlineVariant,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        isMine
                                            ? 'Bạn (${_speakerLabel(item.speaker)})'
                                            : _speakerLabel(item.speaker),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isMine
                                              ? AppTheme.primaryColor
                                              : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Icon(
                                      Icons.volume_up,
                                      size: 13,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  hideBlindText
                                      ? '🔊 Chạm để nghe lại & hiện chữ'
                                      : (isMine && userSaid != null
                                            ? userSaid
                                            : item.en),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontStyle: hideBlindText
                                        ? FontStyle.italic
                                        : FontStyle.normal,
                                    color: hideBlindText
                                        ? cs.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleplayView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_roleplayFinished) {
      final avgPct = _turnAccuracies.isEmpty
          ? null
          : ((_turnAccuracies.reduce((a, b) => a + b) /
                        _turnAccuracies.length) *
                    100)
                .round();
      final nextLevel = _level == _RoleplayLevel.guided
          ? _RoleplayLevel.semiGuided
          : (_level == _RoleplayLevel.semiGuided ? _RoleplayLevel.blind : null);

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(
                Icons.celebration_outlined,
                size: 64,
                color: AppTheme.greenColor,
              ),
              const SizedBox(height: 12),
              Chip(label: Text('Hoàn thành ${_level.label}')),
              const SizedBox(height: 8),
              const Text(
                'Hoàn thành hội thoại!',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (avgPct != null)
                Text(
                  'Điểm giao tiếp trung bình các lượt bạn nói: $avgPct%',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                )
              else
                const Text(
                  'Bạn đã hoàn tất toàn bộ lượt đóng vai.',
                  style: TextStyle(color: Colors.grey),
                ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  if (nextLevel != null)
                    FilledButton.icon(
                      onPressed: () => _startRoleplay(level: nextLevel),
                      icon: const Icon(Icons.trending_up_rounded),
                      label: Text('Thử thách ${nextLevel.label}'),
                    ),
                  ElevatedButton.icon(
                    onPressed: () =>
                        _startRoleplay(role: _userRole == 'A' ? 'B' : 'A'),
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(
                      'Đổi sang vai ${_userRole == 'A' ? widget.dialogue.roleB : widget.dialogue.roleA}',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _startRoleplay(),
                    icon: const Icon(Icons.replay),
                    label: const Text('Luyện lại vai này'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final line = _currentRoleplayLine!;
    final isUserTurn = line.speaker == _userRole;
    final total = widget.dialogue.lines.length;
    final keywords = line.keywords.isNotEmpty
        ? line.keywords
        : extractContentKeywords(line.en);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Role & Auto Turn-taking controls
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text('Vai ${widget.dialogue.roleB} (B)'),
              selected: _userRole == 'B',
              onSelected: (_) => _startRoleplay(role: 'B'),
            ),
            ChoiceChip(
              label: Text('Vai ${widget.dialogue.roleA} (A)'),
              selected: _userRole == 'A',
              onSelected: (_) => _startRoleplay(role: 'A'),
            ),
            FilterChip(
              avatar: Icon(
                _autoTurnTaking
                    ? Icons.autorenew_rounded
                    : Icons.touch_app_outlined,
                size: 16,
              ),
              label: const Text('Tự chuyển lượt'),
              selected: _autoTurnTaking,
              onSelected: (v) {
                setState(() => _autoTurnTaking = v);
                if (!v) {
                  _cancelAutoPace();
                } else {
                  _runCurrentTurnLifecycle();
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 3 progressive difficulty levels
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final lvl in _RoleplayLevel.values)
              ChoiceChip(
                label: Text(lvl.label),
                selected: _level == lvl,
                onSelected: (_) {
                  if (_level == lvl) return;
                  _startRoleplay(level: lvl);
                },
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _level.description,
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),

        LinearProgressIndicator(value: (_roleplayIndex + 1) / total),
        const SizedBox(height: 10),

        // Conversation timeline of earlier turns
        _buildConversationTimeline(context),
        if (_roleplayIndex > 0) const SizedBox(height: 10),

        // Active turn card
        Card(
          elevation: 1.5,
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
                    Chip(
                      label: Text(
                        isUserTurn
                            ? 'Lượt của bạn (${_speakerLabel(line.speaker)})'
                            : 'Đối phương (${_speakerLabel(line.speaker)})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      'Lượt ${_roleplayIndex + 1}/$total',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (!isUserTurn) ...[
                  if (_level == _RoleplayLevel.blind &&
                      !_revealBlindPartnerLine) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            _isAppSpeaking
                                ? Icons.graphic_eq_rounded
                                : Icons.hearing_rounded,
                            size: 36,
                            color: AppTheme.primaryColor,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _isAppSpeaking
                                ? 'Đối phương đang nói... hãy lắng nghe kỹ'
                                : 'Văn bản đang ẩn ở Cấp 3 (Thực chiến)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Hãy nghe lại chậm hơn trước khi mở chữ nếu chưa rõ.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Text(
                      line.en,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        height: 1.4,
                      ),
                    ),
                    if (line.vi.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        line.vi,
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _speakLine(line),
                        icon: const Icon(Icons.volume_up, size: 18),
                        label: const Text('Nghe lại'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _speakLine(line, forceSlow: true),
                        icon: const Icon(Icons.slow_motion_video, size: 18),
                        label: const Text('Nghe chậm'),
                      ),
                      if (_level == _RoleplayLevel.blind &&
                          !_revealBlindPartnerLine)
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _revealBlindPartnerLine = true),
                          icon: const Icon(Icons.visibility_outlined, size: 18),
                          label: const Text('Xem chữ'),
                        ),
                      ElevatedButton.icon(
                        onPressed: _advanceRoleplay,
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Đến lượt bạn'),
                      ),
                    ],
                  ),
                ] else ...[
                  if (_autoTurnTaking && _autoPaceSecondsTotal > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.amberColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            size: 18,
                            color: AppTheme.amberColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Nhịp rảnh tay: Hãy nói to câu của bạn (${_autoPaceSecondsLeft}s)',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _cancelAutoPace,
                            child: const Text('Tạm dừng'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    _level == _RoleplayLevel.guided
                        ? 'Đọc theo câu mẫu với ngữ điệu tự nhiên:'
                        : 'Diễn đạt ý sau bằng tiếng Anh (có thể nói linh hoạt theo cách tự nhiên):',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  if (_level == _RoleplayLevel.guided) ...[
                    if (_showRhythmGuide)
                      RhythmSentenceText(sentence: line.en, fontSize: 18.5)
                    else
                      Text(
                        line.en,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                          height: 1.4,
                        ),
                      ),
                    if (line.vi.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        line.vi,
                        style: TextStyle(
                          fontSize: 14,
                          color: cs.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ] else ...[
                    Text(
                      line.vi.isNotEmpty ? line.vi : line.en,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        height: 1.4,
                      ),
                    ),
                    if ((_level == _RoleplayLevel.semiGuided ||
                            _showKeywordHints) &&
                        keywords.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final kw in keywords)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: AppTheme.primaryColor.withValues(
                                alpha: 0.09,
                              ),
                              label: Text(
                                kw,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (_showRoleplayHint) ...[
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
                            Text(
                              line.en,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            if (line.alternatives.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Cách nói khác: ${line.alternatives.join(' · ')}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_level == _RoleplayLevel.blind && !_showKeywordHints)
                        OutlinedButton.icon(
                          onPressed: () =>
                              setState(() => _showKeywordHints = true),
                          icon: const Icon(Icons.key_outlined, size: 18),
                          label: const Text('Gợi ý từ khóa'),
                        ),
                      if (_level != _RoleplayLevel.guided)
                        OutlinedButton.icon(
                          onPressed: () => setState(
                            () => _showRoleplayHint = !_showRoleplayHint,
                          ),
                          icon: const Icon(Icons.lightbulb_outline, size: 18),
                          label: Text(
                            _showRoleplayHint ? 'Ẩn câu mẫu' : 'Xem câu mẫu',
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => _speakLine(line),
                        icon: const Icon(Icons.volume_up, size: 18),
                        label: const Text('Nghe mẫu'),
                      ),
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
                                : 'Nói kiểm tra (STT)',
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
                      if (_hasRecording) ...[
                        OutlinedButton.icon(
                          onPressed: _togglePlayback,
                          icon: Icon(
                            _isPlayingRecording
                                ? Icons.stop
                                : Icons.play_arrow,
                            size: 18,
                          ),
                          label: Text(
                            _isPlayingRecording ? 'Dừng phát' : 'Nghe giọng mình',
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _compareModelAndRecording(line),
                          icon: Icon(
                            _isComparingAB
                                ? Icons.stop
                                : Icons.compare_arrows_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _isComparingAB ? 'Đang so sánh...' : 'So sánh A/B',
                          ),
                        ),
                      ],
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
                          ? 'Đang ghi âm giọng bạn...'
                          : 'Đang nhận diện giọng nói...',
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
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          _evaluation!.isCommunicativePass
                              ? Icons.check_circle
                              : Icons.info_outline,
                          size: 18,
                          color: _evaluation!.isCommunicativePass
                              ? AppTheme.greenColor
                              : AppTheme.amberColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Độ khớp: ${(_evaluation!.accuracy * 100).round()}% · '
                            'Ý chính: ${(_evaluation!.contentWordAccuracy * 100).round()}%'
                            '${_evaluation!.isCommunicativePass ? ' · Đạt giao tiếp!' : ''}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _evaluation!.isCommunicativePass
                                  ? AppTheme.greenColor
                                  : AppTheme.amberColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _evaluation!.tokens.map((t) {
                        final color = t.matched
                            ? AppTheme.greenColor
                            : (t.isContentWord
                                  ? AppTheme.redColor
                                  : AppTheme.amberColor);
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
                  const SizedBox(height: 16),
                  if (_evaluation != null)
                    ElevatedButton.icon(
                      onPressed: _advanceRoleplay,
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(
                        _roleplayIndex + 1 >= total
                            ? 'Hoàn thành hội thoại'
                            : 'Lượt tiếp theo',
                      ),
                    )
                  else ...[
                    Text(
                      'Tự đánh giá lượt này để tiếp tục (100% offline):',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.greenColor,
                          ),
                          onPressed: () =>
                              _advanceRoleplay(manualSelfScore: 1.0),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Nói trôi chảy'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _advanceRoleplay(manualSelfScore: 0.75),
                          icon: const Icon(Icons.thumb_up_outlined, size: 17),
                          label: const Text('Tạm ổn'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _advanceRoleplay(manualSelfScore: 0.45),
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: const Text('Cần luyện thêm'),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.dialogue.titleVi)),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 780,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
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
                              CefrBadge(level: widget.dialogue.cefrLevel),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(widget.dialogue.topicCategory),
                              ),
                              Text(
                                '${widget.dialogue.lines.length} lượt',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              Text(
                                widget.dialogue.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              SegmentedButton<_TtsSpeed>(
                                showSelectedIcon: false,
                                style: ButtonStyle(
                                  visualDensity: VisualDensity.compact,
                                  padding: WidgetStateProperty.all(
                                    const EdgeInsets.symmetric(horizontal: 8),
                                  ),
                                ),
                                segments: [
                                  for (final sp in _TtsSpeed.values)
                                    ButtonSegment(
                                      value: sp,
                                      label: Text(
                                        sp.label,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                ],
                                selected: {_ttsSpeed},
                                onSelectionChanged: (s) =>
                                    setState(() => _ttsSpeed = s.first),
                              ),
                            ],
                          ),
                          if (widget.dialogue.keyExpressions.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Mẫu câu giao tiếp chính (chạm để nghe, ghép câu & lưu FSRS):',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: widget.dialogue.keyExpressions.map((e) {
                                final saved = _savedExpressions.contains(
                                  SpeakingRepository.normalizeExpressionKey(e),
                                );
                                return ActionChip(
                                  avatar: Icon(
                                    saved
                                        ? Icons.check_circle
                                        : Icons.volume_up_rounded,
                                    size: 16,
                                    color: saved
                                        ? AppTheme.greenColor
                                        : AppTheme.primaryColor,
                                  ),
                                  label: Text(
                                    e,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () => _openExpressionSheet(e),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<_DialogueMode>(
                    segments: const [
                      ButtonSegment(
                        value: _DialogueMode.shadowAll,
                        label: Text('Shadowing toàn bài'),
                        icon: Icon(Icons.chat_bubble_outline),
                      ),
                      ButtonSegment(
                        value: _DialogueMode.roleplay,
                        label: Text('Đóng vai (Roleplay)'),
                        icon: Icon(Icons.theater_comedy_outlined),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) {
                      final next = s.first;
                      if (next == _mode) return;
                      _stopAllAudio();
                      setState(() => _mode = next);
                      if (next == _DialogueMode.roleplay) {
                        _startRoleplay();
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  if (_mode == _DialogueMode.shadowAll)
                    _buildShadowAllView(context)
                  else
                    _buildRoleplayView(context),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
