import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'core/notifications/notification_service.dart';
import 'features/settings/data/settings_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );

  final db = AppDatabase();
  final notifService = NotificationService(db: db);

  runApp(EnglishLearningApp(db: db, notifService: notifService));
}

@pragma('vm:entry-point')
Future<void> backgroundRescheduleReminders() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase();
  final settingsRepo = SettingsRepository(db);
  final notifService = NotificationService(db: db);

  try {
    final prefs = await settingsRepo.getPreferences();
    await notifService.initialize();

    if (prefs.reminderEnabled) {
      if (await notifService.hasNotificationPermission()) {
        await notifService.scheduleFromCron(
          cronExpression: prefs.reminderCronExpression,
          title: 'Đã đến giờ học từ vựng!',
          body: 'Dành vài phút ôn tập từ vựng và làm trắc nghiệm hôm nay nhé.',
          payload: '/review',
          preferredCefr: prefs.preferredCefr,
          preferredGrammarCefr: prefs.preferredGrammarCefr,
          includeIdioms: prefs.reminderIncludeIdioms,
          includeGrammar: prefs.reminderIncludeGrammar,
          spacedRepetition: prefs.reminderSpacedRepetition,
        );
      }
    } else {
      await notifService.cancelAll();
    }
  } catch (e, st) {
    debugPrint('backgroundRescheduleReminders failed: $e\n$st');
  } finally {
    await db.close();
    try {
      await const MethodChannel(
        NotificationService.backgroundChannelName,
      ).invokeMethod<void>('complete');
    } catch (_) {}
  }
}
