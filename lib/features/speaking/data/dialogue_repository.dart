import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../domain/dialogue_models.dart';

class DialogueRepository {
  static const String _assetPath = 'assets/seed/speaking/dialogues.json';

  final String? _rawDialoguesJson;
  List<SpeakingDialogue>? _cached;

  DialogueRepository({this._rawDialoguesJson});

  Future<List<SpeakingDialogue>> getDialogues({String? cefrLevel}) async {
    if (_cached == null) {
      final raw = _rawDialoguesJson ?? await rootBundle.loadString(_assetPath);
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final list = decoded['dialogues'] as List<dynamic>? ?? const [];
      _cached = list
          .map((e) => SpeakingDialogue.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    if (cefrLevel == null || cefrLevel.trim().isEmpty) {
      return _cached!;
    }
    final target = cefrLevel.trim().toUpperCase();
    return _cached!
        .where((d) => d.cefrLevel.toUpperCase() == target)
        .toList();
  }
}
