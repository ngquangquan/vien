class ReadingParagraph {
  final String en;
  final String vi;

  const ReadingParagraph({required this.en, required this.vi});

  Map<String, dynamic> toJson() => {'en': en, 'vi': vi};

  factory ReadingParagraph.fromJson(Map<String, dynamic> json) {
    return ReadingParagraph(
      en: json['en'] as String? ?? '',
      vi: json['vi'] as String? ?? '',
    );
  }
}

class ReadingQuestion {
  final String id;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  const ReadingQuestion({
    required this.id,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });

  factory ReadingQuestion.fromJson(Map<String, dynamic> json) {
    return ReadingQuestion(
      id: json['id'] as String? ?? '',
      question: json['question'] as String? ?? '',
      options: (json['options'] as List<dynamic>?)?.cast<String>() ?? const [],
      correctIndex: json['correctIndex'] as int? ?? 0,
      explanation: json['explanation'] as String? ?? '',
    );
  }
}

class ReadingPassage {
  final String id;
  final String cefrLevel;
  final String topic;
  final String title;
  final int estimatedMinutes;
  final List<String> keyWords;
  final List<ReadingParagraph> paragraphs;
  final List<ReadingQuestion> questions;

  const ReadingPassage({
    required this.id,
    required this.cefrLevel,
    required this.topic,
    required this.title,
    required this.estimatedMinutes,
    this.keyWords = const [],
    required this.paragraphs,
    required this.questions,
  });

  factory ReadingPassage.fromJson(Map<String, dynamic> json) {
    return ReadingPassage(
      id: json['id'] as String,
      cefrLevel: json['cefrLevel'] as String? ?? 'B1',
      topic: json['topic'] as String? ?? 'Chung',
      title: json['title'] as String? ?? '',
      estimatedMinutes: json['estimatedMinutes'] as int? ?? 3,
      keyWords:
          (json['keyWords'] as List<dynamic>?)?.cast<String>() ?? const [],
      paragraphs:
          (json['paragraphs'] as List<dynamic>?)
              ?.map(
                (e) => ReadingParagraph.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      questions:
          (json['questions'] as List<dynamic>?)
              ?.map(
                (e) => ReadingQuestion.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );
  }

  bool get isCustom => id.startsWith('custom-');

  Map<String, dynamic> toJson() => {
    'id': id,
    'cefrLevel': cefrLevel,
    'topic': topic,
    'title': title,
    'estimatedMinutes': estimatedMinutes,
    'keyWords': keyWords,
    'paragraphs': [for (final p in paragraphs) p.toJson()],
    'questions': [
      for (final q in questions)
        {
          'id': q.id,
          'question': q.question,
          'options': q.options,
          'correctIndex': q.correctIndex,
          'explanation': q.explanation,
        },
    ],
  };

  String get fullEnglishText => paragraphs.map((p) => p.en).join('\n\n');
}

class ReadingProgress {
  final String passageId;
  final int completedCount;
  final double lastAccuracy;
  final double bestAccuracy;
  final int lastReadAtMs;

  const ReadingProgress({
    required this.passageId,
    required this.completedCount,
    required this.lastAccuracy,
    required this.bestAccuracy,
    required this.lastReadAtMs,
  });

  Map<String, dynamic> toJson() => {
    'passageId': passageId,
    'completedCount': completedCount,
    'lastAccuracy': lastAccuracy,
    'bestAccuracy': bestAccuracy,
    'lastReadAtMs': lastReadAtMs,
  };

  factory ReadingProgress.fromJson(Map<String, dynamic> json) {
    return ReadingProgress(
      passageId: json['passageId'] as String,
      completedCount: json['completedCount'] as int? ?? 0,
      lastAccuracy: (json['lastAccuracy'] as num?)?.toDouble() ?? 0.0,
      bestAccuracy: (json['bestAccuracy'] as num?)?.toDouble() ?? 0.0,
      lastReadAtMs: json['lastReadAtMs'] as int? ?? 0,
    );
  }
}

/// Offline lookup result when tapping a word inside a reading passage.
class WordLookupResult {
  final String headwordId;
  final String primaryStudyItemId;
  final String spelling;
  final String? ipa;
  final String? cefrLevel;
  final String partOfSpeech;
  final String definitionEn;
  final String? meaningVi;
  final String status; // new | learning | review | mastered
  final bool inWorkingSet;
  final bool isLeech;

  const WordLookupResult({
    required this.headwordId,
    required this.primaryStudyItemId,
    required this.spelling,
    this.ipa,
    this.cefrLevel,
    required this.partOfSpeech,
    required this.definitionEn,
    this.meaningVi,
    required this.status,
    required this.inWorkingSet,
    required this.isLeech,
  });
}

/// Highlight category for a word token inside a reading passage.
enum ReadingWordHighlight { none, learning, leech, mastered }

/// Offline vocabulary coverage breakdown for a [ReadingPassage].
class PassageVocabCoverage {
  final int totalDictionaryWords;
  final int masteredCount;
  final int learningCount;
  final int newCount;
  final List<WordLookupResult> topNewWords;

  const PassageVocabCoverage({
    required this.totalDictionaryWords,
    required this.masteredCount,
    required this.learningCount,
    required this.newCount,
    required this.topNewWords,
  });

  int get knownOrLearningCount => masteredCount + learningCount;

  double get knownRatio => totalDictionaryWords <= 0
      ? 1.0
      : (knownOrLearningCount / totalDictionaryWords).clamp(0.0, 1.0);
}
