import 'dart:math';

/// Output of one FSRS scheduling step.
class FsrsResult {
  final String status;
  final int repetitionCount;
  final double intervalDays;
  final double easeFactor;
  final double stability;
  final double difficulty;
  final int lapses;
  final int dueAtMs;
  final int totalCorrect;
  final int totalIncorrect;

  const FsrsResult({
    required this.status,
    required this.repetitionCount,
    required this.intervalDays,
    required this.easeFactor,
    required this.stability,
    required this.difficulty,
    required this.lapses,
    required this.dueAtMs,
    required this.totalCorrect,
    required this.totalIncorrect,
  });
}

/// FSRS-4.5 spaced repetition scheduler.
///
/// Tracks per-item memory [stability] (S, days for retrievability to fall to
/// 90%) and [difficulty] (D in [1, 10]), while preserving SM-2 compatible
/// fields (`easeFactor`, `repetitionCount`, `intervalDays`, `status`) so
/// existing data and stats stay consistent.
class FsrsScheduler {
  static const int msPerDay = 86400000;
  static const double desiredRetention = 0.90;
  static const double masteredIntervalDays = 21.0;
  static const double minDifficulty = 1.0;
  static const double maxDifficulty = 10.0;
  static const double minStability = 0.1;
  static const double maxIntervalDays = 36500.0;

  /// Power-law forgetting curve constants (FSRS-4.5): R(t, S) = (1 + F * t / S)^C
  static const double _factor = 19.0 / 81.0;
  static const double _decay = -0.5;

  /// Standard FSRS-4.5 default parameters (w0..w16).
  static const List<double> _w = [
    0.4072, // w0: initial stability Again
    1.1829, // w1: initial stability Hard
    3.1262, // w2: initial stability Good
    15.4722, // w3: initial stability Easy
    7.2102, // w4: initial difficulty base
    0.5316, // w5: initial difficulty slope
    1.0651, // w6: difficulty update delta
    0.0234, // w7: mean reversion weight
    1.6160, // w8: recall stability factor
    0.1544, // w9: recall stability decay
    1.0824, // w10: recall retrievability factor
    1.9813, // w11: lapse stability factor
    0.0953, // w12: lapse difficulty power
    0.2975, // w13: lapse stability power
    2.2042, // w14: lapse retrievability factor
    0.2407, // w15: hard penalty
    2.9466, // w16: easy bonus
  ];

  /// Maps legacy 0–5 quality score to FSRS rating (1=Again, 2=Hard, 3=Good, 4=Easy).
  static int qualityToRating(int quality) {
    final q = quality.clamp(0, 5);
    if (q <= 2) return 1;
    if (q == 3) return 2;
    if (q == 4) return 3;
    return 4;
  }

  /// Predicted recall probability R in (0, 1] after [elapsedDays] given [stability].
  static double predictRetrievability({
    required double elapsedDays,
    required double stability,
  }) {
    final s = max(minStability, stability);
    final t = max(0.0, elapsedDays);
    return pow(1.0 + _factor * t / s, _decay).toDouble().clamp(0.0, 1.0);
  }

  /// Optimal interval (in whole days >= 1) until retrievability reaches [retention].
  static double intervalForStability(
    double stability, {
    double retention = desiredRetention,
  }) {
    final r = retention.clamp(0.7, 0.98);
    final raw = (stability / _factor) * (pow(r, 1.0 / _decay) - 1.0);
    return raw.roundToDouble().clamp(1.0, maxIntervalDays);
  }

  static double _initialStability(int rating) =>
      max(minStability, _w[(rating - 1).clamp(0, 3)]);

  static double _initialDifficulty(int rating) {
    final d = _w[4] - exp(_w[5] * (rating - 1)) + 1.0;
    return d.clamp(minDifficulty, maxDifficulty);
  }

  static double _nextDifficulty(double d, int rating) {
    final next = d - _w[6] * (rating - 3);
    // Mean reversion toward D0(Easy) to keep difficulty well-calibrated
    final d0Easy = _initialDifficulty(4);
    final reverted = _w[7] * d0Easy + (1.0 - _w[7]) * next;
    return reverted.clamp(minDifficulty, maxDifficulty);
  }

  static double _nextRecallStability(double d, double s, double r, int rating) {
    final hardPenalty = rating == 2 ? _w[15] : 1.0;
    final easyBonus = rating == 4 ? _w[16] : 1.0;
    final growth =
        1.0 +
        exp(_w[8]) *
            (11.0 - d) *
            pow(s, -_w[9]) *
            (exp((1.0 - r) * _w[10]) - 1.0) *
            hardPenalty *
            easyBonus;
    return max(minStability, s * growth);
  }

  static double _nextForgetStability(double d, double s, double r) {
    final post =
        _w[11] *
        pow(d, -_w[12]) *
        (pow(s + 1.0, _w[13]) - 1.0) *
        exp((1.0 - r) * _w[14]);
    return post.clamp(minStability, s);
  }

  /// Derives a smooth initial FSRS state for legacy items migrated from SM-2.
  static ({double stability, double difficulty}) _bootstrapFromSm2({
    required double currentIntervalDays,
    required double currentEaseFactor,
  }) {
    final s = max(1.0, currentIntervalDays);
    // Map SM-2 easeFactor [1.3 .. 2.8] inversely onto FSRS difficulty [9.0 .. 3.0]
    final normalizedEf = ((currentEaseFactor - 1.3) / 1.5).clamp(0.0, 1.0);
    final d = (9.0 - normalizedEf * 6.0).clamp(minDifficulty, maxDifficulty);
    return (stability: s, difficulty: d);
  }

  static FsrsResult calculateNextSchedule({
    required int quality, // 0 to 5
    required int currentRepetition,
    required double currentIntervalDays,
    required double currentEaseFactor,
    required int currentLapses,
    required int currentTotalCorrect,
    required int currentTotalIncorrect,
    required int nowMs,
    int? lastReviewedAtMs,
    double? currentStability,
    double? currentDifficulty,
  }) {
    final rating = qualityToRating(quality);
    final isSuccess = rating >= 2;

    final isFirstReview =
        currentStability == null &&
        currentRepetition == 0 &&
        currentIntervalDays <= 0.0;

    double nextStability;
    double nextDifficulty;

    if (isFirstReview) {
      nextStability = _initialStability(rating);
      nextDifficulty = _initialDifficulty(rating);
    } else {
      final double prevS;
      final double prevD;
      if (currentStability != null && currentDifficulty != null) {
        prevS = max(minStability, currentStability);
        prevD = currentDifficulty.clamp(minDifficulty, maxDifficulty);
      } else {
        final legacy = _bootstrapFromSm2(
          currentIntervalDays: currentIntervalDays,
          currentEaseFactor: currentEaseFactor,
        );
        prevS = currentStability ?? legacy.stability;
        prevD = currentDifficulty ?? legacy.difficulty;
      }

      final elapsedDays = lastReviewedAtMs != null && nowMs >= lastReviewedAtMs
          ? (nowMs - lastReviewedAtMs) / msPerDay
          : max(0.0, currentIntervalDays);
      final r = predictRetrievability(elapsedDays: elapsedDays, stability: prevS);

      nextDifficulty = _nextDifficulty(prevD, rating);
      if (isSuccess) {
        nextStability = _nextRecallStability(prevD, prevS, r, rating);
      } else {
        nextStability = _nextForgetStability(prevD, prevS, r);
      }
    }

    int nextRepetition;
    double nextInterval;
    int nextLapses = currentLapses;
    int nextCorrect = currentTotalCorrect;
    int nextIncorrect = currentTotalIncorrect;

    if (!isSuccess) {
      nextRepetition = currentRepetition >= 2 ? 1 : 0;
      nextInterval = 1.0;
      nextLapses += 1;
      nextIncorrect += 1;
    } else {
      nextCorrect += 1;
      nextRepetition = currentRepetition + 1;
      nextInterval = intervalForStability(nextStability);
      // Guarantee forward progress on a successful review of a previously
      // scheduled item when elapsed time is very small (e.g. early review).
      if (!isFirstReview &&
          rating >= 3 &&
          nextInterval <= currentIntervalDays &&
          currentIntervalDays < maxIntervalDays) {
        nextInterval = min(maxIntervalDays, currentIntervalDays + 1.0);
      }
    }

    // Keep legacy easeFactor synchronized for any UI/stats still reading it.
    final qDiff = 5 - quality.clamp(0, 5);
    final nextEf = max(
      1.3,
      currentEaseFactor + (0.1 - qDiff * (0.08 + qDiff * 0.02)),
    );

    final String nextStatus;
    if (!isSuccess) {
      nextStatus = 'learning';
    } else if (nextInterval >= masteredIntervalDays) {
      nextStatus = 'mastered';
    } else {
      nextStatus = 'review';
    }

    final nextDueMs = nowMs + (nextInterval * msPerDay).round();

    return FsrsResult(
      status: nextStatus,
      repetitionCount: nextRepetition,
      intervalDays: nextInterval,
      easeFactor: nextEf,
      stability: nextStability,
      difficulty: nextDifficulty,
      lapses: nextLapses,
      dueAtMs: nextDueMs,
      totalCorrect: nextCorrect,
      totalIncorrect: nextIncorrect,
    );
  }

  /// Priority score for due review ordering: items with lowest predicted
  /// retrievability (most likely to be forgotten right now) come first.
  static double calculatePriorityScore({
    required int? dueAtMs,
    required int? lastReviewedAtMs,
    required double? stability,
    required double intervalDays,
    required int totalCorrect,
    required int totalIncorrect,
    required int lapses,
    required int nowMs,
    bool isUserPreference = false,
  }) {
    double urgency = 0.0;
    if (dueAtMs == null) {
      urgency = 2.0;
    } else if (nowMs >= dueAtMs) {
      final effectiveS = stability ?? max(1.0, intervalDays);
      final elapsedDays = lastReviewedAtMs != null && nowMs >= lastReviewedAtMs
          ? (nowMs - lastReviewedAtMs) / msPerDay
          : effectiveS + (nowMs - dueAtMs) / msPerDay;
      final r = predictRetrievability(
        elapsedDays: elapsedDays,
        stability: effectiveS,
      );
      // Lower retrievability => higher urgency (up to ~6.0)
      urgency = 1.0 + (1.0 - r) * 5.0;
    }

    final totalAttempts = totalCorrect + totalIncorrect;
    final errorRate = totalAttempts == 0
        ? 0.5
        : (totalIncorrect / totalAttempts);
    final lapseCapped = min(5, lapses);
    final preferenceBoost = isUserPreference ? 1.5 : 0.0;

    return urgency + (2.0 * errorRate) + (0.5 * lapseCapped) + preferenceBoost;
  }
}
