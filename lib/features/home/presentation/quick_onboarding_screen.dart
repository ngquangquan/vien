import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/cefr_badge.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/presentation/vocab_placement_screen.dart';
import '../../settings/data/settings_repository.dart';

/// Fast 30-second 100% offline onboarding screen to tailor CEFR level,
/// primary learning goal, and daily study pace.
class QuickOnboardingScreen extends StatefulWidget {
  final SettingsRepository settingsRepo;
  final QuizRepository? quizRepo;
  final NotificationService? notifService;

  const QuickOnboardingScreen({
    super.key,
    required this.settingsRepo,
    this.quizRepo,
    this.notifService,
  });

  @override
  State<QuickOnboardingScreen> createState() => _QuickOnboardingScreenState();
}

class _QuickOnboardingScreenState extends State<QuickOnboardingScreen> {
  static const List<({String id, String title, String subtitle, IconData icon})>
  _goals = [
    (
      id: 'communication',
      title: 'Giao tiếp thực tế',
      subtitle: 'Ưu tiên Hội thoại 3 cấp độ, Phản xạ Q&A & Nghe chép',
      icon: Icons.forum_outlined,
    ),
    (
      id: 'work',
      title: 'Tiếng Anh công việc',
      subtitle: 'Ưu tiên Email/Mẫu viết thực tế, Nghe & Hội thoại công sở',
      icon: Icons.work_outline_rounded,
    ),
    (
      id: 'exam',
      title: 'Thi chứng chỉ & Nền tảng',
      subtitle: 'Ưu tiên Từ vựng Oxford CEFR, 50 bài Ngữ pháp & Đọc hiểu',
      icon: Icons.school_outlined,
    ),
    (
      id: 'general',
      title: 'Toàn diện 6 kỹ năng',
      subtitle: 'Cân bằng Từ vựng, Ngữ pháp, Nghe, Nói, Đọc & Viết',
      icon: Icons.auto_awesome_outlined,
    ),
  ];

  static const List<({String level, String desc})> _levels = [
    (level: 'A1', desc: 'Mới bắt đầu / Cần lấy lại gốc'),
    (level: 'A2', desc: 'Cơ bản — Giao tiếp câu ngắn hằng ngày'),
    (level: 'B1', desc: 'Trung cấp — Đọc hiểu & nói được ý chính'),
    (level: 'B2', desc: 'Khá — Giao tiếp tự tin & công việc'),
    (level: 'C1', desc: 'Nâng cao — Tinh chỉnh tự nhiên & học thuật'),
  ];

  static const List<({int minutes, int dailyGoal, String focusMode, String tag})>
  _paces = [
    (minutes: 5, dailyGoal: 8, focusMode: 'consolidate', tag: 'Nhẹ nhàng'),
    (minutes: 10, dailyGoal: 15, focusMode: 'balanced', tag: 'Khuyên dùng'),
    (minutes: 20, dailyGoal: 25, focusMode: 'expand', tag: 'Tăng tốc'),
  ];

  static const List<
      ({
        String id,
        String label,
        String mode,
        List<String> fixedTimes,
        int intervalMinutes,
        String cron,
      })>
  _reminderPresets = [
    (
      id: 'morning_evening',
      label: 'Sáng & Tối (8h, 20h)',
      mode: 'fixed',
      fixedTimes: ['08:00', '20:00'],
      intervalMinutes: 120,
      cron: '0 8,20 * * *',
    ),
    (
      id: 'three_times',
      label: '3 buổi (8h, 12h, 20h)',
      mode: 'fixed',
      fixedTimes: ['08:00', '12:00', '20:00'],
      intervalMinutes: 120,
      cron: '0 8,12,20 * * *',
    ),
    (
      id: 'every_2h',
      label: 'Mỗi 2 giờ (8h–22h)',
      mode: 'interval',
      fixedTimes: ['08:00', '20:00'],
      intervalMinutes: 120,
      cron: '0 8-22/2 * * *',
    ),
  ];

  String _selectedGoal = 'communication';
  String _selectedCefr = 'A1';
  int _selectedPaceIdx = 1; // 10 min/day default
  bool _reminderEnabled = true;
  int? _selectedReminderPresetIdx = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  Future<void> _loadExisting() async {
    final prefs = await widget.settingsRepo.getPreferences();
    if (!mounted) return;
    setState(() {
      _selectedGoal = prefs.learningGoal;
      if (prefs.preferredCefr.isNotEmpty &&
          _levels.any((l) => l.level == prefs.preferredCefr.first)) {
        _selectedCefr = prefs.preferredCefr.first;
      }
      if (!prefs.onboardingCompleted && prefs.dailyGoal == 10) {
        _selectedPaceIdx = 1; // Default new users to recommended 10 min/day
      } else if (prefs.dailyGoal <= 10) {
        _selectedPaceIdx = 0;
      } else if (prefs.dailyGoal >= 22) {
        _selectedPaceIdx = 2;
      } else {
        _selectedPaceIdx = 1;
      }
      _reminderEnabled = prefs.reminderEnabled;
      final presetMatch = _reminderPresets.indexWhere(
        (p) => p.cron == prefs.reminderCronExpression,
      );
      _selectedReminderPresetIdx = presetMatch >= 0 ? presetMatch : null;
    });
  }

  Future<void> _saveAndFinish() async {
    setState(() => _saving = true);
    final current = await widget.settingsRepo.getPreferences();
    final pace = _paces[_selectedPaceIdx];
    final preset = (_reminderEnabled && _selectedReminderPresetIdx != null)
        ? _reminderPresets[_selectedReminderPresetIdx!]
        : null;
    final updated = current.copyWith(
      onboardingCompleted: true,
      learningGoal: _selectedGoal,
      preferredCefr: [_selectedCefr],
      preferredGrammarCefr: [_selectedCefr],
      dailyGoal: pace.dailyGoal,
      studyFocusMode: pace.focusMode,
      reminderEnabled: _reminderEnabled,
      reminderMode: preset?.mode,
      reminderFixedTimes: preset?.fixedTimes,
      reminderIntervalMinutes: preset?.intervalMinutes,
      reminderStartTime: preset != null ? '08:00' : null,
      reminderEndTime: preset != null ? '22:00' : null,
      reminderWeekdays: preset != null ? const [1, 2, 3, 4, 5, 6, 7] : null,
      reminderCronExpression: preset?.cron,
    );
    await widget.settingsRepo.savePreferences(updated);
    if (widget.notifService != null) {
      if (updated.reminderEnabled) {
        try {
          final granted = await widget.notifService!.requestPermission();
          if (granted) {
            await widget.notifService!.scheduleFromCron(
              cronExpression: updated.reminderCronExpression,
              title: 'Đã đến giờ ôn tập tiếng Anh!',
              body:
                  'Dành vài phút hoàn thành mục tiêu ${updated.dailyGoal} lượt hôm nay nhé.',
              payload: '/review',
              preferredCefr: updated.preferredCefr,
              preferredGrammarCefr: updated.preferredGrammarCefr,
              includeIdioms: updated.reminderIncludeIdioms,
              includeGrammar: updated.reminderIncludeGrammar,
              spacedRepetition: updated.reminderSpacedRepetition,
            );
          } else if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Chưa cấp quyền thông báo — bạn có thể bật lại ngay trên Trang chủ.',
                ),
              ),
            );
          }
        } catch (_) {}
      } else {
        try {
          await widget.notifService!.cancelAll();
        } catch (_) {}
      }
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _skipOnboarding() async {
    final current = await widget.settingsRepo.getPreferences();
    await widget.settingsRepo.savePreferences(
      current.copyWith(onboardingCompleted: true),
    );
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thiết lập lộ trình (30 giây)'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _skipOnboarding,
            child: const Text('Bỏ qua'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveContainer(
            maxWidth: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Chọn nhanh vài thông tin để Vien cá nhân hóa lộ trình học, nhắc học và trắc nghiệm 100% offline cho bạn:',
                  style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 18),

                // 1. Primary Goal
                const Text(
                  '1. Mục tiêu chính của bạn',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                for (final g in _goals)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: _selectedGoal == g.id
                        ? AppTheme.primaryColor.withValues(alpha: 0.08)
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: _selectedGoal == g.id
                            ? AppTheme.primaryColor
                            : cs.outlineVariant,
                        width: _selectedGoal == g.id ? 1.6 : 1,
                      ),
                    ),
                    child: ListTile(
                      leading: Icon(
                        g.icon,
                        color: _selectedGoal == g.id
                            ? AppTheme.primaryColor
                            : cs.onSurfaceVariant,
                      ),
                      title: Text(
                        g.title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        g.subtitle,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      trailing: _selectedGoal == g.id
                          ? const Icon(
                              Icons.check_circle,
                              color: AppTheme.primaryColor,
                            )
                          : null,
                      onTap: () => setState(() => _selectedGoal = g.id),
                    ),
                  ),

                const SizedBox(height: 14),

                // 2. Current CEFR level
                const Text(
                  '2. Trình độ tiếng Anh hiện tại',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final lvl in _levels)
                      ChoiceChip(
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CefrBadge(level: lvl.level),
                            const SizedBox(width: 6),
                            Text(lvl.level),
                          ],
                        ),
                        selected: _selectedCefr == lvl.level,
                        onSelected: (_) =>
                            setState(() => _selectedCefr = lvl.level),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _levels
                      .firstWhere((l) => l.level == _selectedCefr)
                      .desc,
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                if (widget.quizRepo != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => VocabPlacementScreen(
                              quizRepo: widget.quizRepo!,
                              settingsRepo: widget.settingsRepo,
                            ),
                          ),
                        );
                        _loadExisting();
                      },
                      icon: const Icon(Icons.analytics_outlined, size: 17),
                      label: const Text('Chưa chắc? Làm nhanh bài xếp loại Từ vựng'),
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // 3. Daily Pace
                const Text(
                  '3. Thời lượng học mỗi ngày',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _paces.length; i++)
                      ChoiceChip(
                        label: Text(
                          '${_paces[i].minutes} phút · ${_paces[i].dailyGoal} lượt (${_paces[i].tag})',
                        ),
                        selected: _selectedPaceIdx == i,
                        onSelected: (_) =>
                            setState(() => _selectedPaceIdx = i),
                      ),
                  ],
                ),

                // 4. Notifications & Permission
                const SizedBox(height: 16),
                const Text(
                  '4. Nhắc học & Trắc nghiệm qua thông báo',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          value: _reminderEnabled,
                          onChanged: (v) =>
                              setState(() => _reminderEnabled = v),
                          secondary: Icon(
                            _reminderEnabled
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_off_outlined,
                            color: _reminderEnabled
                                ? AppTheme.primaryColor
                                : cs.onSurfaceVariant,
                          ),
                          title: const Text(
                            'Bật nhắc học & trắc nghiệm A/B/C',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                          subtitle: const Text(
                            'Trả lời nhanh từ vựng, ngữ pháp, phát âm ngay trên thông báo (sẽ hỏi quyền khi lưu).',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                        if (_reminderEnabled) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                for (var i = 0; i < _reminderPresets.length; i++)
                                  ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(_reminderPresets[i].label),
                                    selected: _selectedReminderPresetIdx == i,
                                    onSelected: (_) => setState(
                                      () => _selectedReminderPresetIdx = i,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  onPressed: _saving ? null : _saveAndFinish,
                  icon: const Icon(Icons.rocket_launch_rounded),
                  label: const Text(
                    'Lưu lộ trình & Bắt đầu học',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
