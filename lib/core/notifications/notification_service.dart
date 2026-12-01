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
  final String? studyItemId;
  final String spelling;
  final String? ipa;
  final String meaning;
  final String? cefrLevel;
  final bool isPhrase;

  const NotificationVocabulary({
    required this.headwordId,
    this.studyItemId,
    required this.spelling,
    required this.ipa,
    required this.meaning,
    required this.cefrLevel,
    this.isPhrase = false,
  });

  String get notificationPayload =>
      isPhrase ? 'phrase:$headwordId' : 'vocabulary:$headwordId';

  String buildNotificationTitle() {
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

  String buildNotificationBody({int? exposureNumber, int? totalExposures}) {
    final trimmed = meaning.trim();
    if (exposureNumber != null &&
        totalExposures != null &&
        exposureNumber > 1) {
      return '[Ôn lại $exposureNumber/$totalExposures] $trimmed';
    }
    return trimmed;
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

    for (var expIdx = 0; expIdx < offsets.length; expIdx++) {
      final target = baseIdx + offsets[expIdx];
      if (target >= slotCount) continue;

      int? chosenIdx;
      int? fallbackIdx;
      for (var idx = target; idx < slotCount; idx++) {
        if (slots[idx] != null) continue;
        fallbackIdx ??= idx;
        final prevSame = idx > 0 && slots[idx - 1]?.item.headwordId == item.headwordId;
        final nextSame =
            idx + 1 < slotCount && slots[idx + 1]?.item.headwordId == item.headwordId;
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
          totalExposures: offsets.length,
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

class NotificationService {
  static const String backgroundChannelName =
      'com.example.vien/reminder_reschedule';
  static const String notificationLogSettingKey = 'notification_schedule_log_v1';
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
          : vocabulary.notificationPayload;
      await _plugin.show(
        id: 9999,
        title: notificationTitle,
        body: notificationBody,
        notificationDetails: _buildNotificationDetails(
          bigText: notificationBody,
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

  Future<({List<String> preferredCefr, bool includeIdioms, bool spacedRepetition})>
  _loadNotificationPrefs(AppDatabase database) async {
    try {
      final row = await (database.select(
        database.userSettings,
      )..where((s) => s.key.equals('user_preferences'))).getSingleOrNull();
      if (row == null) {
        return (
          preferredCefr: const <String>[],
          includeIdioms: true,
          spacedRepetition: true,
        );
      }
      final decoded = json.decode(row.valueJson);
      if (decoded is! Map<String, dynamic>) {
        return (
          preferredCefr: const <String>[],
          includeIdioms: true,
          spacedRepetition: true,
        );
      }
      final rawList = decoded['preferredCefr'];
      final cefr = rawList is List
          ? _normalizeCefrList(rawList.whereType<String>())
          : const <String>[];
      return (
        preferredCefr: cefr,
        includeIdioms: decoded['reminderIncludeIdioms'] as bool? ?? true,
        spacedRepetition: decoded['reminderSpacedRepetition'] as bool? ?? true,
      );
    } catch (e) {
      debugPrint('NotificationService _loadNotificationPrefs failed: $e');
      return (
        preferredCefr: const <String>[],
        includeIdioms: true,
        spacedRepetition: true,
      );
    }
  }

  Future<List<String>> _loadPreferredCefr(AppDatabase database) async {
    final prefs = await _loadNotificationPrefs(database);
    return prefs.preferredCefr;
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
    required _NotificationQueryBucket bucket,
    required List<String> cefrFilter,
    required int fetchLimit,
  }) {
    final cefrPredicate = _buildCefrPredicate(database, cefrFilter);

    if (bucket != _NotificationQueryBucket.allActive) {
      final statusExpr = bucket == _NotificationQueryBucket.activeStudied
          ? database.learningProgress.status.isIn(const ['learning', 'review'])
          : database.learningProgress.status.equals('new');
      Expression<bool> whereExpr =
          statusExpr &
          database.senses.isActive.equals(1) &
          database.headwords.isArchived.equals(0);
      if (cefrPredicate != null) {
        whereExpr = whereExpr & cefrPredicate;
      }

      final orderTerms = bucket == _NotificationQueryBucket.activeStudied
          ? [
              OrderingTerm.desc(database.learningProgress.lapses),
              OrderingTerm.asc(database.learningProgress.dueAtMs),
              OrderingTerm.random(),
            ]
          : [OrderingTerm.random()];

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
    ) queryRows,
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

  Future<List<NotificationVocabulary>> selectVocabulariesForNotification({
    int limit = 50,
    List<String>? preferredCefr,
  }) async {
    final database = db;
    if (database == null || limit <= 0) return const [];

    try {
      final cefrFilter = preferredCefr != null
          ? _normalizeCefrList(preferredCefr)
          : await _loadPreferredCefr(database);
      final fetchLimit = limit * 3;

      final candidates =
          <
            ({
              String headwordId,
              String studyItemId,
              String spelling,
              String meaning,
              String? cefrLevel,
            })
          >[];
      final seenHeadwordIds = <String>{};

      void collectRows(List<TypedResult> rows, int maxCount) {
        for (final row in rows) {
          if (candidates.length >= maxCount) break;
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
            studyItemId: sense.id,
            spelling: headword.spelling,
            meaning: meaning,
            cefrLevel: effectiveCefr,
          ));
        }
      }

      await _collectBucketsWithFallback(
        limit: limit,
        cefrFilter: cefrFilter,
        queryRows: (bucket, cefr) => _queryVocabRows(
          database: database,
          bucket: bucket,
          cefrFilter: cefr,
          fetchLimit: fetchLimit,
        ),
        collectRows: collectRows,
        currentCount: () => candidates.length,
      );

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
          studyItemId: c.studyItemId,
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

    if (bucket != _NotificationQueryBucket.allActive) {
      final statusExpr = bucket == _NotificationQueryBucket.activeStudied
          ? database.learningProgress.status.isIn(const ['learning', 'review'])
          : database.learningProgress.status.equals('new');
      Expression<bool> whereExpr =
          statusExpr &
          database.phraseSenses.isActive.equals(1) &
          database.phrases.isArchived.equals(0);
      if (cefrPredicate != null) {
        whereExpr = whereExpr & cefrPredicate;
      }

      final orderTerms = bucket == _NotificationQueryBucket.activeStudied
          ? [
              OrderingTerm.desc(database.learningProgress.lapses),
              OrderingTerm.asc(database.learningProgress.dueAtMs),
              OrderingTerm.random(),
            ]
          : [OrderingTerm.random()];

      final query =
          database.select(database.learningProgress).join([
              innerJoin(
                database.phraseSenses,
                database.phraseSenses.id.equalsExp(
                  database.learningProgress.studyItemId,
                ),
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
      final cefrFilter = preferredCefr != null
          ? _normalizeCefrList(preferredCefr)
          : await _loadPreferredCefr(database);
      final fetchLimit = limit * 3;

      final results = <NotificationVocabulary>[];
      final seenPhraseIds = <String>{};

      void collectRows(List<TypedResult> rows, int maxCount) {
        for (final row in rows) {
          if (results.length >= maxCount) break;
          final ps = row.readTable(database.phraseSenses);
          final phrase = row.readTable(database.phrases);
          if (!seenPhraseIds.add(phrase.id)) continue;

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

      return results;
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

    if (!useIdioms) {
      return selectVocabulariesForNotification(
        limit: limit,
        preferredCefr: cefr,
      );
    }

    final phraseQuota = limit >= 4 ? (limit / 4).round().clamp(1, limit ~/ 2) : 1;
    final phrases = await selectPhrasesForNotification(
      limit: phraseQuota,
      preferredCefr: cefr,
    );
    final vocabLimit = (limit - phrases.length).clamp(0, limit);
    final vocabs = vocabLimit > 0
        ? await selectVocabulariesForNotification(
            limit: vocabLimit,
            preferredCefr: cefr,
          )
        : const <NotificationVocabulary>[];

    final combined = <NotificationVocabulary>[...vocabs, ...phrases]
      ..shuffle(Random());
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
              preferredCefr: const <String>[],
              includeIdioms: true,
              spacedRepetition: true,
            );
      final useIdioms = includeIdioms ?? storedPrefs.includeIdioms;
      final useSpaced = spacedRepetition ?? storedPrefs.spacedRepetition;
      final cefr = preferredCefr ?? storedPrefs.preferredCefr;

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
          slotCount: upcoming.length,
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

      for (int i = 0; i < upcoming.length; i++) {
        final targetDt = upcoming[i];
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
          if (flatPool.length >= upcoming.length) {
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

        final notificationTitle = vocabulary == null
            ? title
            : vocabulary.buildNotificationTitle();
        final notificationBody = vocabulary == null
            ? body
            : vocabulary.buildNotificationBody(
                exposureNumber: exposureNumber,
                totalExposures: totalExposures,
              );
        final notificationPayload = vocabulary == null
            ? payload
            : vocabulary.notificationPayload;

        var slotScheduled = false;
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
                bigText: notificationBody,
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
                  bigText: notificationBody,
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
