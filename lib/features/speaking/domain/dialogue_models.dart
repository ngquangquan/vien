class DialogueLine {
  final String speaker; // 'A' or 'B'
  final String en;
  final String vi;
  final List<String> alternatives;
  final List<String> keywords;

  const DialogueLine({
    required this.speaker,
    required this.en,
    required this.vi,
    this.alternatives = const [],
    this.keywords = const [],
  });

  factory DialogueLine.fromJson(Map<String, dynamic> json) {
    return DialogueLine(
      speaker: (json['speaker'] as String? ?? 'A').trim().toUpperCase(),
      en: (json['en'] as String? ?? '').trim(),
      vi: (json['vi'] as String? ?? '').trim(),
      alternatives:
          (json['alternatives'] as List<dynamic>?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      keywords:
          (json['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
    );
  }
}

/// Curated real-life communication categories that consolidate granular raw
/// dialogue topics into 7 clean, browsable filters.
class DialogueTopicCategories {
  static const String dailyLife = 'Đời sống & Giao tiếp';
  static const String foodShopping = 'Ăn uống & Mua sắm';
  static const String travel = 'Du lịch & Di chuyển';
  static const String work = 'Công việc & Phỏng vấn';
  static const String business = 'Kinh doanh & Đàm phán';
  static const String health = 'Sức khỏe';
  static const String techEducation = 'Công nghệ & Học thuật';

  static const List<String> all = [
    dailyLife,
    foodShopping,
    travel,
    work,
    business,
    health,
    techEducation,
  ];

  static String normalize(String rawTopic) {
    final t = rawTopic.trim().toLowerCase();
    if (t.contains('sức khỏe')) return health;
    if (t.contains('du lịch') || t.contains('giao thông')) return travel;
    if (t.contains('ăn uống') ||
        t.contains('ẩm thực') ||
        t.contains('mua sắm') ||
        t.contains('dịch vụ') ||
        t.contains('tài chính')) {
      return foodShopping;
    }
    if (t.contains('kinh doanh') || t.contains('thương lượng')) {
      return business;
    }
    if (t.contains('công việc') ||
        t.contains('phỏng vấn') ||
        t.contains('thuyết trình') ||
        t.contains('lãnh đạo')) {
      return work;
    }
    if (t.contains('công nghệ') ||
        t.contains('kỹ thuật') ||
        t.contains('giáo dục')) {
      return techEducation;
    }
    return dailyLife;
  }
}

class SpeakingDialogue {
  final String id;
  final String cefrLevel;
  final String topic;
  final String title;
  final String titleVi;
  final String roleA;
  final String roleB;
  final List<String> keyExpressions;
  final List<DialogueLine> lines;

  const SpeakingDialogue({
    required this.id,
    required this.cefrLevel,
    required this.topic,
    required this.title,
    required this.titleVi,
    required this.roleA,
    required this.roleB,
    required this.keyExpressions,
    required this.lines,
  });

  String get topicCategory => DialogueTopicCategories.normalize(topic);

  factory SpeakingDialogue.fromJson(Map<String, dynamic> json) {
    return SpeakingDialogue(
      id: json['id'] as String,
      cefrLevel: (json['cefrLevel'] as String? ?? 'A1').trim().toUpperCase(),
      topic: json['topic'] as String? ?? '',
      title: json['title'] as String? ?? '',
      titleVi: json['titleVi'] as String? ?? '',
      roleA: json['roleA'] as String? ?? 'A',
      roleB: json['roleB'] as String? ?? 'B',
      keyExpressions:
          (json['keyExpressions'] as List<dynamic>?)?.cast<String>() ??
          const [],
      lines:
          (json['lines'] as List<dynamic>?)
              ?.map((e) => DialogueLine.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}
