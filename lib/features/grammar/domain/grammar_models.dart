class GrammarExample {
  final String en;
  final String vi;

  const GrammarExample({required this.en, required this.vi});

  factory GrammarExample.fromJson(Map<String, dynamic> json) {
    return GrammarExample(
      en: json['en'] as String? ?? '',
      vi: json['vi'] as String? ?? '',
    );
  }
}

class GrammarMistake {
  final String wrong;
  final String right;
  final String explanation;

  const GrammarMistake({
    required this.wrong,
    required this.right,
    required this.explanation,
  });

  factory GrammarMistake.fromJson(Map<String, dynamic> json) {
    return GrammarMistake(
      wrong: json['wrong'] as String? ?? '',
      right: json['right'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
    );
  }
}

enum GrammarExerciseType { wordOrder, fillBlank, errorSpot }

class GrammarExercise {
  final String id;
  final GrammarExerciseType type;
  final String prompt;
  final String explanation;

  // wordOrder
  final List<String> words;
  final String? correctSentence;

  // fillBlank
  final String? sentence;
  final List<String> options;
  final String? correctAnswer;

  // errorSpot
  final List<String> segments;
  final int? errorIndex;
  final String? correction;

  const GrammarExercise({
    required this.id,
    required this.type,
    required this.prompt,
    required this.explanation,
    this.words = const [],
    this.correctSentence,
    this.sentence,
    this.options = const [],
    this.correctAnswer,
    this.segments = const [],
    this.errorIndex,
    this.correction,
  });

  factory GrammarExercise.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? 'fill_blank';
    final type = switch (rawType) {
      'word_order' => GrammarExerciseType.wordOrder,
      'error_spot' => GrammarExerciseType.errorSpot,
      _ => GrammarExerciseType.fillBlank,
    };

    return GrammarExercise(
      id: json['id'] as String? ?? '',
      type: type,
      prompt: json['prompt'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
      words: (json['words'] as List<dynamic>?)?.cast<String>() ?? const [],
      correctSentence: json['correctSentence'] as String?,
      sentence: json['sentence'] as String?,
      options: (json['options'] as List<dynamic>?)?.cast<String>() ?? const [],
      correctAnswer: json['correctAnswer'] as String?,
      segments:
          (json['segments'] as List<dynamic>?)?.cast<String>() ?? const [],
      errorIndex: json['errorIndex'] as int?,
      correction: json['correction'] as String?,
    );
  }

  /// Canonical full English sentence used for TTS after checking answer.
  String? get spokenReference {
    switch (type) {
      case GrammarExerciseType.wordOrder:
        return correctSentence;
      case GrammarExerciseType.fillBlank:
        if (sentence != null && correctAnswer != null) {
          return sentence!.replaceAll('_____', correctAnswer!);
        }
        return null;
      case GrammarExerciseType.errorSpot:
        if (segments.isEmpty || errorIndex == null || correction == null) {
          return null;
        }
        if (errorIndex! < 0 || errorIndex! >= segments.length) return null;
        final fixed = List<String>.from(segments);
        fixed[errorIndex!] = correction!;
        return fixed.join(' ');
    }
  }
}

class GrammarLesson {
  final String id;
  final String cefrLevel;
  final String title;
  final String subtitle;
  final String summary;
  final List<String> formulas;
  final List<String> usages;
  final List<GrammarMistake> commonMistakes;
  final List<GrammarExample> examples;
  final List<GrammarExercise> exercises;

  const GrammarLesson({
    required this.id,
    required this.cefrLevel,
    required this.title,
    required this.subtitle,
    required this.summary,
    required this.formulas,
    required this.usages,
    required this.commonMistakes,
    required this.examples,
    required this.exercises,
  });

  factory GrammarLesson.fromJson(Map<String, dynamic> json) {
    return GrammarLesson(
      id: json['id'] as String,
      cefrLevel: json['cefrLevel'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      formulas:
          (json['formulas'] as List<dynamic>?)?.cast<String>() ?? const [],
      usages: (json['usages'] as List<dynamic>?)?.cast<String>() ?? const [],
      commonMistakes:
          (json['commonMistakes'] as List<dynamic>?)
              ?.map((e) => GrammarMistake.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      examples:
          (json['examples'] as List<dynamic>?)
              ?.map((e) => GrammarExample.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      exercises:
          (json['exercises'] as List<dynamic>?)
              ?.map((e) => GrammarExercise.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

class GrammarLessonProgress {
  final String lessonId;
  final String status; // new | learning | review | mastered
  final int repetitionCount;
  final double intervalDays;
  final double easeFactor;
  final double? fsrsStability;
  final double? fsrsDifficulty;
  final int lapses;
  final int? dueAtMs;
  final int? lastPracticedAtMs;
  final double lastAccuracy;
  final double bestAccuracy;

  const GrammarLessonProgress({
    required this.lessonId,
    required this.status,
    required this.repetitionCount,
    required this.intervalDays,
    required this.easeFactor,
    this.fsrsStability,
    this.fsrsDifficulty,
    required this.lapses,
    this.dueAtMs,
    this.lastPracticedAtMs,
    this.lastAccuracy = 0.0,
    this.bestAccuracy = 0.0,
  });

  bool isDueAt(int nowMs) => dueAtMs != null && dueAtMs! <= nowMs;

  Map<String, dynamic> toJson() => {
    'lessonId': lessonId,
    'status': status,
    'repetitionCount': repetitionCount,
    'intervalDays': intervalDays,
    'easeFactor': easeFactor,
    'fsrsStability': fsrsStability,
    'fsrsDifficulty': fsrsDifficulty,
    'lapses': lapses,
    'dueAtMs': dueAtMs,
    'lastPracticedAtMs': lastPracticedAtMs,
    'lastAccuracy': lastAccuracy,
    'bestAccuracy': bestAccuracy,
  };

  factory GrammarLessonProgress.fromJson(Map<String, dynamic> json) {
    return GrammarLessonProgress(
      lessonId: json['lessonId'] as String,
      status: json['status'] as String? ?? 'new',
      repetitionCount: json['repetitionCount'] as int? ?? 0,
      intervalDays: (json['intervalDays'] as num?)?.toDouble() ?? 0.0,
      easeFactor: (json['easeFactor'] as num?)?.toDouble() ?? 2.5,
      fsrsStability: (json['fsrsStability'] as num?)?.toDouble(),
      fsrsDifficulty: (json['fsrsDifficulty'] as num?)?.toDouble(),
      lapses: json['lapses'] as int? ?? 0,
      dueAtMs: json['dueAtMs'] as int?,
      lastPracticedAtMs: json['lastPracticedAtMs'] as int?,
      lastAccuracy: (json['lastAccuracy'] as num?)?.toDouble() ?? 0.0,
      bestAccuracy: (json['bestAccuracy'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
