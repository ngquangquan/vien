import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../database/app_database.dart';
import 'cron_parser.dart';

class NotificationVocabulary {
  final String headwordId;
  final String spelling;
  final String? ipa;
  final String meaning;
  final String? cefrLevel;

  const NotificationVocabulary({
    required this.headwordId,
    required this.spelling,
    required this.ipa,
    required this.meaning,
    required this.cefrLevel,
  });

  String buildNotificationTitle() {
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

  String buildNotificationBody() {
    return meaning.trim();
  }
}

class NotificationService {
  static const String backgroundChannelName =
      'com.example.vien/reminder_reschedule';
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
        onDidReceiveNotificationResponse: (response) {
          if (onSelectNotification != null) {
            onSelectNotification(response.payload);
          }
        },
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
  }) {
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
    String body = 'Chúc bạn học từ vựng hiệu quả hôm nay! Hệ thống nhắc nhở hoạt động bình thường.',
  }) async {
    try {
      final vocabulary = await _getRandomDueVocabulary();
      final notificationTitle = vocabulary == null
          ? title
          : vocabulary.buildNotificationTitle();
      final notificationBody = vocabulary == null
          ? body
          : vocabulary.buildNotificationBody();
      final payload = vocabulary == null
          ? '/review'
          : 'vocabulary:${vocabulary.headwordId}';
      await _plugin.show(
        id: 9999,
        title: notificationTitle,
        body: notificationBody,
        notificationDetails: _buildNotificationDetails(
          bigText: notificationBody,
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('NotificationService sendTestNotification failed: $e');
    }
  }

  Future<List<String>> _loadPreferredCefr(AppDatabase database) async {
    try {
      final row = await (database.select(
        database.userSettings,
      )..where((s) => s.key.equals('user_preferences'))).getSingleOrNull();
      if (row == null) return const [];
      final decoded = json.decode(row.valueJson);
      if (decoded is! Map<String, dynamic>) return const [];
      final rawList = decoded['preferredCefr'];
      if (rawList is! List) return const [];
      return _normalizeCefrList(rawList.whereType<String>());
    } catch (e) {
      debugPrint('NotificationService _loadPreferredCefr failed: $e');
      return const [];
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

  Future<List<TypedResult>> _queryVocabRows({
    required AppDatabase database,
    required bool onlyDue,
    required List<String> cefrFilter,
    required int fetchLimit,
    required int nowMs,
  }) {
    final cefrPredicate = _buildCefrPredicate(database, cefrFilter);

    if (onlyDue) {
      Expression<bool> whereExpr =
          (database.learningProgress.dueAtMs.isNull() |
              database.learningProgress.dueAtMs.isSmallerOrEqualValue(nowMs)) &
          database.senses.isActive.equals(1) &
          database.headwords.isArchived.equals(0);
      if (cefrPredicate != null) {
        whereExpr = whereExpr & cefrPredicate;
      }

      final query =
          database.select(database.learningProgress).join([
              innerJoin(
                database.senses,
                database.senses.id.equalsExp(
                  database.learningProgress.studyItemId,
                ),
              ),
              innerJoin(
                database.headwords,
                database.headwords.id.equalsExp(database.senses.headwordId),
              ),
            ])
            ..where(whereExpr)
            ..orderBy([OrderingTerm.random()])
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
          ])
          ..where(whereExpr)
          ..orderBy([OrderingTerm.random()])
          ..limit(fetchLimit);
    return query.get();
  }

  Future<List<NotificationVocabulary>> selectVocabulariesForNotification({
    int limit = 50,
    List<String>? preferredCefr,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final cefrFilter = preferredCefr != null
          ? _normalizeCefrList(preferredCefr)
          : await _loadPreferredCefr(database);
      final fetchLimit = limit * 3;

      final candidates =
          <
            ({
              String headwordId,
              String spelling,
              String meaning,
              String? cefrLevel,
            })
          >[];
      final seenHeadwordIds = <String>{};

      void collectRows(List<TypedResult> rows) {
        for (final row in rows) {
          if (candidates.length >= limit) break;
          final sense = row.readTable(database.senses);
          final headword = row.readTable(database.headwords);
          if (!seenHeadwordIds.add(headword.id)) continue;

          final meaning = (sense.meaningVi?.trim().isNotEmpty == true)
              ? sense.meaningVi!.trim()
              : sense.definitionEn.trim();
          final effectiveCefr =
              (sense.cefrLevel?.trim().isNotEmpty == true)
              ? sense.cefrLevel!.trim().toUpperCase()
              : headword.cefrLevel?.trim().toUpperCase();

          candidates.add((
            headwordId: headword.id,
            spelling: headword.spelling,
            meaning: meaning,
            cefrLevel: effectiveCefr,
          ));
        }
      }

      // 1. Due items matching CEFR preference
      final dueRows = await _queryVocabRows(
        database: database,
        onlyDue: true,
        cefrFilter: cefrFilter,
        fetchLimit: fetchLimit,
        nowMs: nowMs,
      );
      collectRows(dueRows);

      // 2. Top up with other active words of the same CEFR level
      if (candidates.length < limit) {
        final activeRows = await _queryVocabRows(
          database: database,
          onlyDue: false,
          cefrFilter: cefrFilter,
          fetchLimit: fetchLimit,
          nowMs: nowMs,
        );
        collectRows(activeRows);
      }

      // 3. Only if the selected CEFR level(s) produced zero matches, fall back
      // to all levels so reminders still work.
      if (candidates.isEmpty && cefrFilter.isNotEmpty) {
        final anyDueRows = await _queryVocabRows(
          database: database,
          onlyDue: true,
          cefrFilter: const [],
          fetchLimit: fetchLimit,
          nowMs: nowMs,
        );
        collectRows(anyDueRows);

        if (candidates.length < limit) {
          final anyActiveRows = await _queryVocabRows(
            database: database,
            onlyDue: false,
            cefrFilter: const [],
            fetchLimit: fetchLimit,
            nowMs: nowMs,
          );
          collectRows(anyActiveRows);
        }
      }

      if (candidates.isEmpty) return const [];

      // Bulk fetch pronunciations for candidates
      final headwordIds = candidates.map((c) => c.headwordId).toSet().toList();
      final pronRows = await (database.select(
        database.pronunciations,
      )..where((p) => p.headwordId.isIn(headwordIds))).get();

      final pronMap = <String, String?>{};
      for (final p in pronRows) {
        final hwId = p.headwordId;
        if (hwId == null || p.ipa == null || p.ipa!.trim().isEmpty) continue;
        final current = pronMap[hwId];
        if (current == null) {
          pronMap[hwId] = p.ipa;
        } else if (p.accent.toLowerCase() == 'uk' ||
            p.accent.toLowerCase() == 'gb') {
          pronMap[hwId] = p.ipa;
        }
      }

      return candidates.map((c) {
        return NotificationVocabulary(
          headwordId: c.headwordId,
          spelling: c.spelling,
          ipa: pronMap[c.headwordId],
          meaning: c.meaning,
          cefrLevel: c.cefrLevel,
        );
      }).toList();
    } catch (e, st) {
      debugPrint(
        'NotificationService selectVocabulariesForNotification failed: $e\n$st',
      );
      return const [];
    }
  }

  Future<NotificationVocabulary?> _getRandomDueVocabulary() async {
    final list = await selectVocabulariesForNotification(limit: 1);
    if (list.isEmpty) return null;
    return list.first;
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

  /// Schedules reminders only if pending notifications have dropped below half
  /// of the platform's target batch size.
  Future<int?> rescheduleFromCronIfNeeded({
    required String cronExpression,
    required String title,
    required String body,
    String? payload,
    List<String>? preferredCefr,
  }) async {
    final targetCount = defaultOccurrencesCount;
    final threshold = targetCount ~/ 2;
    if (_isDesktop) {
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

      // Pre-fetch random vocabularies matching user's CEFR preference
      final dueVocabs = await selectVocabulariesForNotification(
        limit: count,
        preferredCefr: preferredCefr,
      );
      final random = Random();
      final pool = List<NotificationVocabulary>.from(dueVocabs)..shuffle(random);
      String? lastHeadwordId;

      int scheduledCount = 0;
      final isDesktop = _isDesktop;

      for (int i = 0; i < upcoming.length; i++) {
        final targetDt = upcoming[i];
        final notifId = 100 + i;

        NotificationVocabulary? vocabulary;
        if (pool.isNotEmpty) {
          if (pool.length >= upcoming.length) {
            vocabulary = pool[i];
          } else {
            final idx = i % pool.length;
            if (i > 0 && idx == 0) {
              pool.shuffle(random);
              if (pool.length > 1 && pool.first.headwordId == lastHeadwordId) {
                final swap = pool[0];
                pool[0] = pool[1];
                pool[1] = swap;
              }
            }
            vocabulary = pool[idx];
            lastHeadwordId = vocabulary.headwordId;
          }
        }

        final notificationTitle = vocabulary == null
            ? title
            : vocabulary.buildNotificationTitle();
        final notificationBody = vocabulary == null
            ? body
            : vocabulary.buildNotificationBody();
        final notificationPayload = vocabulary == null
            ? payload
            : 'vocabulary:${vocabulary.headwordId}';

        if (isDesktop) {
          // On Desktop platforms, zonedSchedule is not supported by plugins. Use in-memory timers.
          final delay = targetDt.difference(DateTime.now());
          if (!delay.isNegative) {
            final timer = Timer(delay, () async {
              try {
                await _plugin.show(
                  id: notifId,
                  title: notificationTitle,
                  body: notificationBody,
                  notificationDetails: _buildNotificationDetails(
                    bigText: notificationBody,
                  ),
                  payload: notificationPayload,
                );
              } catch (e) {
                debugPrint('Desktop scheduled reminder error: $e');
              }
            });
            _desktopTimers.add(timer);
            scheduledCount++;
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
                bigText: notificationBody,
              ),
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              payload: notificationPayload,
            );
            scheduledCount++;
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
                  bigText: notificationBody,
                ),
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                payload: notificationPayload,
              );
              scheduledCount++;
            } catch (e2) {
              debugPrint('Failed to schedule item $i at $targetDt: $e2');
            }
          }
        }
      }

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
