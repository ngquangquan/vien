import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../data/speaking_repository.dart';
import '../domain/dialogue_models.dart';
import '../domain/speech_evaluator.dart';

enum _DialogueMode { shadowAll, roleplay }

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
  bool _showVi = true;

  // Full-dialogue playback state
  bool _isPlayingAll = false;
  int? _activePlayIndex;
  int _playbackRunId = 0;

  // Roleplay state
  String _userRole = 'B';
  int _roleplayIndex = 0;
  bool _roleplayFinished = false;
  bool _showRoleplayHint = false;
  bool _isRecording = false;
  bool _hasRecording = false;
  bool _isPlayingRecording = false;
  bool _isListeningStt = false;
  String _sttText = '';
  String? _sttError;
  SpeechEvaluation? _evaluation;
  final List<double> _turnAccuracies = [];

  SpeakingCapabilities _capabilities = SpeakingCapabilities.unsupported;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _initCapabilities();
    _bindCallbacks();
  }

  Future<void> _initCapabilities() async {
    final caps = await widget.speakingService.getCapabilities();
    if (!mounted || _isDisposed) return;
    setState(() => _capabilities = caps);
  }

  void _bindCallbacks() {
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
          );
        }
      });
    };
    widget.speakingService.onSpeechResult = (finalText) {
      if (!mounted || _isDisposed) return;
      final line = _currentRoleplayLine;
      setState(() {
        _isListeningStt = false;
        _sttText = finalText;
        _sttError = null;
        if (line != null) {
          _evaluation = evaluateSpeech(
            expectedSentence: line.en,
            spokenText: finalText,
          );
        }
      });
    };
    widget.speakingService.onSpeechError = (code) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isListeningStt = false;
        _sttError =
            'Không nhận diện được giọng nói (mã $code). Hãy thử nói rõ hơn.';
      });
    };
    widget.speakingService.onPlaybackComplete = () {
      if (!mounted || _isDisposed) return;
      setState(() => _isPlayingRecording = false);
    };
  }

  DialogueLine? get _currentRoleplayLine {
    if (_roleplayIndex < 0 || _roleplayIndex >= widget.dialogue.lines.length) {
      return null;
    }
    return widget.dialogue.lines[_roleplayIndex];
  }

  void _stopAllAudio() {
    _playbackRunId++;
    _isPlayingAll = false;
    _activePlayIndex = null;
    TtsService().stop();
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
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopAllAudio();
    widget.speakingService.onSpeechPartial = null;
    widget.speakingService.onSpeechResult = null;
    widget.speakingService.onSpeechError = null;
    widget.speakingService.onPlaybackComplete = null;
    super.dispose();
  }

  TtsAccent _accentForSpeaker(String speaker) {
    if (speaker == 'A') return widget.initialAccent;
    return widget.initialAccent == TtsAccent.us ? TtsAccent.uk : TtsAccent.us;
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
      await TtsService().speakAndWait(
        line.en,
        accent: _accentForSpeaker(line.speaker),
      );
      if (!mounted || _isDisposed || _playbackRunId != runId) return;
      await Future<void>.delayed(const Duration(milliseconds: 550));
    }

    if (!mounted || _isDisposed || _playbackRunId != runId) return;
    setState(() {
      _isPlayingAll = false;
      _activePlayIndex = null;
    });
  }

  Future<void> _startRoleplay({String? role}) async {
    _stopAllAudio();
    setState(() {
      if (role != null) _userRole = role;
      _roleplayIndex = 0;
      _roleplayFinished = false;
      _showRoleplayHint = false;
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
      _turnAccuracies.clear();
    });
    await _speakAppTurnIfNeeded();
  }

  Future<void> _speakAppTurnIfNeeded() async {
    final line = _currentRoleplayLine;
    if (line == null || line.speaker == _userRole) return;
    final runId = ++_playbackRunId;
    await TtsService().speakAndWait(
      line.en,
      accent: _accentForSpeaker(line.speaker),
    );
    if (!mounted || _isDisposed || _playbackRunId != runId) return;
  }

  Future<void> _advanceRoleplay() async {
    if (_evaluation != null) {
      _turnAccuracies.add(_evaluation!.accuracy);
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
        );
      }
      if (!mounted || _isDisposed) return;
      setState(() => _roleplayFinished = true);
      return;
    }
    setState(() {
      _roleplayIndex++;
      _showRoleplayHint = false;
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
    });
    await _speakAppTurnIfNeeded();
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
    if (_isRecording) {
      final ok = await widget.speakingService.stopRecording();
      if (!mounted || _isDisposed) return;
      setState(() {
        _isRecording = false;
        _hasRecording = ok;
      });
      return;
    }
    if (!await _ensureMicPermission()) return;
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
      setState(() => _isListeningStt = false);
      return;
    }
    if (!await _ensureMicPermission()) return;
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
        _sttError = 'Thiết bị chưa hỗ trợ nhận diện giọng nói offline.';
      }
    });
  }

  String _speakerLabel(String speaker) =>
      speaker == 'A' ? widget.dialogue.roleA : widget.dialogue.roleB;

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
                      onTap: () => TtsService().speak(
                        line.en,
                        accent: _accentForSpeaker(line.speaker),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${line.speaker} • ${_speakerLabel(line.speaker)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isA
                                        ? AppTheme.primaryColor
                                        : AppTheme.accentColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.volume_up,
                                  size: 16,
                                  color: cs.onSurfaceVariant,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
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

  Widget _buildRoleplayView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_roleplayFinished) {
      final avgPct = _turnAccuracies.isEmpty
          ? null
          : ((_turnAccuracies.reduce((a, b) => a + b) /
                        _turnAccuracies.length) *
                    100)
                .round();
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
              const SizedBox(height: 16),
              const Text(
                'Hoàn thành hội thoại!',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (avgPct != null)
                Text(
                  'Độ khớp trung bình các lượt bạn nói: $avgPct%',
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: Text('Bạn đóng vai ${widget.dialogue.roleB} (B)'),
              selected: _userRole == 'B',
              onSelected: (_) => _startRoleplay(role: 'B'),
            ),
            ChoiceChip(
              label: Text('Bạn đóng vai ${widget.dialogue.roleA} (A)'),
              selected: _userRole == 'A',
              onSelected: (_) => _startRoleplay(role: 'A'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: (_roleplayIndex + 1) / total),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Chip(
                      label: Text(
                        isUserTurn
                            ? 'Lượt của bạn (${_speakerLabel(line.speaker)})'
                            : 'Máy nói (${_speakerLabel(line.speaker)})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Lượt ${_roleplayIndex + 1}/$total',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (!isUserTurn) ...[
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
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => TtsService().speak(
                          line.en,
                          accent: _accentForSpeaker(line.speaker),
                        ),
                        icon: const Icon(Icons.volume_up),
                        label: const Text('Nghe lại'),
                      ),
                      ElevatedButton.icon(
                        onPressed: _advanceRoleplay,
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Tiếp tục'),
                      ),
                    ],
                  ),
                ] else ...[
                  const Text(
                    'Hãy nói câu tiếng Anh tương ứng với ý sau:',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    line.vi.isNotEmpty ? line.vi : line.en,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_showRoleplayHint)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        line.en,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => setState(
                          () => _showRoleplayHint = !_showRoleplayHint,
                        ),
                        icon: const Icon(Icons.lightbulb_outline, size: 18),
                        label: Text(
                          _showRoleplayHint
                              ? 'Ẩn gợi ý tiếng Anh'
                              : 'Hiện gợi ý tiếng Anh',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => TtsService().speak(
                          line.en,
                          accent: _accentForSpeaker(line.speaker),
                        ),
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
                                : 'Nói vào Micro (STT)',
                          ),
                        ),
                      if (_capabilities.canRecord)
                        OutlinedButton.icon(
                          onPressed: _toggleRecord,
                          icon: Icon(
                            _isRecording ? Icons.stop : Icons.fiber_manual_record,
                            size: 18,
                          ),
                          label: Text(
                            _isRecording ? 'Dừng ghi âm' : 'Ghi âm',
                          ),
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
                      style: const TextStyle(color: AppTheme.redColor),
                    ),
                  ],
                  if (_evaluation != null) ...[
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 6),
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
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _advanceRoleplay,
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(
                      _roleplayIndex + 1 >= total
                          ? 'Hoàn thành hội thoại'
                          : 'Lượt tiếp theo',
                    ),
                  ),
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
                          Row(
                            children: [
                              CefrBadge(level: widget.dialogue.cefrLevel),
                              const SizedBox(width: 8),
                              Chip(label: Text(widget.dialogue.topic)),
                              const Spacer(),
                              Text(
                                '${widget.dialogue.lines.length} lượt',
                                style: const TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.dialogue.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          if (widget.dialogue.keyExpressions.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: widget.dialogue.keyExpressions
                                  .map(
                                    (e) => Chip(
                                      label: Text(
                                        e,
                                        style: const TextStyle(fontSize: 12),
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
