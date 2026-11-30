class DialogueLine {
  final String speaker; // 'A' or 'B'
  final String en;
  final String vi;

  const DialogueLine({
    required this.speaker,
    required this.en,
    required this.vi,
  });

  factory DialogueLine.fromJson(Map<String, dynamic> json) {
    return DialogueLine(
      speaker: (json['speaker'] as String? ?? 'A').trim().toUpperCase(),
      en: (json['en'] as String? ?? '').trim(),
      vi: (json['vi'] as String? ?? '').trim(),
    );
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
