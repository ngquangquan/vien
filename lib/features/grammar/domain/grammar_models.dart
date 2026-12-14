class GrammarCategoryInfo {
  final String id;
  final String title;
  final String shortTitle;
  final String description;
  final int order;

  const GrammarCategoryInfo({
    required this.id,
    required this.title,
    required this.shortTitle,
    required this.description,
    required this.order,
  });

  static const List<GrammarCategoryInfo> all = [
    GrammarCategoryInfo(
      id: 'sentence_basics',
      title: 'Chặng 1 · Đặt câu & Nền tảng',
      shortTitle: 'Đặt câu',
      description: 'To be, trật tự câu S-V-O, phủ định, câu hỏi và đại từ',
      order: 1,
    ),
    GrammarCategoryInfo(
      id: 'verb_conjugation',
      title: 'Chặng 2 · Chia động từ',
      shortTitle: 'Chia động từ',
      description: 'Quy tắc -s/-es, -ing, -ed, bất quy tắc V1-V2-V3, hòa hợp S-V',
      order: 2,
    ),
    GrammarCategoryInfo(
      id: 'tenses',
      title: 'Chặng 3 · 12 Thì tiếng Anh',
      shortTitle: '12 Thì',
      description: 'Hiện tại, Quá khứ, Tương lai từ cơ bản đến hoàn thành tiếp diễn',
      order: 3,
    ),
    GrammarCategoryInfo(
      id: 'nouns_modifiers',
      title: 'Chặng 4 · Từ loại & Bổ ngữ',
      shortTitle: 'Từ loại',
      description: 'Mạo từ, giới từ, lượng từ, so sánh và tính từ -ed/-ing',
      order: 4,
    ),
    GrammarCategoryInfo(
      id: 'clauses_structures',
      title: 'Chặng 5 · Câu phức & Bị động',
      shortTitle: 'Câu phức',
      description: 'Bị động, điều kiện, mệnh đề quan hệ, tường thuật, wish',
      order: 5,
    ),
    GrammarCategoryInfo(
      id: 'advanced',
      title: 'Chặng 6 · Ngữ pháp nâng cao',
      shortTitle: 'Nâng cao',
      description: 'Đảo ngữ, câu chẻ, thức giả định, tỉnh lược và rào đón C1',
      order: 6,
    ),
  ];

  static GrammarCategoryInfo byId(String id) {
    for (final cat in all) {
      if (cat.id == id) return cat;
    }
    return all[4];
  }
}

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

class GrammarConjugationRow {
  final String subject;
  final String form;
  final String example;

  const GrammarConjugationRow({
    required this.subject,
    required this.form,
    required this.example,
  });

  factory GrammarConjugationRow.fromJson(Map<String, dynamic> json) {
    return GrammarConjugationRow(
      subject: json['subject'] as String? ?? '',
      form: json['form'] as String? ?? '',
      example: json['example'] as String? ?? '',
    );
  }
}

class GrammarTeachingStep {
  final String title;
  final String body;
  final String? highlight;
  final String? exampleEn;
  final String? exampleVi;
  final String? tip;

  const GrammarTeachingStep({
    required this.title,
    required this.body,
    this.highlight,
    this.exampleEn,
    this.exampleVi,
    this.tip,
  });

  factory GrammarTeachingStep.fromJson(Map<String, dynamic> json) {
    return GrammarTeachingStep(
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      highlight: json['highlight'] as String?,
      exampleEn: json['exampleEn'] as String?,
      exampleVi: json['exampleVi'] as String?,
      tip: json['tip'] as String?,
    );
  }
}

enum GrammarExerciseType { wordOrder, fillBlank, errorSpot, conjugation }

class GrammarExercise {
  final String id;
  final GrammarExerciseType type;
  final String prompt;
  final String explanation;
  final String? hint;

  // wordOrder
  final List<String> words;
  final String? correctSentence;

  // fillBlank & conjugation
  final String? sentence;
  final List<String> options;
  final String? correctAnswer;

  // conjugation
  final String? baseVerb;
  final List<String> acceptedAnswers;

  // errorSpot
  final List<String> segments;
  final int? errorIndex;
  final String? correction;

  const GrammarExercise({
    required this.id,
    required this.type,
    required this.prompt,
    required this.explanation,
    this.hint,
    this.words = const [],
    this.correctSentence,
    this.sentence,
    this.options = const [],
    this.correctAnswer,
    this.baseVerb,
    this.acceptedAnswers = const [],
    this.segments = const [],
    this.errorIndex,
    this.correction,
  });

  factory GrammarExercise.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? 'fill_blank';
    final type = switch (rawType) {
      'word_order' => GrammarExerciseType.wordOrder,
      'error_spot' => GrammarExerciseType.errorSpot,
      'conjugation' => GrammarExerciseType.conjugation,
      _ => GrammarExerciseType.fillBlank,
    };

    return GrammarExercise(
      id: json['id'] as String? ?? '',
      type: type,
      prompt: json['prompt'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
      hint: json['hint'] as String?,
      words: (json['words'] as List<dynamic>?)?.cast<String>() ?? const [],
      correctSentence: json['correctSentence'] as String?,
      sentence: json['sentence'] as String?,
      options: (json['options'] as List<dynamic>?)?.cast<String>() ?? const [],
      correctAnswer: json['correctAnswer'] as String?,
      baseVerb: json['baseVerb'] as String?,
      acceptedAnswers:
          (json['acceptedAnswers'] as List<dynamic>?)?.cast<String>() ??
          const [],
      segments:
          (json['segments'] as List<dynamic>?)?.cast<String>() ?? const [],
      errorIndex: json['errorIndex'] as int?,
      correction: json['correction'] as String?,
    );
  }

  /// Normalizes typed conjugation answers (case, whitespace, curly apostrophes).
  static String normalizeAnswer(String value) {
    return value
        .trim()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
  }

  /// Evaluates a typed answer for [GrammarExerciseType.conjugation].
  bool isConjugationAnswerCorrect(String input) {
    final normalized = normalizeAnswer(input);
    if (normalized.isEmpty) return false;
    final candidates = <String>{
      if (correctAnswer != null) normalizeAnswer(correctAnswer!),
      for (final alt in acceptedAnswers) normalizeAnswer(alt),
    };
    return candidates.contains(normalized);
  }

  /// Displayable canonical answer for feedback comparison.
  String get canonicalAnswer {
    switch (type) {
      case GrammarExerciseType.wordOrder:
        return correctSentence ?? words.join(' ');
      case GrammarExerciseType.fillBlank:
      case GrammarExerciseType.conjugation:
        return correctAnswer ?? '';
      case GrammarExerciseType.errorSpot:
        final wrongPart =
            (errorIndex != null &&
                errorIndex! >= 0 &&
                errorIndex! < segments.length)
            ? segments[errorIndex!]
            : '';
        if (wrongPart.isNotEmpty && correction != null) {
          return '$wrongPart → $correction';
        }
        return correction ?? wrongPart;
    }
  }

  /// Canonical full English sentence used for TTS after checking answer.
  String? get spokenReference {
    switch (type) {
      case GrammarExerciseType.wordOrder:
        return correctSentence;
      case GrammarExerciseType.fillBlank:
      case GrammarExerciseType.conjugation:
        if (sentence != null && correctAnswer != null) {
          return sentence!.replaceAll(RegExp(r'_{2,}'), correctAnswer!);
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

  /// Returns a tailored Vietnamese learning hint without giving away the entire answer.
  String buildRuleHint(GrammarLesson lesson) {
    if (hint != null && hint!.trim().isNotEmpty) {
      return hint!.trim();
    }
    final signalHint = lesson.signalWords.isNotEmpty
        ? ' Dấu hiệu thường gặp: ${lesson.signalWords.take(4).join(', ')}.'
        : '';
    final formulaHint = lesson.formulas.isNotEmpty
        ? ' Công thức: ${lesson.formulas.first}.'
        : '';

    switch (type) {
      case GrammarExerciseType.wordOrder:
        final ordered = words;
        if (ordered.length >= 2) {
          return 'Bắt đầu câu bằng "${ordered.first}" theo trật tự chuẩn của bài.$formulaHint';
        }
        return 'Xác định Chủ ngữ (S) → Động từ (V) → Tân ngữ/Trạng ngữ.$formulaHint';
      case GrammarExerciseType.fillBlank:
        return 'Chú ý chủ ngữ và dấu hiệu thời gian/ngữ cảnh trong câu.$formulaHint$signalHint';
      case GrammarExerciseType.conjugation:
        final base = baseVerb != null ? ' từ gốc "$baseVerb"' : '';
        return 'Chia động từ$base dựa vào chủ ngữ và cấu trúc bài học.$formulaHint$signalHint';
      case GrammarExerciseType.errorSpot:
        return 'So từng cụm với công thức bài học để phát hiện chỗ chia sai hoặc sai dạng từ.$formulaHint';
    }
  }

  /// Builds a partially masked hint for [GrammarExerciseType.conjugation], e.g. `g _ _ s`.
  String? buildMaskedConjugationHint() {
    final ans = correctAnswer?.trim();
    if (ans == null || ans.isEmpty) return null;
    final parts = ans.split(' ');
    final maskedParts = parts.map((word) {
      if (word.length <= 2) return '${word[0]}_';
      final buf = StringBuffer(word[0]);
      for (var i = 1; i < word.length; i++) {
        final ch = word[i];
        if (ch == "'" || ch == '-') {
          buf.write(ch);
        } else if (i == word.length - 1 && word.length >= 5) {
          buf.write(ch);
        } else {
          buf.write('_');
        }
      }
      return buf.toString();
    });
    return maskedParts.join(' ');
  }
}

class GrammarLesson {
  final String id;
  final int order;
  final String category;
  final String cefrLevel;
  final String title;
  final String subtitle;
  final String summary;
  final List<String> formulas;
  final List<String> signalWords;
  final List<GrammarConjugationRow> conjugationTable;
  final List<String> usages;
  final List<GrammarMistake> commonMistakes;
  final List<GrammarExample> examples;
  final List<GrammarTeachingStep> teachingSteps;
  final List<GrammarExercise> exercises;

  const GrammarLesson({
    required this.id,
    this.order = 0,
    this.category = 'clauses_structures',
    required this.cefrLevel,
    required this.title,
    required this.subtitle,
    required this.summary,
    required this.formulas,
    this.signalWords = const [],
    this.conjugationTable = const [],
    required this.usages,
    required this.commonMistakes,
    required this.examples,
    this.teachingSteps = const [],
    required this.exercises,
  });

  GrammarCategoryInfo get categoryInfo => GrammarCategoryInfo.byId(category);

  /// Interactive step-by-step teaching cards (uses custom JSON steps when present,
  /// otherwise builds a structured 4-step walkthrough from lesson content).
  List<GrammarTeachingStep> get effectiveTeachingSteps {
    if (teachingSteps.isNotEmpty) return teachingSteps;

    final steps = <GrammarTeachingStep>[
      GrammarTeachingStep(
        title: '1. Bản chất & Khi nào dùng?',
        body: summary,
        highlight: signalWords.isNotEmpty
            ? 'Dấu hiệu nhận biết: ${signalWords.join(' · ')}'
            : (usages.isNotEmpty ? usages.first : null),
        exampleEn: examples.isNotEmpty ? examples.first.en : null,
        exampleVi: examples.isNotEmpty ? examples.first.vi : null,
        tip: usages.length > 1 ? usages[1] : null,
      ),
    ];

    if (formulas.isNotEmpty) {
      steps.add(
        GrammarTeachingStep(
          title: '2. Công thức & Cách chia',
          body: usages.isNotEmpty
              ? usages.map((u) => '• $u').join('\n')
              : 'Nắm vững cấu trúc khẳng định, phủ định và nghi vấn dưới đây:',
          highlight: formulas.join('\n'),
          tip: conjugationTable.isNotEmpty
              ? 'Xem bảng chia chi tiết theo từng ngôi ngay bên dưới.'
              : null,
        ),
      );
    }

    if (examples.isNotEmpty) {
      final ex = examples.length > 1 ? examples[1] : examples.first;
      steps.add(
        GrammarTeachingStep(
          title: '3. Phân tích ví dụ thực tế',
          body:
              'Nghe và đọc to câu mẫu để ghi nhớ vị trí của chủ ngữ, động từ và các thành phần bổ nghĩa.',
          exampleEn: ex.en,
          exampleVi: ex.vi,
          highlight: formulas.isNotEmpty ? formulas.first : null,
          tip:
              'Mẹo: Tự thay đổi chủ ngữ (I → She / They) và đọc lại câu mẫu để luyện phản xạ chia động từ.',
        ),
      );
    }

    if (commonMistakes.isNotEmpty) {
      final m = commonMistakes.first;
      steps.add(
        GrammarTeachingStep(
          title: '4. Tránh lỗi sai phổ biến',
          body: m.explanation,
          highlight: '❌ ${m.wrong}\n✅ ${m.right}',
          tip: commonMistakes.length > 1
              ? 'Còn ${commonMistakes.length - 1} lỗi dễ nhầm khác trong bài tổng hợp.'
              : 'Hãy chú ý bẫy này khi làm bài tập củng cố!',
        ),
      );
    }

    return steps;
  }

  factory GrammarLesson.fromJson(Map<String, dynamic> json) {
    return GrammarLesson(
      id: json['id'] as String,
      order: json['order'] as int? ?? 0,
      category: json['category'] as String? ?? 'clauses_structures',
      cefrLevel: json['cefrLevel'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      formulas:
          (json['formulas'] as List<dynamic>?)?.cast<String>() ?? const [],
      signalWords:
          (json['signalWords'] as List<dynamic>?)?.cast<String>() ?? const [],
      conjugationTable:
          (json['conjugationTable'] as List<dynamic>?)
              ?.map(
                (e) =>
                    GrammarConjugationRow.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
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
      teachingSteps:
          (json['teachingSteps'] as List<dynamic>?)
              ?.map(
                (e) => GrammarTeachingStep.fromJson(e as Map<String, dynamic>),
              )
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
  final bool lessonCompleted;
  final List<String> missedExerciseIds;
  final int totalAttempts;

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
    this.lessonCompleted = false,
    this.missedExerciseIds = const [],
    this.totalAttempts = 0,
  });

  bool isDueAt(int nowMs) => dueAtMs != null && dueAtMs! <= nowMs;

  bool get hasMistakes => missedExerciseIds.isNotEmpty;

  bool get needsRemediation =>
      hasMistakes || (lastPracticedAtMs != null && lastAccuracy < 0.75);

  GrammarLessonProgress copyWith({
    String? status,
    int? repetitionCount,
    double? intervalDays,
    double? easeFactor,
    double? fsrsStability,
    double? fsrsDifficulty,
    int? lapses,
    int? dueAtMs,
    int? lastPracticedAtMs,
    double? lastAccuracy,
    double? bestAccuracy,
    bool? lessonCompleted,
    List<String>? missedExerciseIds,
    int? totalAttempts,
  }) {
    return GrammarLessonProgress(
      lessonId: lessonId,
      status: status ?? this.status,
      repetitionCount: repetitionCount ?? this.repetitionCount,
      intervalDays: intervalDays ?? this.intervalDays,
      easeFactor: easeFactor ?? this.easeFactor,
      fsrsStability: fsrsStability ?? this.fsrsStability,
      fsrsDifficulty: fsrsDifficulty ?? this.fsrsDifficulty,
      lapses: lapses ?? this.lapses,
      dueAtMs: dueAtMs ?? this.dueAtMs,
      lastPracticedAtMs: lastPracticedAtMs ?? this.lastPracticedAtMs,
      lastAccuracy: lastAccuracy ?? this.lastAccuracy,
      bestAccuracy: bestAccuracy ?? this.bestAccuracy,
      lessonCompleted: lessonCompleted ?? this.lessonCompleted,
      missedExerciseIds: missedExerciseIds ?? this.missedExerciseIds,
      totalAttempts: totalAttempts ?? this.totalAttempts,
    );
  }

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
    'lessonCompleted': lessonCompleted,
    'missedExerciseIds': missedExerciseIds,
    'totalAttempts': totalAttempts,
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
      lessonCompleted: json['lessonCompleted'] as bool? ?? false,
      missedExerciseIds:
          (json['missedExerciseIds'] as List<dynamic>?)?.cast<String>() ??
          const [],
      totalAttempts: json['totalAttempts'] as int? ?? 0,
    );
  }
}

class GrammarMistakeEntry {
  final GrammarLesson lesson;
  final GrammarExercise exercise;

  const GrammarMistakeEntry({required this.lesson, required this.exercise});
}
