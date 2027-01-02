import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/notifications/cron_parser.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/tts/tts_service.dart';
import '../../../core/utils/responsive.dart';
import '../../tags/data/tags_repository.dart';
import '../../tags/presentation/tags_screen.dart';
import '../data/settings_repository.dart';
import 'backup_screen.dart';
import 'reminder_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  final SettingsRepository settingsRepo;
  final TagsRepository tagsRepo;
  final BackupService backupService;
  final NotificationService notifService;
  final ValueListenable<int>? refreshListenable;

  const SettingsScreen({
    super.key,
    required this.settingsRepo,
    required this.tagsRepo,
    required this.backupService,
    required this.notifService,
    this.refreshListenable,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  UserPreferences _prefs = const UserPreferences();
  bool _hasNotifPermission = true;
  bool _requestingNotifPerm = false;
  bool _isLoading = true;

  final List<String> _cefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];
  final List<String> _grammarCefrOptions = ['A1', 'A2', 'B1', 'B2', 'C1'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.refreshListenable?.addListener(_onExternalRefresh);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        _prefs.reminderEnabled) {
      _refreshNotifPermission();
    }
  }

  Future<void> _refreshNotifPermission() async {
    final granted = await widget.notifService.hasNotificationPermission();
    if (!mounted || granted == _hasNotifPermission) return;
    setState(() => _hasNotifPermission = granted);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshListenable != widget.refreshListenable) {
      oldWidget.refreshListenable?.removeListener(_onExternalRefresh);
      widget.refreshListenable?.addListener(_onExternalRefresh);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.refreshListenable?.removeListener(_onExternalRefresh);
    super.dispose();
  }

  void _onExternalRefresh() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    final prefs = await widget.settingsRepo.getPreferences();
    var hasPerm = true;
    if (prefs.reminderEnabled) {
      hasPerm = await widget.notifService.hasNotificationPermission();
    }
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _hasNotifPermission = hasPerm;
      _isLoading = false;
    });
  }

  Future<void> _updateDailyGoal(int goal) async {
    final updated = _prefs.copyWith(dailyGoal: goal);
    await widget.settingsRepo.savePreferences(updated);
    if (!mounted) return;
    setState(() => _prefs = updated);
  }

  Future<void> _updateThemeMode(String mode) async {
    final updated = _prefs.copyWith(themeMode: mode);
    await widget.settingsRepo.savePreferences(updated);
    if (!mounted) return;
    setState(() => _prefs = updated);
  }

  Future<void> _updateStudyFocusMode(StudyFocusMode mode) async {
    final updated = _prefs.copyWith(studyFocusMode: mode.key);
    await widget.settingsRepo.savePreferences(updated);
    if (!mounted) return;
    setState(() => _prefs = updated);

    if (updated.reminderEnabled &&
        await widget.notifService.hasNotificationPermission()) {
      await widget.notifService.scheduleFromCron(
        cronExpression: updated.reminderCronExpression,
        title: 'Đã đến giờ ôn tập tiếng Anh!',
        body:
            'Dành vài phút hoàn thành mục tiêu ${updated.dailyGoal} từ hôm nay nhé.',
        payload: '/review',
        preferredCefr: updated.preferredCefr,
        preferredGrammarCefr: updated.preferredGrammarCefr,
        includeIdioms: updated.reminderIncludeIdioms,
        includeGrammar: updated.reminderIncludeGrammar,
        spacedRepetition: updated.reminderSpacedRepetition,
      );
    }
  }

  Future<void> _toggleCefr(String level) async {
    final list = _prefs.preferredCefr
        .where((e) => _cefrOptions.contains(e))
        .toList();
    if (list.contains(level)) {
      list.remove(level);
    } else {
      list.add(level);
    }

    final updated = _prefs.copyWith(preferredCefr: list);
    await widget.settingsRepo.savePreferences(updated);
    if (!mounted) return;
    setState(() => _prefs = updated);

    if (updated.reminderEnabled &&
        await widget.notifService.hasNotificationPermission()) {
      await widget.notifService.scheduleFromCron(
        cronExpression: updated.reminderCronExpression,
        title: 'Đã đến giờ ôn tập tiếng Anh!',
        body:
            'Dành vài phút hoàn thành mục tiêu ${updated.dailyGoal} từ hôm nay nhé.',
        payload: '/review',
        preferredCefr: updated.preferredCefr,
        preferredGrammarCefr: updated.preferredGrammarCefr,
        includeIdioms: updated.reminderIncludeIdioms,
        includeGrammar: updated.reminderIncludeGrammar,
        spacedRepetition: updated.reminderSpacedRepetition,
      );
    }
  }

  Future<void> _toggleGrammarCefr(String level) async {
    final list = List<String>.from(_prefs.preferredGrammarCefr);
    if (list.contains(level)) {
      list.remove(level);
    } else {
      list.add(level);
    }

    final updated = _prefs.copyWith(preferredGrammarCefr: list);
    await widget.settingsRepo.savePreferences(updated);
    if (!mounted) return;
    setState(() => _prefs = updated);

    if (updated.reminderEnabled &&
        await widget.notifService.hasNotificationPermission()) {
      await widget.notifService.scheduleFromCron(
        cronExpression: updated.reminderCronExpression,
        title: 'Đã đến giờ ôn tập tiếng Anh!',
        body:
            'Dành vài phút hoàn thành mục tiêu ${updated.dailyGoal} từ hôm nay nhé.',
        payload: '/review',
        preferredCefr: updated.preferredCefr,
        preferredGrammarCefr: updated.preferredGrammarCefr,
        includeIdioms: updated.reminderIncludeIdioms,
        includeGrammar: updated.reminderIncludeGrammar,
        spacedRepetition: updated.reminderSpacedRepetition,
      );
    }
  }



  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: SafeArea(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final reminderDesc = _prefs.reminderEnabled
        ? CronParser.toVietnamese(_prefs.reminderCronExpression)
        : 'Đang tắt thông báo nhắc nhở';

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt & Tùy chọn')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ResponsiveContainer(
              maxWidth: 800,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Daily Study Goal
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mục tiêu ôn tập hàng ngày',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${_prefs.dailyGoal} từ / ngày',
                            style: const TextStyle(
                              fontSize: 18,
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Slider(
                            value: _prefs.dailyGoal.toDouble(),
                            min: 5,
                            max: 50,
                            divisions: 9,
                            label: '${_prefs.dailyGoal}',
                            onChanged: (val) => _updateDailyGoal(val.round()),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Study Focus Mode (Consolidate vs Balanced vs Expand)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Chế độ cân bằng Học mới & Ôn tập',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Tự động giảm từ mới và tăng ôn lại khi còn nhiều từ/ngữ pháp chưa vững:',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<StudyFocusMode>(
                            segments: const [
                              ButtonSegment<StudyFocusMode>(
                                value: StudyFocusMode.consolidate,
                                label: Text('Củng cố'),
                                icon: Icon(Icons.shield_outlined, size: 17),
                              ),
                              ButtonSegment<StudyFocusMode>(
                                value: StudyFocusMode.balanced,
                                label: Text('Cân bằng'),
                                icon: Icon(Icons.balance_outlined, size: 17),
                              ),
                              ButtonSegment<StudyFocusMode>(
                                value: StudyFocusMode.expand,
                                label: Text('Mở rộng'),
                                icon: Icon(Icons.bolt_outlined, size: 17),
                              ),
                            ],
                            selected: {_prefs.focusMode},
                            onSelectionChanged: (set) =>
                                _updateStudyFocusMode(set.first),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(
                                alpha: 0.07,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _prefs.focusMode.description,
                              style: const TextStyle(fontSize: 12.5, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Preferred CEFR Levels
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Trình độ Từ vựng (CEFR)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Áp dụng cho từ vựng, cụm từ, quiz và thông báo từ vựng (để trống = tất cả):',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: _cefrOptions.map((c) {
                              final isSelected =
                                  _prefs.preferredCefr.contains(c);
                              return FilterChip(
                                label: Text(c),
                                selected: isSelected,
                                selectedColor: AppTheme.getCefrColor(c)
                                    .withValues(alpha: 0.2),
                                onSelected: (_) => _toggleCefr(c),
                              );
                            }).toList(),
                          ),
                          const Divider(height: 24),
                          const Text(
                            'Trình độ Ngữ pháp (CEFR — tách riêng)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Độc lập với từ vựng — áp dụng cho lộ trình ngữ pháp, phiên ôn và thông báo ngữ pháp (để trống = học tuần tự A1 → C1):',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: _grammarCefrOptions.map((c) {
                              final isSelected =
                                  _prefs.preferredGrammarCefr.contains(c);
                              return FilterChip(
                                label: Text(c),
                                selected: isSelected,
                                selectedColor: const Color(
                                  0xFFEC4899,
                                ).withValues(alpha: 0.18),
                                onSelected: (_) => _toggleGrammarCefr(c),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Notification Reminder
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text(
                            'Nhắc nhở học tập (Thông báo)',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            _prefs.reminderEnabled && !_hasNotifPermission
                                ? 'Chưa cấp quyền thông báo từ hệ thống'
                                : reminderDesc,
                            style: TextStyle(
                              color: _prefs.reminderEnabled
                                  ? (_hasNotifPermission
                                        ? AppTheme.primaryColor
                                        : AppTheme.amberColor)
                                  : Colors.grey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          value: _prefs.reminderEnabled,
                          onChanged: _requestingNotifPerm
                              ? null
                              : (val) async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  final updated = _prefs.copyWith(
                                    reminderEnabled: val,
                                  );
                                  setState(() {
                                    _prefs = updated;
                                    _requestingNotifPerm = true;
                                  });
                                  try {
                                    await widget.settingsRepo.savePreferences(
                                      updated,
                                    );
                                    if (!mounted) return;
                                    if (val) {
                                      final granted = await widget.notifService
                                          .requestPermission();
                                      if (granted) {
                                        await widget.notifService
                                            .scheduleFromCron(
                                          cronExpression:
                                              updated.reminderCronExpression,
                                          title: 'Đã đến giờ ôn tập tiếng Anh!',
                                          body:
                                              'Dành vài phút hoàn thành mục tiêu ${updated.dailyGoal} từ hôm nay nhé.',
                                          payload: '/review',
                                          preferredCefr: updated.preferredCefr,
                                          preferredGrammarCefr:
                                              updated.preferredGrammarCefr,
                                          includeIdioms:
                                              updated.reminderIncludeIdioms,
                                          includeGrammar:
                                              updated.reminderIncludeGrammar,
                                          spacedRepetition:
                                              updated.reminderSpacedRepetition,
                                        );
                                      } else {
                                        messenger.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Quyền thông báo đang bị tắt — hãy bật Cho phép thông báo trong Cài đặt thiết bị.',
                                            ),
                                            backgroundColor: AppTheme.redColor,
                                          ),
                                        );
                                      }
                                      if (mounted) {
                                        setState(
                                          () => _hasNotifPermission = granted,
                                        );
                                      }
                                    } else {
                                      await widget.notifService.cancelAll();
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(
                                        () => _requestingNotifPerm = false,
                                      );
                                    }
                                  }
                                },
                        ),
                        if (_prefs.reminderEnabled && !_hasNotifPermission) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.notifications_off_outlined,
                              color: AppTheme.amberColor,
                            ),
                            title: const Text(
                              'Cấp quyền thông báo ngay',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: const Text(
                              'Cần cấp quyền để Android/iOS hiển thị nhắc học & trắc nghiệm A/B/C',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            enabled: !_requestingNotifPerm,
                            onTap: _requestingNotifPerm
                                ? null
                                : () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    setState(() => _requestingNotifPerm = true);
                                    try {
                                      final granted = await widget.notifService
                                          .requestPermission();
                                      if (granted) {
                                        await widget.notifService
                                            .scheduleFromCron(
                                          cronExpression:
                                              _prefs.reminderCronExpression,
                                          title:
                                              'Đã đến giờ ôn tập tiếng Anh!',
                                          body:
                                              'Dành vài phút hoàn thành mục tiêu ${_prefs.dailyGoal} từ hôm nay nhé.',
                                          payload: '/review',
                                          preferredCefr: _prefs.preferredCefr,
                                          preferredGrammarCefr:
                                              _prefs.preferredGrammarCefr,
                                          includeIdioms:
                                              _prefs.reminderIncludeIdioms,
                                          includeGrammar:
                                              _prefs.reminderIncludeGrammar,
                                          spacedRepetition:
                                              _prefs.reminderSpacedRepetition,
                                        );
                                      }
                                      if (!mounted) return;
                                      setState(
                                        () => _hasNotifPermission = granted,
                                      );
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            granted
                                                ? 'Đã cấp quyền và lên lịch nhắc học!'
                                                : 'Bạn chưa cấp quyền — vui lòng bật trong Cài đặt thiết bị > Ứng dụng > Vien.',
                                          ),
                                          backgroundColor: granted
                                              ? AppTheme.greenColor
                                              : AppTheme.redColor,
                                        ),
                                      );
                                    } finally {
                                      if (mounted) {
                                        setState(
                                          () => _requestingNotifPerm = false,
                                        );
                                      }
                                    }
                                  },
                          ),
                        ],
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.alarm_on,
                            color: AppTheme.primaryColor,
                          ),
                          title: const Text('Cấu hình lịch & chu kỳ nhắc nhở'),
                          subtitle: Text(
                            'Mốc giờ • Chu kỳ lặp • Biểu thức Cron: ${_prefs.reminderCronExpression}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (ctx) => ReminderSettingsScreen(
                                  settingsRepo: widget.settingsRepo,
                                  notifService: widget.notifService,
                                ),
                              ),
                            );
                            if (mounted) {
                              _load();
                            }
                          },
                        ),
                        if (_prefs.reminderEnabled) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.notifications_active_outlined,
                              color: AppTheme.accentColor,
                            ),
                            title: const Text('Thử gửi thông báo ngay bây giờ'),
                            subtitle: const Text('Kiểm tra âm thanh và hiển thị'),
                            trailing: const Icon(Icons.send, size: 18),
                            onTap: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final granted =
                                  await widget.notifService.requestPermission();
                              if (mounted) {
                                setState(() => _hasNotifPermission = granted);
                              }
                              if (!granted) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Quyền thông báo đang bị tắt! Vui lòng bật Cho phép thông báo trong Cài đặt thiết bị.',
                                    ),
                                    backgroundColor: AppTheme.redColor,
                                  ),
                                );
                                return;
                              }
                              await widget.notifService.sendTestNotification();
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Đã gửi thông báo kiểm tra!'),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // TTS Voice Settings
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.record_voice_over_outlined, color: AppTheme.primaryColor),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Giọng đọc & Phát âm (Offline TTS)',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Sử dụng công nghệ Text-to-Speech của thiết bị, phát âm chuẩn mọi từ và câu ví dụ mà không cần kết nối mạng.',
                            style: TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Text('Tốc độ đọc:', style: TextStyle(fontWeight: FontWeight.w500)),
                              const SizedBox(width: 8),
                              Text('${(_prefs.ttsSpeechRate * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryColor)),
                            ],
                          ),
                          Slider(
                            value: _prefs.ttsSpeechRate.clamp(0.2, 1.0),
                            min: 0.2,
                            max: 1.0,
                            divisions: 8,
                            label: '${(_prefs.ttsSpeechRate * 100).round()}%',
                            onChanged: (val) {
                              setState(() {
                                _prefs = _prefs.copyWith(ttsSpeechRate: val);
                              });
                              TtsService().setSpeechRate(val);
                            },
                            onChangeEnd: (val) async {
                              final updated = _prefs.copyWith(
                                ttsSpeechRate: val,
                              );
                              await widget.settingsRepo.savePreferences(
                                updated,
                              );
                            },
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    TtsService().speak(
                                      'Hello! Welcome to English vocabulary learning.',
                                      accent: TtsAccent.us,
                                    );
                                  },
                                  icon: const Icon(Icons.volume_up, size: 18),
                                  label: const Text('Thử giọng US'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    TtsService().speak(
                                      'Hello! Welcome to English vocabulary learning.',
                                      accent: TtsAccent.uk,
                                    );
                                  },
                                  icon: const Icon(Icons.volume_up, size: 18),
                                  label: const Text('Thử giọng UK'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Theme Appearance Selector
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.brightness_6_outlined,
                                color: AppTheme.primaryColor,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Giao diện hiển thị',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<String>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: 'system',
                                icon: Icon(Icons.phone_android, size: 16),
                                label: Text('Theo máy'),
                              ),
                              ButtonSegment(
                                value: 'light',
                                icon: Icon(Icons.light_mode_outlined, size: 16),
                                label: Text('Sáng'),
                              ),
                              ButtonSegment(
                                value: 'dark',
                                icon: Icon(Icons.dark_mode_outlined, size: 16),
                                label: Text('Tối'),
                              ),
                            ],
                            selected: {_prefs.themeMode},
                            onSelectionChanged: (set) =>
                                _updateThemeMode(set.first),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Tools & Management
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(
                            Icons.label_outline,
                            color: AppTheme.primaryColor,
                          ),
                          title: const Text('Quản lý thẻ chủ đề (Tags)'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (ctx) =>
                                    TagsScreen(tagsRepo: widget.tagsRepo),
                              ),
                            );
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.cloud_sync_outlined,
                            color: AppTheme.accentColor,
                          ),
                          title: const Text('Sao lưu & Khôi phục dữ liệu'),
                          subtitle: const Text('Xuất / Nhập JSON offline'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (ctx) => BackupScreen(
                                  backupService: widget.backupService,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Center(
                    child: Text(
                      'English Learning App • Hoạt động 100% Offline\nChuẩn CEFR • Thuật toán thích ứng FSRS',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
