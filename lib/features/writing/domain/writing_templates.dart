import '../data/writing_repository.dart';

class WritingTemplate {
  final String id;
  final String cefrLevel;
  final String category;
  final String titleVi;
  final String taskVi;
  final List<String> checklistVi;
  final List<String> starterFrames;
  final List<WritingTargetWord> targetKeywords;
  final String sampleEn;
  final String sampleVi;

  const WritingTemplate({
    required this.id,
    required this.cefrLevel,
    required this.category,
    required this.titleVi,
    required this.taskVi,
    required this.checklistVi,
    required this.starterFrames,
    required this.targetKeywords,
    required this.sampleEn,
    required this.sampleVi,
  });

  static List<WritingTemplate> byCefr(String? cefrLevel) {
    if (cefrLevel == null || cefrLevel.trim().isEmpty) return templates;
    final target = cefrLevel.trim().toUpperCase();
    return templates.where((t) => t.cefrLevel == target).toList();
  }

  static WritingTargetWord _kw(
    String spelling,
    String meaningVi,
    String pos,
    String cefr, [
    List<String> extraForms = const [],
  ]) {
    final base = spelling.toLowerCase();
    return WritingTargetWord(
      spelling: spelling,
      meaningVi: meaningVi,
      partOfSpeech: pos,
      cefrLevel: cefr,
      acceptedForms: {
        base,
        for (final f in extraForms) f.toLowerCase(),
      },
    );
  }

  static final List<WritingTemplate> templates = [
    // A1
    WritingTemplate(
      id: 'wt-a1-intro',
      cefrLevel: 'A1',
      category: 'Đời sống',
      titleVi: 'Tự giới thiệu bản thân ngắn gọn',
      taskVi:
          'Viết 3–4 câu giới thiệu tên, nơi sống, công việc/học tập và sở thích của bạn.',
      checklistVi: const [
        'Tên và thành phố bạn đang sống',
        'Công việc hoặc ngành học hiện tại',
        'Một sở thích vào cuối tuần',
      ],
      starterFrames: const [
        'Hi, my name is ... and I live in ...',
        'I work as a ... / I am studying ...',
        'In my free time, I really enjoy ...',
      ],
      targetKeywords: [
        _kw('live', 'sống', 'verb', 'A1', ['lives', 'lived', 'living']),
        _kw('work', 'làm việc', 'verb', 'A1', ['works', 'worked', 'working']),
        _kw('enjoy', 'yêu thích', 'verb', 'A1', ['enjoys', 'enjoyed', 'enjoying']),
      ],
      sampleEn:
          'Hi, my name is Minh and I live in Ho Chi Minh City. I work as a software developer at a local company. In my free time, I enjoy running in the park and practicing English.',
      sampleVi:
          'Chào bạn, mình tên Minh và đang sống ở TP.HCM. Mình làm lập trình viên tại một công ty trong nước. Lúc rảnh mình thích chạy bộ ở công viên và luyện tiếng Anh.',
    ),
    WritingTemplate(
      id: 'wt-a1-routine',
      cefrLevel: 'A1',
      category: 'Đời sống',
      titleVi: 'Nhật ký một ngày của bạn',
      taskVi:
          'Mô tả nhanh lịch trình buổi sáng, công việc ban ngày và hoạt động buổi tối.',
      checklistVi: const [
        'Giờ thức dậy và bữa sáng',
        'Hoạt động chính buổi sáng/chiều',
        'Cách bạn thư giãn buổi tối',
      ],
      starterFrames: const [
        'Every morning, I usually wake up at ...',
        'After breakfast, I go to ...',
        'In the evening, I relax by ...',
      ],
      targetKeywords: [
        _kw('usually', 'thường xuyên', 'adverb', 'A1'),
        _kw('morning', 'buổi sáng', 'noun', 'A1', ['mornings']),
        _kw('relax', 'thư giãn', 'verb', 'A1', ['relaxes', 'relaxed', 'relaxing']),
      ],
      sampleEn:
          'Every morning, I usually wake up at six thirty and make coffee. Then I work from nine to five. In the evening, I cook a simple dinner and relax with a good book.',
      sampleVi:
          'Mỗi sáng mình thường dậy lúc 6 giờ 30 và pha cà phê. Sau đó mình làm việc từ 9 giờ đến 5 giờ. Buổi tối mình nấu bữa tối đơn giản và thư giãn với một cuốn sách hay.',
    ),

    // A2
    WritingTemplate(
      id: 'wt-a2-meetup',
      cefrLevel: 'A2',
      category: 'Tin nhắn',
      titleVi: 'Nhắn tin hẹn bạn đi ăn cuối tuần',
      taskVi:
          'Viết tin nhắn rủ bạn đi ăn/cà phê cuối tuần này kèm địa điểm và giờ dự kiến.',
      checklistVi: const [
        'Hỏi thăm ngắn và hỏi bạn có rảnh không',
        'Đề xuất thời gian và địa điểm cụ thể',
        'Hỏi xác nhận lại',
      ],
      starterFrames: const [
        'Hey ..., how has your week been?',
        'Are you free this Saturday evening?',
        'How about meeting at ... around ...?',
      ],
      targetKeywords: [
        _kw('free', 'rảnh rỗi', 'adjective', 'A2'),
        _kw('meet', 'gặp mặt', 'verb', 'A2', ['meets', 'met', 'meeting']),
        _kw('weekend', 'cuối tuần', 'noun', 'A2', ['weekends']),
      ],
      sampleEn:
          'Hey Alex, how has your week been? Are you free this weekend? I found a cozy noodle shop downtown—how about meeting there on Saturday at seven?',
      sampleVi:
          'Này Alex, tuần này của bạn sao rồi? Cuối tuần này bạn rảnh không? Mình mới tìm được quán mì ấm cúng ở trung tâm—thứ Bảy 7 giờ gặp ở đó nhé?',
    ),
    WritingTemplate(
      id: 'wt-a2-review',
      cefrLevel: 'A2',
      category: 'Đời sống',
      titleVi: 'Viết đánh giá quán cà phê / nhà hàng',
      taskVi:
          'Viết đoạn review ngắn (3–5 câu) về một quán ăn bạn vừa ghé: đồ ăn, không gian và có gợi ý mọi người thử không.',
      checklistVi: const [
        'Tên quán và món bạn đã gọi',
        'Nhận xét hương vị & thái độ phục vụ',
        'Lời khuyên có nên quay lại không',
      ],
      starterFrames: const [
        'I visited ... yesterday and ordered ...',
        'The food was ... and the staff were ...',
        'I would definitely recommend this place to ...',
      ],
      targetKeywords: [
        _kw('ordered', 'đã gọi món', 'verb', 'A2', ['order', 'orders', 'ordering']),
        _kw('delicious', 'ngon miệng', 'adjective', 'A2'),
        _kw('recommend', 'gợi ý', 'verb', 'A2', ['recommends', 'recommended']),
      ],
      sampleEn:
          'I visited Sunrise Café yesterday and ordered an iced latte with a croissant. Everything tasted fresh and delicious, and the staff were very friendly. I definitely recommend this spot for working or chatting with friends.',
      sampleVi:
          'Hôm qua mình ghé Sunrise Café và gọi latte đá kèm bánh sừng bò. Mọi thứ đều tươi ngon và nhân viên rất thân thiện. Mình chắc chắn gợi ý quán này để làm việc hoặc trò chuyện cùng bạn bè.',
    ),
    WritingTemplate(
      id: 'wt-a2-sick',
      cefrLevel: 'A2',
      category: 'Email',
      titleVi: 'Nhắn tin / Email xin nghỉ ốm trong ngày',
      taskVi:
          'Báo cho quản lý biết hôm nay bạn không khỏe nên xin nghỉ 1 ngày và nêu phương án bàn giao việc gấp.',
      checklistVi: const [
        'Lý do xin nghỉ ngắn gọn, lịch sự',
        'Thời gian dự kiến quay lại làm việc',
        'Người hỗ trợ hoặc cách liên hệ nếu gấp',
      ],
      starterFrames: const [
        'Hi ..., I am writing to let you know that I am not feeling well today.',
        'I need to take a sick day to rest and recover.',
        'I will check urgent messages if needed and plan to return tomorrow.',
      ],
      targetKeywords: [
        _kw('today', 'hôm nay', 'noun', 'A2'),
        _kw('rest', 'nghỉ ngơi', 'verb', 'A2', ['rests', 'rested', 'resting']),
        _kw('return', 'quay lại', 'verb', 'A2', ['returns', 'returned', 'returning']),
      ],
      sampleEn:
          'Hi Sarah, I am writing to let you know that I woke up with a fever today and need to take a sick day to rest. Lan can cover the client call at two, and I plan to return tomorrow morning.',
      sampleVi:
          'Chào Sarah, mình nhắn báo sáng nay bị sốt nên xin nghỉ ốm hôm nay để nghỉ ngơi. Lan có thể hỗ trợ cuộc gọi khách hàng lúc 2 giờ, và mình dự kiến quay lại sáng mai.',
    ),

    // B1
    WritingTemplate(
      id: 'wt-b1-leave',
      cefrLevel: 'B1',
      category: 'Email',
      titleVi: 'Email xin nghỉ phép có kế hoạch',
      taskVi:
          'Viết email chuyên nghiệp xin nghỉ phép 2 ngày vào tuần tới và nêu rõ kế hoạch bàn giao công việc.',
      checklistVi: const [
        'Nêu rõ ngày bắt đầu và ngày quay lại',
        'Cam kết hoàn thành/bàn giao việc trước khi nghỉ',
        'Lời cảm ơn quản lý xem xét',
      ],
      starterFrames: const [
        'Dear ..., I would like to request annual leave from ... to ...',
        'Before I leave, I will complete ... and hand over ...',
        'Thank you in advance for your approval.',
      ],
      targetKeywords: [
        _kw('request', 'đề nghị / xin', 'verb', 'B1', ['requests', 'requested']),
        _kw('complete', 'hoàn thành', 'verb', 'B1', ['completes', 'completed', 'completing']),
        _kw('hand over', 'bàn giao', 'phrasal_verb', 'B1', ['handed over', 'handing over']),
      ],
      sampleEn:
          'Dear Manager, I would like to request two days of annual leave next Thursday and Friday for a family trip. Before leaving, I will complete the monthly report and hand over urgent tasks to Nam. Thank you in advance for your approval.',
      sampleVi:
          'Kính gửi Quản lý, tôi xin phép nghỉ phép năm 2 ngày thứ Năm và thứ Sáu tuần tới để đi cùng gia đình. Trước khi nghỉ tôi sẽ hoàn thành báo cáo tháng và bàn giao việc gấp cho Nam. Cảm ơn anh/chị đã xem xét.',
    ),
    WritingTemplate(
      id: 'wt-b1-status',
      cefrLevel: 'B1',
      category: 'Công việc',
      titleVi: 'Cập nhật tiến độ dự án cuối tuần',
      taskVi:
          'Tóm tắt việc đã xong tuần này, một vướng mắc nhỏ đang gặp và kế hoạch tuần tới.',
      checklistVi: const [
        '1–2 hạng mục đã hoàn thành',
        '1 rủi ro hoặc vướng mắc cần lưu ý',
        'Mục tiêu ưu tiên đầu tuần tới',
      ],
      starterFrames: const [
        'Here is a quick update on our progress this week.',
        'We have finished ..., however we are currently waiting for ...',
        'Next week, our main priority will be ...',
      ],
      targetKeywords: [
        _kw('progress', 'tiến độ', 'noun', 'B1'),
        _kw('finished', 'đã xong', 'verb', 'B1', ['finish', 'finishes', 'finishing']),
        _kw('priority', 'ưu tiên', 'noun', 'B1', ['priorities']),
      ],
      sampleEn:
          'Here is a quick update on our progress this week. We finished the login redesign and fixed five bugs, though we are still waiting for final copy from marketing. Next week, our main priority is testing the payment flow.',
      sampleVi:
          'Dưới đây là cập nhật nhanh tiến độ tuần này. Nhóm đã hoàn thiện thiết kế lại màn đăng nhập và sửa 5 lỗi, dù vẫn đang chờ nội dung chốt từ marketing. Tuần tới ưu tiên chính là kiểm thử luồng thanh toán.',
    ),
    WritingTemplate(
      id: 'wt-b1-thankyou',
      cefrLevel: 'B1',
      category: 'Email',
      titleVi: 'Email cảm ơn sau buổi phỏng vấn',
      taskVi:
          'Gửi lời cảm ơn nhà tuyển dụng, nhắc lại 1 điểm ấn tượng trong buổi trao đổi và khẳng định sự hào hứng với vị trí.',
      checklistVi: const [
        'Cảm ơn thời gian phỏng vấn',
        'Nhắc 1 chi tiết cụ thể đã bàn',
        'Khẳng định mong muốn đồng hành',
      ],
      starterFrames: const [
        'Thank you so much for taking the time to speak with me today.',
        'I really enjoyed learning more about ...',
        'I am very excited about the opportunity to contribute to ...',
      ],
      targetKeywords: [
        _kw('appreciate', 'trân trọng', 'verb', 'B1', ['appreciates', 'appreciated']),
        _kw('opportunity', 'cơ hội', 'noun', 'B1', ['opportunities']),
        _kw('contribute', 'đóng góp', 'verb', 'B1', ['contributes', 'contributed', 'contributing']),
      ],
      sampleEn:
          'Dear Alex, I truly appreciate you taking the time to speak with me today about the mobile engineer role. I enjoyed hearing about your offline-first roadmap and am excited about the opportunity to contribute to the team.',
      sampleVi:
          'Chào Alex, mình rất trân trọng thời gian bạn đã trò chuyện hôm nay về vị trí kỹ sư di động. Mình rất thích lộ trình offline-first của nhóm và hào hứng với cơ hội được đóng góp.',
    ),

    // B2
    WritingTemplate(
      id: 'wt-b2-delay',
      cefrLevel: 'B2',
      category: 'Công việc',
      titleVi: 'Email báo trễ hạn & đề xuất phương án xử lý',
      taskVi:
          'Thông báo sớm cho khách hàng rằng 1 hạng mục cần thêm 2 ngày, giải thích nguyên nhân khách quan và đưa mốc giao rõ ràng.',
      checklistVi: const [
        'Thông báo sớm và xin lỗi ngắn gọn',
        'Nêu rõ nguyên nhân và phần nào vẫn đúng hạn',
        'Chốt mốc thời gian mới đáng tin cậy',
      ],
      starterFrames: const [
        'I am writing to give you an early heads-up regarding Friday’s delivery.',
        'While the core module is on track, we encountered an unexpected issue with ...',
        'To ensure high quality, we propose delivering the final piece by ...',
      ],
      targetKeywords: [
        _kw('unexpected', 'bất ngờ', 'adjective', 'B2'),
        _kw('quality', 'chất lượng', 'noun', 'B2'),
        _kw('propose', 'đề xuất', 'verb', 'B2', ['proposes', 'proposed', 'proposing']),
      ],
      sampleEn:
          'Hi team, I am writing to share an early update on Friday’s release. While core features are on track, we ran into an unexpected sync bug during testing. To protect quality, I propose shipping the core build on Friday and delivering the sync patch by Tuesday.',
      sampleVi:
          'Chào cả nhóm, mình gửi cập nhật sớm về bản phát hành thứ Sáu. Các tính năng lõi vẫn đúng tiến độ nhưng ta gặp lỗi đồng bộ bất ngờ khi kiểm thử. Để đảm bảo chất lượng, mình đề xuất giao bản lõi vào thứ Sáu và bản vá đồng bộ vào thứ Ba.',
    ),
    WritingTemplate(
      id: 'wt-b2-feedback',
      cefrLevel: 'B2',
      category: 'Email',
      titleVi: 'Phản hồi phàn nàn của khách hàng chuyên nghiệp',
      taskVi:
          'Xin lỗi khách hàng về trải nghiệm giao hàng chậm, giải thích cách khắc phục ngay và gửi lời cảm ơn họ đã phản hồi.',
      checklistVi: const [
        'Thừa nhận sự bất tiện chân thành',
        'Hành động khắc phục cụ thể ngay lập tức',
        'Cam kết cải thiện và giữ liên hệ',
      ],
      starterFrames: const [
        'Thank you for bringing this to our attention, and we sincerely apologize for ...',
        'We have already investigated the issue and arranged ...',
        'Please let us know if there is anything else we can do to make this right.',
      ],
      targetKeywords: [
        _kw('apologize', 'xin lỗi', 'verb', 'B2', ['apologizes', 'apologized']),
        _kw('resolved', 'đã giải quyết', 'verb', 'B2', ['resolve', 'resolves', 'resolving']),
        _kw('feedback', 'phản hồi', 'noun', 'B2'),
      ],
      sampleEn:
          'Dear Customer, thank you for your honest feedback, and we sincerely apologize for the delayed shipment. We have resolved the courier issue and upgraded your package to express delivery at no extra cost.',
      sampleVi:
          'Chào Quý khách, cảm ơn phản hồi thẳng thắn của bạn và chúng tôi thành thật xin lỗi vì đơn hàng bị trễ. Chúng tôi đã xử lý sự cố vận chuyển và nâng cấp đơn sang giao hỏa tốc miễn phí.',
    ),
    WritingTemplate(
      id: 'wt-b2-opinion',
      cefrLevel: 'B2',
      category: 'Ý kiến',
      titleVi: 'Đoạn văn nêu quan điểm về làm việc kết hợp (Hybrid)',
      taskVi:
          'Viết 4–5 câu trình bày ưu điểm, thách thức và kết luận cá nhân về mô hình làm việc kết hợp văn phòng & tại nhà.',
      checklistVi: const [
        'Câu chủ đề nêu quan điểm rõ ràng',
        '1 lợi ích cụ thể + 1 hạn chế cần cân nhắc',
        'Câu kết ngắn gọn',
      ],
      starterFrames: const [
        'In my view, a hybrid work model offers the best balance between ...',
        'On one hand, working remotely allows ...',
        'However, regular office days remain valuable for ...',
      ],
      targetKeywords: [
        _kw('balance', 'cân bằng', 'noun', 'B2', ['balanced', 'balancing']),
        _kw('however', 'tuy nhiên', 'adverb', 'B2'),
        _kw('collaboration', 'sự hợp tác', 'noun', 'B2', ['collaborate']),
      ],
      sampleEn:
          'In my view, a hybrid schedule offers the healthiest balance between focus and teamwork. On one hand, remote days eliminate commuting stress and boost deep work. However, meeting in person twice a week remains essential for creative collaboration.',
      sampleVi:
          'Theo mình, lịch làm việc kết hợp mang lại sự cân bằng lành mạnh nhất giữa tập trung và làm việc nhóm. Một mặt, làm từ xa bỏ bớt áp lực đi lại và tăng hiệu suất. Tuy nhiên, gặp trực tiếp 2 buổi mỗi tuần vẫn rất cần cho sự hợp tác sáng tạo.',
    ),

    // C1
    WritingTemplate(
      id: 'wt-c1-proposal',
      cefrLevel: 'C1',
      category: 'Công việc',
      titleVi: 'Đề xuất cải tiến quy trình làm việc',
      taskVi:
          'Viết đoạn đề xuất ngắn thuyết phục ban quản lý áp dụng một cải tiến (tự động hóa báo cáo / chuẩn hóa tài liệu) kèm tác động đo lường được.',
      checklistVi: const [
        'Chỉ ra nút thắt tốn thời gian hiện tại',
        'Đề xuất giải pháp cụ thể, ít rủi ro',
        'Nêu kết quả kỳ vọng đo lường được',
      ],
      starterFrames: const [
        'Currently, our team spends significant time manually ...',
        'To address this bottleneck, I propose piloting ...',
        'Even a modest improvement would free up ... and reduce errors.',
      ],
      targetKeywords: [
        _kw('bottleneck', 'nút thắt', 'noun', 'C1', ['bottlenecks']),
        _kw('implement', 'triển khai', 'verb', 'C1', ['implements', 'implemented', 'implementing']),
        _kw('measurable', 'đo lường được', 'adjective', 'C1'),
      ],
      sampleEn:
          'Currently, our operations team loses roughly six hours a week compiling manual spreadsheets, creating a recurring bottleneck. I propose we implement a lightweight automated template on a two-week pilot. This low-risk change should deliver measurable time savings while cutting reporting errors.',
      sampleVi:
          'Hiện đội vận hành mất khoảng 6 giờ mỗi tuần tổng hợp bảng tính thủ công, tạo nút thắt lặp lại. Mình đề xuất triển khai biểu mẫu tự động gọn nhẹ thử nghiệm trong 2 tuần. Thay đổi ít rủi ro này sẽ mang lại mức tiết kiệm thời gian đo lường được và giảm sai sót báo cáo.',
    ),
  ];
}
