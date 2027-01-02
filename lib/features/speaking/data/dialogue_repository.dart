import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../domain/dialogue_models.dart';

class DialogueRepository {
  static const String _assetPath = 'assets/seed/speaking/dialogues.json';

  final String? _rawDialoguesJson;
  List<SpeakingDialogue>? _cached;

  DialogueRepository({this._rawDialoguesJson});

  Future<List<SpeakingDialogue>> _loadAll() async {
    if (_cached == null) {
      final raw = _rawDialoguesJson ?? await rootBundle.loadString(_assetPath);
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = decoded['dialogues'] as List<dynamic>? ?? const [];
      _cached = list
          .map((e) => SpeakingDialogue.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return _cached!;
  }

  Future<int> getTotalCount() async => (await _loadAll()).length;

  Future<List<SpeakingDialogue>> getDialogues({
    String? cefrLevel,
    String? topicCategory,
  }) async {
    Iterable<SpeakingDialogue> items = await _loadAll();

    if (cefrLevel != null && cefrLevel.trim().isNotEmpty) {
      final target = cefrLevel.trim().toUpperCase();
      items = items.where((d) => d.cefrLevel.toUpperCase() == target);
    }
    if (topicCategory != null && topicCategory.trim().isNotEmpty) {
      final targetCat = topicCategory.trim();
      items = items.where((d) => d.topicCategory == targetCat);
    }
    return items.toList();
  }
}
