import '../../../../core/database/app_database.dart';

class SenseDetail {
  final Sense sense;
  final List<Example> examples;
  final List<Tag> tags;
  final LearningProgressData? progress;

  const SenseDetail({
    required this.sense,
    this.examples = const [],
    this.tags = const [],
    this.progress,
  });
}

class RelatedPhraseSummary {
  final Phrase phrase;
  final String? meaningVi;
  final String? definitionEn;

  const RelatedPhraseSummary({
    required this.phrase,
    this.meaningVi,
    this.definitionEn,
  });
}

class HeadwordDetail {
  final Headword headword;
  final List<Pronunciation> pronunciations;
  final List<Inflection> inflections;
  final List<SenseDetail> senses;

  const HeadwordDetail({
    required this.headword,
    this.pronunciations = const [],
    this.inflections = const [],
    this.senses = const [],
  });
}

enum LearningStatusFilter { all, unstarted, learning, leech, mastered }

class VocabularyFilter {
  final String? query;
  final List<String> cefrLevels;
  final List<String> partsOfSpeech;
  final List<String> tagIds;
  final bool? isFavorite;
  final bool onlyArchived;
  final LearningStatusFilter statusFilter;

  const VocabularyFilter({
    this.query,
    this.cefrLevels = const [],
    this.partsOfSpeech = const [],
    this.tagIds = const [],
    this.isFavorite,
    this.onlyArchived = false,
    this.statusFilter = LearningStatusFilter.all,
  });

  bool get hasActiveFilter =>
      (query != null && query!.trim().isNotEmpty) ||
      cefrLevels.isNotEmpty ||
      partsOfSpeech.isNotEmpty ||
      tagIds.isNotEmpty ||
      isFavorite != null ||
      onlyArchived ||
      statusFilter != LearningStatusFilter.all;
}
