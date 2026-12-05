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

import '../../features/review/data/review_repository.dart';
import '../../features/review/domain/cloze_helper.dart';
import '../../features/review/domain/fsrs_scheduler.dart';
import '../database/app_database.dart';
import 'cron_parser.dart';

/// How a vocabulary notification prompts the learner.
enum NotificationCardStyle {
  /// First exposure: shows word, IPA, meaning, example, and mnemonic.
  intro,

  /// Active recall: shows word/IPA and asks the learner to recall its meaning.
  recallMeaning,

  /// Active recall in context: masks the word inside an example sentence.
  cloze,

  /// Random confirmation of an already mastered word.
  spotCheck,
}

/// Parsed payload attached to vocabulary/phrase notifications.
class NotificationPayload {
  final bool isPhrase;
  final String targetId;
  final String? studyItemId;
  final bool isRecall;
  final bool isSpotCheck;

  const NotificationPayload({
    required this.isPhrase,
    required this.targetId,
    this.studyItemId,
    this.isRecall = false,
    this.isSpotCheck = false,
  });

  static NotificationPayload? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split('|');
    final head = parts.first;

    bool isPhrase;
    String targetId;
    if (head.startsWith('vocabulary:')) {
      isPhrase = false;
      targetId = head.substring('vocabulary:'.length);
    } else if (head.startsWith('phrase:')) {
      isPhrase = true;
      targetId = head.substring('phrase:'.length);
    } else {
      return null;
    }
    if (targetId.isEmpty) return null;

    String? studyItemId;
    var isRecall = false;
    var isSpotCheck = false;
    for (final segment in parts.skip(1)) {
      if (segment.startsWith('item:')) {
        final v = segment.substring('item:'.length);
        if (v.isNotEmpty) studyItemId = v;
      } else if (segment.startsWith('mode:')) {
        final mode = segment.substring('mode:'.length);
        isSpotCheck = mode == 'spot';
        isRecall = mode == 'recall' || mode == 'spot';
      }
    }

    return NotificationPayload(
      isPhrase: isPhrase,
      targetId: targetId,
      studyItemId: studyItemId,
      isRecall: isRecall,
      isSpotCheck: isSpotCheck,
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

  String buildPayload({NotificationCardStyle? style}) {
    final base = isPhrase ? 'phrase:$headwordId' : 'vocabulary:$headwordId';
    if (studyItemId == null || studyItemId!.isEmpty) return base;
    final resolved = style ?? resolveCardStyle();
    final mode = switch (resolved) {
      NotificationCardStyle.spotCheck => 'spot',
      NotificationCardStyle.recallMeaning ||
      NotificationCardStyle.cloze => 'recall',
      NotificationCardStyle.intro => 'intro',
    };
    return '$base|item:$studyItemId|mode:$mode';
  }

  /// Picks an appropriate active-recall style based on exposure count and
  /// memory state: first exposure teaches the word; later exposures test it.
  NotificationCardStyle resolveCardStyle({int? exposureNumber}) {
    if (isSpotCheck) return NotificationCardStyle.spotCheck;
    final exp = exposureNumber ?? 1;
    final hasCloze =
        exampleEn != null &&
        maskTargetWordDetail(
              exampleEn!,
              spelling,
              inflections: inflections,
            ) !=
            null;
    if (status == 'new' && exp <= 1) {
      return NotificationCardStyle.intro;
    }
    if (hasCloze && (exp >= 3 || status == 'review' || isLeech)) {
      return NotificationCardStyle.cloze;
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
      NotificationCardStyle.spotCheck => '🔍 Kiểm tra chéo: ${_formattedWordTitle()}',
      NotificationCardStyle.cloze =>
        isPhrase ? '💬 Điền cụm từ còn thiếu' : '✏️ Điền từ còn thiếu',
      NotificationCardStyle.intro ||
      NotificationCardStyle.recallMeaning =>
        isLeech ? '⚠️ ${_formattedWordTitle()}' : _formattedWordTitle(),
    };
  }

  String buildNotificationBody({
    int? exposureNumber,
    int? totalExposures,
    NotificationCardStyle? style,
  }) {
    final trimmed = meaning.trim();
    final prefix =
        (exposureNumber != null &&
            totalExposures != null &&
            exposureNumber > 1)
        ? '[Ôn lại $exposureNumber/$totalExposures] '
        : '';

    final effective = style ?? NotificationCardStyle.intro;
    switch (effective) {
      case NotificationCardStyle.intro:
        return '$prefix$trimmed';

      case NotificationCardStyle.recallMeaning:
        return '${prefix}Bạn còn nhớ nghĩa? Chạm để kiểm tra hoặc chọn bên dưới.';

      case NotificationCardStyle.cloze:
        final masked = exampleEn == null
            ? null
            : maskTargetWordDetail(
                exampleEn!,
                spelling,
                inflections: inflections,
              );
        if (masked == null) {
          return '${prefix}Bạn còn nhớ nghĩa? Chạm để kiểm tra hoặc chọn bên dưới.';
        }
        return '$prefix"${masked.maskedSentence}" (Nghĩa: $trimmed)';

      case NotificationCardStyle.spotCheck:
        return 'Bạn vẫn nhớ chắc từ đã thuộc này chứ? Chọn Nhớ rồi / Quên hoặc chạm để kiểm tra.';
    }
  }

  /// Expanded body for Android BigTextStyle: adds example context & mnemonic
  /// without spoiling the answer on active-recall notifications.
  String buildExpandedBigText({
    int? exposureNumber,
    int? totalExposures,
    NotificationCardStyle? style,
  }) {
    final effective = style ?? NotificationCardStyle.intro;
    final lines = <String>[
      buildNotificationBody(
        exposureNumber: exposureNumber,
        totalExposures: totalExposures,
        style: effective,
      ),
    ];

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

/// Top-level background callback for interactive notification action buttons
/// ("Nhớ rồi ✓" / "Quên • Ôn lại") when the app is closed.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  final actionId = response.actionId;
  if (actionId == null || actionId.isEmpty) return;

  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  try {
    final service = NotificationService(db: db);
    await service.handleNotificationAction(
      actionId: actionId,
      payload: response.payload,
      input: response.input,
    );
  } catch (e, st) {
    debugPrint('notificationTapBackground failed: $e\n$st');
  } finally {
    await db.close();
  }
}

class NotificationService {
  static const String backgroundChannelName =
      'com.example.vien/reminder_reschedule';
  static const String notificationLogSettingKey = 'notification_schedule_log_v1';
  static const String actionRememberedId = 'action_remembered';
  static const String actionForgotId = 'action_forgot';
  static const String actionInlineReplyId = 'action_inline_reply';
  static const MethodChannel _backgroundChannel = MethodChannel(
    backgroundChannelName,
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;
  final AppDatabase? db;
  final List<Timer> _desktopTimers = [];

  NotificationService({this.db});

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

  void _clearDesktopTimers() {
    for (final timer in _desktopTimers) {
      timer.cancel();
    }
    _desktopTimers.clear();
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
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const windowsSettings = WindowsInitializationSettings(
        appName: 'Vien',
        appUserModelId: 'com.vien.app',
        guid: '3c19d4b0-3118-4b71-9c6f-6821d3f9b231',
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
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
              input: response.input,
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

      // Create Android Notification Channel with max importance
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidImpl != null) {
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
      }

      _isInitialized = true;
    } catch (e, st) {
      debugPrint('NotificationService initialize failed: $e\n$st');
    }
  }

  /// Processes interactive notification actions ("Nhớ rồi ✓", "Quên • Ôn lại",
  /// and Android inline typed reply) directly against the local database.
  Future<bool> handleNotificationAction({
    required String actionId,
    required String? payload,
    String? input,
  }) async {
    final database = db;
    if (database == null) return false;
    final parsed = NotificationPayload.parse(payload);
    final studyItemId = parsed?.studyItemId;
    if (studyItemId == null || studyItemId.isEmpty) return false;

    final repo = ReviewRepository(database);
    final now = DateTime.now().millisecondsSinceEpoch;

    Future<void> recordSpotCheckPass() async {
      await database.transaction(() async {
        await (database.update(database.learningProgress)
              ..where((p) => p.studyItemId.equals(studyItemId)))
            .write(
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

    if (actionId == actionInlineReplyId) {
      final typed = input?.trim() ?? '';
      if (typed.isEmpty) return false;
      final candidate = await repo.getCandidateByStudyItemId(studyItemId);
      if (candidate == null) return false;
      final verdict = judgeTypedAnswer(
        typed,
        candidate.title,
        acceptedForms: candidate.inflections,
      );
      if (verdict != TypedAnswerVerdict.wrong) {
        if (parsed!.isSpotCheck) {
          await recordSpotCheckPass();
        } else {
          await repo.submitReviewResult(
            studyItemId: studyItemId,
            quality: verdict == TypedAnswerVerdict.exact ? 5 : 3,
            studyMode: 'notification',
            isCorrect: 1,
            learningStep: const Value(null),
          );
        }
      } else {
        await repo.submitReviewResult(
          studyItemId: studyItemId,
          quality: 1,
          studyMode: parsed!.isSpotCheck ? 'spot_check' : 'notification',
          isCorrect: 0,
          learningStep: const Value(2),
          spotCheckAtMs: parsed.isSpotCheck ? now : null,
        );
      }
      return true;
    }

    if (actionId == actionRememberedId) {
      if (parsed!.isSpotCheck) {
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
      return true;
    }

    if (actionId == actionForgotId) {
      await repo.submitReviewResult(
        studyItemId: studyItemId,
        quality: 1,
        studyMode: parsed!.isSpotCheck ? 'spot_check' : 'notification',
        isCorrect: 0,
        learningStep: const Value(2),
        spotCheckAtMs: parsed.isSpotCheck ? now : null,
      );
      return true;
    }

    return false;
  }

  Future<String?> getLaunchPayload() async {
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp != true) return null;
    return launchDetails?.notificationResponse?.payload;
  }

  Future<bool> requestPermission() async {
    try {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidImpl != null) {
        final areEnabled = await androidImpl.areNotificationsEnabled();
        if (areEnabled == false) {
          final granted = await androidImpl.requestNotificationsPermission();
          return granted ?? false;
        }
        try {
          await androidImpl.requestExactAlarmsPermission();
        } catch (_) {}
        return areEnabled ?? true;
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
    bool includeActions = false,
    bool includeInlineReply = false,
  }) {
    final actions = !includeActions
        ? null
        : <AndroidNotificationAction>[
            const AndroidNotificationAction(
              actionRememberedId,
              'Nhớ rồi ✓',
              showsUserInterface: false,
              cancelNotification: true,
            ),
            const AndroidNotificationAction(
              actionForgotId,
              'Quên • Ôn lại',
              showsUserInterface: false,
              cancelNotification: true,
            ),
            if (includeInlineReply)
              const AndroidNotificationAction(
                actionInlineReplyId,
                'Gõ trả lời',
                showsUserInterface: false,
                cancelNotification: true,
                inputs: <AndroidNotificationActionInput>[
                  AndroidNotificationActionInput(
                    label: 'Nhập từ tiếng Anh...',
                  ),
                ],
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
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      windows: const WindowsNotificationDetails(),
    );
  }

  /// Sends an immediate test notification for the user to verify permissions and appearance
  Future<void> sendTestNotification({
    String title = 'Nhắc nhở học tập (Thử nghiệm)',
    String body =
        'Chúc bạn học từ vựng hiệu quả hôm nay! Hệ thống nhắc nhở hoạt động bình thường.',
  }) async {
    try {
      final vocabulary = await _getRandomDueVocabulary();
      final style = vocabulary?.resolveCardStyle(exposureNumber: 1);
      final notificationTitle = vocabulary == null
          ? title
          : vocabulary.buildNotificationTitle(style: style);
      final notificationBody = vocabulary == null
          ? body
          : vocabulary.buildNotificationBody(style: style);
      final expandedBody = vocabulary == null
          ? body
          : vocabulary.buildExpandedBigText(style: style);
      final payload = vocabulary == null
          ? '/review'
          : vocabulary.buildPayload(style: style);
      await _plugin.show(
        id: 9999,
        title: notificationTitle,
        body: notificationBody,
        notificationDetails: _buildNotificationDetails(
          bigText: expandedBody,
          includeActions: vocabulary?.studyItemId != null,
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

  Future<
    ({
      int dailyGoal,
      List<String> preferredCefr,
      List<String> preferredTags,
      bool includeIdioms,
      bool spacedRepetition,
      bool activeRecall,
      bool inlineReply,
      bool pauseOnGoalReached,
    })
  >
  _loadNotificationPrefs(AppDatabase database) async {
    const defaults = (
      dailyGoal: 10,
      preferredCefr: <String>[],
      preferredTags: <String>[],
      includeIdioms: true,
      spacedRepetition: true,
      activeRecall: true,
      inlineReply: true,
      pauseOnGoalReached: false,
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
      final rawTags = decoded['preferredTags'];
      final tags = rawTags is List
          ? rawTags.whereType<String>().where((t) => t.isNotEmpty).toList()
          : const <String>[];
      return (
        dailyGoal: decoded['dailyGoal'] as int? ?? 10,
        preferredCefr: cefr,
        preferredTags: tags,
        includeIdioms: decoded['reminderIncludeIdioms'] as bool? ?? true,
        spacedRepetition: decoded['reminderSpacedRepetition'] as bool? ?? true,
        activeRecall: decoded['reminderActiveRecall'] as bool? ?? true,
        inlineReply: decoded['reminderInlineReply'] as bool? ?? true,
        pauseOnGoalReached:
            decoded['reminderPauseOnGoalReached'] as bool? ?? false,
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

  /// Collects items in priority order (~60% actively studied, ~40% new),
  /// filling any shortfall from remaining active or unstarted rows, and falling
  /// back across all CEFR levels only when [cefrFilter] yields zero matches.
  Future<void> _collectBucketsWithFallback({
    required int limit,
    required List<String> cefrFilter,
    required Future<List<TypedResult>> Function(
      _NotificationQueryBucket bucket,
      List<String> cefr,
    )
    queryRows,
    required void Function(List<TypedResult> rows, int maxCount) collectRows,
    required int Function() currentCount,
  }) async {
    final activeQuota = limit == 1 ? 1 : (limit * 0.6).round().clamp(1, limit);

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
            cefrLevel:
                (sense.cefrLevel ?? hw.cefrLevel)?.trim().toUpperCase(),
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
          final effectiveCefr =
              (sense.cefrLevel?.trim().isNotEmpty == true)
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

      final existingRow = await (database.select(
        database.userSettings,
      )..where((s) => s.key.equals(notificationLogSettingKey))).getSingleOrNull();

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
    bool? includeIdioms,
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
      includeIdioms: includeIdioms,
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
    bool? includeIdioms,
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

      final upcoming = CronParser.nextOccurrences(
        cronExpression,
        count: count,
      );

      final database = db;
      final storedPrefs = database != null
          ? await _loadNotificationPrefs(database)
          : (
              dailyGoal: 10,
              preferredCefr: const <String>[],
              preferredTags: const <String>[],
              includeIdioms: true,
              spacedRepetition: true,
              activeRecall: true,
              inlineReply: true,
              pauseOnGoalReached: false,
            );
      final useIdioms = includeIdioms ?? storedPrefs.includeIdioms;
      final useSpaced = spacedRepetition ?? storedPrefs.spacedRepetition;
      final useActiveRecall = storedPrefs.activeRecall;
      final useInlineReply = storedPrefs.inlineReply;
      final cefr = preferredCefr ?? storedPrefs.preferredCefr;

      var effectiveUpcoming = upcoming;
      if (storedPrefs.pauseOnGoalReached &&
          database != null &&
          storedPrefs.dailyGoal > 0) {
        final todayProgress = await ReviewRepository(
          database,
        ).getDailyStudyProgress();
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
      final random = Random();
      String? lastHeadwordId;

      if (useSpaced) {
        final uniqueTarget = (count / 3).ceil().clamp(8, count);
        final items = await selectMixedItemsForNotification(
          limit: uniqueTarget,
          preferredCefr: cefr,
          includeIdioms: useIdioms,
        );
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
        flatPool = List<NotificationVocabulary>.from(items)..shuffle(random);
      }

      int scheduledCount = 0;
      final isDesktop = _isDesktop;
      final scheduledEntries = <({String studyItemId, int scheduledAtMs})>[];

      for (int i = 0; i < effectiveUpcoming.length; i++) {
        final targetDt = effectiveUpcoming[i];
        final notifId = 100 + i;

        NotificationVocabulary? vocabulary;
        int? exposureNumber;
        int? totalExposures;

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

        final resolvedStyle = vocabulary?.resolveCardStyle(
          exposureNumber: exposureNumber,
        );
        final style = resolvedStyle == null
            ? null
            : (!useActiveRecall &&
                      resolvedStyle != NotificationCardStyle.spotCheck
                  ? NotificationCardStyle.intro
                  : resolvedStyle);
        final notificationTitle = vocabulary == null
            ? title
            : vocabulary.buildNotificationTitle(style: style);
        final notificationBody = vocabulary == null
            ? body
            : vocabulary.buildNotificationBody(
                exposureNumber: exposureNumber,
                totalExposures: totalExposures,
                style: style,
              );
        final expandedBody = vocabulary == null
            ? body
            : vocabulary.buildExpandedBigText(
                exposureNumber: exposureNumber,
                totalExposures: totalExposures,
                style: style,
              );
        final notificationPayload = vocabulary == null
            ? payload
            : vocabulary.buildPayload(style: style);
        final hasActions = vocabulary?.studyItemId != null;
        final allowInlineReply =
            hasActions &&
            useInlineReply &&
            style != null &&
            style != NotificationCardStyle.intro;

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
                    includeActions: hasActions,
                    includeInlineReply: allowInlineReply,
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

          try {
            await _plugin.zonedSchedule(
              id: notifId,
              title: notificationTitle,
              body: notificationBody,
              scheduledDate: tzTarget,
              notificationDetails: _buildNotificationDetails(
                bigText: expandedBody,
                includeActions: hasActions,
                includeInlineReply: allowInlineReply,
              ),
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              payload: notificationPayload,
            );
            slotScheduled = true;
          } catch (e) {
            debugPrint(
              'Exact alarm scheduling failed for item $i, retrying with inexact: $e',
            );
            try {
              await _plugin.zonedSchedule(
                id: notifId,
                title: notificationTitle,
                body: notificationBody,
                scheduledDate: tzTarget,
                notificationDetails: _buildNotificationDetails(
                  bigText: expandedBody,
                  includeActions: hasActions,
                  includeInlineReply: allowInlineReply,
                ),
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                payload: notificationPayload,
              );
              slotScheduled = true;
            } catch (e2) {
              debugPrint('Failed to schedule item $i at $targetDt: $e2');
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
