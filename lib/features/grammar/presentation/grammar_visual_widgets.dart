import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/speaking/speaking_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../speaking/domain/speech_evaluator.dart';
import '../domain/grammar_models.dart';

/// Visual 12-tense timeline axis (Past — NOW — Future) helping learners grasp
/// the core aspect of each tense in a glance.
class TenseTimelineWidget extends StatelessWidget {
  final String timelineKey;
  final bool compact;

  const TenseTimelineWidget({
    super.key,
    required this.timelineKey,
    this.compact = false,
  });

  String get _caption => switch (timelineKey) {
    'present_simple' => 'Lặp đi lặp lại đều đặn (quá khứ · hiện tại · tương lai)',
    'present_continuous' => 'Đang diễn ra liên tục ngay tại thời điểm NOW',
    'past_simple' => 'Xảy ra và đã chấm dứt hoàn toàn tại một điểm trong quá khứ',
    'past_continuous' => 'Đang kéo dài trong quá khứ (thường bị hành động khác cắt ngang)',
    'future_simple' => 'Hành động sẽ xảy ra tại một điểm trong tương lai',
    'present_perfect' => 'Bắt đầu trong quá khứ và kéo dài / ảnh hưởng tới NOW',
    'present_perfect_continuous' => 'Kéo dài liên tục từ quá khứ cho đến tận NOW',
    'past_perfect' => 'Xảy ra XONG TRƯỚC (1) một hành động khác (2) trong quá khứ',
    'past_perfect_continuous' => 'Kéo dài liên tục trước khi chạm một mốc quá khứ',
    'future_continuous' => 'Sẽ đang diễn ra tại một thời điểm cụ thể trong tương lai',
    'future_perfect' => 'Sẽ hoàn tất TRƯỚC một mốc thời gian trong tương lai',
    'future_perfect_continuous' => 'Kéo dài liên tục tính tới một mốc trong tương lai',
    'future_continuous_perfect' => 'Đang diễn ra tại mốc (TLTD) hoặc xong trước mốc (TLHT) ở tương lai',
    _ => 'Sơ đồ trục thời gian',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final height = compact ? 54.0 : 68.0;

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.timeline_rounded,
                size: 15,
                color: AppTheme.primaryColor,
              ),
              const SizedBox(width: 6),
              const Text(
                'Trục thời gian trực quan',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: height,
            child: CustomPaint(
              painter: _TimelinePainter(
                timelineKey: timelineKey,
                axisColor: cs.outline,
                primaryColor: AppTheme.primaryColor,
                accentColor: const Color(0xFFEC4899),
                amberColor: AppTheme.amberColor,
                greenColor: AppTheme.greenColor,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Quá khứ',
                style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
              ),
              const Text(
                'HIỆN TẠI (NOW)',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
              Text(
                'Tương lai',
                style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
              ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 6),
            Text(
              _caption,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  final String timelineKey;
  final Color axisColor;
  final Color primaryColor;
  final Color accentColor;
  final Color amberColor;
  final Color greenColor;

  _TimelinePainter({
    required this.timelineKey,
    required this.axisColor,
    required this.primaryColor,
    required this.accentColor,
    required this.amberColor,
    required this.greenColor,
  });

  void _drawWave(Canvas canvas, double x1, double x2, double y, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path()..moveTo(x1, y);
    const amp = 6.0;
    const step = 10.0;
    var x = x1;
    var dir = -1.0;
    while (x + step <= x2) {
      final mid = x + step / 2;
      path.quadraticBezierTo(mid, y + dir * amp, x + step, y);
      x += step;
      dir = -dir;
    }
    if (x < x2) {
      path.lineTo(x2, y);
    }
    canvas.drawPath(path, paint);
  }

  void _drawDot(
    Canvas canvas,
    double x,
    double y,
    Color color, {
    double radius = 6,
  }) {
    canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);
    canvas.drawCircle(
      Offset(x, y),
      radius + 3,
      Paint()
        ..color = color.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill,
    );
  }

  void _drawArrow(Canvas canvas, double x1, double x2, double y, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x1, y), Offset(x2, y), paint);
    final head = Path()
      ..moveTo(x2, y)
      ..lineTo(x2 - 8, y - 5)
      ..lineTo(x2 - 8, y + 5)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.56;
    final left = 12.0;
    final right = size.width - 12.0;
    final nowX = size.width * 0.5;
    final span = right - left;

    // Base timeline axis
    final axisPaint = Paint()
      ..color = axisColor.withValues(alpha: 0.6)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(left, midY), Offset(right, midY), axisPaint);
    // Arrow head on right end of axis
    canvas.drawLine(
      Offset(right - 7, midY - 4),
      Offset(right, midY),
      axisPaint,
    );
    canvas.drawLine(
      Offset(right - 7, midY + 4),
      Offset(right, midY),
      axisPaint,
    );

    // Vertical NOW marker
    final nowPaint = Paint()
      ..color = primaryColor
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(nowX, midY - 18),
      Offset(nowX, midY + 14),
      nowPaint,
    );

    switch (timelineKey) {
      case 'present_simple':
        for (final frac in [0.16, 0.32, 0.50, 0.68, 0.84]) {
          _drawDot(canvas, left + span * frac, midY, accentColor, radius: 5);
        }
      case 'present_continuous':
        _drawWave(canvas, nowX - span * 0.14, nowX + span * 0.14, midY - 12, accentColor);
        _drawDot(canvas, nowX, midY, accentColor, radius: 5.5);
      case 'past_simple':
        _drawDot(canvas, left + span * 0.25, midY, accentColor, radius: 6.5);
      case 'past_continuous':
        _drawWave(canvas, left + span * 0.12, left + span * 0.38, midY - 12, primaryColor);
        _drawDot(canvas, left + span * 0.28, midY, accentColor, radius: 5.5);
      case 'future_simple':
        _drawDot(canvas, left + span * 0.76, midY, greenColor, radius: 6.5);
      case 'present_perfect':
        final startX = left + span * 0.22;
        _drawDot(canvas, startX, midY, amberColor, radius: 5);
        _drawArrow(canvas, startX + 6, nowX - 3, midY - 12, accentColor);
      case 'present_perfect_continuous':
        final startX = left + span * 0.18;
        _drawDot(canvas, startX, midY, amberColor, radius: 5);
        _drawWave(canvas, startX + 4, nowX, midY - 12, accentColor);
      case 'past_perfect':
        final p1 = left + span * 0.15;
        final p2 = left + span * 0.36;
        _drawDot(canvas, p1, midY, accentColor, radius: 6);
        _drawArrow(canvas, p1 + 7, p2 - 7, midY - 12, accentColor);
        _drawDot(canvas, p2, midY, amberColor, radius: 5);
      case 'past_perfect_continuous':
        final p1 = left + span * 0.10;
        final p2 = left + span * 0.36;
        _drawWave(canvas, p1, p2 - 4, midY - 12, accentColor);
        _drawDot(canvas, p2, midY, amberColor, radius: 5.5);
      case 'future_continuous':
        _drawWave(
          canvas,
          left + span * 0.64,
          left + span * 0.88,
          midY - 12,
          greenColor,
        );
        _drawDot(canvas, left + span * 0.76, midY, greenColor, radius: 5);
      case 'future_perfect':
        final fMilestone = left + span * 0.84;
        _drawArrow(canvas, nowX + 6, fMilestone - 6, midY - 12, greenColor);
        _drawDot(canvas, fMilestone, midY, amberColor, radius: 6);
      case 'future_perfect_continuous':
        final fMilestone = left + span * 0.86;
        _drawWave(canvas, left + span * 0.38, fMilestone - 5, midY - 12, greenColor);
        _drawDot(canvas, fMilestone, midY, amberColor, radius: 5.5);
      case 'future_continuous_perfect':
        final f1 = left + span * 0.68;
        final f2 = left + span * 0.88;
        _drawWave(canvas, f1 - 16, f1 + 16, midY - 14, primaryColor);
        _drawArrow(canvas, nowX + 6, f2 - 6, midY - 4, greenColor);
        _drawDot(canvas, f2, midY, amberColor, radius: 5.5);
      default:
        _drawDot(
          canvas,
          nowX + math.min(0, 0),
          midY,
          primaryColor,
          radius: 5,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter oldDelegate) =>
      oldDelegate.timelineKey != timelineKey;
}

/// Color-coded syntactic breakdown of an example sentence (`S`, `Aux`, `V`, `O`, `Signal`).
class SentenceBreakdownWidget extends StatelessWidget {
  final List<GrammarBreakdownToken> tokens;

  const SentenceBreakdownWidget({super.key, required this.tokens});

  ({Color color, String label}) _styleForRole(String role) {
    return switch (role) {
      'S' => (color: const Color(0xFF2563EB), label: 'Chủ ngữ (S)'),
      'aux' => (color: const Color(0xFF7C3AED), label: 'Trợ ĐT'),
      'V' => (color: const Color(0xFFEA580C), label: 'Động từ (V)'),
      'O' => (color: const Color(0xFF059669), label: 'Tân / Bổ ngữ'),
      'signal' => (color: const Color(0xFFD97706), label: 'Dấu hiệu'),
      _ => (color: const Color(0xFF64748B), label: 'Thành phần'),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (tokens.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 8,
      children: [
        for (final token in tokens)
          Builder(
            builder: (context) {
              final st = _styleForRole(token.role);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: st.color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: st.color.withValues(alpha: 0.35)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      token.text,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: st.color,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      st.label,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: st.color.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Compact 3-star mastery indicator (1⭐ Theory/Basic · 2⭐ Solid · 3⭐ Deep Production).
class GrammarMasteryStars extends StatelessWidget {
  final int stars;
  final double size;

  const GrammarMasteryStars({super.key, required this.stars, this.size = 15});

  @override
  Widget build(BuildContext context) {
    final clamped = stars.clamp(0, 3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Icon(
            i < clamped ? Icons.star_rounded : Icons.star_border_rounded,
            size: size,
            color: i < clamped ? AppTheme.amberColor : Colors.grey.shade400,
          ),
      ],
    );
  }
}

/// Optional speaking-reflex bar shown inside grammar feedback cards so the
/// learner can speak the solved sentence aloud and get instant word-by-word
/// STT feedback without affecting FSRS scoring.
class GrammarSpeakPracticeBar extends StatefulWidget {
  final String expectedSentence;
  final SpeakingService? speakingService;

  /// Optional grammar focus snippet (e.g. conjugated verb) to call out if missed.
  final String? focusTarget;

  const GrammarSpeakPracticeBar({
    super.key,
    required this.expectedSentence,
    this.speakingService,
    this.focusTarget,
  });

  @override
  State<GrammarSpeakPracticeBar> createState() =>
      _GrammarSpeakPracticeBarState();
}

class _GrammarSpeakPracticeBarState extends State<GrammarSpeakPracticeBar> {
  bool _canRecognize = false;
  bool _isListening = false;
  String _partial = '';
  SpeechEvaluation? _eval;

  @override
  void initState() {
    super.initState();
    _checkCapabilities();
  }

  @override
  void didUpdateWidget(covariant GrammarSpeakPracticeBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expectedSentence != widget.expectedSentence) {
      _stopListeningQuietly();
      _partial = '';
      _eval = null;
    }
  }

  @override
  void dispose() {
    _stopListeningQuietly();
    super.dispose();
  }

  void _stopListeningQuietly() {
    final service = widget.speakingService;
    if (service != null && _isListening) {
      service.stopListening();
      service.onSpeechPartial = null;
      service.onSpeechResult = null;
      service.onSpeechError = null;
    }
    _isListening = false;
  }

  Future<void> _checkCapabilities() async {
    final service = widget.speakingService;
    if (service == null) return;
    final caps = await service.getCapabilities();
    if (!mounted) return;
    setState(() => _canRecognize = caps.canRecognize);
  }

  Future<void> _toggleSpeak() async {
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
      final granted = await service.requestMicPermission();
      if (!granted) return;
    }
    if (!mounted) return;

    service.onSpeechPartial = (text) {
      if (!mounted || !_isListening) return;
      setState(() => _partial = text);
    };
    service.onSpeechResult = (finalText) {
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _partial = finalText;
        _eval = evaluateSpeech(
          expectedSentence: widget.expectedSentence,
          spokenText: finalText,
        );
      });
    };
    service.onSpeechError = (_) {
      if (!mounted) return;
      setState(() => _isListening = false);
    };

    setState(() {
      _isListening = true;
      _partial = '';
      _eval = null;
    });
    final started = await service.startListening(locale: 'en-US');
    if (!started && mounted) {
      setState(() => _isListening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRecognize) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final eval = _eval;
    final pct = eval == null ? null : (eval.accuracy * 100).round();
    final passed = pct != null && pct >= 80;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isListening ? Icons.graphic_eq_rounded : Icons.mic_none_rounded,
                size: 18,
                color: _isListening ? AppTheme.redColor : AppTheme.primaryColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _isListening
                      ? 'Đang nghe... hãy đọc to câu đúng'
                      : (pct != null
                            ? (passed
                                  ? 'Phản xạ nói tốt ($pct%)!'
                                  : 'Đọc lại rõ hơn nhé ($pct%)')
                            : 'Luyện phản xạ nói câu vừa học'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: _isListening
                        ? AppTheme.redColor
                        : (pct != null
                              ? (passed
                                    ? AppTheme.greenColor
                                    : AppTheme.amberColor)
                              : cs.onSurface),
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: _toggleSpeak,
                icon: Icon(
                  _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 16,
                ),
                label: Text(_isListening ? 'Dừng' : 'Đọc lại'),
              ),
            ],
          ),
          if (_isListening && _partial.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '“$_partial”',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
          if (eval != null && eval.tokens.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final tok in eval.tokens)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (tok.matched ? AppTheme.greenColor : AppTheme.redColor)
                              .withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      tok.displayWord,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: tok.matched
                            ? AppTheme.greenColor
                            : AppTheme.redColor,
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.focusTarget != null &&
                widget.focusTarget!.trim().isNotEmpty &&
                eval.missedWords.any(
                  (m) => widget.focusTarget!
                      .toLowerCase()
                      .contains(m.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')),
                )) ...[
              const SizedBox(height: 5),
              Text(
                '💡 Chú ý đọc rõ cấu trúc trọng tâm: "${widget.focusTarget}"',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.amberColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Visual 6-track Skill Mastery Map highlighting stars earned, mistake count,
/// and the learner's weakest grammar track. Tapping a row filters the roadmap
/// to that track.
class GrammarSkillMapWidget extends StatelessWidget {
  final List<GrammarCategoryStats> stats;
  final String? selectedCategoryId;
  final ValueChanged<String> onSelectCategory;

  const GrammarSkillMapWidget({
    super.key,
    required this.stats,
    required this.onSelectCategory,
    this.selectedCategoryId,
  });

  String? _weakestCategoryId() {
    GrammarCategoryStats? weakest;
    for (final s in stats) {
      if (s.totalLessons == 0) continue;
      if (s.mistakeCount > 0) {
        if (weakest == null || s.mistakeCount > weakest.mistakeCount) {
          weakest = s;
        }
      }
    }
    if (weakest != null) return weakest.category.id;
    // Fallback: started track with lowest mastery ratio
    for (final s in stats) {
      if (s.startedLessons == 0 || s.totalLessons == 0) continue;
      if (weakest == null || s.masteryRatio < weakest.masteryRatio) {
        weakest = s;
      }
    }
    return weakest?.category.id;
  }

  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final weakestId = _weakestCategoryId();
    final totalEarned = stats.fold<int>(0, (sum, s) => sum + s.earnedStars);
    final totalMax = stats.fold<int>(0, (sum, s) => sum + s.maxStars);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.radar_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Bản đồ năng lực 6 chặng',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                ),
                const Icon(
                  Icons.star_rounded,
                  size: 15,
                  color: AppTheme.amberColor,
                ),
                const SizedBox(width: 2),
                Text(
                  '$totalEarned/$totalMax',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final s in stats)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelectCategory(s.category.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selectedCategoryId == s.category.id
                          ? AppTheme.primaryColor.withValues(alpha: 0.1)
                          : cs.surfaceContainerHighest.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selectedCategoryId == s.category.id
                            ? AppTheme.primaryColor
                            : (s.category.id == weakestId
                                  ? AppTheme.amberColor.withValues(alpha: 0.6)
                                  : Colors.transparent),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.category.shortTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            if (s.mistakeCount > 0) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.redColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${s.mistakeCount} lỗi',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.redColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ] else if (s.category.id == weakestId) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.amberColor.withValues(
                                    alpha: 0.16,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Cần củng cố',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.amberColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              '${s.earnedStars}/${s.maxStars} ⭐',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: s.masteryRatio.clamp(0.0, 1.0),
                            minHeight: 5,
                            backgroundColor: cs.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              s.mistakeCount > 0
                                  ? AppTheme.redColor
                                  : (s.masteryRatio >= 0.75
                                        ? AppTheme.greenColor
                                        : AppTheme.primaryColor),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
