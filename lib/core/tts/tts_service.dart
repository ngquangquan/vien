import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum TtsAccent {
  us('en-US', 'US'),
  uk('en-GB', 'UK');

  final String locale;
  final String label;
  const TtsAccent(this.locale, this.label);
}

class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;
  TtsService._internal();

  final FlutterTts _flutterTts = FlutterTts();
  bool _isInitialized = false;
  double _speechRate = 0.5; // Tốc độ chuẩn dễ nghe

  double get speechRate => _speechRate;

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      if (!kIsWeb) {
        if (Platform.isIOS) {
          await _flutterTts.setSharedInstance(true);
          await _flutterTts.setIosAudioCategory(
            // playback, not ambientSolo: must be audible with the silent
            // switch on. Bluetooth output is implicit for playback; the
            // allowBluetooth option is only valid with playAndRecord and
            // would make setCategory fail.
            IosTextToSpeechAudioCategory.playback,
            [IosTextToSpeechAudioCategoryOptions.mixWithOthers],
          );
        }
      }

      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(_speechRate);

      _flutterTts.setErrorHandler((msg) {
        debugPrint('TTS error: $msg');
      });

      _isInitialized = true;
    } catch (e) {
      debugPrint('Error initializing TTS: $e');
    }
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.1, 1.0);
    await _flutterTts.setSpeechRate(_speechRate);
  }

  Future<void> speak(
    String text, {
    TtsAccent accent = TtsAccent.us,
    double? customRate,
    String? languageOverride,
    double? pitch,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;

    if (!_isInitialized) {
      await initialize();
    }

    try {
      await _flutterTts.stop();
      await _flutterTts.setLanguage(languageOverride ?? accent.locale);
      await _flutterTts.setPitch((pitch ?? 1.0).clamp(0.5, 2.0));

      if (customRate != null) {
        await _flutterTts.setSpeechRate(customRate.clamp(0.1, 1.0));
      } else {
        await _flutterTts.setSpeechRate(_speechRate);
      }

      await _flutterTts.speak(cleanText);
    } catch (e) {
      debugPrint('TTS speak error: $e');
    }
  }

  /// Speaks [text] and awaits completion (with an adaptive safety timeout
  /// scaled to text length so longer paragraphs don't terminate prematurely).
  Future<void> speakAndWait(
    String text, {
    TtsAccent accent = TtsAccent.us,
    double? customRate,
    String? languageOverride,
    double? pitch,
    Duration? timeout,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;

    if (!_isInitialized) {
      await initialize();
    }

    final effectiveTimeout =
        timeout ??
        Duration(
          seconds: math.max(20, (cleanText.length / 5).ceil()).clamp(20, 90),
        );

    try {
      await _flutterTts.stop();
      await _flutterTts.awaitSpeakCompletion(true);
      await _flutterTts.setLanguage(languageOverride ?? accent.locale);
      await _flutterTts.setPitch((pitch ?? 1.0).clamp(0.5, 2.0));
      await _flutterTts.setSpeechRate(
        (customRate ?? _speechRate).clamp(0.1, 1.0),
      );
      await _flutterTts
          .speak(cleanText)
          .timeout(effectiveTimeout, onTimeout: () => 0);
    } catch (e) {
      debugPrint('TTS speakAndWait error: $e');
    } finally {
      try {
        await _flutterTts.awaitSpeakCompletion(false);
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    try {
      await _flutterTts.stop();
    } catch (e) {
      debugPrint('TTS stop error: $e');
    }
  }
}
