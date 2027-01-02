import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../features/grammar/data/grammar_repository.dart';
import '../../features/grammar/domain/grammar_models.dart';
import '../../features/review/data/review_repository.dart';
import '../../features/review/domain/cloze_helper.dart';
import '../../features/review/domain/fsrs_scheduler.dart';
import '../../features/review/domain/learning_session_engine.dart';
import '../../features/speaking/domain/pronunciation_drills.dart';
import '../database/app_database.dart';
import 'cron_parser.dart';

/// 3-option multiple choice quiz attached directly to a notification so the
/// learner must pick the right answer instead of self-rating.
class NotificationQuizOptions {
  final List<String> options;
  final int correctIndex;

  const NotificationQuizOptions({
    required this.options,
    required this.correctIndex,
  });

  /// Concise label that fits cleanly on an Android notification action button.
  static String formatButtonLabel(int index, String text) {
    final letter = String.fromCharCode(65 + index);
    // Use the first short clause (before ';', '(' or ',') so button text stays crisp.
    final firstClause = text
        .trim()
        .split(RegExp(r'[;(]'))
        .first
        .trim()
        .replaceAll(RegExp(r'[.,]+$'), '');
    final clean = firstClause.isNotEmpty ? firstClause : text.trim();
    if (clean.length <= 16) return '$letter. $clean';
    return '$letter. ${clean.substring(0, 15).trimRight()}…';
  }
}

/// Builds 3 distinct choices (1 correct + 2 distractors) for a notification.
NotificationQuizOptions? buildNotificationQuizOptions({
  required NotificationVocabulary item,
  required NotificationCardStyle style,
  required List<DistractorEntry> distractors,
  Random? random,
}) {
  if (style == NotificationCardStyle.intro) return null;
  final rng = random ?? Random();
  final askWord =
      style == NotificationCardStyle.cloze ||
      style == NotificationCardStyle.reverseRecall;
  final correct = askWord ? item.spelling.trim() : item.meaning.trim();
  if (correct.isEmpty) return null;

  final targetSpelling = item.spelling.trim().toLowerCase();
  final pool = distractors.where((d) {
    if (item.studyItemId != null && d.id == item.studyItemId) return false;
    if (d.title.trim().toLowerCase() == targetSpelling) return false;
    if (!askWord && (d.meaningVi?.trim().isEmpty ?? true)) return false;
    return true;
  }).toList()..shuffle(rng);

  // Prefer matching phrase vs single-word (for cloze) and same CEFR level
  // so the right choice doesn't stand out by length or difficulty.
  pool.sort((a, b) {
    if (askWord) {
      final aPhraseMatch = (a.title.trim().contains(' ') == item.isPhrase)
          ? 0
          : 1;
      final bPhraseMatch = (b.title.trim().contains(' ') == item.isPhrase)
          ? 0
          : 1;
      final pCmp = aPhraseMatch.compareTo(bPhraseMatch);
      if (pCmp != 0) return pCmp;
    }
    final aSame = (item.cefrLevel != null && a.cefrLevel == item.cefrLevel)
        ? 0
        : 1;
    final bSame = (item.cefrLevel != null && b.cefrLevel == item.cefrLevel)
        ? 0
        : 1;
    return aSame.compareTo(bSame);
  });

  final seenTexts = <String>{correct.toLowerCase()};
  final wrong = <String>[];
  for (final d in pool) {
    if (wrong.length >= 2) break;
    final candidateText = askWord
        ? d.title.trim()
        : (d.meaningVi?.trim().isNotEmpty == true
              ? d.meaningVi!.trim()
              : d.definitionEn.trim());
    if (candidateText.isEmpty) continue;
    if (!seenTexts.add(candidateText.toLowerCase())) continue;
    wrong.add(candidateText);
  }
  if (wrong.length < 2) return null;

  final options = [correct, ...wrong]..shuffle(rng);
  return NotificationQuizOptions(
    options: options,
    correctIndex: options.indexOf(correct),
  );
}

/// How a vocabulary notification prompts the learner.
enum NotificationCardStyle {
  /// First exposure: shows word, IPA, meaning, example, and mnemonic.
  intro,

  /// Active recall: shows word/IPA and asks the learner to recall its meaning.
  recallMeaning,

  /// Reverse active recall: shows Vietnamese meaning and asks for the English word.
  reverseRecall,

  /// Active recall in context: masks the word inside an example sentence.
  cloze,

  /// Random confirmation of an already mastered word.
  spotCheck,
}

/// Builds 3 distinct A/B/C choices for a fill-blank or error-spot grammar exercise.
NotificationQuizOptions? buildGrammarNotificationQuizOptions(
  GrammarExercise exercise, {
  Random? random,
}) {
  final rng = random ?? Random();
  if (exercise.type == GrammarExerciseType.fillBlank) {
    final correct = exercise.correctAnswer?.trim() ?? '';
    if (correct.isEmpty) return null;
    final wrong =
        exercise.options
            .map((o) => o.trim())
            .where((o) => o.isNotEmpty && o != correct)
            .toSet()
            .toList()
          ..shuffle(rng);
    if (wrong.length < 2) return null;
    final options = [correct, wrong[0], wrong[1]]..shuffle(rng);
    return NotificationQuizOptions(
      options: options,
      correctIndex: options.indexOf(correct),
    );
  }

  if (exercise.type == GrammarExerciseType.errorSpot) {
    final errIdx = exercise.errorIndex;
    if (errIdx == null ||
        errIdx < 0 ||
        errIdx >= exercise.segments.length ||
        exercise.segments.length < 3) {
      return null;
    }
    final wrongSeg = exercise.segments[errIdx].trim();
    if (wrongSeg.isEmpty) return null;
    final otherSegs = <String>[];
    for (var i = 0; i < exercise.segments.length; i++) {
      if (i == errIdx) continue;
      final seg = exercise.segments[i].trim();
      if (seg.isNotEmpty && seg != wrongSeg && !otherSegs.contains(seg)) {
        otherSegs.add(seg);
      }
    }
    otherSegs.shuffle(rng);
    if (otherSegs.length < 2) return null;
    final options = [wrongSeg, otherSegs[0], otherSegs[1]]..shuffle(rng);
    return NotificationQuizOptions(
      options: options,
      correctIndex: options.indexOf(wrongSeg),
    );
  }

  return null;
}

/// Grammar notification card: either a quick teaching tip (formula + signal
/// words + example) or an interactive 3-option A/B/C grammar quiz (supports
/// both `fillBlank` and `errorSpot`, plus hidden-title Contrastive mode).
class NotificationGrammarItem {
  final GrammarLesson lesson;
  final GrammarExercise? exercise;
  final NotificationQuizOptions? quiz;
  final bool hideLessonTitle;

  const NotificationGrammarItem({
    required this.lesson,
    this.exercise,
    this.quiz,
    this.hideLessonTitle = false,
  });

  bool get isQuiz => exercise != null && quiz != null;

  bool get isErrorSpot =>
      isQuiz && exercise!.type == GrammarExerciseType.errorSpot;

  String buildNotificationTitle() {
    if (isErrorSpot) {
      return hideLessonTitle
          ? '🔍 Tìm lỗi sai ngữ pháp [${lesson.cefrLevel}]'
          : '🔍 Tìm lỗi sai [${lesson.cefrLevel}]: ${lesson.title}';
    }
    if (isQuiz && hideLessonTitle) {
      return '⚖️ Phân biệt ngữ pháp [${lesson.cefrLevel}]';
    }
    final prefix = isQuiz ? '📐 Ôn ngữ pháp' : '📐 Học ngữ pháp';
    return '$prefix [${lesson.cefrLevel}]: ${lesson.title}';
  }

  String buildNotificationBody() {
    if (isErrorSpot) {
      final sentence = exercise!.segments.join(' ');
      return 'Cụm nào viết SAI? "$sentence" — Chọn A / B / C:';
    }
    if (isQuiz) {
      final sentence = exercise!.sentence?.trim() ?? exercise!.prompt;
      return '$sentence — Chọn A / B / C bên dưới:';
    }
    if (lesson.formulas.isNotEmpty) {
      return '${lesson.formulas.first} · Chạm để học bài tương tác';
    }
    return lesson.summary;
  }

  String buildExpandedBigText() {
    final lines = <String>[];
    if (isErrorSpot) {
      lines.add('Tìm cụm viết SAI trong câu:');
      lines.add('"${exercise!.segments.join(' ')}"');
      for (var i = 0; i < quiz!.options.length; i++) {
        final letter = String.fromCharCode(65 + i);
        lines.add('$letter. ${quiz!.options[i]}');
      }
      if (!hideLessonTitle) {
        lines.add('💡 Gợi ý: ${exercise!.buildRuleHint(lesson)}');
      }
    } else if (isQuiz) {
      lines.add(exercise!.sentence?.trim() ?? exercise!.prompt);
      for (var i = 0; i < quiz!.options.length; i++) {
        final letter = String.fromCharCode(65 + i);
        lines.add('$letter. ${quiz!.options[i]}');
      }
      if (!hideLessonTitle) {
        lines.add('💡 Gợi ý: ${exercise!.buildRuleHint(lesson)}');
      }
    } else {
      lines.add(lesson.summary);
      if (lesson.formulas.isNotEmpty) {
        lines.add('Công thức: ${lesson.formulas.first}');
      }
      if (lesson.signalWords.isNotEmpty) {
        lines.add('Dấu hiệu: ${lesson.signalWords.take(4).join(', ')}');
      }
      if (lesson.examples.isNotEmpty) {
        lines.add('Ví dụ: "${lesson.examples.first.en}"');
        lines.add(lesson.examples.first.vi);
      }
      lines.add('👉 Chạm để mở bài giảng tương tác & làm bài tập!');
    }
    return lines.join('\n');
  }

  String buildPayload() {
    if (isQuiz) {
      return 'grammar:${lesson.id}|ex:${exercise!.id}|mode:quiz|ans:${quiz!.correctIndex}';
    }
    return 'grammar:${lesson.id}|mode:teach';
  }
}

/// Pronunciation ending-sound notification card (`-ed` -> `/t/, /d/, /ɪd/`
/// or `-s/-es` -> `/s/, /z/, /ɪz/`), matching Android's 3 A/B/C buttons cleanly.
class NotificationPronunciationItem {
  final EndingSoundItem item;
  final NotificationQuizOptions quiz;

  const NotificationPronunciationItem({required this.item, required this.quiz});

  factory NotificationPronunciationItem.fromEnding(EndingSoundItem item) {
    final options = item.family == EndingSoundFamily.ed
        ? const ['/t/', '/d/', '/ɪd/']
        : const ['/s/', '/z/', '/ɪz/'];
    final correctIdx = options.indexOf(item.soundGroup);
    return NotificationPronunciationItem(
      item: item,
      quiz: NotificationQuizOptions(
        options: options,
        correctIndex: correctIdx < 0 ? 0 : correctIdx,
      ),
    );
  }

  String get suffixLabel =>
      item.family == EndingSoundFamily.ed ? '-ed' : '-s/-es';

  String buildNotificationTitle() =>
      '🗣️ Phát âm đuôi $suffixLabel: "${item.inflectedWord}"';

  String buildNotificationBody() =>
      'Âm cuối của "${item.inflectedWord}" (gốc: ${item.baseWord}) đọc là gì? Chọn A / B / C:';

  String buildExpandedBigText() {
    final lines = <String>[
      'Âm cuối $suffixLabel của "${item.inflectedWord}" (từ gốc: ${item.baseWord}) phát âm là:',
      for (var i = 0; i < quiz.options.length; i++)
        '${String.fromCharCode(65 + i)}. ${quiz.options[i]}',
      'Ví dụ: "${item.example}"',
    ];
    return lines.join('\n');
  }

  String buildPayload() =>
      'pronunciation:${item.inflectedWord}|ans:${quiz.correctIndex}';
}

/// Word-stress 3-option notification card (`Âm 1` / `Âm 2` / `Âm 3`).
class NotificationWordStressItem {
  final WordStressItem item;
  final NotificationQuizOptions quiz;

  const NotificationWordStressItem({required this.item, required this.quiz});

  factory NotificationWordStressItem.fromWordStress(WordStressItem item) {
    const options = ['Âm 1', 'Âm 2', 'Âm 3'];
    final correctIdx = (item.stressSyllable - 1).clamp(0, 2);
    return NotificationWordStressItem(
      item: item,
      quiz: NotificationQuizOptions(
        options: options,
        correctIndex: correctIdx,
      ),
    );
  }

  String buildNotificationTitle() => '🎯 Trọng âm từ: "${item.word}"';

  String buildNotificationBody() =>
      '${item.syllables} (${item.meaningVi}) — Trọng âm chính rơi vào âm mấy?';

  String buildExpandedBigText() {
    final lines = <String>[
      'Từ "${item.word}" (${item.meaningVi}) tách âm: ${item.syllables}',
      'Trọng âm chính rơi vào âm tiết nào?',
      for (var i = 0; i < quiz.options.length; i++)
        '${String.fromCharCode(65 + i)}. ${quiz.options[i]}',
    ];
    return lines.join('\n');
  }

  String buildPayload() => 'stress:${item.word}|ans:${quiz.correctIndex}';
}

/// Irregular-verb (V1 – V2 – V3) 3-option cloze notification card.
class NotificationIrregularVerbItem {
  final IrregularVerbDrillItem item;
  final NotificationQuizOptions quiz;

  const NotificationIrregularVerbItem({required this.item, required this.quiz});

  factory NotificationIrregularVerbItem.fromDrill(
    IrregularVerbDrillItem item, {
    Random? random,
  }) {
    final rng = random ?? Random();
    final options = <String>[item.correctAnswer, ...item.distractors.take(2)]
      ..shuffle(rng);
    return NotificationIrregularVerbItem(
      item: item,
      quiz: NotificationQuizOptions(
        options: options,
        correctIndex: options.indexOf(item.correctAnswer),
      ),
    );
  }

  String buildNotificationTitle() =>
      '⚡ Bất quy tắc: "${item.v1}" (${item.meaningVi})';

  String buildNotificationBody() =>
      '${item.sentence} — Chọn dạng đúng của "${item.v1}" (A / B / C):';

  String buildExpandedBigText() {
    final lines = <String>[
      'Chia động từ bất quy tắc "${item.v1}" (${item.meaningVi}):',
      item.sentence,
      for (var i = 0; i < quiz.options.length; i++)
        '${String.fromCharCode(65 + i)}. ${quiz.options[i]}',
    ];
    return lines.join('\n');
  }

  String buildPayload() => 'irregular:${item.v1}|ans:${quiz.correctIndex}';
}

/// Parsed payload attached to vocabulary, phrase, grammar, pronunciation,
/// word-stress, or irregular-verb notifications.
class NotificationPayload {
  final bool isPhrase;
  final bool isGrammar;
  final bool isGrammarTeach;
  final bool isPronunciation;
  final bool isWordStress;
  final bool isIrregularVerb;
  final String targetId;
  final String? studyItemId;
  final String? grammarExerciseId;
  final bool isRecall;
  final bool isSpotCheck;
  final int? correctChoiceIndex;

  const NotificationPayload({
    required this.isPhrase,
    this.isGrammar = false,
    this.isGrammarTeach = false,
    this.isPronunciation = false,
    this.isWordStress = false,
    this.isIrregularVerb = false,
    required this.targetId,
    this.studyItemId,
    this.grammarExerciseId,
    this.isRecall = false,
    this.isSpotCheck = false,
    this.correctChoiceIndex,
  });

  static NotificationPayload? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split('|');
    final head = parts.first;

    bool isPhrase = false;
    bool isGrammar = false;
    bool isPronunciation = false;
    bool isWordStress = false;
    bool isIrregularVerb = false;
    String targetId;
    if (head.startsWith('vocabulary:')) {
      targetId = head.substring('vocabulary:'.length);
    } else if (head.startsWith('phrase:')) {
      isPhrase = true;
      targetId = head.substring('phrase:'.length);
    } else if (head.startsWith('grammar:')) {
      isGrammar = true;
      targetId = head.substring('grammar:'.length);
    } else if (head.startsWith('pronunciation:')) {
      isPronunciation = true;
      targetId = head.substring('pronunciation:'.length);
    } else if (head.startsWith('stress:')) {
      isWordStress = true;
      targetId = head.substring('stress:'.length);
    } else if (head.startsWith('irregular:')) {
      isIrregularVerb = true;
      targetId = head.substring('irregular:'.length);
    } else {
      return null;
    }
    if (targetId.isEmpty) return null;

    String? studyItemId;
    String? grammarExerciseId;
    var isRecall = false;
    var isSpotCheck = false;
    var isGrammarTeach = false;
    int? correctChoiceIndex;
    for (final segment in parts.skip(1)) {
      if (segment.startsWith('item:')) {
        final v = segment.substring('item:'.length);
        if (v.isNotEmpty) studyItemId = v;
      } else if (segment.startsWith('ex:')) {
        final v = segment.substring('ex:'.length);
        if (v.isNotEmpty) grammarExerciseId = v;
      } else if (segment.startsWith('mode:')) {
        final mode = segment.substring('mode:'.length);
        isSpotCheck = mode == 'spot';
        isRecall = mode == 'recall' || mode == 'spot';
        isGrammarTeach = mode == 'teach';
      } else if (segment.startsWith('ans:')) {
        correctChoiceIndex = int.tryParse(segment.substring('ans:'.length));
      }
    }

    return NotificationPayload(
      isPhrase: isPhrase,
      isGrammar: isGrammar,
      isGrammarTeach: isGrammarTeach,
      isPronunciation: isPronunciation,
      isWordStress: isWordStress,
      isIrregularVerb: isIrregularVerb,
      targetId: targetId,
      studyItemId: studyItemId,
      grammarExerciseId: grammarExerciseId,
      isRecall: isRecall,
      isSpotCheck: isSpotCheck,
      correctChoiceIndex: correctChoiceIndex,
    );
  }
}

class NotificationVocabulary {
  final String headwordId;
  final String? studyItemId;
  final String spelling;
  final String? ipa;
  final String meaning;
  final String? cefrLevel;
  final bool isPhrase;
  final String? exampleEn;
  final String? exampleVi;
  final String? mnemonic;
  final List<String> inflections;
  final String status;
  final bool isLeech;
  final bool isSpotCheck;

  const NotificationVocabulary({
    required this.headwordId,
    this.studyItemId,
    required this.spelling,
    required this.ipa,
    required this.meaning,
    required this.cefrLevel,
    this.isPhrase = false,
    this.exampleEn,
    this.exampleVi,
    this.mnemonic,
    this.inflections = const [],
    this.status = 'new',
    this.isLeech = false,
    this.isSpotCheck = false,
  });

  String get notificationPayload => buildPayload();

  String buildPayload({NotificationCardStyle? style, int? correctChoiceIndex}) {
    final base = isPhrase ? 'phrase:$headwordId' : 'vocabulary:$headwordId';
    if (studyItemId == null || studyItemId!.isEmpty) return base;
    final resolved = style ?? resolveCardStyle();
    final mode = switch (resolved) {
      NotificationCardStyle.spotCheck => 'spot',
      NotificationCardStyle.recallMeaning ||
      NotificationCardStyle.reverseRecall ||
      NotificationCardStyle.cloze => 'recall',
      NotificationCardStyle.intro => 'intro',
    };
    final ansPart = correctChoiceIndex == null
        ? ''
        : '|ans:$correctChoiceIndex';
    return '$base|item:$studyItemId|mode:$mode$ansPart';
  }

  /// Picks an appropriate active-recall style based on exposure count and
  /// memory state: first exposure teaches the word; later exposures test it.
  NotificationCardStyle resolveCardStyle({int? exposureNumber}) {
    if (isSpotCheck) return NotificationCardStyle.spotCheck;
    final exp = exposureNumber ?? 1;
    final hasCloze =
        exampleEn != null &&
        maskTargetWordDetail(exampleEn!, spelling, inflections: inflections) !=
            null;
    if (status == 'new' && exp <= 1) {
      return NotificationCardStyle.intro;
    }
    if (exp >= 4) {
      return NotificationCardStyle.reverseRecall;
    }
    if (hasCloze && (exp >= 3 || status == 'review' || isLeech)) {
      return NotificationCardStyle.cloze;
    }
    if (!hasCloze && (exp >= 3 || status == 'review' || status == 'mastered')) {
      return NotificationCardStyle.reverseRecall;
    }
    if (exp >= 2 || status != 'new') {
      return NotificationCardStyle.recallMeaning;
    }
    return NotificationCardStyle.intro;
  }

  String _formattedWordTitle() {
    if (isPhrase) {
      return '💬 $spelling';
    }
    final pronunciation = ipa?.trim();
    if (pronunciation == null || pronunciation.isEmpty) {
      return spelling;
    }
    final displayIpa =
        pronunciation.startsWith('/') && pronunciation.endsWith('/')
        ? pronunciation
        : '/$pronunciation/';
    return '$spelling  $displayIpa';
  }

  String buildNotificationTitle({NotificationCardStyle? style}) {
    final effective = style ?? NotificationCardStyle.intro;
    return switch (effective) {
      NotificationCardStyle.spotCheck =>
        '🔍 Kiểm tra chéo: ${_formattedWordTitle()}',
      NotificationCardStyle.cloze =>
        isPhrase ? '💬 Điền cụm từ còn thiếu' : '✏️ Điền từ còn thiếu',
      NotificationCardStyle.reverseRecall =>
        isPhrase
            ? '🇻🇳→🇬🇧 Chọn đúng cụm từ'
            : '🇻🇳→🇬🇧 Chọn đúng từ tiếng Anh',
      NotificationCardStyle.intro || NotificationCardStyle.recallMeaning =>
        isLeech ? '⚠️ ${_formattedWordTitle()}' : _formattedWordTitle(),
    };
  }

  String buildNotificationBody({
    int? exposureNumber,
    int? totalExposures,
    NotificationCardStyle? style,
    NotificationQuizOptions? quiz,
  }) {
    final trimmed = meaning.trim();
    final prefix =
        (exposureNumber != null && totalExposures != null && exposureNumber > 1)
        ? '[Ôn lại $exposureNumber/$totalExposures] '
        : '';

    final effective = style ?? NotificationCardStyle.intro;
    switch (effective) {
      case NotificationCardStyle.intro:
        return '$prefix$trimmed';

      case NotificationCardStyle.recallMeaning:
        if (quiz != null) {
          return '${prefix}Chọn nghĩa đúng (A / B / C) bên dưới:';
        }
        return '${prefix}Bạn còn nhớ nghĩa? Chạm để kiểm tra.';

      case NotificationCardStyle.reverseRecall:
        if (quiz != null) {
          return '$prefix"$trimmed" — Chọn từ tiếng Anh đúng (A / B / C):';
        }
        return '$prefix"$trimmed" trong tiếng Anh là gì? Chạm để kiểm tra.';

      case NotificationCardStyle.cloze:
        final masked = exampleEn == null
            ? null
            : maskTargetWordDetail(
                exampleEn!,
                spelling,
                inflections: inflections,
              );
        if (masked == null) {
          return quiz != null
              ? '${prefix}Chọn nghĩa đúng (A / B / C) bên dưới:'
              : '${prefix}Bạn còn nhớ nghĩa? Chạm để kiểm tra.';
        }
        return '$prefix"${masked.maskedSentence}" (Nghĩa: $trimmed)';

      case NotificationCardStyle.spotCheck:
        if (quiz != null) {
          return 'Kiểm tra từ đã thuộc — chọn nghĩa đúng (A / B / C):';
        }
        return 'Bạn vẫn nhớ chắc từ đã thuộc này chứ? Chạm để kiểm tra.';
    }
  }

  /// Expanded body for Android BigTextStyle: lists full A/B/C options so long
  /// Vietnamese meanings are never cut off, plus example context & mnemonic.
  String buildExpandedBigText({
    int? exposureNumber,
    int? totalExposures,
    NotificationCardStyle? style,
    NotificationQuizOptions? quiz,
  }) {
    final effective = style ?? NotificationCardStyle.intro;
    final lines = <String>[
      buildNotificationBody(
        exposureNumber: exposureNumber,
        totalExposures: totalExposures,
        style: effective,
        quiz: quiz,
      ),
    ];

    if (quiz != null) {
      for (var i = 0; i < quiz.options.length; i++) {
        final letter = String.fromCharCode(65 + i);
        lines.add('$letter. ${quiz.options[i]}');
      }
    }

    final cleanExample = exampleEn?.trim();
    final cleanExampleVi = exampleVi?.trim();
    final cleanMnemonic = mnemonic?.trim();

    if (effective == NotificationCardStyle.intro) {
      if (cleanExample != null && cleanExample.isNotEmpty) {
        lines.add('Ví dụ: "$cleanExample"');
        if (cleanExampleVi != null && cleanExampleVi.isNotEmpty) {
          lines.add(cleanExampleVi);
        }
      }
      if (cleanMnemonic != null && cleanMnemonic.isNotEmpty) {
        lines.add('💡 Mẹo nhớ: $cleanMnemonic');
      }
    } else if (effective == NotificationCardStyle.recallMeaning) {
      if (cleanExample != null && cleanExample.isNotEmpty) {
        lines.add('Ngữ cảnh: "$cleanExample"');
      }
      if (cleanMnemonic != null && cleanMnemonic.isNotEmpty) {
        lines.add('💡 Gợi ý: $cleanMnemonic');
      }
    } else if (effective == NotificationCardStyle.reverseRecall) {
      if (cleanExampleVi != null && cleanExampleVi.isNotEmpty) {
        lines.add('Gợi ý ngữ cảnh: $cleanExampleVi');
      }
      if (cleanMnemonic != null && cleanMnemonic.isNotEmpty) {
        lines.add('💡 Mẹo nhớ: $cleanMnemonic');
      }
    } else if (effective == NotificationCardStyle.cloze) {
      if (cleanExampleVi != null && cleanExampleVi.isNotEmpty) {
        lines.add('Dịch câu: $cleanExampleVi');
      }
      if (cleanMnemonic != null && cleanMnemonic.isNotEmpty) {
        lines.add('💡 Gợi ý: $cleanMnemonic');
      }
    } else if (effective == NotificationCardStyle.spotCheck) {
      if (cleanExample != null && cleanExample.isNotEmpty) {
        lines.add('Ngữ cảnh: "$cleanExample"');
      }
    }

    return lines.join('\n');
  }
}

class ScheduledNotificationSlot {
  final NotificationVocabulary item;
  final int exposureNumber;
  final int totalExposures;

  const ScheduledNotificationSlot({
    required this.item,
    required this.exposureNumber,
    required this.totalExposures,
  });
}

/// Arranges [items] across [slotCount] upcoming notification slots using an
/// expanding spacing cycle ([repeatOffsets], e.g. `+3 -> +10 -> +25` slots)
/// while avoiding back-to-back duplicates whenever multiple items exist.
List<ScheduledNotificationSlot> buildSpacedNotificationSchedule(
  List<NotificationVocabulary> items, {
  required int slotCount,
  List<int> repeatOffsets = const [0, 3, 10, 25],
}) {
  if (items.isEmpty || slotCount <= 0) return const [];
  final offsets = repeatOffsets.isEmpty ? const [0] : repeatOffsets;
  final slots = List<ScheduledNotificationSlot?>.filled(slotCount, null);

  for (final item in items) {
    final baseIdx = slots.indexWhere((s) => s == null);
    if (baseIdx == -1) break;

    // Spot-check items appear once instead of repeating 4 times.
    final itemOffsets = item.isSpotCheck ? const [0] : offsets;

    for (var expIdx = 0; expIdx < itemOffsets.length; expIdx++) {
      final target = baseIdx + itemOffsets[expIdx];
      if (target >= slotCount) continue;

      int? chosenIdx;
      int? fallbackIdx;
      for (var idx = target; idx < slotCount; idx++) {
        if (slots[idx] != null) continue;
        fallbackIdx ??= idx;
        final prevSame =
            idx > 0 && slots[idx - 1]?.item.headwordId == item.headwordId;
        final nextSame =
            idx + 1 < slotCount &&
            slots[idx + 1]?.item.headwordId == item.headwordId;
        if (!prevSame && !nextSame) {
          chosenIdx = idx;
          break;
        }
      }

      final slotIdx = chosenIdx ?? fallbackIdx;
      if (slotIdx != null) {
        slots[slotIdx] = ScheduledNotificationSlot(
          item: item,
          exposureNumber: expIdx + 1,
          totalExposures: itemOffsets.length,
        );
      }
    }
  }

  var cursor = 0;
  for (var i = 0; i < slotCount; i++) {
    if (slots[i] != null) continue;
    NotificationVocabulary picked = items[cursor % items.length];
    if (items.length > 1 &&
        i > 0 &&
        slots[i - 1]?.item.headwordId == picked.headwordId) {
      cursor++;
      picked = items[cursor % items.length];
    }
    cursor++;
    slots[i] = ScheduledNotificationSlot(
      item: picked,
      exposureNumber: 1,
      totalExposures: 1,
    );
  }

  return slots.cast<ScheduledNotificationSlot>();
}

enum _NotificationQueryBucket { activeStudied, newItems, allActive }

/// Top-level background callback for interactive notification quiz buttons
/// (A / B / C) when the app is closed.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  final actionId = response.actionId;
  if (actionId == null || actionId.isEmpty) return;

  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  try {
    final service = NotificationService(db: db);
    await service.initializeForFeedback();
    await service.handleNotificationAction(
      actionId: actionId,
      payload: response.payload,
      notificationId: response.id,
      showFeedback: true,
    );
  } catch (e, st) {
    debugPrint('notificationTapBackground failed: $e\n$st');
  } finally {
    await db.close();
  }
}

class NotificationService {
  static const String backgroundChannelName =
      'com.quarnstudio.vien/reminder_reschedule';
  static const String notificationLogSettingKey =
      'notification_schedule_log_v1';
  static const String feedbackChannelId = 'study_feedback_channel';
  static const List<String> choiceActionIds = [
    'choice_0',
    'choice_1',
    'choice_2',
  ];
  // Legacy action IDs kept only so already-scheduled notifications from older
  // installs still resolve gracefully instead of failing silently.
  static const String actionRememberedId = 'action_remembered';
  static const String actionForgotId = 'action_forgot';
  static const MethodChannel _backgroundChannel = MethodChannel(
    backgroundChannelName,
  );

  static int? choiceIndexForAction(String actionId) {
    final idx = choiceActionIds.indexOf(actionId);
    return idx >= 0 ? idx : null;
  }

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;
  final AppDatabase? db;
  final String? rawGrammarLessonsJson;
  final List<Timer> _desktopTimers = [];

  NotificationService({this.db, this.rawGrammarLessonsJson});

  int get defaultOccurrencesCount {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 100;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return 50;
    }
    return 50;
  }

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// iOS has no BigTextStyle and its action titles are fixed per category, so
  /// the buttons are plain A/B/C and the option texts must be in the body.
  String _bodyFor(String body, String expanded) => _isIOS ? expanded : body;

  static const String _quizCategoryId = 'quiz_choice';

  // Shared by both initialize paths so the background isolate registers the
  // same categories as the main one.
  static final DarwinInitializationSettings _darwinInitSettings =
      DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        notificationCategories: [
          DarwinNotificationCategory(
            _quizCategoryId,
            actions: [
              for (var i = 0; i < choiceActionIds.length; i++)
                DarwinNotificationAction.plain(
                  choiceActionIds[i],
                  String.fromCharCode(65 + i),
                ),
            ],
          ),
        ],
      );

  void _clearDesktopTimers() {
    for (final timer in _desktopTimers) {
      timer.cancel();
    }
    _desktopTimers.clear();
  }

  Future<void> _ensureAndroidChannels(
    AndroidFlutterLocalNotificationsPlugin? androidImpl,
  ) async {
    if (androidImpl == null) return;
    await androidImpl.createNotificationChannel(
      const AndroidNotificationChannel(
        'study_reminder_channel',
        'Nhắc nhở học tập',
        description: 'Thông báo lịch học từ vựng và ôn tập',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );
    await androidImpl.createNotificationChannel(
      const AndroidNotificationChannel(
        feedbackChannelId,
        'Phản hồi trắc nghiệm',
        description: 'Hiển thị nhanh kết quả đúng/sai sau khi chọn đáp án trên thông báo',
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
      ),
    );
  }

  /// Lightweight plugin init for background isolate action handlers so they
  /// can immediately post the silent right/wrong feedback notification.
  Future<void> initializeForFeedback() async {
    if (_isInitialized) return;
    try {
      final initSettings = InitializationSettings(
        android: const AndroidInitializationSettings(
          '@drawable/ic_launcher_foreground',
        ),
        iOS: _darwinInitSettings,
        windows: const WindowsInitializationSettings(
          appName: 'Vien',
          appUserModelId: 'com.quarnstudio.vien',
          guid: '3c19d4b0-3118-4b71-9c6f-6821d3f9b231',
        ),
      );
      await _plugin.initialize(settings: initSettings);
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await _ensureAndroidChannels(androidImpl);
      _isInitialized = true;
    } catch (e) {
      debugPrint('NotificationService initializeForFeedback failed: $e');
    }
  }

  Future<void> initialize({
    void Function(String? payload)? onSelectNotification,
    VoidCallback? onActionHandled,
  }) async {
    if (_isInitialized) return;

    try {
      // tz.local stays UTC on purpose: reminders are one-shot absolute
      // instants (TZDateTime.from below), so the zone does not affect them.
      tz.initializeTimeZones();

      const androidSettings = AndroidInitializationSettings(
        '@drawable/ic_launcher_foreground',
      );
      const windowsSettings = WindowsInitializationSettings(
        appName: 'Vien',
        appUserModelId: 'com.quarnstudio.vien',
        guid: '3c19d4b0-3118-4b71-9c6f-6821d3f9b231',
      );

      final initSettings = InitializationSettings(
        android: androidSettings,
        iOS: _darwinInitSettings,
        windows: windowsSettings,
      );

      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) async {
          final actionId = response.actionId;
          if (actionId != null && actionId.isNotEmpty) {
            final handled = await handleNotificationAction(
              actionId: actionId,
              payload: response.payload,
              notificationId: response.id,
              showFeedback: true,
            );
            if (handled) {
              onActionHandled?.call();
              return;
            }
          }
          if (onSelectNotification != null) {
            onSelectNotification(response.payload);
          }
        },
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );

      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await _ensureAndroidChannels(androidImpl);

      _isInitialized = true;
    } catch (e, st) {
      debugPrint('NotificationService initialize failed: $e\n$st');
    }
  }

  /// Processes interactive 3-choice quiz actions (`choice_0`..`choice_2`, plus
  /// legacy fallback actions) directly against the local database and posts an
  /// optional silent feedback notification replacing the answered prompt.
  Future<bool> handleNotificationAction({
    required String actionId,
    required String? payload,
    int? notificationId,
    bool showFeedback = false,
  }) async {
    final database = db;
    if (database == null) return false;
    final parsed = NotificationPayload.parse(payload);
    if (parsed == null) return false;

    if (parsed.isPronunciation) {
      final pickedChoice = choiceIndexForAction(actionId);
      final expectedChoice = parsed.correctChoiceIndex;
      if (pickedChoice == null || expectedChoice == null) return false;
      final isCorrect = pickedChoice == expectedChoice;
      if (showFeedback) {
        EndingSoundItem? matched;
        for (final item in [
          ...EndingSoundItem.edItems,
          ...EndingSoundItem.sEsItems,
        ]) {
          if (item.inflectedWord.toLowerCase() ==
              parsed.targetId.toLowerCase()) {
            matched = item;
            break;
          }
        }
        final wordLabel = matched != null
            ? '${matched.inflectedWord} ${matched.ipa}'
            : parsed.targetId;
        final detail = matched != null
            ? 'Đáp án: ${matched.soundGroup} · ${matched.explanationVi}'
            : (isCorrect
                  ? 'Phát âm âm cuối chuẩn xác!'
                  : 'Mở tab Phát âm trong Luyện nói để nghe lại nhé.');
        await _showFeedbackNotification(
          id: notificationId ?? 9996,
          correct: isCorrect,
          word: wordLabel,
          customBody: detail,
          isSpotCheck: false,
          tapPayload: 'pronunciation:${parsed.targetId}',
        );
      }
      return true;
    }

    if (parsed.isWordStress) {
      final pickedChoice = choiceIndexForAction(actionId);
      final expectedChoice = parsed.correctChoiceIndex;
      if (pickedChoice == null || expectedChoice == null) return false;
      final isCorrect = pickedChoice == expectedChoice;
      if (showFeedback) {
        WordStressItem? matched;
        for (final item in WordStressItem.items) {
          if (item.word.toLowerCase() == parsed.targetId.toLowerCase()) {
            matched = item;
            break;
          }
        }
        final wordLabel = matched != null
            ? '${matched.word} ${matched.ipa}'
            : parsed.targetId;
        final detail = matched != null
            ? 'Trọng âm: Âm ${matched.stressSyllable} (${matched.syllables}) · ${matched.ruleVi}'
            : (isCorrect
                  ? 'Nhận diện trọng âm chuẩn xác!'
                  : 'Mở tab Trọng âm trong Luyện phát âm để nghe lại nhé.');
        await _showFeedbackNotification(
          id: notificationId ?? 9995,
          correct: isCorrect,
          word: wordLabel,
          customBody: detail,
          isSpotCheck: false,
          tapPayload: 'stress:${parsed.targetId}',
        );
      }
      return true;
    }

    if (parsed.isIrregularVerb) {
      final pickedChoice = choiceIndexForAction(actionId);
      final expectedChoice = parsed.correctChoiceIndex;
      if (pickedChoice == null || expectedChoice == null) return false;
      final isCorrect = pickedChoice == expectedChoice;
      if (showFeedback) {
        IrregularVerbDrillItem? matched;
        for (final item in IrregularVerbDrillItem.items) {
          if (item.v1.toLowerCase() == parsed.targetId.toLowerCase()) {
            matched = item;
            break;
          }
        }
        final wordLabel = matched != null
            ? matched.formsSummary
            : parsed.targetId;
        final detail = matched != null
            ? 'Đáp án: ${matched.correctAnswer} (${matched.meaningVi}) · ${matched.explanationVi}'
            : (isCorrect
                  ? 'Chia động từ bất quy tắc chuẩn xác!'
                  : 'Mở bài Động từ bất quy tắc để ôn lại bảng V1–V2–V3 nhé.');
        await _showFeedbackNotification(
          id: notificationId ?? 9994,
          correct: isCorrect,
          word: wordLabel,
          customBody: detail,
          isSpotCheck: false,
          tapPayload: 'irregular:${parsed.targetId}',
        );
      }
      return true;
    }

    if (parsed.isGrammar) {
      final pickedChoice = choiceIndexForAction(actionId);
      final expectedChoice = parsed.correctChoiceIndex;
      if (pickedChoice == null || expectedChoice == null) return false;
      final isCorrect = pickedChoice == expectedChoice;
      final grammarRepo = GrammarRepository(
        database,
        rawLessonsJson: rawGrammarLessonsJson,
      );
      await grammarRepo.recordSingleExerciseOutcome(
        lessonId: parsed.targetId,
        exerciseId: parsed.grammarExerciseId ?? '',
        isCorrect: isCorrect,
      );
      if (showFeedback) {
        String? answerText;
        String? explanationText;
        try {
          final lesson = await grammarRepo.getLessonById(parsed.targetId);
          if (lesson != null) {
            for (final ex in lesson.exercises) {
              if (ex.id == parsed.grammarExerciseId) {
                answerText = ex.canonicalAnswer;
                explanationText = ex.explanation;
                break;
              }
            }
          }
        } catch (_) {}
        final detailParts = <String>[
          if (answerText != null && answerText.isNotEmpty)
            'Đáp án: $answerText',
          if (explanationText != null && explanationText.isNotEmpty)
            explanationText,
          if (isCorrect)
            'Đã cập nhật lịch ôn FSRS.'
          else
            'Đã lưu vào mục Câu hay sai để bạn ôn lại.',
        ];
        await _showFeedbackNotification(
          id: notificationId ?? 9997,
          correct: isCorrect,
          word: '(Ngữ pháp)',
          customBody: detailParts.join(' · '),
          isSpotCheck: false,
          tapPayload: 'grammar:${parsed.targetId}|mode:teach',
        );
      }
      return true;
    }

    final studyItemId = parsed.studyItemId;
    if (studyItemId == null || studyItemId.isEmpty) return false;

    final repo = ReviewRepository(database);
    final now = DateTime.now().millisecondsSinceEpoch;

    Future<void> recordSpotCheckPass() async {
      await database.transaction(() async {
        await (database.update(
          database.learningProgress,
        )..where((p) => p.studyItemId.equals(studyItemId))).write(
          LearningProgressCompanion(
            lastSpotCheckAtMs: Value(now),
            updatedAtMs: Value(now),
          ),
        );
        await database
            .into(database.reviewEvents)
            .insert(
              ReviewEventsCompanion.insert(
                id: 'notif-spot-$studyItemId-$now',
                studyItemId: studyItemId,
                isCorrect: const Value(1),
                quality: const Value(4),
                studyMode: 'spot_check',
                answeredAtMs: now,
              ),
            );
      });
    }

    Future<void> recordCorrect() async {
      if (parsed.isSpotCheck) {
        await recordSpotCheckPass();
      } else {
        await repo.submitReviewResult(
          studyItemId: studyItemId,
          quality: 4,
          studyMode: 'notification',
          isCorrect: 1,
          learningStep: const Value(null),
        );
      }
    }

    Future<void> recordWrong() async {
      await repo.submitReviewResult(
        studyItemId: studyItemId,
        quality: 1,
        studyMode: parsed.isSpotCheck ? 'spot_check' : 'notification',
        isCorrect: 0,
        learningStep: const Value(2),
        spotCheckAtMs: parsed.isSpotCheck ? now : null,
      );
    }

    Future<void> maybeShowFeedback({required bool correct}) async {
      if (!showFeedback) return;
      final candidate = await repo.getCandidateByStudyItemId(studyItemId);
      final meaning = (candidate?.meaningVi?.trim().isNotEmpty == true)
          ? candidate!.meaningVi!.trim()
          : candidate?.definitionEn.trim();
      final tapPayload = parsed.isPhrase
          ? 'phrase:${parsed.targetId}'
          : 'vocabulary:${parsed.targetId}';
      await _showFeedbackNotification(
        id: notificationId ?? 9998,
        correct: correct,
        word: candidate?.title,
        meaning: meaning,
        isSpotCheck: parsed.isSpotCheck,
        tapPayload: tapPayload,
      );
    }

    final pickedChoice = choiceIndexForAction(actionId);
    if (pickedChoice != null) {
      final expectedChoice = parsed.correctChoiceIndex;
      if (expectedChoice == null) return false;
      final isCorrect = pickedChoice == expectedChoice;
      if (isCorrect) {
        await recordCorrect();
      } else {
        await recordWrong();
      }
      await maybeShowFeedback(correct: isCorrect);
      return true;
    }

    if (actionId == actionRememberedId) {
      await recordCorrect();
      await maybeShowFeedback(correct: true);
      return true;
    }

    if (actionId == actionForgotId) {
      await recordWrong();
      await maybeShowFeedback(correct: false);
      return true;
    }

    return false;
  }

  Future<void> _showFeedbackNotification({
    required int id,
    required bool correct,
    String? word,
    String? meaning,
    String? customBody,
    required bool isSpotCheck,
    required String tapPayload,
  }) async {
    try {
      final label = (word != null && word.isNotEmpty) ? ' $word' : '';
      final title = correct
          ? (isSpotCheck ? '✅ Chuẩn xác!$label' : '✅ Chính xác!$label')
          : '❌ Chưa đúng!$label';
      final meaningText = (meaning != null && meaning.isNotEmpty)
          ? meaning
          : '';
      final body = (customBody != null && customBody.isNotEmpty)
          ? customBody
          : (correct
                ? (meaningText.isNotEmpty
                      ? '$meaningText • ${isSpotCheck ? 'Giữ vững trạng thái đã thuộc.' : 'Đã cập nhật lịch ôn FSRS.'}'
                      : (isSpotCheck
                            ? 'Giữ vững trạng thái đã thuộc.'
                            : 'Đã cập nhật lịch ôn FSRS.'))
                : (meaningText.isNotEmpty
                      ? 'Đáp án đúng: $meaningText • Đã đưa vào nhóm học lại.'
                      : 'Đã đưa vào nhóm học lại.'));

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          feedbackChannelId,
          'Phản hồi trắc nghiệm',
          channelDescription: 'Hiển thị nhanh kết quả đúng/sai sau khi chọn đáp án trên thông báo',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          enableVibration: false,
          autoCancel: true,
          timeoutAfter: correct ? 8000 : 10000,
          icon: '@drawable/ic_launcher_foreground',
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: false,
          presentBadge: false,
        ),
        windows: const WindowsNotificationDetails(),
      );

      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: tapPayload,
      );
    } catch (e) {
      debugPrint('NotificationService _showFeedbackNotification failed: $e');
    }
  }

  Future<String?> getLaunchPayload() async {
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp != true) return null;
    return launchDetails?.notificationResponse?.payload;
  }

  /// Returns whether OS notification display permission is currently granted.
  /// Defaults to `true` on desktop platforms or test environments without a
  /// native notification plugin bound.
  Future<bool> hasNotificationPermission() async {
    if (_isDesktop) return true;
    try {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidImpl != null) {
        final enabled = await androidImpl.areNotificationsEnabled();
        return enabled ?? true;
      }

      final iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (iosImpl != null) {
        final status = await iosImpl.checkPermissions();
        return status?.isEnabled ?? true;
      }
    } catch (e) {
      debugPrint('NotificationService hasNotificationPermission failed: $e');
    }
    return true;
  }

  Future<bool> requestPermission({bool requestExactAlarms = false}) async {
    if (_isDesktop) return true;
    try {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidImpl != null) {
        final areEnabled = await androidImpl.areNotificationsEnabled();
        var granted = areEnabled ?? true;
        if (areEnabled == false) {
          granted = (await androidImpl.requestNotificationsPermission()) ?? false;
        }
        if (granted && requestExactAlarms) {
          try {
            final canExact = await androidImpl.canScheduleExactNotifications();
            if (canExact == false) {
              await androidImpl.requestExactAlarmsPermission();
            }
          } catch (_) {}
        }
        return granted;
      }

      final iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (iosImpl != null) {
        final granted = await iosImpl.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
    } catch (e) {
      debugPrint('NotificationService requestPermission failed: $e');
    }

    return true;
  }

  NotificationDetails _buildNotificationDetails({
    String channelId = 'study_reminder_channel',
    String channelName = 'Nhắc nhở học tập',
    String channelDescription = 'Thông báo lịch học từ vựng và ôn tập',
    String? bigText,
    NotificationQuizOptions? quizOptions,
  }) {
    final actions = quizOptions == null
        ? null
        : <AndroidNotificationAction>[
            for (
              var i = 0;
              i < quizOptions.options.length && i < choiceActionIds.length;
              i++
            )
              AndroidNotificationAction(
                choiceActionIds[i],
                NotificationQuizOptions.formatButtonLabel(
                  i,
                  quizOptions.options[i],
                ),
                showsUserInterface: false,
                cancelNotification: true,
              ),
          ];

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      icon: '@drawable/ic_launcher_foreground',
      styleInformation: bigText == null
          ? null
          : BigTextStyleInformation(bigText),
      actions: actions,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        categoryIdentifier: quizOptions == null ? null : _quizCategoryId,
      ),
      windows: const WindowsNotificationDetails(),
    );
  }

  Future<List<DistractorEntry>> _loadNotificationDistractors(
    AppDatabase? database, {
    required List<String> preferredCefr,
    List<NotificationVocabulary> extraItems = const [],
    int limit = 60,
  }) async {
    final merged = <DistractorEntry>[];
    final seenIds = <String>{};

    if (database != null) {
      try {
        final pool = await ReviewRepository(database)
            .getDistractorPool(limit: limit, preferredCefr: preferredCefr);
        for (final entry in pool) {
          if (seenIds.add(entry.id)) {
            merged.add(entry);
          }
        }
      } catch (e) {
        debugPrint(
          'NotificationService _loadNotificationDistractors failed: $e',
        );
      }
    }

    for (final item in extraItems) {
      final id = item.studyItemId ?? item.headwordId;
      if (!seenIds.add(id)) continue;
      merged.add(
        DistractorEntry(
          id: id,
          title: item.spelling,
          partOfSpeech: item.isPhrase ? 'phrase' : '',
          meaningVi: item.meaning,
          definitionEn: item.meaning,
          cefrLevel: item.cefrLevel,
        ),
      );
    }

    return merged;
  }

  /// Sends an immediate test notification for the user to verify permissions,
  /// appearance, and 3-option A/B/C quiz buttons.
  Future<void> sendTestNotification({
    String title = 'Nhắc nhở học tập (Thử nghiệm)',
    String body = 'Chúc bạn học từ vựng hiệu quả hôm nay! Hệ thống nhắc nhở hoạt động bình thường.',
  }) async {
    try {
      final database = db;
      final prefs = database != null
          ? await _loadNotificationPrefs(database)
          : (
              dailyGoal: 10,
              preferredCefr: const <String>[],
              preferredGrammarCefr: const <String>[],
              preferredTags: const <String>[],
              includeIdioms: true,
              includeGrammar: true,
              spacedRepetition: true,
              activeRecall: true,
              pauseOnGoalReached: false,
              studyFocusMode: 'balanced',
            );
      final vocabulary = await _getRandomDueVocabulary();
      NotificationCardStyle? style;
      NotificationQuizOptions? quiz;
      if (vocabulary != null) {
        style = vocabulary.resolveCardStyle(exposureNumber: 2);
        if (prefs.activeRecall && style == NotificationCardStyle.intro) {
          style = NotificationCardStyle.recallMeaning;
        } else if (!prefs.activeRecall) {
          style = NotificationCardStyle.intro;
        }
        if (vocabulary.studyItemId != null &&
            style != NotificationCardStyle.intro) {
          final distractors = await _loadNotificationDistractors(
            database,
            preferredCefr: prefs.preferredCefr,
            limit: 40,
          );
          quiz = buildNotificationQuizOptions(
            item: vocabulary,
            style: style,
            distractors: distractors,
          );
        }
      }
      final notificationTitle = vocabulary == null
          ? title
          : vocabulary.buildNotificationTitle(style: style);
      final notificationBody = vocabulary == null
          ? body
          : vocabulary.buildNotificationBody(style: style, quiz: quiz);
      final expandedBody = vocabulary == null
          ? body
          : vocabulary.buildExpandedBigText(style: style, quiz: quiz);
      final payload = vocabulary == null
          ? '/review'
          : vocabulary.buildPayload(
              style: style,
              correctChoiceIndex: quiz?.correctIndex,
            );
      await _plugin.show(
        id: 9999,
        title: notificationTitle,
        body: _bodyFor(notificationBody, expandedBody),
        notificationDetails: _buildNotificationDetails(
          bigText: expandedBody,
          quizOptions: quiz,
        ),
        payload: payload,
      );
      if (vocabulary?.studyItemId != null) {
        await recordScheduledNotifications([
          (
            studyItemId: vocabulary!.studyItemId!,
            scheduledAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        ]);
      }
    } catch (e) {
      debugPrint('NotificationService sendTestNotification failed: $e');
    }
  }

  /// Sends an immediate grammar test notification (interactive A/B/C quiz if
  /// active recall is enabled, or teaching tip) so the learner can verify
  /// grammar reminders right away.
  Future<void> sendTestGrammarNotification() async {
    try {
      final database = db;
      final prefs = database != null
          ? await _loadNotificationPrefs(database)
          : (
              dailyGoal: 10,
              preferredCefr: const <String>[],
              preferredGrammarCefr: const <String>[],
              preferredTags: const <String>[],
              includeIdioms: true,
              includeGrammar: true,
              spacedRepetition: true,
              activeRecall: true,
              pauseOnGoalReached: false,
              studyFocusMode: 'balanced',
            );
      final items = await selectGrammarItemsForNotification(
        limit: 2,
        preferredCefr: prefs.preferredGrammarCefr,
        activeRecall: prefs.activeRecall,
        preferQuizForTest: prefs.activeRecall,
      );
      if (items.isEmpty) {
        await _plugin.show(
          id: 9996,
          title: '📐 Nhắc học Ngữ pháp (Thử nghiệm)',
          body: 'Dành 3 phút ôn lại 1 chủ điểm ngữ pháp theo lộ trình hôm nay nhé!',
          notificationDetails: _buildNotificationDetails(),
          payload: '/review',
        );
        return;
      }
      final item = items.first;
      await _plugin.show(
        id: 9996,
        title: item.buildNotificationTitle(),
        body: _bodyFor(item.buildNotificationBody(), item.buildExpandedBigText()),
        notificationDetails: _buildNotificationDetails(
          bigText: item.buildExpandedBigText(),
          quizOptions: item.quiz,
        ),
        payload: item.buildPayload(),
      );
    } catch (e) {
      debugPrint('NotificationService sendTestGrammarNotification failed: $e');
    }
  }

  /// Selects grammar lessons/exercises for notification reminders:
  /// 1) Lessons with saved mistakes or due for FSRS review -> A/B/C quiz
  /// 2) Next unlearned lessons in easy-to-hard order -> teaching tip card
  /// 3) Active lessons -> A/B/C quiz or tip card
  Future<List<NotificationGrammarItem>> selectGrammarItemsForNotification({
    int limit = 6,
    List<String>? preferredCefr,
    bool activeRecall = true,
    bool preferQuizForTest = false,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    try {
      final repo = GrammarRepository(
        database,
        rawLessonsJson: rawGrammarLessonsJson,
      );
      final lessons = await repo.getLessons();
      if (lessons.isEmpty) return const [];
      final progressMap = await repo.getProgressMap();
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final prefs = await _loadNotificationPrefs(database);
      final cefrSet = _normalizeCefrList(
        preferredCefr ?? prefs.preferredGrammarCefr,
      ).toSet();
      final rng = Random();

      // Determine which lessons belong to an unlocked contrastive pack (>= 2
      // studied lessons in the pack) so notification quizzes hide the lesson
      // title and test true contextual discrimination.
      final contrastiveLessonIds = <String>{};
      for (final pack in GrammarContrastivePack.defaults) {
        final studiedInPack = pack.lessonIds
            .where((id) => progressMap.containsKey(id))
            .length;
        if (studiedInPack >= 2) {
          contrastiveLessonIds.addAll(pack.lessonIds);
        }
      }

      NotificationGrammarItem buildForLesson(
        GrammarLesson lesson, {
        required bool wantQuiz,
        Set<String> priorityExerciseIds = const {},
      }) {
        if (wantQuiz) {
          final supported = lesson.exercises
              .where(
                (e) =>
                    e.type == GrammarExerciseType.fillBlank ||
                    e.type == GrammarExerciseType.errorSpot,
              )
              .toList();
          if (supported.isNotEmpty) {
            final priorityMatches = supported
                .where((e) => priorityExerciseIds.contains(e.id))
                .toList();
            final pool = priorityMatches.isNotEmpty
                ? priorityMatches
                : supported;
            final ex = pool[rng.nextInt(pool.length)];
            final quiz = buildGrammarNotificationQuizOptions(ex, random: rng);
            if (quiz != null) {
              return NotificationGrammarItem(
                lesson: lesson,
                exercise: ex,
                quiz: quiz,
                hideLessonTitle: contrastiveLessonIds.contains(lesson.id),
              );
            }
          }
        }
        return NotificationGrammarItem(lesson: lesson);
      }

      final results = <NotificationGrammarItem>[];
      final seenLessonIds = <String>{};

      // 1. Lessons with missed exercises or due for FSRS review (highest priority)
      final dueOrWeak =
          lessons.where((l) {
            final p = progressMap[l.id];
            if (p == null) return false;
            return p.missedExerciseIds.isNotEmpty || p.isDueAt(nowMs);
          }).toList()..sort((a, b) {
            final pa = progressMap[a.id]!;
            final pb = progressMap[b.id]!;
            final mCmp = pb.missedExerciseIds.length.compareTo(
              pa.missedExerciseIds.length,
            );
            if (mCmp != 0) return mCmp;
            return (pa.dueAtMs ?? 0).compareTo(pb.dueAtMs ?? 0);
          });

      for (final lesson in dueOrWeak) {
        if (results.length >= limit) break;
        if (!seenLessonIds.add(lesson.id)) continue;
        final missed = progressMap[lesson.id]?.missedExerciseIds.toSet() ?? {};
        results.add(
          buildForLesson(
            lesson,
            wantQuiz: activeRecall,
            priorityExerciseIds: missed,
          ),
        );
      }

      // 2. Next unlearned lessons along the easy-to-hard roadmap.
      // When in consolidate mode and weak/due lessons already exist, stay focused
      // on those weak topics rather than introducing brand-new grammar.
      final skipNewGrammar =
          prefs.studyFocusMode == 'consolidate' && dueOrWeak.isNotEmpty;

      List<GrammarLesson> filterByCefr(List<GrammarLesson> source) {
        if (cefrSet.isEmpty) return source;
        final matched = source
            .where((l) => cefrSet.contains(l.cefrLevel.toUpperCase()))
            .toList();
        return matched.isNotEmpty ? matched : source;
      }

      if (!skipNewGrammar) {
        final unlearned = filterByCefr(
          lessons.where((l) => !progressMap.containsKey(l.id)).toList(),
        );
        for (final lesson in unlearned) {
          if (results.length >= limit) break;
          if (!seenLessonIds.add(lesson.id)) continue;
          results.add(
            buildForLesson(lesson, wantQuiz: preferQuizForTest && activeRecall),
          );
        }
      }

      // 3. Remaining lessons for quiz rotation
      final remaining = filterByCefr(lessons);
      for (final lesson in remaining) {
        if (results.length >= limit) break;
        if (!seenLessonIds.add(lesson.id)) continue;
        results.add(buildForLesson(lesson, wantQuiz: activeRecall));
      }

      return results;
    } catch (e) {
      // Asset bundle unavailable in isolated DB-only tests: fail gracefully.
      debugPrint('NotificationService selectGrammarItemsForNotification: $e');
      return const [];
    }
  }

  Future<
    ({
      int dailyGoal,
      List<String> preferredCefr,
      List<String> preferredGrammarCefr,
      List<String> preferredTags,
      bool includeIdioms,
      bool includeGrammar,
      bool spacedRepetition,
      bool activeRecall,
      bool pauseOnGoalReached,
      String studyFocusMode,
    })
  >
  _loadNotificationPrefs(AppDatabase database) async {
    const defaults = (
      dailyGoal: 10,
      preferredCefr: <String>[],
      preferredGrammarCefr: <String>[],
      preferredTags: <String>[],
      includeIdioms: true,
      includeGrammar: true,
      spacedRepetition: true,
      activeRecall: true,
      pauseOnGoalReached: false,
      studyFocusMode: 'balanced',
    );
    try {
      final row = await (database.select(
        database.userSettings,
      )..where((s) => s.key.equals('user_preferences'))).getSingleOrNull();
      if (row == null) return defaults;
      final decoded = json.decode(row.valueJson);
      if (decoded is! Map<String, dynamic>) return defaults;
      final rawCefr = decoded['preferredCefr'];
      final cefr = rawCefr is List
          ? _normalizeCefrList(rawCefr.whereType<String>())
          : const <String>[];
      final rawGrammarCefr = decoded['preferredGrammarCefr'];
      final grammarCefr = rawGrammarCefr is List
          ? _normalizeCefrList(rawGrammarCefr.whereType<String>())
          : const <String>[];
      final rawTags = decoded['preferredTags'];
      final tags = rawTags is List
          ? rawTags.whereType<String>().where((t) => t.isNotEmpty).toList()
          : const <String>[];
      return (
        dailyGoal: decoded['dailyGoal'] as int? ?? 10,
        preferredCefr: cefr,
        preferredGrammarCefr: grammarCefr,
        preferredTags: tags,
        includeIdioms: decoded['reminderIncludeIdioms'] as bool? ?? true,
        includeGrammar: decoded['reminderIncludeGrammar'] as bool? ?? true,
        spacedRepetition: decoded['reminderSpacedRepetition'] as bool? ?? true,
        activeRecall: decoded['reminderActiveRecall'] as bool? ?? true,
        pauseOnGoalReached:
            decoded['reminderPauseOnGoalReached'] as bool? ?? false,
        studyFocusMode: decoded['studyFocusMode'] as String? ?? 'balanced',
      );
    } catch (e) {
      debugPrint('NotificationService _loadNotificationPrefs failed: $e');
      return defaults;
    }
  }

  List<String> _normalizeCefrList(Iterable<String> levels) {
    return levels
        .map((level) => level.trim().toUpperCase())
        .where((level) => level.isNotEmpty)
        .toSet()
        .toList();
  }

  Expression<bool>? _buildCefrPredicate(
    AppDatabase database,
    List<String> cefrFilter,
  ) {
    if (cefrFilter.isEmpty) return null;
    return database.senses.cefrLevel.isIn(cefrFilter) |
        (database.senses.cefrLevel.isNull() &
            database.headwords.cefrLevel.isIn(cefrFilter));
  }

  Future<Set<String>> _loadTaggedStudyItemIds(
    AppDatabase database,
    List<String> preferredTags,
  ) async {
    if (preferredTags.isEmpty) return const {};
    final rows = await (database.select(
      database.itemTags,
    )..where((t) => t.tagId.isIn(preferredTags))).get();
    return rows.map((r) => r.studyItemId).toSet();
  }

  Future<List<TypedResult>> _queryVocabRows({
    required AppDatabase database,
    required _NotificationQueryBucket bucket,
    required List<String> cefrFilter,
    required int fetchLimit,
    Set<String> preferredTagItemIds = const {},
  }) {
    final cefrPredicate = _buildCefrPredicate(database, cefrFilter);
    final lp = database.learningProgress;

    if (bucket != _NotificationQueryBucket.allActive) {
      final statusExpr = bucket == _NotificationQueryBucket.activeStudied
          ? lp.status.isIn(const ['learning', 'review'])
          : lp.status.equals('new');
      Expression<bool> whereExpr =
          statusExpr &
          database.senses.isActive.equals(1) &
          database.headwords.isArchived.equals(0);
      if (cefrPredicate != null) {
        whereExpr = whereExpr & cefrPredicate;
      }
      if (bucket == _NotificationQueryBucket.newItems &&
          preferredTagItemIds.isNotEmpty) {
        whereExpr = whereExpr & lp.studyItemId.isIn(preferredTagItemIds);
      }

      // Active-studied priority: leeches -> in working set -> most lapses -> earliest due
      final orderTerms = bucket == _NotificationQueryBucket.activeStudied
          ? [
              OrderingTerm.desc(lp.isLeech),
              OrderingTerm.desc(lp.learningStep),
              OrderingTerm.desc(lp.lapses),
              OrderingTerm.asc(lp.dueAtMs),
              OrderingTerm.random(),
            ]
          : [OrderingTerm.random()];

      final query =
          database.select(lp).join([
              innerJoin(
                database.senses,
                database.senses.id.equalsExp(lp.studyItemId),
              ),
              innerJoin(
                database.headwords,
                database.headwords.id.equalsExp(database.senses.headwordId),
              ),
            ])
            ..where(whereExpr)
            ..orderBy(orderTerms)
            ..limit(fetchLimit);
      return query.get();
    }

    Expression<bool> whereExpr =
        database.senses.isActive.equals(1) &
        database.headwords.isArchived.equals(0);
    if (cefrPredicate != null) {
      whereExpr = whereExpr & cefrPredicate;
    }

    final query =
        database.select(database.senses).join([
            innerJoin(
              database.headwords,
              database.headwords.id.equalsExp(database.senses.headwordId),
            ),
            leftOuterJoin(lp, lp.studyItemId.equalsExp(database.senses.id)),
          ])
          ..where(whereExpr)
          ..orderBy([OrderingTerm.random()])
          ..limit(fetchLimit);
    return query.get();
  }

  double _activeRatioForFocusMode(String focusMode) {
    return switch (focusMode) {
      'consolidate' => 0.8,
      'expand' => 0.45,
      _ => 0.6,
    };
  }

  /// Collects items in priority order (actively studied vs new, scaled by
  /// [activeRatio]), filling any shortfall from remaining active or unstarted
  /// rows, and falling back across all CEFR levels only when [cefrFilter]
  /// yields zero matches.
  Future<void> _collectBucketsWithFallback({
    required int limit,
    required List<String> cefrFilter,
    double activeRatio = 0.6,
    required Future<List<TypedResult>> Function(
      _NotificationQueryBucket bucket,
      List<String> cefr,
    )
    queryRows,
    required void Function(List<TypedResult> rows, int maxCount) collectRows,
    required int Function() currentCount,
  }) async {
    final activeQuota = limit == 1
        ? 1
        : (limit * activeRatio).round().clamp(1, limit);

    Future<void> runForCefr(List<String> cefr) async {
      final activeRows = await queryRows(
        _NotificationQueryBucket.activeStudied,
        cefr,
      );
      collectRows(activeRows, activeQuota);

      if (currentCount() < limit) {
        final newRows = await queryRows(
          _NotificationQueryBucket.newItems,
          cefr,
        );
        collectRows(newRows, limit);
      }

      if (currentCount() < limit && activeRows.isNotEmpty) {
        collectRows(activeRows, limit);
      }

      if (currentCount() < limit) {
        final allRows = await queryRows(
          _NotificationQueryBucket.allActive,
          cefr,
        );
        collectRows(allRows, limit);
      }
    }

    await runForCefr(cefrFilter);
    if (currentCount() == 0 && cefrFilter.isNotEmpty) {
      await runForCefr(const []);
    }
  }

  /// Selects a small set of mastered, non-due words for random spot-check
  /// notifications so high-frequency reminders also verify long-term memory.
  Future<List<NotificationVocabulary>> selectSpotChecksForNotification({
    int limit = 4,
    List<String>? preferredCefr,
    DateTime? now,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    try {
      final prefs = await _loadNotificationPrefs(database);
      final cefrFilter = preferredCefr != null
          ? _normalizeCefrList(preferredCefr)
          : prefs.preferredCefr;
      final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
      final recentCutoff = nowMs - 3 * FsrsScheduler.msPerDay;
      final lp = database.learningProgress;
      final cefrPredicate = _buildCefrPredicate(database, cefrFilter);

      Expression<bool> whereExpr =
          lp.learningStep.isNull() &
          lp.status.equals('mastered') &
          lp.dueAtMs.isNotNull() &
          lp.dueAtMs.isBiggerThanValue(nowMs) &
          (lp.lastSpotCheckAtMs.isNull() |
              lp.lastSpotCheckAtMs.isSmallerThanValue(recentCutoff)) &
          database.senses.isActive.equals(1) &
          database.headwords.isArchived.equals(0);
      if (cefrPredicate != null) {
        whereExpr = whereExpr & cefrPredicate;
      }

      final rows =
          await (database.select(lp).join([
                  innerJoin(
                    database.senses,
                    database.senses.id.equalsExp(lp.studyItemId),
                  ),
                  innerJoin(
                    database.headwords,
                    database.headwords.id.equalsExp(database.senses.headwordId),
                  ),
                ])
                ..where(whereExpr)
                ..orderBy([
                  OrderingTerm.asc(lp.lastSpotCheckAtMs),
                  OrderingTerm.asc(lp.lastReviewedAtMs),
                  OrderingTerm.random(),
                ])
                ..limit(limit * 2))
              .get();

      final seenHw = <String>{};
      final raw = <NotificationVocabulary>[];
      for (final row in rows) {
        if (raw.length >= limit) break;
        final sense = row.readTable(database.senses);
        final hw = row.readTable(database.headwords);
        final prog = row.readTable(lp);
        if (!seenHw.add(hw.id)) continue;
        final meaning = (sense.meaningVi?.trim().isNotEmpty == true)
            ? sense.meaningVi!.trim()
            : sense.definitionEn.trim();
        raw.add(
          NotificationVocabulary(
            headwordId: hw.id,
            studyItemId: sense.id,
            spelling: hw.spelling,
            ipa: null,
            meaning: meaning,
            cefrLevel: (sense.cefrLevel ?? hw.cefrLevel)?.trim().toUpperCase(),
            mnemonic: prog.mnemonic,
            status: prog.status,
            isLeech: prog.isLeech == 1,
            isSpotCheck: true,
          ),
        );
      }

      return await _hydrateNotificationMetadata(database, raw);
    } catch (e) {
      debugPrint('selectSpotChecksForNotification failed: $e');
      return const [];
    }
  }

  Future<List<NotificationVocabulary>> selectVocabulariesForNotification({
    int limit = 50,
    List<String>? preferredCefr,
    List<String>? preferredTags,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    try {
      final prefs = await _loadNotificationPrefs(database);
      final cefrFilter = preferredCefr != null
          ? _normalizeCefrList(preferredCefr)
          : prefs.preferredCefr;
      final tagIds = await _loadTaggedStudyItemIds(
        database,
        preferredTags ?? prefs.preferredTags,
      );
      final fetchLimit = limit * 3;

      final rawItems = <NotificationVocabulary>[];
      final seenHeadwordIds = <String>{};

      void collectRows(List<TypedResult> rows, int maxCount) {
        for (final row in rows) {
          if (rawItems.length >= maxCount) break;
          final sense = row.readTable(database.senses);
          final headword = row.readTable(database.headwords);
          if (!seenHeadwordIds.add(headword.id)) continue;
          final prog = row.readTableOrNull(database.learningProgress);

          final meaning = (sense.meaningVi?.trim().isNotEmpty == true)
              ? sense.meaningVi!.trim()
              : sense.definitionEn.trim();
          final effectiveCefr = (sense.cefrLevel?.trim().isNotEmpty == true)
              ? sense.cefrLevel!.trim().toUpperCase()
              : headword.cefrLevel?.trim().toUpperCase();

          rawItems.add(
            NotificationVocabulary(
              headwordId: headword.id,
              studyItemId: sense.id,
              spelling: headword.spelling,
              ipa: null,
              meaning: meaning,
              cefrLevel: effectiveCefr,
              mnemonic: prog?.mnemonic,
              status: prog?.status ?? 'new',
              isLeech: prog?.isLeech == 1,
            ),
          );
        }
      }

      await _collectBucketsWithFallback(
        limit: limit,
        cefrFilter: cefrFilter,
        activeRatio: _activeRatioForFocusMode(prefs.studyFocusMode),
        queryRows: (bucket, cefr) async {
          if (bucket == _NotificationQueryBucket.newItems &&
              tagIds.isNotEmpty) {
            final tagged = await _queryVocabRows(
              database: database,
              bucket: bucket,
              cefrFilter: cefr,
              fetchLimit: fetchLimit,
              preferredTagItemIds: tagIds,
            );
            if (tagged.length >= limit) return tagged;
            final rest = await _queryVocabRows(
              database: database,
              bucket: bucket,
              cefrFilter: cefr,
              fetchLimit: fetchLimit,
            );
            return [...tagged, ...rest];
          }
          return _queryVocabRows(
            database: database,
            bucket: bucket,
            cefrFilter: cefr,
            fetchLimit: fetchLimit,
          );
        },
        collectRows: collectRows,
        currentCount: () => rawItems.length,
      );

      if (rawItems.isEmpty) return const [];
      return await _hydrateNotificationMetadata(database, rawItems);
    } catch (e, st) {
      debugPrint(
        'NotificationService selectVocabulariesForNotification failed: $e\n$st',
      );
      return const [];
    }
  }

  /// Bulk-hydrates IPA pronunciations, example sentences, and inflections so
  /// notifications can render rich BigText and Cloze prompts in 3 fast queries.
  Future<List<NotificationVocabulary>> _hydrateNotificationMetadata(
    AppDatabase database,
    List<NotificationVocabulary> items,
  ) async {
    if (items.isEmpty) return items;

    final headwordIds = items
        .where((i) => !i.isPhrase)
        .map((i) => i.headwordId)
        .toSet()
        .toList();
    final studyItemIds = items
        .map((i) => i.studyItemId)
        .whereType<String>()
        .toSet()
        .toList();

    final pronMap = <String, String?>{};
    final inflectionMap = <String, List<String>>{};
    if (headwordIds.isNotEmpty) {
      final pronRows = await (database.select(
        database.pronunciations,
      )..where((p) => p.headwordId.isIn(headwordIds))).get();
      for (final p in pronRows) {
        final hwId = p.headwordId;
        if (hwId == null || p.ipa == null || p.ipa!.trim().isEmpty) continue;
        final current = pronMap[hwId];
        if (current == null ||
            p.accent.toLowerCase() == 'uk' ||
            p.accent.toLowerCase() == 'gb') {
          pronMap[hwId] = p.ipa;
        }
      }

      final infRows = await (database.select(
        database.inflections,
      )..where((inf) => inf.headwordId.isIn(headwordIds))).get();
      for (final inf in infRows) {
        inflectionMap.putIfAbsent(inf.headwordId, () => []).add(inf.form);
      }
    }

    final exampleMap = <String, ({String en, String? vi})>{};
    if (studyItemIds.isNotEmpty) {
      final exRows =
          await (database.select(database.examples)
                ..where((e) => e.studyItemId.isIn(studyItemIds))
                ..orderBy([(e) => OrderingTerm(expression: e.sortOrder)]))
              .get();
      for (final e in exRows) {
        exampleMap.putIfAbsent(
          e.studyItemId,
          () => (en: e.englishText, vi: e.vietnameseText),
        );
      }
    }

    return [
      for (final item in items)
        NotificationVocabulary(
          headwordId: item.headwordId,
          studyItemId: item.studyItemId,
          spelling: item.spelling,
          ipa: item.isPhrase ? null : (item.ipa ?? pronMap[item.headwordId]),
          meaning: item.meaning,
          cefrLevel: item.cefrLevel,
          isPhrase: item.isPhrase,
          exampleEn: item.studyItemId == null
              ? item.exampleEn
              : (item.exampleEn ?? exampleMap[item.studyItemId!]?.en),
          exampleVi: item.studyItemId == null
              ? item.exampleVi
              : (item.exampleVi ?? exampleMap[item.studyItemId!]?.vi),
          mnemonic: item.mnemonic,
          inflections: item.isPhrase
              ? const []
              : (inflectionMap[item.headwordId] ?? item.inflections),
          status: item.status,
          isLeech: item.isLeech,
          isSpotCheck: item.isSpotCheck,
        ),
    ];
  }

  Expression<bool>? _buildPhraseCefrPredicate(
    AppDatabase database,
    List<String> cefrFilter,
  ) {
    if (cefrFilter.isEmpty) return null;
    return database.phraseSenses.cefrLevel.isIn(cefrFilter) |
        (database.phraseSenses.cefrLevel.isNull() &
            database.phrases.cefrLevel.isIn(cefrFilter));
  }

  Future<List<TypedResult>> _queryPhraseRows({
    required AppDatabase database,
    required _NotificationQueryBucket bucket,
    required List<String> cefrFilter,
    required int fetchLimit,
  }) {
    final cefrPredicate = _buildPhraseCefrPredicate(database, cefrFilter);
    final lp = database.learningProgress;

    if (bucket != _NotificationQueryBucket.allActive) {
      final statusExpr = bucket == _NotificationQueryBucket.activeStudied
          ? lp.status.isIn(const ['learning', 'review'])
          : lp.status.equals('new');
      Expression<bool> whereExpr =
          statusExpr &
          database.phraseSenses.isActive.equals(1) &
          database.phrases.isArchived.equals(0);
      if (cefrPredicate != null) {
        whereExpr = whereExpr & cefrPredicate;
      }

      final orderTerms = bucket == _NotificationQueryBucket.activeStudied
          ? [
              OrderingTerm.desc(lp.isLeech),
              OrderingTerm.desc(lp.learningStep),
              OrderingTerm.desc(lp.lapses),
              OrderingTerm.asc(lp.dueAtMs),
              OrderingTerm.random(),
            ]
          : [OrderingTerm.random()];

      final query =
          database.select(lp).join([
              innerJoin(
                database.phraseSenses,
                database.phraseSenses.id.equalsExp(lp.studyItemId),
              ),
              innerJoin(
                database.phrases,
                database.phrases.id.equalsExp(database.phraseSenses.phraseId),
              ),
            ])
            ..where(whereExpr)
            ..orderBy(orderTerms)
            ..limit(fetchLimit);
      return query.get();
    }

    Expression<bool> whereExpr =
        database.phraseSenses.isActive.equals(1) &
        database.phrases.isArchived.equals(0);
    if (cefrPredicate != null) {
      whereExpr = whereExpr & cefrPredicate;
    }

    final query =
        database.select(database.phraseSenses).join([
            innerJoin(
              database.phrases,
              database.phrases.id.equalsExp(database.phraseSenses.phraseId),
            ),
            leftOuterJoin(
              lp,
              lp.studyItemId.equalsExp(database.phraseSenses.id),
            ),
          ])
          ..where(whereExpr)
          ..orderBy([OrderingTerm.random()])
          ..limit(fetchLimit);
    return query.get();
  }

  Future<List<NotificationVocabulary>> selectPhrasesForNotification({
    int limit = 15,
    List<String>? preferredCefr,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    try {
      final prefs = await _loadNotificationPrefs(database);
      final cefrFilter = preferredCefr != null
          ? _normalizeCefrList(preferredCefr)
          : prefs.preferredCefr;
      final fetchLimit = limit * 3;

      final results = <NotificationVocabulary>[];
      final seenPhraseIds = <String>{};

      void collectRows(List<TypedResult> rows, int maxCount) {
        for (final row in rows) {
          if (results.length >= maxCount) break;
          final ps = row.readTable(database.phraseSenses);
          final phrase = row.readTable(database.phrases);
          if (!seenPhraseIds.add(phrase.id)) continue;
          final prog = row.readTableOrNull(database.learningProgress);

          final meaning = (ps.meaningVi?.trim().isNotEmpty == true)
              ? ps.meaningVi!.trim()
              : ps.definitionEn.trim();
          final effectiveCefr = (ps.cefrLevel?.trim().isNotEmpty == true)
              ? ps.cefrLevel!.trim().toUpperCase()
              : phrase.cefrLevel?.trim().toUpperCase();

          results.add(
            NotificationVocabulary(
              headwordId: phrase.id,
              studyItemId: ps.id,
              spelling: phrase.phrase,
              ipa: null,
              meaning: meaning,
              cefrLevel: effectiveCefr,
              isPhrase: true,
              mnemonic: prog?.mnemonic,
              status: prog?.status ?? 'new',
              isLeech: prog?.isLeech == 1,
            ),
          );
        }
      }

      await _collectBucketsWithFallback(
        limit: limit,
        cefrFilter: cefrFilter,
        activeRatio: _activeRatioForFocusMode(prefs.studyFocusMode),
        queryRows: (bucket, cefr) => _queryPhraseRows(
          database: database,
          bucket: bucket,
          cefrFilter: cefr,
          fetchLimit: fetchLimit,
        ),
        collectRows: collectRows,
        currentCount: () => results.length,
      );

      return await _hydrateNotificationMetadata(database, results);
    } catch (e, st) {
      debugPrint(
        'NotificationService selectPhrasesForNotification failed: $e\n$st',
      );
      return const [];
    }
  }

  Future<List<NotificationVocabulary>> selectMixedItemsForNotification({
    int limit = 40,
    List<String>? preferredCefr,
    bool? includeIdioms,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    final prefs = await _loadNotificationPrefs(database);
    final cefr = preferredCefr ?? prefs.preferredCefr;
    final useIdioms = includeIdioms ?? prefs.includeIdioms;

    // Reserve ~12% for mastered spot-checks when mastered items exist.
    final spotQuota = limit >= 8 ? (limit * 0.12).round().clamp(1, 5) : 0;
    final spotChecks = spotQuota > 0
        ? await selectSpotChecksForNotification(
            limit: spotQuota,
            preferredCefr: cefr,
          )
        : const <NotificationVocabulary>[];
    final remaining = (limit - spotChecks.length).clamp(0, limit);

    if (!useIdioms) {
      final vocabs = remaining > 0
          ? await selectVocabulariesForNotification(
              limit: remaining,
              preferredCefr: cefr,
            )
          : const <NotificationVocabulary>[];
      return [...vocabs, ...spotChecks];
    }

    final phraseQuota = remaining >= 4
        ? (remaining / 4).round().clamp(1, remaining ~/ 2)
        : (remaining > 0 ? 1 : 0);
    final phrases = phraseQuota > 0
        ? await selectPhrasesForNotification(
            limit: phraseQuota,
            preferredCefr: cefr,
          )
        : const <NotificationVocabulary>[];
    final vocabLimit = (remaining - phrases.length).clamp(0, remaining);
    final vocabs = vocabLimit > 0
        ? await selectVocabulariesForNotification(
            limit: vocabLimit,
            preferredCefr: cefr,
          )
        : const <NotificationVocabulary>[];

    final combined = <NotificationVocabulary>[
      ...vocabs,
      ...phrases,
      ...spotChecks,
    ]..shuffle(Random());
    return combined;
  }

  Future<NotificationVocabulary?> _getRandomDueVocabulary() async {
    final list = await selectMixedItemsForNotification(limit: 4);
    if (list.isEmpty) return null;
    return list[Random().nextInt(list.length)];
  }

  Future<void> _cancelPendingReminders() async {
    if (_isDesktop) return;
    try {
      await _plugin.cancelAllPendingNotifications();
      return;
    } catch (e) {
      debugPrint('cancelAllPendingNotifications failed, falling back: $e');
    }

    try {
      final pending = await _plugin.pendingNotificationRequests();
      await Future.wait([
        for (final req in pending)
          if (req.id >= 100 && req.id < 9999) _plugin.cancel(id: req.id),
      ]);
    } catch (e) {
      debugPrint('Cancel pending reminders fallback failed: $e');
    }
  }

  Future<void> _syncAndroidBackgroundJobs({
    required bool enabled,
    List<DateTime> upcoming = const [],
  }) async {
    if (!_isAndroid) return;
    int? refillDelayMs;
    if (enabled && upcoming.isNotEmpty) {
      final refillIndex = ((upcoming.length * 3) ~/ 4).clamp(
        0,
        upcoming.length - 1,
      );
      final rawDelayMs = upcoming[refillIndex]
          .difference(DateTime.now())
          .inMilliseconds;
      const minRefillDelayMs = 15 * 60 * 1000;
      refillDelayMs = rawDelayMs < minRefillDelayMs
          ? minRefillDelayMs
          : rawDelayMs;
    }
    try {
      await _backgroundChannel.invokeMethod<void>('syncBackgroundJobs', {
        'enabled': enabled,
        'refillDelayMs': ?refillDelayMs,
      });
    } catch (e) {
      debugPrint('NotificationService _syncAndroidBackgroundJobs failed: $e');
    }
  }

  Future<void> recordScheduledNotifications(
    List<({String studyItemId, int scheduledAtMs})> entries, {
    bool replaceFuture = false,
    DateTime? now,
  }) async {
    final database = db;
    if (database == null) return;

    try {
      final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
      final cutoffMs = nowMs - const Duration(days: 7).inMilliseconds;

      final merged = <({String id, int at})>[];
      final seenPairs = <String>{};

      void addEntry(String id, int at) {
        if (id.isEmpty || at < cutoffMs) return;
        final key = '$id|$at';
        if (seenPairs.add(key)) {
          merged.add((id: id, at: at));
        }
      }

      final existingRow =
          await (database.select(database.userSettings)
                ..where((s) => s.key.equals(notificationLogSettingKey)))
              .getSingleOrNull();

      if (existingRow != null) {
        final decoded = json.decode(existingRow.valueJson);
        if (decoded is List) {
          for (final raw in decoded) {
            if (raw is! Map) continue;
            final id = raw['id'];
            final at = raw['at'];
            if (id is! String || at is! int) continue;
            if (replaceFuture && at > nowMs) continue;
            addEntry(id, at);
          }
        }
      }

      for (final entry in entries) {
        addEntry(entry.studyItemId, entry.scheduledAtMs);
      }

      merged.sort((a, b) => a.at.compareTo(b.at));
      final trimmed = merged.length > 300
          ? merged.sublist(merged.length - 300)
          : merged;

      final payloadJson = json.encode([
        for (final item in trimmed) {'id': item.id, 'at': item.at},
      ]);

      await database
          .into(database.userSettings)
          .insertOnConflictUpdate(
            UserSettingsCompanion.insert(
              key: notificationLogSettingKey,
              valueJson: payloadJson,
              updatedAtMs: nowMs,
            ),
          );
    } catch (e) {
      debugPrint('NotificationService recordScheduledNotifications failed: $e');
    }
  }

  /// Schedules reminders only if pending notifications have dropped below half
  /// of the platform's target batch size.
  Future<int?> rescheduleFromCronIfNeeded({
    required String cronExpression,
    required String title,
    required String body,
    String? payload,
    List<String>? preferredCefr,
    List<String>? preferredGrammarCefr,
    bool? includeIdioms,
    bool? includeGrammar,
    bool? spacedRepetition,
  }) async {
    final targetCount = defaultOccurrencesCount;
    final threshold = targetCount ~/ 2;
    if (_isDesktop) {
      _desktopTimers.removeWhere((t) => !t.isActive);
      if (_desktopTimers.length >= threshold) return null;
    } else {
      try {
        final pending = await _plugin.pendingNotificationRequests();
        if (pending.length >= threshold) return null;
      } catch (e) {
        debugPrint('pendingNotificationRequests check failed: $e');
      }
    }

    return scheduleFromCron(
      cronExpression: cronExpression,
      title: title,
      body: body,
      occurrencesToSchedule: targetCount,
      payload: payload,
      preferredCefr: preferredCefr,
      preferredGrammarCefr: preferredGrammarCefr,
      includeIdioms: includeIdioms,
      includeGrammar: includeGrammar,
      spacedRepetition: spacedRepetition,
    );
  }

  /// Schedules notifications based on a standard Cron expression or multiple upcoming slots
  Future<int> scheduleFromCron({
    required String cronExpression,
    required String title,
    required String body,
    int? occurrencesToSchedule,
    String? payload,
    List<String>? preferredCefr,
    List<String>? preferredGrammarCefr,
    bool? includeIdioms,
    bool? includeGrammar,
    bool? spacedRepetition,
  }) async {
    try {
      if (CronParser.validate(cronExpression) != null) {
        debugPrint('Invalid cron expression for scheduling: $cronExpression');
        return 0;
      }

      final count = occurrencesToSchedule ?? defaultOccurrencesCount;

      _clearDesktopTimers();
      await _cancelPendingReminders();

      final upcoming = CronParser.nextOccurrences(cronExpression, count: count);

      final database = db;
      final storedPrefs = database != null
          ? await _loadNotificationPrefs(database)
          : (
              dailyGoal: 10,
              preferredCefr: const <String>[],
              preferredGrammarCefr: const <String>[],
              preferredTags: const <String>[],
              includeIdioms: true,
              includeGrammar: true,
              spacedRepetition: true,
              activeRecall: true,
              pauseOnGoalReached: false,
              studyFocusMode: 'balanced',
            );
      final useIdioms = includeIdioms ?? storedPrefs.includeIdioms;
      final useGrammar = includeGrammar ?? storedPrefs.includeGrammar;
      final useSpaced = spacedRepetition ?? storedPrefs.spacedRepetition;
      final useActiveRecall = storedPrefs.activeRecall;
      final cefr = preferredCefr ?? storedPrefs.preferredCefr;
      final grammarCefr =
          preferredGrammarCefr ?? storedPrefs.preferredGrammarCefr;

      var effectiveUpcoming = upcoming;
      if (storedPrefs.pauseOnGoalReached &&
          database != null &&
          storedPrefs.dailyGoal > 0) {
        final todayProgress = await ReviewRepository(database)
            .getDailyStudyProgress();
        if (todayProgress.reviewedToday >= storedPrefs.dailyGoal) {
          final nowDt = DateTime.now();
          effectiveUpcoming = upcoming
              .where(
                (dt) =>
                    dt.year != nowDt.year ||
                    dt.month != nowDt.month ||
                    dt.day != nowDt.day,
              )
              .toList();
        }
      }

      List<ScheduledNotificationSlot> spacedSlots = const [];
      List<NotificationVocabulary> flatPool = const [];
      List<NotificationVocabulary> selectedItems = const [];
      final random = Random();
      String? lastHeadwordId;

      if (useSpaced) {
        final uniqueTarget = (count / 3).ceil().clamp(8, count);
        final items = await selectMixedItemsForNotification(
          limit: uniqueTarget,
          preferredCefr: cefr,
          includeIdioms: useIdioms,
        );
        selectedItems = items;
        spacedSlots = buildSpacedNotificationSchedule(
          items,
          slotCount: effectiveUpcoming.length,
        );
      } else {
        final items = await selectMixedItemsForNotification(
          limit: count,
          preferredCefr: cefr,
          includeIdioms: useIdioms,
        );
        selectedItems = items;
        flatPool = List<NotificationVocabulary>.from(items)..shuffle(random);
      }

      final distractors = await _loadNotificationDistractors(
        database,
        preferredCefr: cefr,
        extraItems: selectedItems,
        limit: 80,
      );

      final grammarItems = (useGrammar && effectiveUpcoming.length >= 2)
          ? await selectGrammarItemsForNotification(
              limit: (effectiveUpcoming.length / 5).ceil().clamp(1, 10),
              preferredCefr: grammarCefr,
              activeRecall: useActiveRecall,
            )
          : const <NotificationGrammarItem>[];
      var grammarCursor = 0;

      // Ending-sound (-ed / -s/-es) and word-stress quizzes interleaved lightly
      // (~10% of slots) when active recall is enabled.
      final pronunciationPool = useActiveRecall
          ? ([...EndingSoundItem.edItems, ...EndingSoundItem.sEsItems]
                  ..shuffle(random))
                .map(NotificationPronunciationItem.fromEnding)
                .toList()
          : const <NotificationPronunciationItem>[];
      var pronunciationCursor = 0;

      final wordStressPool = useActiveRecall
          ? (List<WordStressItem>.from(WordStressItem.items)..shuffle(random))
                .map(NotificationWordStressItem.fromWordStress)
                .toList()
          : const <NotificationWordStressItem>[];
      var wordStressCursor = 0;
      var pronunciationSlotCounter = 0;

      // Irregular-verb (V1-V2-V3) quizzes interleaved lightly (~7% of slots)
      // when grammar + active recall are enabled.
      final irregularPool = (useGrammar && useActiveRecall)
          ? (List<IrregularVerbDrillItem>.from(IrregularVerbDrillItem.items)
                  ..shuffle(random))
                .map(
                  (item) => NotificationIrregularVerbItem.fromDrill(
                    item,
                    random: random,
                  ),
                )
                .toList()
          : const <NotificationIrregularVerbItem>[];
      var irregularCursor = 0;

      int scheduledCount = 0;
      final isDesktop = _isDesktop;
      var canUseExactAlarms = true;
      if (!isDesktop) {
        try {
          final androidImpl = _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
          if (androidImpl != null) {
            canUseExactAlarms =
                (await androidImpl.canScheduleExactNotifications()) ?? true;
          }
        } catch (_) {
          canUseExactAlarms = false;
        }
      }
      final scheduledEntries = <({String studyItemId, int scheduledAtMs})>[];

      for (int i = 0; i < effectiveUpcoming.length; i++) {
        final targetDt = effectiveUpcoming[i];
        final notifId = 100 + i;

        // Interleave grammar reminders on ~20% of slots (every 5th slot, starting
        // at slot 2 when >= 3 slots exist, or slot 1 if 2 slots).
        final isGrammarSlot =
            grammarItems.isNotEmpty &&
            ((effectiveUpcoming.length >= 3 && i % 5 == 2) ||
                (effectiveUpcoming.length == 2 && i == 1));
        final grammarItem = isGrammarSlot
            ? grammarItems[grammarCursor++ % grammarItems.length]
            : null;

        final isPronunciationSlot =
            grammarItem == null &&
            (pronunciationPool.isNotEmpty || wordStressPool.isNotEmpty) &&
            effectiveUpcoming.length >= 5 &&
            i % 9 == 4;
        NotificationPronunciationItem? pronunciationItem;
        NotificationWordStressItem? wordStressItem;
        if (isPronunciationSlot) {
          final pickStress =
              wordStressPool.isNotEmpty &&
              (pronunciationPool.isEmpty || pronunciationSlotCounter.isOdd);
          pronunciationSlotCounter++;
          if (pickStress) {
            wordStressItem =
                wordStressPool[wordStressCursor++ % wordStressPool.length];
          } else {
            pronunciationItem =
                pronunciationPool[pronunciationCursor++ %
                    pronunciationPool.length];
          }
        }

        final isIrregularSlot =
            grammarItem == null &&
            pronunciationItem == null &&
            wordStressItem == null &&
            irregularPool.isNotEmpty &&
            effectiveUpcoming.length >= 7 &&
            i % 13 == 6;
        final irregularItem = isIrregularSlot
            ? irregularPool[irregularCursor++ % irregularPool.length]
            : null;

        NotificationVocabulary? vocabulary;
        int? exposureNumber;
        int? totalExposures;

        if (grammarItem == null &&
            pronunciationItem == null &&
            wordStressItem == null &&
            irregularItem == null) {
          if (useSpaced && i < spacedSlots.length) {
            final slot = spacedSlots[i];
            vocabulary = slot.item;
            exposureNumber = slot.exposureNumber;
            totalExposures = slot.totalExposures;
          } else if (flatPool.isNotEmpty) {
            if (flatPool.length >= effectiveUpcoming.length) {
              vocabulary = flatPool[i];
            } else {
              final idx = i % flatPool.length;
              if (i > 0 && idx == 0) {
                flatPool.shuffle(random);
                if (flatPool.length > 1 &&
                    flatPool.first.headwordId == lastHeadwordId) {
                  final swap = flatPool[0];
                  flatPool[0] = flatPool[1];
                  flatPool[1] = swap;
                }
              }
              vocabulary = flatPool[idx];
              lastHeadwordId = vocabulary.headwordId;
            }
          }
        }

        final resolvedStyle = vocabulary?.resolveCardStyle(
          exposureNumber: exposureNumber,
        );
        final style = resolvedStyle == null
            ? null
            : (!useActiveRecall &&
                      resolvedStyle != NotificationCardStyle.spotCheck
                  ? NotificationCardStyle.intro
                  : resolvedStyle);
        final quiz = grammarItem != null
            ? grammarItem.quiz
            : (pronunciationItem != null
                  ? pronunciationItem.quiz
                  : (wordStressItem != null
                        ? wordStressItem.quiz
                        : (irregularItem != null
                              ? irregularItem.quiz
                              : (vocabulary != null &&
                                        vocabulary.studyItemId != null &&
                                        style != null &&
                                        style != NotificationCardStyle.intro
                                    ? buildNotificationQuizOptions(
                                        item: vocabulary,
                                        style: style,
                                        distractors: distractors,
                                        random: random,
                                      )
                                    : null))));
        final notificationTitle = grammarItem != null
            ? grammarItem.buildNotificationTitle()
            : (pronunciationItem != null
                  ? pronunciationItem.buildNotificationTitle()
                  : (wordStressItem != null
                        ? wordStressItem.buildNotificationTitle()
                        : (irregularItem != null
                              ? irregularItem.buildNotificationTitle()
                              : (vocabulary == null
                                    ? title
                                    : vocabulary.buildNotificationTitle(
                                        style: style,
                                      )))));
        final notificationBody = grammarItem != null
            ? grammarItem.buildNotificationBody()
            : (pronunciationItem != null
                  ? pronunciationItem.buildNotificationBody()
                  : (wordStressItem != null
                        ? wordStressItem.buildNotificationBody()
                        : (irregularItem != null
                              ? irregularItem.buildNotificationBody()
                              : (vocabulary == null
                                    ? body
                                    : vocabulary.buildNotificationBody(
                                        exposureNumber: exposureNumber,
                                        totalExposures: totalExposures,
                                        style: style,
                                        quiz: quiz,
                                      )))));
        final expandedBody = grammarItem != null
            ? grammarItem.buildExpandedBigText()
            : (pronunciationItem != null
                  ? pronunciationItem.buildExpandedBigText()
                  : (wordStressItem != null
                        ? wordStressItem.buildExpandedBigText()
                        : (irregularItem != null
                              ? irregularItem.buildExpandedBigText()
                              : (vocabulary == null
                                    ? body
                                    : vocabulary.buildExpandedBigText(
                                        exposureNumber: exposureNumber,
                                        totalExposures: totalExposures,
                                        style: style,
                                        quiz: quiz,
                                      )))));
        final notificationPayload = grammarItem != null
            ? grammarItem.buildPayload()
            : (pronunciationItem != null
                  ? pronunciationItem.buildPayload()
                  : (wordStressItem != null
                        ? wordStressItem.buildPayload()
                        : (irregularItem != null
                              ? irregularItem.buildPayload()
                              : (vocabulary == null
                                    ? payload
                                    : vocabulary.buildPayload(
                                        style: style,
                                        correctChoiceIndex: quiz?.correctIndex,
                                      )))));

        var slotScheduled = false;
        if (isDesktop) {
          // On Desktop platforms, zonedSchedule is not supported by plugins. Use in-memory timers.
          final delay = targetDt.difference(DateTime.now());
          if (!delay.isNegative) {
            late final Timer timer;
            timer = Timer(delay, () async {
              _desktopTimers.remove(timer);
              try {
                await _plugin.show(
                  id: notifId,
                  title: notificationTitle,
                  body: notificationBody,
                  notificationDetails: _buildNotificationDetails(
                    bigText: expandedBody,
                    quizOptions: quiz,
                  ),
                  payload: notificationPayload,
                );
              } catch (e) {
                debugPrint('Desktop scheduled reminder error: $e');
              }
            });
            _desktopTimers.add(timer);
            slotScheduled = true;
          }
        } else {
          // On Mobile (Android / iOS): Use zonedSchedule with precise timestamp
          final tzTarget = tz.TZDateTime.from(targetDt, tz.local);
          final primaryMode = canUseExactAlarms
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle;

          try {
            await _plugin.zonedSchedule(
              id: notifId,
              title: notificationTitle,
              body: _bodyFor(notificationBody, expandedBody),
              scheduledDate: tzTarget,
              notificationDetails: _buildNotificationDetails(
                bigText: expandedBody,
                quizOptions: quiz,
              ),
              androidScheduleMode: primaryMode,
              payload: notificationPayload,
            );
            slotScheduled = true;
          } catch (e) {
            if (primaryMode == AndroidScheduleMode.exactAllowWhileIdle) {
              canUseExactAlarms = false;
              debugPrint(
                'Exact alarm scheduling failed for item $i, retrying with inexact: $e',
              );
              try {
                await _plugin.zonedSchedule(
                  id: notifId,
                  title: notificationTitle,
                  body: _bodyFor(notificationBody, expandedBody),
                  scheduledDate: tzTarget,
                  notificationDetails: _buildNotificationDetails(
                    bigText: expandedBody,
                    quizOptions: quiz,
                  ),
                  androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                  payload: notificationPayload,
                );
                slotScheduled = true;
              } catch (e2) {
                debugPrint('Failed to schedule item $i at $targetDt: $e2');
              }
            } else {
              debugPrint('Failed to schedule item $i at $targetDt: $e');
            }
          }
        }

        if (slotScheduled) {
          scheduledCount++;
          final studyItemId = vocabulary?.studyItemId;
          if (studyItemId != null) {
            scheduledEntries.add((
              studyItemId: studyItemId,
              scheduledAtMs: targetDt.millisecondsSinceEpoch,
            ));
          }
        }
      }

      await recordScheduledNotifications(scheduledEntries, replaceFuture: true);
      await _syncAndroidBackgroundJobs(enabled: true, upcoming: upcoming);

      debugPrint(
        'Successfully scheduled $scheduledCount notifications for cron $cronExpression',
      );
      return scheduledCount;
    } catch (e, st) {
      debugPrint('NotificationService scheduleFromCron failed: $e\n$st');
      return 0;
    }
  }

  Future<void> cancelAll() async {
    _clearDesktopTimers();
    await _syncAndroidBackgroundJobs(enabled: false);
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('NotificationService cancelAll failed: $e');
    }
  }
}
