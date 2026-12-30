import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vien/features/speaking/data/dialogue_repository.dart';
import 'package:vien/features/speaking/domain/sentence_cleaner.dart';

void main() {
  group('cleanSentenceForSpeaking', () {
    test('strips dictionary frame prefixes while preserving full sentences', () {
      expect(
        cleanSentenceForSpeaking(
          'admire somebody/something, I really admire your enthusiasm.',
        ),
        'I really admire your enthusiasm.',
      );
      expect(
        cleanSentenceForSpeaking('add something, Next add the flour.'),
        'Next add the flour.',
      );
      expect(
        cleanSentenceForSpeaking(
          "in somebody's absence, The decision was made in my absence (= while I was not there).",
        ),
        'The decision was made in my absence.',
      );
    });

    test('rejects dictionary fragments and slash templates', () {
      expect(cleanSentenceForSpeaking('high/low academic standards'), isNull);
      expect(cleanSentenceForSpeaking('a man/horse/unit'), isNull);
      expect(cleanSentenceForSpeaking('to abuse alcohol/drugs'), isNull);
      expect(cleanSentenceForSpeaking('too short'), isNull);
    });

    test('preserves natural sentences that contain the word somebody', () {
      expect(
        cleanSentenceForSpeaking(
          "There's almost always somebody at home in the evenings.",
        ),
        "There's almost always somebody at home in the evenings.",
      );
    });
  });

  group('DialogueRepository & dialogues.json', () {
    late DialogueRepository repo;

    setUp(() async {
      final raw = await File('assets/seed/speaking/dialogues.json').readAsString();
      repo = DialogueRepository(rawDialoguesJson: raw);
    });

    test('contains 45 valid unique dialogues covering A1-C1', () async {
      final all = await repo.getDialogues();
      expect(all, hasLength(45));
      expect(all.map((d) => d.id).toSet(), hasLength(45));

      final levels = all.map((d) => d.cefrLevel).toSet();
      expect(levels, {'A1', 'A2', 'B1', 'B2', 'C1'});

      for (final d in all) {
        expect(d.title, isNotEmpty);
        expect(d.titleVi, isNotEmpty);
        expect(d.keyExpressions, isNotEmpty);
        expect(d.lines.length, greaterThanOrEqualTo(6));
        final speakers = d.lines.map((l) => l.speaker).toSet();
        expect(speakers, {'A', 'B'}, reason: 'Dialogue ${d.id} must have A & B');
        for (final line in d.lines) {
          expect(line.en, isNotEmpty);
          expect(line.vi, isNotEmpty);
        }
      }
    });

    test('filters dialogues by CEFR level', () async {
      expect(await repo.getDialogues(cefrLevel: 'A1'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'A2'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'B1'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'B2'), hasLength(9));
      expect(await repo.getDialogues(cefrLevel: 'C1'), hasLength(9));
    });
  });
}
