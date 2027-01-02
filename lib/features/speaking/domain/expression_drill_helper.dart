import 'dialogue_models.dart';

class ExpressionContextInfo {
  final String expression;
  final DialogueLine? matchedLine;
  final bool isFrame;
  final String framePrefix;
  final List<String> substitutionSlots;

  const ExpressionContextInfo({
    required this.expression,
    this.matchedLine,
    this.isFrame = false,
    this.framePrefix = '',
    this.substitutionSlots = const [],
  });

  List<String> get sampleSentences {
    if (!isFrame || substitutionSlots.isEmpty) return const [];
    final prefix = framePrefix.trim();
    return [
      for (final slot in substitutionSlots)
        prefix.endsWith('?')
            ? '${prefix.substring(0, prefix.length - 1)} $slot?'
            : '$prefix $slot',
    ];
  }
}

/// Inspects a dialogue's `keyExpression` offline to locate its context line
/// and build substitution-drill slots for customizable sentence frames.
ExpressionContextInfo inspectDialogueExpression(
  String expression,
  SpeakingDialogue dialogue,
) {
  final clean = expression.trim();
  final hasEllipsis = clean.contains('...') || clean.contains('…');
  final coreStem = clean
      .replaceAll('...', '')
      .replaceAll('…', '')
      .replaceAll(RegExp(r'[?!.,]+$'), '')
      .trim();

  // Locate the best matching line in the dialogue for real context.
  DialogueLine? matchedLine;
  final lowerStem = coreStem.toLowerCase();
  if (lowerStem.isNotEmpty) {
    for (final line in dialogue.lines) {
      if (line.en.toLowerCase().contains(lowerStem)) {
        matchedLine = line;
        break;
      }
    }
    if (matchedLine == null) {
      final stemWords = lowerStem
          .split(RegExp(r'\s+'))
          .where((w) => w.length > 2)
          .toList();
      if (stemWords.isNotEmpty) {
        var bestOverlap = 0;
        for (final line in dialogue.lines) {
          final lowerLine = line.en.toLowerCase();
          final overlap = stemWords.where(lowerLine.contains).length;
          if (overlap > bestOverlap) {
            bestOverlap = overlap;
            matchedLine = line;
          }
        }
      }
    }
  }

  final slots = _suggestSlotsForFrame(clean, coreStem, dialogue.topicCategory);
  return ExpressionContextInfo(
    expression: clean,
    matchedLine: matchedLine,
    isFrame: hasEllipsis || slots.isNotEmpty,
    framePrefix: coreStem,
    substitutionSlots: slots,
  );
}

List<String> _suggestSlotsForFrame(
  String raw,
  String stem,
  String topicCategory,
) {
  final lower = stem.toLowerCase();
  if (lower.startsWith('can i have') ||
      lower.startsWith('could i have') ||
      lower.startsWith('i\'d like') ||
      lower.startsWith('i would like')) {
    return const [
      'a cup of green tea, please?',
      'the menu, please?',
      'the bill, please?',
    ];
  }
  if (lower.startsWith('i work as')) {
    return const [
      'a software engineer.',
      'a teacher at a local school.',
      'a project manager.',
    ];
  }
  if (lower.startsWith('turn left at') || lower.startsWith('turn right at')) {
    return const [
      'the next corner.',
      'the traffic light.',
      'the post office.',
    ];
  }
  if (lower.startsWith('do you have')) {
    return const [
      'this in a smaller size?',
      'any vegetarian options?',
      'a table for two?',
    ];
  }
  if (lower.startsWith('how much is') || lower.startsWith('how much does')) {
    return const ['a round-trip ticket?', 'this shirt?', 'it per night?'];
  }
  if (lower.startsWith('how long does')) {
    return const [
      'it take to get there?',
      'the meeting usually last?',
      'delivery take?',
    ];
  }
  if (lower.startsWith('could you') || lower.startsWith('would you mind')) {
    return const [
      'say that again slowly?',
      'send me the details by email?',
      'help me with this?',
    ];
  }
  if (lower.startsWith('i\'m looking for') ||
      lower.startsWith('i am looking for')) {
    return const [
      'a quiet café nearby.',
      'a birthday gift for my friend.',
      'the departure gate.',
    ];
  }
  if (lower.startsWith('what do you think') ||
      lower.startsWith('in my opinion') ||
      lower.startsWith('from my perspective')) {
    return const [
      'this plan is practical.',
      'we should start earlier.',
      'we need more feedback first.',
    ];
  }
  if (raw.contains('...') || raw.contains('…')) {
    switch (topicCategory) {
      case DialogueTopicCategories.foodShopping:
        return const ['this one, please.', 'a medium size.', 'the receipt.'];
      case DialogueTopicCategories.travel:
        return const ['the airport.', 'the train station.', 'my hotel.'];
      case DialogueTopicCategories.work:
      case DialogueTopicCategories.business:
        return const [
          'the next deadline.',
          'our team proposal.',
          'the schedule tomorrow.',
        ];
      case DialogueTopicCategories.health:
        return const [
          'a mild headache.',
          'an appointment tomorrow.',
          'some rest.',
        ];
      default:
        return const ['this weekend.', 'a little bit more.', 'right away.'];
    }
  }
  return const [];
}
