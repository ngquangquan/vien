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
import '../domain/branching_scenarios.dart';
import '../domain/speech_evaluator.dart';

class _BranchHistoryEntry {
  final bool isUser;
  final String speakerLabel;
  final String en;
  final String vi;

  const _BranchHistoryEntry({
    required this.isUser,
    required this.speakerLabel,
    required this.en,
    required this.vi,
  });
}

/// Interactive 100% offline branching conversation trainer.
/// Learners react to unexpected real-life twists by choosing an intent,
/// speaking their response (with Record/A-B Compare, optional STT, and
/// multi-variant LCS grading), and dynamically branching to different endings.
class BranchingScenarioScreen extends StatefulWidget {
  final BranchingScenario scenario;
  final SpeakingService speakingService;
  final SpeakingRepository? speakingRepo;
  final TtsAccent initialAccent;

  const BranchingScenarioScreen({
    super.key,
    required this.scenario,
    required this.speakingService,
    this.speakingRepo,
    this.initialAccent = TtsAccent.us,
  });

  @override
  State<BranchingScenarioScreen> createState() =>
      _BranchingScenarioScreenState();
}

class _BranchingScenarioScreenState extends State<BranchingScenarioScreen> {
  late String _currentNodeId;
  BranchingChoice? _selectedChoice;
  final List<_BranchHistoryEntry> _history = [];
  final List<double> _turnScores = [];

  bool _blindPartner = false;
  bool _revealCurrentPartner = false;
  bool _showRhythm = true;
  bool _showModelAnswer = false;
  bool _recordedCompletion = false;

  SpeakingCapabilities _capabilities = SpeakingCapabilities.unsupported;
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
  bool _isDisposed = false;

  BranchingNode get _currentNode => widget.scenario.nodes[_currentNodeId]!;

  @override
  void initState() {
    super.initState();
    _currentNodeId = widget.scenario.startNodeId;
    _initCapabilities();
    _bindCallbacks();
    _speakPartnerLine(_currentNode);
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
      final choice = _selectedChoice;
      setState(() {
        _sttText = partial;
        _sttError = null;
        if (choice != null) {
          _evaluation = evaluateSpeech(
            expectedSentence: choice.expectedEn,
            spokenText: partial,
            alternatives: choice.alternatives,
            requiredKeywords: choice.keywords,
          );
        }
      });
    };
    widget.speakingService.onSpeechResult = (finalText) {
      if (!mounted || _isDisposed) return;
      final choice = _selectedChoice;
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
        _sttText = finalText;
        _sttError = null;
        if (choice != null) {
          _evaluation = evaluateSpeech(
            expectedSentence: choice.expectedEn,
            spokenText: finalText,
            alternatives: choice.alternatives,
            requiredKeywords: choice.keywords,
          );
        }
      });
    };
    widget.speakingService.onSpeechError = (code) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isListeningStt = false;
        _micLevel = 0.0;
        _sttError =
            'Không nhận diện được giọng nói (mã $code). Bạn vẫn có thể Ghi âm & So sánh A/B hoàn toàn offline.';
      });
    };
    widget.speakingService.onPlaybackComplete = () {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isPlayingRecording = false;
        _isComparingAB = false;
      });
    };
  }

  void _stopAllAudio() {
    _compareRunId++;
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

  TtsAccent get _partnerAccent => widget.initialAccent;
  TtsAccent get _userAccent =>
      widget.initialAccent == TtsAccent.us ? TtsAccent.uk : TtsAccent.us;

  void _speakPartnerLine(BranchingNode node, {bool slow = false}) {
    try {
      TtsService().speak(
        node.partnerEn,
        accent: _partnerAccent,
        customRate: slow ? 0.36 : 0.50,
        pitch: 0.95,
      );
    } catch (_) {}
  }

  void _speakUserSample(String text, {bool slow = false}) {
    try {
      TtsService().speak(
        text,
        accent: _userAccent,
        customRate: slow ? 0.36 : 0.50,
        pitch: 1.12,
      );
    } catch (_) {}
  }

  void _selectChoice(BranchingChoice choice) {
    _stopAllAudio();
    setState(() {
      _selectedChoice = choice;
      _showModelAnswer = false;
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
    });
  }

  Future<void> _commitChoice({double? manualSelfScore}) async {
    final choice = _selectedChoice;
    if (choice == null) return;
    final current = _currentNode;

    final score = _evaluation != null
        ? math.max(
            _evaluation!.accuracy,
            _evaluation!.isCommunicativePass
                ? math.max(_evaluation!.contentWordAccuracy, 0.8)
                : _evaluation!.accuracy,
          )
        : (manualSelfScore ?? 0.85);
    _turnScores.add(score);

    _history.add(
      _BranchHistoryEntry(
        isUser: false,
        speakerLabel: widget.scenario.partnerRole,
        en: current.partnerEn,
        vi: current.partnerVi,
      ),
    );
    _history.add(
      _BranchHistoryEntry(
        isUser: true,
        speakerLabel: 'Bạn (${widget.scenario.userRole})',
        en: _sttText.trim().isNotEmpty ? _sttText.trim() : choice.expectedEn,
        vi: choice.vi,
      ),
    );

    _stopAllAudio();
    final nextNode = widget.scenario.nodes[choice.nextNodeId]!;

    setState(() {
      _currentNodeId = nextNode.id;
      _selectedChoice = null;
      _revealCurrentPartner = false;
      _showModelAnswer = false;
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
    });

    _speakPartnerLine(nextNode);

    if (nextNode.isEnding && !_recordedCompletion) {
      _recordedCompletion = true;
      final avg = _turnScores.isEmpty
          ? 1.0
          : _turnScores.reduce((a, b) => a + b) / _turnScores.length;
      if (widget.speakingRepo != null) {
        await widget.speakingRepo!.recordDialogueResult(
          dialogueId: widget.scenario.id,
          accuracy: avg,
          level: _blindPartner ? 3 : 2,
        );
      }
    }
  }

  void _restartScenario() {
    _stopAllAudio();
    setState(() {
      _currentNodeId = widget.scenario.startNodeId;
      _selectedChoice = null;
      _history.clear();
      _turnScores.clear();
      _revealCurrentPartner = false;
      _showModelAnswer = false;
      _recordedCompletion = false;
      _hasRecording = false;
      _sttText = '';
      _sttError = null;
      _evaluation = null;
    });
    _speakPartnerLine(_currentNode);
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

  Future<void> _compareAB(String expectedEn) async {
    if (_isComparingAB) {
      _stopAllAudio();
      if (mounted) setState(() {});
      return;
    }
    final runId = ++_compareRunId;
    setState(() => _isComparingAB = true);
    try {
      await TtsService().speakAndWait(
        expectedEn,
        accent: _userAccent,
        customRate: 0.50,
        pitch: 1.12,
      );
    } catch (_) {}
    if (!mounted || _isDisposed || _compareRunId != runId) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted || _isDisposed || _compareRunId != runId) return;
    _bindCallbacks();
    final started = await widget.speakingService.playRecording();
    if (!mounted || _isDisposed || _compareRunId != runId) return;
    setState(() {
      _isPlayingRecording = started;
      if (!started) _isComparingAB = false;
    });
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
      _sttText = '';
      _sttError = null;
      _evaluation = null;
    });
    final ok = await widget.speakingService.startListening(
      locale: _userAccent.locale,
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final node = _currentNode;
    final hidePartner = _blindPartner && !_revealCurrentPartner && !node.isEnding;

    return Scaffold(
      appBar: AppBar(title: Text(widget.scenario.titleVi)),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Situation header card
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
                              CefrBadge(level: widget.scenario.cefrLevel),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(Icons.alt_route_rounded, size: 15),
                                label: Text(
                                  '${widget.scenario.totalEndings} kết cục',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  widget.scenario.topicCategory,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.scenario.situationVi,
                            style: const TextStyle(fontSize: 13.5, height: 1.4),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              FilterChip(
                                visualDensity: VisualDensity.compact,
                                label: const Text('Ẩn chữ đối phương'),
                                selected: _blindPartner,
                                onSelected: (v) =>
                                    setState(() => _blindPartner = v),
                              ),
                              FilterChip(
                                visualDensity: VisualDensity.compact,
                                label: const Text('Nhịp câu'),
                                selected: _showRhythm,
                                onSelected: (v) =>
                                    setState(() => _showRhythm = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Conversation history
                  if (_history.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (final entry in _history)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Align(
                          alignment: entry.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => entry.isUser
                                  ? _speakUserSample(entry.en)
                                  : TtsService().speak(
                                      entry.en,
                                      accent: _partnerAccent,
                                      pitch: 0.95,
                                    ),
                              child: Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: entry.isUser
                                      ? AppTheme.primaryColor.withValues(
                                          alpha: 0.1,
                                        )
                                      : cs.surfaceContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: entry.isUser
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
                                            entry.speakerLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: entry.isUser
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
                                      entry.en,
                                      style: const TextStyle(fontSize: 13.5),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],

                  const SizedBox(height: 10),

                  // Current partner turn card
                  Card(
                    color: cs.surfaceContainerHigh,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  widget.scenario.partnerRole,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Wrap(
                                spacing: 4,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _speakPartnerLine(node),
                                    icon: const Icon(Icons.volume_up, size: 16),
                                    label: const Text('Nghe'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _speakPartnerLine(node, slow: true),
                                    icon: const Icon(
                                      Icons.slow_motion_video,
                                      size: 16,
                                    ),
                                    label: const Text('Chậm'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (hidePartner) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(
                                  alpha: 0.08,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.hearing_rounded,
                                    color: AppTheme.primaryColor,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Lời đối phương đang ẩn — hãy nghe trước rồi chọn phản ứng!',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => setState(
                                      () => _revealCurrentPartner = true,
                                    ),
                                    child: const Text('Xem chữ'),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            if (_showRhythm)
                              RhythmSentenceText(
                                sentence: node.partnerEn,
                                fontSize: 16.5,
                              )
                            else
                              Text(
                                node.partnerEn,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              node.partnerVi,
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

                  const SizedBox(height: 14),

                  // Branching Ending OR Choices OR Speaking Panel
                  if (node.isEnding)
                    _buildEndingCard(context, node)
                  else if (_selectedChoice == null)
                    _buildChoicesPanel(context, node)
                  else
                    _buildSpeakingPanel(context, _selectedChoice!),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChoicesPanel(BuildContext context, BranchingNode node) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Chọn hướng phản ứng của bạn:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 8),
        for (final choice in node.choices)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _selectChoice(choice),
              child: Padding(
                padding: const EdgeInsets.all(14),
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
                            color: AppTheme.primaryColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            choice.toneTag,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: cs.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      choice.intentVi,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (choice.keywords.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Từ khóa: ${choice.keywords.join(' · ')}',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSpeakingPanel(BuildContext context, BranchingChoice choice) {
    final cs = Theme.of(context).colorScheme;
    final keywords = choice.keywords.isNotEmpty
        ? choice.keywords
        : extractContentKeywords(choice.expectedEn);

    return Card(
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'Hướng đã chọn · ${choice.toneTag}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    _stopAllAudio();
                    setState(() => _selectedChoice = null);
                  },
                  icon: const Icon(Icons.undo_rounded, size: 16),
                  label: const Text('Đổi hướng khác'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              choice.vi,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                height: 1.4,
              ),
            ),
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
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
              ],
            ),
            if (_showModelAnswer) ...[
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
                    if (_showRhythm)
                      RhythmSentenceText(
                        sentence: choice.expectedEn,
                        fontSize: 15,
                      )
                    else
                      Text(
                        choice.expectedEn,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    if (choice.alternatives.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Cách nói tự nhiên khác:\n• ${choice.alternatives.join('\n• ')}',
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _showModelAnswer = !_showModelAnswer),
                  icon: const Icon(Icons.lightbulb_outline, size: 18),
                  label: Text(_showModelAnswer ? 'Ẩn câu mẫu' : 'Xem câu mẫu'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _speakUserSample(choice.expectedEn),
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
                      _isListeningStt ? 'Đang nghe... (Dừng)' : 'Nói kiểm tra',
                    ),
                  ),
                if (_capabilities.canRecord)
                  OutlinedButton.icon(
                    onPressed: _toggleRecord,
                    icon: Icon(
                      _isRecording ? Icons.stop : Icons.fiber_manual_record,
                      size: 18,
                      color: _isRecording ? AppTheme.redColor : null,
                    ),
                    label: Text(_isRecording ? 'Dừng ghi âm' : 'Ghi âm'),
                  ),
                if (_hasRecording) ...[
                  OutlinedButton.icon(
                    onPressed: _togglePlayback,
                    icon: Icon(
                      _isPlayingRecording ? Icons.stop : Icons.play_arrow,
                      size: 18,
                    ),
                    label: Text(_isPlayingRecording ? 'Dừng' : 'Nghe lại'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _compareAB(choice.expectedEn),
                    icon: Icon(
                      _isComparingAB
                          ? Icons.stop
                          : Icons.compare_arrows_rounded,
                      size: 18,
                    ),
                    label: Text(_isComparingAB ? 'Đang so...' : 'So sánh A/B'),
                  ),
                ],
              ],
            ),
            if (_isRecording || _isListeningStt) ...[
              const SizedBox(height: 10),
              MicLevelMeter(
                isActive: true,
                level: _micLevel,
                color: _isRecording ? AppTheme.redColor : AppTheme.primaryColor,
                label: _isRecording
                    ? 'Đang ghi âm câu trả lời...'
                    : 'Đang nghe giọng bạn...',
              ),
            ],
            if (_sttText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Bạn đã nói: "$_sttText"',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ],
            if (_sttError != null) ...[
              const SizedBox(height: 6),
              Text(
                _sttError!,
                style: const TextStyle(color: AppTheme.redColor, fontSize: 12.5),
              ),
            ],
            if (_evaluation != null) ...[
              const SizedBox(height: 8),
              Text(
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
            ],
            const SizedBox(height: 14),
            if (_evaluation != null)
              ElevatedButton.icon(
                onPressed: _commitChoice,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Gửi lời đáp & Tiếp tục'),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.greenColor,
                    ),
                    onPressed: () => _commitChoice(manualSelfScore: 1.0),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Nói trôi chảy'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _commitChoice(manualSelfScore: 0.75),
                    icon: const Icon(Icons.thumb_up_outlined, size: 17),
                    label: const Text('Tạm ổn'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _commitChoice(manualSelfScore: 0.45),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Cần luyện thêm'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEndingCard(BuildContext context, BranchingNode node) {
    final avgPct = _turnScores.isEmpty
        ? 100
        : ((_turnScores.reduce((a, b) => a + b) / _turnScores.length) * 100)
              .round();
    return Card(
      color: AppTheme.greenColor.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.greenColor.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.emoji_events_outlined,
              size: 48,
              color: AppTheme.greenColor,
            ),
            const SizedBox(height: 8),
            Text(
              node.endingTitleVi ?? 'Hoàn thành tình huống!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Điểm giao tiếp nhánh này: $avgPct%',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryColor,
              ),
            ),
            if (node.endingTipVi != null) ...[
              const SizedBox(height: 10),
              Text(
                '💡 Mẹo giao tiếp: ${node.endingTipVi!}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, height: 1.4),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _restartScenario,
                  icon: const Icon(Icons.alt_route_rounded, size: 18),
                  label: const Text('Thử nhánh phản ứng khác'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Về danh sách hội thoại'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
