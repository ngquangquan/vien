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

/// Curated mixed-topic drill pack contrasting commonly confused grammar rules
/// without revealing the lesson title before answering.
class GrammarContrastivePack {
  final String id;
  final String title;
  final String subtitle;
  final String cefrLabel;
  final List<String> lessonIds;
  final String focusTip;

  const GrammarContrastivePack({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.cefrLabel,
    required this.lessonIds,
    required this.focusTip,
  });

  static const List<GrammarContrastivePack> defaults = [
    GrammarContrastivePack(
      id: 'mix-a1-present',
      title: 'Hiện tại đơn vs Hiện tại tiếp diễn',
      subtitle: 'Phân biệt thói quen lặp lại với hành động đang diễn ra',
      cefrLabel: 'A1',
      lessonIds: ['gram-a1-present-simple', 'gram-a1-present-continuous'],
      focusTip:
          'Tìm dấu hiệu thói quen (every day, usually) so với hành động ngay lúc nói (now, Look!, at the moment).',
    ),
    GrammarContrastivePack(
      id: 'mix-a1-be-vs-verb',
      title: 'To be vs Động từ thường & Chia đuôi',
      subtitle: 'Không bao giờ viết nhầm "She is work" hay quên chia -s/-es',
      cefrLabel: 'A1',
      lessonIds: [
        'gram-a1-be-sentence-basics',
        'gram-a1-verb-conjugation-rules',
        'gram-a1-present-simple',
      ],
      focusTip:
          'Có tính từ/nghề nghiệp → dùng To be; có động từ hành động → chia trực tiếp, không kèm am/is/are.',
    ),
    GrammarContrastivePack(
      id: 'mix-a2-past',
      title: 'Quá khứ đơn vs Quá khứ tiếp diễn',
      subtitle: 'Hành động đang diễn ra bị hành động khác cắt ngang',
      cefrLabel: 'A2',
      lessonIds: ['gram-a2-past-simple', 'gram-a2-past-continuous'],
      focusTip:
          'Hành động nền đang diễn ra dùng was/were + V-ing (While...); hành động cắt ngang hoặc xong hẳn dùng V2/-ed.',
    ),
    GrammarContrastivePack(
      id: 'mix-a2-future',
      title: 'Tương lai: Will vs Be going to vs HT tiếp diễn',
      subtitle: 'Phân biệt quyết định tức thì, dự định sẵn và lịch cố định',
      cefrLabel: 'A2',
      lessonIds: ['gram-a2-future', 'gram-a1-present-continuous'],
      focusTip:
          'Quyết định/lời hứa ngay lúc nói → will; đã lên kế hoạch trước hoặc có dấu hiệu rõ → be going to.',
    ),
    GrammarContrastivePack(
      id: 'mix-b1-past-vs-pp',
      title: 'Quá khứ đơn vs Hiện tại hoàn thành',
      subtitle: 'Cặp thì dễ nhầm nhất của người học tiếng Anh',
      cefrLabel: 'B1',
      lessonIds: [
        'gram-a2-past-simple',
        'gram-b1-present-perfect',
        'gram-b1-present-perfect-continuous',
      ],
      focusTip:
          'Có mốc quá khứ đã khép lại (yesterday, ago, in 2020) → QKĐ; nối tới hiện tại (since, for, yet, already) → HTHT.',
    ),
    GrammarContrastivePack(
      id: 'mix-b1-verbs-passive',
      title: 'V-ing vs to-V, Used to & Bị động',
      subtitle: 'Luyện phản xạ chọn đúng dạng động từ trong câu phức',
      cefrLabel: 'B1',
      lessonIds: [
        'gram-b1-gerund-infinitive',
        'gram-b1-used-to',
        'gram-b1-passive-voice',
      ],
      focusTip:
          'Xác định chủ ngữ tự thực hiện hành động (chủ động) hay bị tác động (be + V3), và chú ý động từ đi trước.',
    ),
    GrammarContrastivePack(
      id: 'mix-b2-all-past',
      title: 'Tổng hợp 4 thì Quá khứ (QKĐ · QKTD · QKHT · QKHTTD)',
      subtitle: 'Xác định thứ tự trước – sau và thời lượng trong quá khứ',
      cefrLabel: 'B2',
      lessonIds: [
        'gram-a2-past-simple',
        'gram-a2-past-continuous',
        'gram-b2-past-perfect',
        'gram-b2-past-perfect-continuous',
      ],
      focusTip:
          'Xảy ra TRƯỚC một mốc quá khứ khác → had + V3 (kết quả) hoặc had been + V-ing (nhấn mạnh thời lượng).',
    ),
    GrammarContrastivePack(
      id: 'mix-b2-conditionals',
      title: 'Câu điều kiện Loại 1, 2, 3, Hỗn hợp & Wish',
      subtitle: 'Phân biệt tình huống có thật, giả định hiện tại và tiếc nuối quá khứ',
      cefrLabel: 'B1–B2',
      lessonIds: [
        'gram-b1-conditionals-1-2',
        'gram-b2-conditionals-3-mixed',
        'gram-b2-wish-if-only',
      ],
      focusTip:
          'Loại 1: có thể xảy ra (HTĐ → will); Loại 2: trái hiện tại (QKĐ → would); Loại 3: trái quá khứ (had V3 → would have V3).',
    ),
    GrammarContrastivePack(
      id: 'mix-c1-emphasis-inversion',
      title: 'Nhấn mạnh C1: Đảo ngữ · Fronting · Câu chẻ',
      subtitle: 'Phân biệt đảo trợ động từ, đảo So/Such và cấu trúc It is...that / What...is',
      cefrLabel: 'C1',
      lessonIds: [
        'gram-c1-inversion',
        'gram-c1-fronting-emphasis',
        'gram-c1-cleft-sentences',
      ],
      focusTip:
          'Trạng ngữ phủ định (Not only, Rarely) & So/Such đầu câu → đảo trợ động từ/To be lên trước S; câu chẻ dùng It is/was...that hoặc What...is.',
    ),
    GrammarContrastivePack(
      id: 'mix-c1-hypothetical-clauses',
      title: 'Giả định & Mệnh đề C1: Subjunctive · Unreal Past · Nhượng bộ',
      subtitle: 'Phân biệt động từ nguyên mẫu giả định với quá khứ giả định và đảo tính từ',
      cefrLabel: 'C1',
      lessonIds: [
        'gram-c1-subjunctive',
        'gram-c1-unreal-past',
        'gram-c1-concessive-clauses',
      ],
      focusTip:
          'Sau insist/recommend/vital that → V-inf (Subjunctive); sau It is high time / would rather + S2 / as if → V2/ed (Unreal Past).',
    ),
  ];
}

/// A color-coded syntactic chunk inside an example sentence.
class GrammarBreakdownToken {
  final String text;

  /// One of: `S`, `aux`, `V`, `O`, `signal`, `other`.
  final String role;

  const GrammarBreakdownToken({required this.text, required this.role});

  factory GrammarBreakdownToken.fromJson(Map<String, dynamic> json) {
    return GrammarBreakdownToken(
      text: json['text'] as String? ?? '',
      role: json['role'] as String? ?? 'other',
    );
  }
}

class GrammarExample {
  final String en;
  final String vi;
  final List<GrammarBreakdownToken> breakdown;

  const GrammarExample({
    required this.en,
    required this.vi,
    this.breakdown = const [],
  });

  factory GrammarExample.fromJson(Map<String, dynamic> json) {
    return GrammarExample(
      en: json['en'] as String? ?? '',
      vi: json['vi'] as String? ?? '',
      breakdown:
          (json['breakdown'] as List<dynamic>?)
              ?.map(
                (e) =>
                    GrammarBreakdownToken.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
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

enum GrammarExerciseType {
  wordOrder,
  fillBlank,
  errorSpot,
  conjugation,
  sentenceTransform,
  viToEn,
}

class GrammarExercise {
  final String id;
  final GrammarExerciseType type;
  final String prompt;
  final String explanation;
  final String? hint;

  // wordOrder, sentenceTransform & viToEn
  final List<String> words;
  final String? correctSentence;
  final String? sourceSentence;
  final List<String> keywords;

  // fillBlank & conjugation
  final String? sentence;
  final List<String> options;
  final String? correctAnswer;

  // conjugation, sentenceTransform & viToEn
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
    this.sourceSentence,
    this.keywords = const [],
    this.sentence,
    this.options = const [],
    this.correctAnswer,
    this.baseVerb,
    this.acceptedAnswers = const [],
    this.segments = const [],
    this.errorIndex,
    this.correction,
  });

  bool get isDeepProduction =>
      type == GrammarExerciseType.sentenceTransform ||
      type == GrammarExerciseType.viToEn;

  factory GrammarExercise.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? 'fill_blank';
    final type = switch (rawType) {
      'word_order' => GrammarExerciseType.wordOrder,
      'error_spot' => GrammarExerciseType.errorSpot,
      'conjugation' => GrammarExerciseType.conjugation,
      'sentence_transform' => GrammarExerciseType.sentenceTransform,
      'vi_to_en' => GrammarExerciseType.viToEn,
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
      sourceSentence: json['sourceSentence'] as String?,
      keywords:
          (json['keywords'] as List<dynamic>?)?.cast<String>() ?? const [],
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

  static const Map<String, String> _contractionExpansions = {
    "don't": 'do not',
    "doesn't": 'does not',
    "didn't": 'did not',
    "isn't": 'is not',
    "aren't": 'are not',
    "wasn't": 'was not',
    "weren't": 'were not',
    "haven't": 'have not',
    "hasn't": 'has not',
    "hadn't": 'had not',
    "won't": 'will not',
    "can't": 'can not',
    'cannot': 'can not',
    "couldn't": 'could not',
    "shouldn't": 'should not',
    "wouldn't": 'would not',
    "mustn't": 'must not',
    "i'm": 'i am',
    "you're": 'you are',
    "we're": 'we are',
    "they're": 'they are',
    "i've": 'i have',
    "you've": 'you have',
    "we've": 'we have',
    "they've": 'they have',
    "i'll": 'i will',
    "you'll": 'you will',
    "he'll": 'he will',
    "she'll": 'she will',
    "it'll": 'it will',
    "we'll": 'we will',
    "they'll": 'they will',
    "that's": 'that is',
    "there's": 'there is',
    "it's": 'it is',
  };

  /// Normalizes full English sentences for `sentenceTransform` and `viToEn`
  /// grading: case-insensitive, punctuation-tolerant, and contraction-equivalent.
  static String normalizeSentence(String value) {
    var s = normalizeAnswer(value);
    s = s.replaceAll(RegExp(r'[.,!?;:"]+'), ' ');
    final tokens = s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).map((t) {
      return _contractionExpansions[t] ?? t;
    });
    return tokens.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Evaluates a typed answer for [GrammarExerciseType.conjugation].
  bool isConjugationAnswerCorrect(String input) {
    final normalized = normalizeAnswer(input);
    final expanded = normalizeSentence(input);
    if (normalized.isEmpty) return false;
    final candidates = <String>{
      if (correctAnswer != null) normalizeAnswer(correctAnswer!),
      for (final alt in acceptedAnswers) normalizeAnswer(alt),
    };
    if (candidates.contains(normalized)) return true;
    final expandedCandidates = <String>{
      if (correctAnswer != null) normalizeSentence(correctAnswer!),
      for (final alt in acceptedAnswers) normalizeSentence(alt),
    };
    return expandedCandidates.contains(expanded);
  }

  /// Evaluates a full typed English sentence for [GrammarExerciseType.sentenceTransform]
  /// and [GrammarExerciseType.viToEn].
  bool isSentenceAnswerCorrect(String input) {
    final normalized = normalizeSentence(input);
    if (normalized.isEmpty) return false;
    final candidates = <String>{
      if (correctSentence != null) normalizeSentence(correctSentence!),
      for (final alt in acceptedAnswers) normalizeSentence(alt),
    };
    return candidates.contains(normalized);
  }

  /// Displayable canonical answer for feedback comparison.
  String get canonicalAnswer {
    switch (type) {
      case GrammarExerciseType.wordOrder:
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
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
      case GrammarExerciseType.sentenceTransform:
      case GrammarExerciseType.viToEn:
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
      case GrammarExerciseType.sentenceTransform:
        return 'Giữ nguyên ý nghĩa gốc nhưng đổi cấu trúc đúng công thức.$formulaHint';
      case GrammarExerciseType.viToEn:
        final kw = keywords.isNotEmpty
            ? ' Từ gợi ý: ${keywords.join(' / ')}.'
            : '';
        return 'Xác định thì & trật tự S-V-O trước khi viết.$kw$formulaHint';
    }
  }

  /// Builds a starter skeleton (first 2–3 words + `...`) for Level 2 hints on
  /// `sentenceTransform` and `viToEn` exercises.
  String? buildSentenceStarterHint() {
    final target = correctSentence?.trim();
    if (target == null || target.isEmpty) return null;
    final parts = target.split(RegExp(r'\s+'));
    if (parts.length <= 2) return '${parts.first} ...';
    final takeCount = parts.length >= 6 ? 3 : 2;
    return '${parts.take(takeCount).join(' ')} ...';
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
  final String? timelineKey;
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
    this.timelineKey,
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

  bool get hasDeepExercises => exercises.any((e) => e.isDeepProduction);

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
      timelineKey: json['timelineKey'] as String?,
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
  final bool completedDeepDrills;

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
    this.completedDeepDrills = false,
  });

  bool isDueAt(int nowMs) => dueAtMs != null && dueAtMs! <= nowMs;

  bool get hasMistakes => missedExerciseIds.isNotEmpty;

  bool get needsRemediation =>
      hasMistakes || (lastPracticedAtMs != null && lastAccuracy < 0.75);

  /// 3-tier mastery rating (0–3 stars):
  /// - 1⭐: Completed theory or passed basic drill (>= 60%)
  /// - 2⭐: Solid accuracy (>= 80%) with zero uncleared mistakes
  /// - 3⭐: Deep mastery (>= 90% & completed sentence-transform / Vi→En drills, or FSRS mastered)
  int get masteryStars {
    if (!lessonCompleted && lastPracticedAtMs == null) return 0;
    if (!hasMistakes &&
        ((bestAccuracy >= 0.9 && completedDeepDrills) ||
            status == 'mastered')) {
      return 3;
    }
    if (!hasMistakes && bestAccuracy >= 0.8) {
      return 2;
    }
    if (lessonCompleted || bestAccuracy >= 0.6) {
      return 1;
    }
    return 0;
  }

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
    bool? completedDeepDrills,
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
      completedDeepDrills: completedDeepDrills ?? this.completedDeepDrills,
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
    'completedDeepDrills': completedDeepDrills,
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
      completedDeepDrills: json['completedDeepDrills'] as bool? ?? false,
    );
  }
}

class GrammarMistakeEntry {
  final GrammarLesson lesson;
  final GrammarExercise exercise;

  const GrammarMistakeEntry({required this.lesson, required this.exercise});
}

/// Aggregated mastery progress across one of the 6 grammar tracks.
class GrammarCategoryStats {
  final GrammarCategoryInfo category;
  final int totalLessons;
  final int startedLessons;
  final int earnedStars;
  final int maxStars;
  final int mistakeCount;
  final GrammarLesson? weakestLesson;

  const GrammarCategoryStats({
    required this.category,
    required this.totalLessons,
    required this.startedLessons,
    required this.earnedStars,
    required this.maxStars,
    required this.mistakeCount,
    this.weakestLesson,
  });

  double get masteryRatio => maxStars <= 0 ? 0.0 : earnedStars / maxStars;
}

class GrammarPassageBlank {
  final int index; // 1-based matching `___1___`
  final List<String> options;
  final String correctAnswer;
  final String explanation;
  final String grammarFocus;

  const GrammarPassageBlank({
    required this.index,
    required this.options,
    required this.correctAnswer,
    required this.explanation,
    required this.grammarFocus,
  });

  factory GrammarPassageBlank.fromJson(Map<String, dynamic> json) {
    return GrammarPassageBlank(
      index: json['index'] as int? ?? 1,
      options: (json['options'] as List<dynamic>?)?.cast<String>() ?? const [],
      correctAnswer: json['correctAnswer'] as String? ?? '',
      explanation: json['explanation'] as String? ?? '',
      grammarFocus: json['grammarFocus'] as String? ?? '',
    );
  }
}

/// Connected mini-story or dialogue with 4–6 sequential grammar blanks
/// (Context Cloze Passage) testing multi-tense/structure coordination.
class GrammarPassage {
  final String id;
  final String cefrLevel;
  final String title;
  final String subtitle;
  final String text; // contains ___1___, ___2___, ...
  final String translationVi;
  final List<GrammarPassageBlank> blanks;

  const GrammarPassage({
    required this.id,
    required this.cefrLevel,
    required this.title,
    required this.subtitle,
    required this.text,
    required this.translationVi,
    required this.blanks,
  });

  String get completedEnglishText {
    var out = text;
    for (final b in blanks) {
      out = out.replaceAll('___${b.index}___', b.correctAnswer);
    }
    return out;
  }

  factory GrammarPassage.fromJson(Map<String, dynamic> json) {
    return GrammarPassage(
      id: json['id'] as String,
      cefrLevel: json['cefrLevel'] as String? ?? 'A1',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      text: json['text'] as String? ?? '',
      translationVi: json['translationVi'] as String? ?? '',
      blanks:
          (json['blanks'] as List<dynamic>?)
              ?.map(
                (e) => GrammarPassageBlank.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );
  }
}
