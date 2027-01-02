import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SpeakingCapabilities {
  final bool canRecord;
  final bool canRecognize;
  final bool hasPermission;

  const SpeakingCapabilities({
    required this.canRecord,
    required this.canRecognize,
    required this.hasPermission,
  });

  static const unsupported = SpeakingCapabilities(
    canRecord: false,
    canRecognize: false,
    hasPermission: false,
  );
}

class SpeakingService {
  static const String channelName = 'com.quarnstudio.vien/speaking';
  static const MethodChannel _channel = MethodChannel(channelName);

  void Function(String partial)? onSpeechPartial;
  void Function(String finalText)? onSpeechResult;
  void Function(String errorCode)? onSpeechError;
  void Function(double level)? onMicLevel;
  VoidCallback? onPlaybackComplete;

  bool _handlerBound = false;

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void _ensureHandler() {
    if (_handlerBound || !_isSupportedPlatform) return;
    _handlerBound = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onSpeechPartial':
          onSpeechPartial?.call(call.arguments as String? ?? '');
        case 'onSpeechResult':
          onSpeechResult?.call(call.arguments as String? ?? '');
        case 'onSpeechError':
          onSpeechError?.call(call.arguments as String? ?? '');
        case 'onMicLevel':
          final raw = (call.arguments as num?)?.toDouble() ?? 0.0;
          onMicLevel?.call(raw.clamp(0.0, 1.0));
        case 'onPlaybackComplete':
          onPlaybackComplete?.call();
      }
    });
  }

  Future<SpeakingCapabilities> getCapabilities() async {
    if (!_isSupportedPlatform) return SpeakingCapabilities.unsupported;
    _ensureHandler();
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getCapabilities',
      );
      if (res == null) return SpeakingCapabilities.unsupported;
      return SpeakingCapabilities(
        canRecord: res['canRecord'] as bool? ?? false,
        canRecognize: res['canRecognize'] as bool? ?? false,
        hasPermission: res['hasPermission'] as bool? ?? false,
      );
    } catch (_) {
      return SpeakingCapabilities.unsupported;
    }
  }

  Future<bool> requestMicPermission() async {
    if (!_isSupportedPlatform) return false;
    _ensureHandler();
    try {
      final granted = await _channel.invokeMethod<bool>('requestMicPermission');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startRecording() async {
    if (!_isSupportedPlatform) return false;
    _ensureHandler();
    try {
      await _channel.invokeMethod<String>('startRecording');
      return true;
    } catch (e) {
      debugPrint('SpeakingService startRecording failed: $e');
      return false;
    }
  }

  Future<bool> stopRecording() async {
    if (!_isSupportedPlatform) return false;
    try {
      final hasFile = await _channel.invokeMethod<bool>('stopRecording');
      return hasFile ?? false;
    } catch (e) {
      debugPrint('SpeakingService stopRecording failed: $e');
      return false;
    }
  }

  Future<bool> playRecording() async {
    if (!_isSupportedPlatform) return false;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('playRecording');
      return true;
    } catch (e) {
      debugPrint('SpeakingService playRecording failed: $e');
      return false;
    }
  }

  Future<void> stopPlayback() async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('stopPlayback');
    } catch (_) {}
  }

  Future<bool> startListening({String locale = 'en-US'}) async {
    if (!_isSupportedPlatform) return false;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('startListening', {'locale': locale});
      return true;
    } catch (e) {
      debugPrint('SpeakingService startListening failed: $e');
      return false;
    }
  }

  Future<void> stopListening() async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('stopListening');
    } catch (_) {}
  }
}
