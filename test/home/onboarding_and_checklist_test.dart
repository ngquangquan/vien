import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/notifications/notification_service.dart';
import 'package:vien/features/grammar/data/grammar_repository.dart';
import 'package:vien/features/home/domain/daily_checklist.dart';
import 'package:vien/features/home/presentation/home_screen.dart';
import 'package:vien/features/home/presentation/quick_onboarding_screen.dart';
import 'package:vien/features/phrases/data/phrases_repository.dart';
import 'package:vien/features/quiz/data/quiz_repository.dart';
import 'package:vien/features/reading/data/reading_repository.dart';
import 'package:vien/features/review/data/review_repository.dart';
import 'package:vien/features/settings/data/settings_repository.dart';
import 'package:vien/features/speaking/data/dialogue_repository.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/vocabulary/data/vocabulary_repository.dart';
import 'package:vien/features/writing/data/writing_repository.dart';

class _FakeNotificationService extends NotificationService {
  bool granted;
  bool nextRequestResult;
  int requestCalls = 0;
  int scheduleCalls = 0;
  int cancelCalls = 0;
  String? lastCron;

  _FakeNotificationService({
    this.granted = false,
    this.nextRequestResult = true,
  });

  @override
  Future<bool> hasNotificationPermission() async => granted;

  @override
  Future<bool> requestPermission({bool requestExactAlarms = false}) async {
    requestCalls++;
    granted = nextRequestResult;
    return granted;
  }

  @override
  Future<int> scheduleFromCron({
    required String cronExpression,
    required String title,
    required String body,
    int? occurrencesToSchedule,
    String? payload,
    List<String>? preferredCefr,
    List<String>? preferredGrammarCefr,
    bool? includeIdioms,
    bool? includeGrammar,
    bool? spacedRepetition,
  }) async {
    scheduleCalls++;
    lastCron = cronExpression;
    return 10;
  }

  @override
  Future<void> cancelAll() async {
    cancelCalls++;
  }
}

void main() {
  group('DailyChecklist & UserPreferences onboarding', () {
    test('buildDailyChecklist adapts 3 steps to each learningGoal and completion state', () {
      const baseActivity = DailyActivitySnapshot(
        reviewedToday: 5,
        dailyGoal: 10,
        didListeningToday: true,
        didSpeakingToday: false,
        didReadingToday: true,
        didGrammarToday: true,
        didWritingToday: true,
      );

      final comm = buildDailyChecklist(
        learningGoal: 'communication',
        activity: baseActivity,
      );
      expect(comm, hasLength(3));
      expect(comm.map((e) => e.action), [
        DailyChecklistAction.review,
        DailyChecklistAction.listening,
        DailyChecklistAction.speaking,
      ]);
      expect(comm[0].completed, isFalse);
      expect(comm[1].completed, isTrue);
      expect(comm[2].completed, isFalse);

      final work = buildDailyChecklist(
        learningGoal: 'work',
        activity: baseActivity,
      );
      expect(work.map((e) => e.action), [
        DailyChecklistAction.review,
        DailyChecklistAction.listening,
        DailyChecklistAction.writing,
      ]);
      expect(work[2].completed, isTrue);

      final exam = buildDailyChecklist(
        learningGoal: 'exam',
        activity: baseActivity,
      );
      expect(exam.map((e) => e.action), [
        DailyChecklistAction.review,
        DailyChecklistAction.grammar,
        DailyChecklistAction.reading,
      ]);
      expect(exam[1].completed, isTrue);
      expect(exam[2].completed, isTrue);

      final general = buildDailyChecklist(
        learningGoal: 'general',
        activity: baseActivity,
      );
      expect(general, hasLength(3));
      expect(general[1].completed, isTrue);
      expect(general[2].completed, isTrue);
    });

    test('isTimestampToday distinguishes today vs yesterday vs null', () {
      final ref = DateTime(2027, 1, 2, 15, 0);
      expect(isTimestampToday(null, now: ref), isFalse);
      expect(
        isTimestampToday(DateTime(2027, 1, 2, 8, 30).millisecondsSinceEpoch, now: ref),
        isTrue,
      );
      expect(
        isTimestampToday(DateTime(2027, 1, 1, 23, 59).millisecondsSinceEpoch, now: ref),
        isFalse,
      );
    });

    test('UserPreferences defaults new users to onboardingCompleted=false and legacy JSON to true', () {
      const fresh = UserPreferences();
      expect(fresh.onboardingCompleted, isFalse);
      expect(fresh.learningGoal, 'communication');

      final legacy = UserPreferences.fromJson({'dailyGoal': 12});
      expect(legacy.onboardingCompleted, isTrue);
      expect(legacy.dailyGoal, 12);

      final explicit = UserPreferences.fromJson({
        'onboardingCompleted': false,
        'learningGoal': 'work',
      });
      expect(explicit.onboardingCompleted, isFalse);
      expect(explicit.learningGoal, 'work');
    });
  });

  group('QuickOnboardingScreen & HomeScreen checklist widgets', () {
    late AppDatabase db;
    late VocabularyRepository vocabRepo;
    late PhrasesRepository phrasesRepo;
    late ReviewRepository reviewRepo;
    late QuizRepository quizRepo;
    late SettingsRepository settingsRepo;
    late SpeakingRepository speakingRepo;
    late GrammarRepository grammarRepo;
    late WritingRepository writingRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      vocabRepo = VocabularyRepository(db);
      phrasesRepo = PhrasesRepository(db);
      reviewRepo = ReviewRepository(db);
      quizRepo = QuizRepository(db, reviewRepo);
      settingsRepo = SettingsRepository(db);
      speakingRepo = SpeakingRepository(db);
      grammarRepo = GrammarRepository(db, rawLessonsJson: '{"lessons":[]}');
      writingRepo = WritingRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('QuickOnboardingScreen saves goal, CEFR, and pace on 360px phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: QuickOnboardingScreen(
            settingsRepo: settingsRepo,
            quizRepo: quizRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tiếng Anh công việc'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('B1').first);
      await tester.tap(find.text('B1').first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('20 phút · 25 lượt (Tăng tốc)'));
      await tester.tap(find.text('20 phút · 25 lượt (Tăng tốc)'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Lưu lộ trình & Bắt đầu học'));
      await tester.tap(find.text('Lưu lộ trình & Bắt đầu học'));
      await tester.pumpAndSettle();

      final saved = await settingsRepo.getPreferences();
      expect(saved.onboardingCompleted, isTrue);
      expect(saved.learningGoal, 'work');
      expect(saved.preferredCefr, ['B1']);
      expect(saved.preferredGrammarCefr, ['B1']);
      expect(saved.dailyGoal, 25);
      expect(saved.studyFocusMode, 'expand');
    });

    testWidgets('HomeScreen displays 30s onboarding banner and live 3-step checklist on 360px phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Record today's listening + writing activity so work checklist shows 2/3 done
      await speakingRepo.recordListeningClozeResult(accuracy: 0.9);
      await writingRepo.saveEntry(
        prompt: const WritingPrompt(targets: []),
        text: 'I am writing to share our weekly project update.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            vocabRepo: vocabRepo,
            phrasesRepo: phrasesRepo,
            reviewRepo: reviewRepo,
            quizRepo: quizRepo,
            settingsRepo: settingsRepo,
            speakingRepo: speakingRepo,
            grammarRepo: grammarRepo,
            readingRepo: ReadingRepository(db, rawPassagesJson: '{"passages":[]}'),
            dialogueRepo: DialogueRepository(rawDialoguesJson: '{"dialogues":[]}'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // New user sees 30s onboarding banner + daily 3-step checklist (1/3 done for communication: listening)
      expect(find.text('Thiết lập lộ trình 30 giây'), findsOneWidget);
      expect(find.text('Lộ trình 3 việc hôm nay'), findsOneWidget);
      expect(find.text('1/3 xong'), findsOneWidget);
      // Cloze attempt is reflected in Listening action card & 6-skill dashboard
      expect(find.text('0 chép · 1 điền từ'), findsOneWidget);
      expect(find.text('1 bài · TB 90%'), findsOneWidget);

      // Tap "Thiết lập ngay (30s)" -> switch goal to "Tiếng Anh công việc" -> save
      await tester.tap(find.text('Thiết lập ngay (30s)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tiếng Anh công việc'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lưu lộ trình & Bắt đầu học'));
      await tester.tap(find.text('Lưu lộ trình & Bắt đầu học'));
      await tester.pumpAndSettle();

      // Onboarding banner disappears and Work checklist reflects both Listening & Writing done today (2/3)
      expect(find.text('Thiết lập lộ trình 30 giây'), findsNothing);
      expect(find.text('2/3 xong'), findsOneWidget);
      expect(find.text('Tiếng Anh công việc'), findsOneWidget);

      // Flush Drift StreamBuilder timer cleanly
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets(
      'QuickOnboardingScreen saves notification preset and requests permission on save',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final fakeNotif = _FakeNotificationService(
          granted: false,
          nextRequestResult: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: QuickOnboardingScreen(
              settingsRepo: settingsRepo,
              quizRepo: quizRepo,
              notifService: fakeNotif,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('3 buổi (8h, 12h, 20h)'));
        await tester.tap(find.text('3 buổi (8h, 12h, 20h)'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Lưu lộ trình & Bắt đầu học'));
        await tester.tap(find.text('Lưu lộ trình & Bắt đầu học'));
        await tester.pumpAndSettle();

        final saved = await settingsRepo.getPreferences();
        expect(saved.dailyGoal, 15);
        expect(saved.studyFocusMode, 'balanced');
        expect(saved.reminderEnabled, isTrue);
        expect(saved.reminderCronExpression, '0 8,12,20 * * *');
        expect(saved.reminderFixedTimes, ['08:00', '12:00', '20:00']);
        expect(fakeNotif.requestCalls, 1);
        expect(fakeNotif.scheduleCalls, 1);
        expect(fakeNotif.lastCron, '0 8,12,20 * * *');
      },
    );

    testWidgets(
      'HomeScreen shows 1-tap notification permission banner when OS permission is missing',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // User already completed onboarding with reminders enabled, but OS permission not granted
        await settingsRepo.savePreferences(
          const UserPreferences(
            onboardingCompleted: true,
            reminderEnabled: true,
          ),
        );
        final fakeNotif = _FakeNotificationService(
          granted: false,
          nextRequestResult: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              vocabRepo: vocabRepo,
              phrasesRepo: phrasesRepo,
              reviewRepo: reviewRepo,
              quizRepo: quizRepo,
              settingsRepo: settingsRepo,
              notifService: fakeNotif,
              speakingRepo: speakingRepo,
              grammarRepo: grammarRepo,
              readingRepo: ReadingRepository(db, rawPassagesJson: '{"passages":[]}'),
              dialogueRepo: DialogueRepository(rawDialoguesJson: '{"dialogues":[]}'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chưa cấp quyền thông báo nhắc học'), findsOneWidget);
        expect(find.text('Cấp quyền ngay'), findsOneWidget);

        await tester.tap(find.text('Cấp quyền ngay'));
        await tester.pumpAndSettle();

        expect(fakeNotif.requestCalls, 1);
        expect(fakeNotif.scheduleCalls, 1);
        expect(find.text('Chưa cấp quyền thông báo nhắc học'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
