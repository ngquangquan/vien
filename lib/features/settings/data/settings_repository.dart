import 'dart:convert';

import '../../../core/database/app_database.dart';

/// Controls how aggressively the app prioritizes consolidating weak/due items
/// vs introducing new vocabulary and grammar topics.
enum StudyFocusMode {
  /// Prioritize fixing weak/due items, aggressively throttle new words.
  consolidate('consolidate', 'Ưu tiên củng cố', 'Củng cố'),

  /// Smart balance between spaced review and steady new material.
  balanced('balanced', 'Cân bằng thông minh', 'Cân bằng'),

  /// Higher new-word pace; only throttles when review backlog is very large.
  expand('expand', 'Tăng tốc mở rộng', 'Mở rộng');

  final String key;
  final String label;
  final String shortLabel;

  const StudyFocusMode(this.key, this.label, this.shortLabel);

  static StudyFocusMode fromKey(String? raw) {
    for (final mode in values) {
      if (mode.key == raw) return mode;
    }
    return StudyFocusMode.balanced;
  }

  String get description => switch (this) {
    StudyFocusMode.consolidate =>
      'Tập trung ôn chắc từ hay quên & ngữ pháp yếu. Tự giảm 50% từ mới khi có ≥ 6 từ yếu (hoặc ≥ 2 bài ngữ pháp yếu) và tạm dừng từ mới khi ≥ 12 từ yếu (hoặc ≥ 3 bài ngữ pháp yếu).',
    StudyFocusMode.balanced =>
      'Cân bằng giữa ôn tập FSRS và học kiến thức mới (~40–50% mục tiêu). Tự giảm 50% từ mới khi có ≥ 12 từ yếu/đến hạn và tạm dừng khi ≥ 25 từ.',
    StudyFocusMode.expand =>
      'Đẩy nhanh tốc độ học từ mới & mở chủ điểm ngữ pháp mới (~60–70% mục tiêu). Chỉ tự giảm từ mới khi tồn đọng ôn tập rất lớn.',
  };
}

class UserPreferences {
  final int dailyGoal;
  final List<String> preferredCefr;
  final List<String> preferredGrammarCefr;
  final List<String> preferredTags;
  final bool darkTheme;
  final String themeMode; // 'system' | 'light' | 'dark'

  // Study Reminder Settings
  final bool reminderEnabled;
  final String reminderMode; // 'fixed' | 'interval' | 'cron'
  final List<String> reminderFixedTimes; // e.g. ['08:00', '20:00']
  final int reminderIntervalMinutes; // e.g. 120 (2h)
  final String reminderStartTime; // '08:00'
  final String reminderEndTime; // '22:00'
  final String reminderCronExpression; // '0 8,20 * * *'
  final List<int> reminderWeekdays; // 1 = Mon ... 7 = Sun
  final bool reminderIncludeIdioms;
  final bool reminderIncludeGrammar;
  final bool reminderSpacedRepetition;
  final bool reminderActiveRecall;
  final bool reminderInlineReply;
  final bool reminderPauseOnGoalReached;
  final double ttsSpeechRate;

  // Unified Daily Review preferences
  final bool reviewAudioPrompted;
  final bool reviewAllowListening;
  final bool reviewAllowSpeaking;
  final bool reviewIncludeGrammar;
  final String studyFocusMode; // 'consolidate' | 'balanced' | 'expand'
  final bool onboardingCompleted;
  final String learningGoal; // 'communication' | 'work' | 'exam' | 'general'

  const UserPreferences({
    this.dailyGoal = 10,
    // New users start at A1; saved preferences keep whatever they stored,
    // including an explicit empty list (= all levels).
    this.preferredCefr = const ['A1'],
    this.preferredGrammarCefr = const [],
    this.preferredTags = const [],
    this.darkTheme = false,
    this.themeMode = 'system',
    this.reminderEnabled = true,
    this.reminderMode = 'fixed',
    this.reminderFixedTimes = const ['08:00', '20:00'],
    this.reminderIntervalMinutes = 120,
    this.reminderStartTime = '08:00',
    this.reminderEndTime = '22:00',
    this.reminderCronExpression = '0 8,20 * * *',
    this.reminderWeekdays = const [1, 2, 3, 4, 5, 6, 7],
    this.reminderIncludeIdioms = true,
    this.reminderIncludeGrammar = true,
    this.reminderSpacedRepetition = true,
    this.reminderActiveRecall = true,
    this.reminderInlineReply = true,
    this.reminderPauseOnGoalReached = false,
    this.ttsSpeechRate = 0.5,
    this.reviewAudioPrompted = false,
    this.reviewAllowListening = true,
    this.reviewAllowSpeaking = true,
    this.reviewIncludeGrammar = true,
    this.studyFocusMode = 'balanced',
    this.onboardingCompleted = false,
    this.learningGoal = 'communication',
  });

  StudyFocusMode get focusMode => StudyFocusMode.fromKey(studyFocusMode);

  UserPreferences copyWith({
    int? dailyGoal,
    List<String>? preferredCefr,
    List<String>? preferredGrammarCefr,
    List<String>? preferredTags,
    bool? darkTheme,
    String? themeMode,
    bool? reminderEnabled,
    String? reminderMode,
    List<String>? reminderFixedTimes,
    int? reminderIntervalMinutes,
    String? reminderStartTime,
    String? reminderEndTime,
    String? reminderCronExpression,
    List<int>? reminderWeekdays,
    bool? reminderIncludeIdioms,
    bool? reminderIncludeGrammar,
    bool? reminderSpacedRepetition,
    bool? reminderActiveRecall,
    bool? reminderInlineReply,
    bool? reminderPauseOnGoalReached,
    double? ttsSpeechRate,
    bool? reviewAudioPrompted,
    bool? reviewAllowListening,
    bool? reviewAllowSpeaking,
    bool? reviewIncludeGrammar,
    String? studyFocusMode,
    bool? onboardingCompleted,
    String? learningGoal,
  }) {
    return UserPreferences(
      dailyGoal: dailyGoal ?? this.dailyGoal,
      preferredCefr: preferredCefr ?? this.preferredCefr,
      preferredGrammarCefr: preferredGrammarCefr ?? this.preferredGrammarCefr,
      preferredTags: preferredTags ?? this.preferredTags,
      darkTheme: darkTheme ?? (themeMode != null ? themeMode == 'dark' : this.darkTheme),
      themeMode: themeMode ?? this.themeMode,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderMode: reminderMode ?? this.reminderMode,
      reminderFixedTimes: reminderFixedTimes ?? this.reminderFixedTimes,
      reminderIntervalMinutes:
          reminderIntervalMinutes ?? this.reminderIntervalMinutes,
      reminderStartTime: reminderStartTime ?? this.reminderStartTime,
      reminderEndTime: reminderEndTime ?? this.reminderEndTime,
      reminderCronExpression:
          reminderCronExpression ?? this.reminderCronExpression,
      reminderWeekdays: reminderWeekdays ?? this.reminderWeekdays,
      reminderIncludeIdioms:
          reminderIncludeIdioms ?? this.reminderIncludeIdioms,
      reminderIncludeGrammar:
          reminderIncludeGrammar ?? this.reminderIncludeGrammar,
      reminderSpacedRepetition:
          reminderSpacedRepetition ?? this.reminderSpacedRepetition,
      reminderActiveRecall: reminderActiveRecall ?? this.reminderActiveRecall,
      reminderInlineReply: reminderInlineReply ?? this.reminderInlineReply,
      reminderPauseOnGoalReached:
          reminderPauseOnGoalReached ?? this.reminderPauseOnGoalReached,
      ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
      reviewAudioPrompted: reviewAudioPrompted ?? this.reviewAudioPrompted,
      reviewAllowListening: reviewAllowListening ?? this.reviewAllowListening,
      reviewAllowSpeaking: reviewAllowSpeaking ?? this.reviewAllowSpeaking,
      reviewIncludeGrammar: reviewIncludeGrammar ?? this.reviewIncludeGrammar,
      studyFocusMode: studyFocusMode ?? this.studyFocusMode,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      learningGoal: learningGoal ?? this.learningGoal,
    );
  }

  Map<String, dynamic> toJson() => {
    'dailyGoal': dailyGoal,
    'preferredCefr': preferredCefr,
    'preferredGrammarCefr': preferredGrammarCefr,
    'preferredTags': preferredTags,
    'darkTheme': themeMode == 'dark' || (themeMode == 'system' && darkTheme),
    'themeMode': themeMode,
    'reminderEnabled': reminderEnabled,
    'reminderMode': reminderMode,
    'reminderFixedTimes': reminderFixedTimes,
    'reminderIntervalMinutes': reminderIntervalMinutes,
    'reminderStartTime': reminderStartTime,
    'reminderEndTime': reminderEndTime,
    'reminderCronExpression': reminderCronExpression,
    'reminderWeekdays': reminderWeekdays,
    'reminderIncludeIdioms': reminderIncludeIdioms,
    'reminderIncludeGrammar': reminderIncludeGrammar,
    'reminderSpacedRepetition': reminderSpacedRepetition,
    'reminderActiveRecall': reminderActiveRecall,
    'reminderInlineReply': reminderInlineReply,
    'reminderPauseOnGoalReached': reminderPauseOnGoalReached,
    'ttsSpeechRate': ttsSpeechRate,
    'reviewAudioPrompted': reviewAudioPrompted,
    'reviewAllowListening': reviewAllowListening,
    'reviewAllowSpeaking': reviewAllowSpeaking,
    'reviewIncludeGrammar': reviewIncludeGrammar,
    'studyFocusMode': studyFocusMode,
    'onboardingCompleted': onboardingCompleted,
    'learningGoal': learningGoal,
  };

  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    return UserPreferences(
      dailyGoal: json['dailyGoal'] as int? ?? 10,
      preferredCefr:
          (json['preferredCefr'] as List<dynamic>?)?.cast<String>() ?? const [],
      preferredGrammarCefr:
          (json['preferredGrammarCefr'] as List<dynamic>?)?.cast<String>() ??
          const [],
      preferredTags:
          (json['preferredTags'] as List<dynamic>?)?.cast<String>() ?? const [],
      darkTheme: json['darkTheme'] as bool? ?? false,
      themeMode: switch (json['themeMode'] as String?) {
        'light' => 'light',
        'dark' => 'dark',
        'system' => 'system',
        _ => (json['darkTheme'] as bool? ?? false) ? 'dark' : 'system',
      },
      reminderEnabled: json['reminderEnabled'] as bool? ?? true,
      reminderMode: json['reminderMode'] as String? ?? 'fixed',
      reminderFixedTimes:
          (json['reminderFixedTimes'] as List<dynamic>?)?.cast<String>() ??
          const ['08:00', '20:00'],
      reminderIntervalMinutes: json['reminderIntervalMinutes'] as int? ?? 120,
      reminderStartTime: json['reminderStartTime'] as String? ?? '08:00',
      reminderEndTime: json['reminderEndTime'] as String? ?? '22:00',
      reminderCronExpression:
          json['reminderCronExpression'] as String? ?? '0 8,20 * * *',
      reminderWeekdays:
          (json['reminderWeekdays'] as List<dynamic>?)?.cast<int>() ??
          const [1, 2, 3, 4, 5, 6, 7],
      reminderIncludeIdioms: json['reminderIncludeIdioms'] as bool? ?? true,
      reminderIncludeGrammar: json['reminderIncludeGrammar'] as bool? ?? true,
      reminderSpacedRepetition:
          json['reminderSpacedRepetition'] as bool? ?? true,
      reminderActiveRecall: json['reminderActiveRecall'] as bool? ?? true,
      reminderInlineReply: json['reminderInlineReply'] as bool? ?? true,
      reminderPauseOnGoalReached:
          json['reminderPauseOnGoalReached'] as bool? ?? false,
      ttsSpeechRate:
          ((json['ttsSpeechRate'] as num?)?.toDouble() ?? 0.5).clamp(0.1, 1.0),
      reviewAudioPrompted: json['reviewAudioPrompted'] as bool? ?? false,
      reviewAllowListening: json['reviewAllowListening'] as bool? ?? true,
      reviewAllowSpeaking: json['reviewAllowSpeaking'] as bool? ?? true,
      reviewIncludeGrammar: json['reviewIncludeGrammar'] as bool? ?? true,
      studyFocusMode: StudyFocusMode.fromKey(
        json['studyFocusMode'] as String?,
      ).key,
      // Existing saved configs without this key belong to returning users.
      onboardingCompleted: json['onboardingCompleted'] as bool? ?? true,
      learningGoal: json['learningGoal'] as String? ?? 'communication',
    );
  }
}

class SettingsRepository {
  final AppDatabase db;

  SettingsRepository(this.db);

  static const String _prefKey = 'user_preferences';

  Future<UserPreferences> getPreferences() async {
    final row = await (db.select(
      db.userSettings,
    )..where((s) => s.key.equals(_prefKey))).getSingleOrNull();
    return _decodeRow(row);
  }

  Stream<UserPreferences> watchPreferences() {
    return (db.select(db.userSettings)..where((s) => s.key.equals(_prefKey)))
        .watchSingleOrNull()
        .map(_decodeRow);
  }

  UserPreferences _decodeRow(UserSetting? row) {
    if (row == null) return const UserPreferences();
    try {
      final jsonMap = json.decode(row.valueJson) as Map<String, dynamic>;
      return UserPreferences.fromJson(jsonMap);
    } catch (_) {
      return const UserPreferences();
    }
  }

  Future<void> savePreferences(UserPreferences prefs) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db
        .into(db.userSettings)
        .insertOnConflictUpdate(
          UserSettingsCompanion.insert(
            key: _prefKey,
            valueJson: json.encode(prefs.toJson()),
            updatedAtMs: now,
          ),
        );
  }
}
