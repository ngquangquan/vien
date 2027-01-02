enum DailyChecklistAction {
  review,
  listening,
  speaking,
  reading,
  grammar,
  writing,
}

class DailyChecklistItem {
  final String id;
  final String titleVi;
  final String subtitleVi;
  final DailyChecklistAction action;
  final bool completed;

  const DailyChecklistItem({
    required this.id,
    required this.titleVi,
    required this.subtitleVi,
    required this.action,
    required this.completed,
  });
}

class DailyActivitySnapshot {
  final int reviewedToday;
  final int dailyGoal;
  final bool didListeningToday;
  final bool didSpeakingToday;
  final bool didReadingToday;
  final bool didGrammarToday;
  final bool didWritingToday;

  const DailyActivitySnapshot({
    required this.reviewedToday,
    required this.dailyGoal,
    required this.didListeningToday,
    required this.didSpeakingToday,
    required this.didReadingToday,
    required this.didGrammarToday,
    required this.didWritingToday,
  });
}

bool isTimestampToday(int? timestampMs, {DateTime? now}) {
  if (timestampMs == null || timestampMs <= 0) return false;
  final ref = now ?? DateTime.now();
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  return dt.year == ref.year && dt.month == ref.month && dt.day == ref.day;
}

String learningGoalLabelVi(String goal) => switch (goal) {
  'work' => 'Tiếng Anh công việc',
  'exam' => 'Thi chứng chỉ & Nền tảng',
  'general' => 'Toàn diện 6 kỹ năng',
  _ => 'Giao tiếp thực tế',
};

/// Builds a concise, personalized 3-step daily checklist driven entirely by
/// offline activity timestamps and the learner's chosen [learningGoal].
List<DailyChecklistItem> buildDailyChecklist({
  required String learningGoal,
  required DailyActivitySnapshot activity,
}) {
  final effectiveGoal = activity.dailyGoal > 0 ? activity.dailyGoal : 10;
  final reviewDone = activity.reviewedToday >= effectiveGoal;
  final reviewStep = DailyChecklistItem(
    id: 'step-review',
    titleVi: 'Ôn tập FSRS hôm nay',
    subtitleVi: reviewDone
        ? 'Đã đạt mục tiêu ${activity.reviewedToday}/$effectiveGoal lượt!'
        : 'Hoàn thành ${activity.reviewedToday}/$effectiveGoal lượt từ vựng & ngữ pháp',
    action: DailyChecklistAction.review,
    completed: reviewDone,
  );

  switch (learningGoal) {
    case 'work':
      return [
        reviewStep,
        DailyChecklistItem(
          id: 'step-work-input',
          titleVi: 'Nghe chép hoặc Điền từ 1 bài',
          subtitleVi: activity.didListeningToday
              ? 'Đã hoàn thành luyện nghe hôm nay'
              : 'Luyện tai 3–5 phút với câu hội thoại hoặc đoạn văn',
          action: DailyChecklistAction.listening,
          completed: activity.didListeningToday,
        ),
        DailyChecklistItem(
          id: 'step-work-writing',
          titleVi: 'Viết 1 đoạn thực tế (Email / Báo cáo)',
          subtitleVi: activity.didWritingToday
              ? 'Đã lưu bài viết hôm nay vào Sổ viết'
              : 'Thử 1 trong 12 mẫu viết & soát lỗi offline',
          action: DailyChecklistAction.writing,
          completed: activity.didWritingToday,
        ),
      ];
    case 'exam':
      return [
        reviewStep,
        DailyChecklistItem(
          id: 'step-exam-grammar',
          titleVi: 'Hoàn thành 1 bài Ngữ pháp CEFR',
          subtitleVi: activity.didGrammarToday
              ? 'Đã luyện ngữ pháp hôm nay'
              : 'Củng cố công thức & sửa lỗi hay sai theo cấp độ',
          action: DailyChecklistAction.grammar,
          completed: activity.didGrammarToday,
        ),
        DailyChecklistItem(
          id: 'step-exam-reading',
          titleVi: 'Đọc hiểu & làm Quiz 1 bài',
          subtitleVi: activity.didReadingToday
              ? 'Đã hoàn thành bài đọc hôm nay'
              : 'Đọc theo trình độ, tra từ 1 chạm & thêm vào FSRS',
          action: DailyChecklistAction.reading,
          completed: activity.didReadingToday,
        ),
      ];
    case 'general':
      return [
        reviewStep,
        DailyChecklistItem(
          id: 'step-gen-input',
          titleVi: 'Đầu vào: Nghe hoặc Đọc 1 bài ngắn',
          subtitleVi: (activity.didListeningToday || activity.didReadingToday)
              ? 'Đã hoàn thành kỹ năng Nghe/Đọc hôm nay'
              : 'Nghe Cloze hoặc đọc 1 bài ngắn theo trình độ',
          action: activity.didListeningToday
              ? DailyChecklistAction.reading
              : DailyChecklistAction.listening,
          completed: activity.didListeningToday || activity.didReadingToday,
        ),
        DailyChecklistItem(
          id: 'step-gen-output',
          titleVi: 'Đầu ra: Nói hội thoại hoặc Viết ngắn',
          subtitleVi: (activity.didSpeakingToday || activity.didWritingToday)
              ? 'Đã hoàn thành kỹ năng Nói/Viết hôm nay'
              : 'Thực hành 1 hội thoại phản xạ hoặc viết 3 câu',
          action: activity.didSpeakingToday
              ? DailyChecklistAction.writing
              : DailyChecklistAction.speaking,
          completed: activity.didSpeakingToday || activity.didWritingToday,
        ),
      ];
    case 'communication':
    default:
      return [
        reviewStep,
        DailyChecklistItem(
          id: 'step-comm-listening',
          titleVi: 'Luyện Nghe 3–5 phút (Dictation / Cloze)',
          subtitleVi: activity.didListeningToday
              ? 'Đã hoàn thành luyện nghe hôm nay'
              : 'Nghe câu hội thoại thực tế & chép chính tả',
          action: DailyChecklistAction.listening,
          completed: activity.didListeningToday,
        ),
        DailyChecklistItem(
          id: 'step-comm-speaking',
          titleVi: 'Luyện Nói 1 hội thoại hoặc Phản xạ Q&A',
          subtitleVi: activity.didSpeakingToday
              ? 'Đã luyện nói hôm nay'
              : 'Đóng vai 3 cấp độ, rẽ nhánh hoặc nối âm offline',
          action: DailyChecklistAction.speaking,
          completed: activity.didSpeakingToday,
        ),
      ];
  }
}
