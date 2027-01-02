/// Curated 100% offline bank of real-life Q&A Rapid Fire prompts (A1–C1)
/// and essential Survival Conversation Chunks (fillers, repair, polite refusal).
class QaRapidFireItem {
  final String id;
  final String cefrLevel;
  final String category;
  final String questionEn;
  final String questionVi;
  final List<String> suggestedIdeasVi;
  final List<String> sentenceFrames;
  final String sampleAnswerEn;
  final String sampleAnswerVi;
  final List<String> usefulKeywords;

  const QaRapidFireItem({
    required this.id,
    required this.cefrLevel,
    required this.category,
    required this.questionEn,
    required this.questionVi,
    required this.suggestedIdeasVi,
    required this.sentenceFrames,
    required this.sampleAnswerEn,
    required this.sampleAnswerVi,
    required this.usefulKeywords,
  });

  static List<QaRapidFireItem> filtered({String? cefrLevel}) {
    if (cefrLevel == null || cefrLevel.trim().isEmpty) return items;
    final target = cefrLevel.trim().toUpperCase();
    final matched = items.where((e) => e.cefrLevel == target).toList();
    return matched.isEmpty ? items : matched;
  }

  static const List<QaRapidFireItem> items = [
    // --- A1 (6 items) ---
    QaRapidFireItem(
      id: 'qa-a1-weekend',
      cefrLevel: 'A1',
      category: 'Đời sống',
      questionEn: 'What do you usually do on weekends?',
      questionVi: 'Cuối tuần bạn thường làm gì?',
      suggestedIdeasVi: [
        'Ngủ nướng và uống cà phê với bạn',
        'Ở nhà dọn dẹp, nấu ăn và xem phim',
        'Đi tập thể dục hoặc về thăm gia đình',
      ],
      sentenceFrames: [
        'On weekends, I usually...',
        'Most of the time, I like to... and...',
      ],
      sampleAnswerEn:
          'On weekends, I usually sleep in a bit, meet my friends for coffee, and watch a movie at home.',
      sampleAnswerVi:
          'Cuối tuần mình thường ngủ nướng một chút, đi cà phê với bạn và xem phim ở nhà.',
      usefulKeywords: ['usually', 'coffee', 'friends', 'relax', 'home'],
    ),
    QaRapidFireItem(
      id: 'qa-a1-morning',
      cefrLevel: 'A1',
      category: 'Đời sống',
      questionEn: 'What time do you wake up every day?',
      questionVi: 'Mỗi ngày bạn thức dậy lúc mấy giờ?',
      suggestedIdeasVi: [
        'Dậy lúc 6:30 để kịp đi làm/đi học',
        'Dậy sớm tập thể dục 20 phút',
        'Cuối tuần dậy muộn hơn khoảng 8 giờ',
      ],
      sentenceFrames: [
        'I usually wake up at... on weekdays.',
        'After waking up, I always...',
      ],
      sampleAnswerEn:
          'I usually wake up at six thirty on weekdays, brush my teeth, and make a quick cup of coffee.',
      sampleAnswerVi:
          'Ngày thường mình hay dậy lúc 6 giờ 30, đánh răng và pha nhanh một ly cà phê.',
      usefulKeywords: ['wake up', 'weekdays', 'morning', 'breakfast', 'coffee'],
    ),
    QaRapidFireItem(
      id: 'qa-a1-food',
      cefrLevel: 'A1',
      category: 'Ăn uống',
      questionEn: 'What is your favorite food and why?',
      questionVi: 'Món ăn yêu thích của bạn là gì và tại sao?',
      suggestedIdeasVi: [
        'Phở bò hoặc bún chả vì nóng hổi, đậm đà',
        'Đồ ăn nhà nấu vì lành mạnh',
        'Hay ăn món đó vào buổi sáng hoặc cuối tuần',
      ],
      sentenceFrames: [
        'My favorite food is... because it is...',
        'I really love eating... especially when...',
      ],
      sampleAnswerEn:
          'My favorite food is beef pho because the broth is warm, fresh, and really delicious.',
      sampleAnswerVi:
          'Món mình thích nhất là phở bò vì nước dùng ấm nóng, thanh mát và rất ngon.',
      usefulKeywords: ['favorite', 'delicious', 'fresh', 'spicy', 'healthy'],
    ),
    QaRapidFireItem(
      id: 'qa-a1-hometown',
      cefrLevel: 'A1',
      category: 'Giao tiếp',
      questionEn: 'Where are you from? What is it like there?',
      questionVi: 'Bạn đến từ đâu? Nơi đó thế nào?',
      suggestedIdeasVi: [
        'Thành phố lớn, nhộn nhịp và nhiều đồ ăn ngon',
        'Quê yên bình, con người thân thiện',
        'Thời tiết ấm áp quanh năm',
      ],
      sentenceFrames: [
        "I'm from... It's a ... city.",
        'People there are very... and the food is...',
      ],
      sampleAnswerEn:
          "I'm from Da Nang. It's a clean coastal city with friendly people and great street food.",
      sampleAnswerVi:
          'Mình đến từ Đà Nẵng. Đó là thành phố biển sạch sẽ, con người thân thiện và đồ ăn đường phố rất ngon.',
      usefulKeywords: ['from', 'city', 'friendly', 'weather', 'food'],
    ),
    QaRapidFireItem(
      id: 'qa-a1-hobby',
      cefrLevel: 'A1',
      category: 'Đời sống',
      questionEn: 'What do you like doing in your free time?',
      questionVi: 'Bạn thích làm gì trong thời gian rảnh?',
      suggestedIdeasVi: [
        'Nghe nhạc, đọc sách hoặc học tiếng Anh',
        'Chơi thể thao như chạy bộ, cầu lông',
        'Nấu ăn thử công thức mới',
      ],
      sentenceFrames: [
        'In my free time, I enjoy...',
        'It helps me relax after...',
      ],
      sampleAnswerEn:
          'In my free time, I enjoy listening to podcasts and going for a run in the park. It helps me relax.',
      sampleAnswerVi:
          'Thời gian rảnh mình thích nghe podcast và chạy bộ ở công viên. Nó giúp mình thư giãn.',
      usefulKeywords: ['free time', 'enjoy', 'relax', 'music', 'park'],
    ),
    QaRapidFireItem(
      id: 'qa-a1-job',
      cefrLevel: 'A1',
      category: 'Công việc',
      questionEn: 'What do you do for a living?',
      questionVi: 'Bạn làm nghề gì?',
      suggestedIdeasVi: [
        'Nói tên nghề hoặc ngành học của bạn',
        'Làm việc ở công ty / làm tự do (freelance)',
        'Nêu 1 điều bạn thích về công việc đó',
      ],
      sentenceFrames: [
        'I work as a... at...',
        'I like my job because...',
      ],
      sampleAnswerEn:
          'I work as a software developer at a tech company. I enjoy solving problems with my team.',
      sampleAnswerVi:
          'Mình là lập trình viên ở một công ty công nghệ. Mình thích giải quyết vấn đề cùng cả nhóm.',
      usefulKeywords: ['work as', 'company', 'team', 'office', 'enjoy'],
    ),

    // --- A2 (6 items) ---
    QaRapidFireItem(
      id: 'qa-a2-last-weekend',
      cefrLevel: 'A2',
      category: 'Đời sống',
      questionEn: 'How was your last weekend? Did you do anything fun?',
      questionVi: 'Cuối tuần vừa rồi của bạn thế nào? Có đi đâu vui không?',
      suggestedIdeasVi: [
        'Dùng thì quá khứ đơn (went, visited, ate, watched)',
        'Đi ăn cùng gia đình hoặc tụ tập bạn bè',
        'Chỉ nghỉ ngơi sạc lại năng lượng ở nhà',
      ],
      sentenceFrames: [
        'It was pretty good! I went to... and...',
        'Actually, I stayed home and... because I was tired.',
      ],
      sampleAnswerEn:
          'It was pretty relaxing! On Saturday I visited my parents, and on Sunday I caught up on some reading.',
      sampleAnswerVi:
          'Khá là thư giãn! Thứ Bảy mình về thăm bố mẹ, còn Chủ Nhật mình đọc bù mấy cuốn sách.',
      usefulKeywords: ['visited', 'went', 'stayed', 'relaxing', 'Saturday'],
    ),
    QaRapidFireItem(
      id: 'qa-a2-travel',
      cefrLevel: 'A2',
      category: 'Du lịch',
      questionEn: 'If you could travel anywhere next month, where would you go?',
      questionVi: 'Nếu tháng sau được đi du lịch bất cứ đâu, bạn sẽ đi đâu?',
      suggestedIdeasVi: [
        'Nhật Bản / Đà Lạt / Phú Quốc / châu Âu',
        'Muốn ngắm cảnh, chụp ảnh và thử ẩm thực địa phương',
        'Đi cùng gia đình hoặc bạn thân',
      ],
      sentenceFrames: [
        "I'd love to visit... because...",
        "I've always wanted to try... there.",
      ],
      sampleAnswerEn:
          "I'd love to visit Japan next month. I've always wanted to see Kyoto and try authentic ramen.",
      sampleAnswerVi:
          'Mình rất muốn đi Nhật tháng sau. Mình luôn muốn ngắm Kyoto và ăn thử mì ramen chuẩn vị.',
      usefulKeywords: ['visit', 'always wanted', 'scenery', 'local food', 'trip'],
    ),
    QaRapidFireItem(
      id: 'qa-a2-refuse-invite',
      cefrLevel: 'A2',
      category: 'Xử lý tình huống',
      questionEn: 'Hey, are you free for dinner tonight around seven?',
      questionVi: 'Này, tối nay khoảng 7 giờ bạn có rảnh đi ăn tối không? (Thử từ chối khéo và hẹn dịp khác)',
      suggestedIdeasVi: [
        'Cảm ơn lời mời trước ("I\'d love to, but...")',
        'Nêu lý do ngắn gọn (bận việc / đã có hẹn)',
        'Đề xuất đổi sang tối mai hoặc cuối tuần',
      ],
      sentenceFrames: [
        "I'd love to, but I already have...",
        'Can we take a rain check and meet on... instead?',
      ],
      sampleAnswerEn:
          "I'd love to, but I have to finish a report tonight. How about grabbing dinner this Friday instead?",
      sampleAnswerVi:
          'Mình rất muốn đi, nhưng tối nay phải làm xong báo cáo. Hay mình đổi sang tối thứ Sáu này nhé?',
      usefulKeywords: ['love to', 'unfortunately', 'busy', 'instead', 'Friday'],
    ),
    QaRapidFireItem(
      id: 'qa-a2-english',
      cefrLevel: 'A2',
      category: 'Học tập',
      questionEn: 'Why are you learning English, and how do you practice it?',
      questionVi: 'Tại sao bạn học tiếng Anh và bạn luyện tập bằng cách nào?',
      suggestedIdeasVi: [
        'Phục vụ công việc, du lịch hoặc giao tiếp tự tin',
        'Luyện nghe–nói 15 phút mỗi ngày',
        'Học từ vựng kèm hội thoại thực tế',
      ],
      sentenceFrames: [
        "I'm learning English mainly for...",
        'Every day, I try to practice by...',
      ],
      sampleAnswerEn:
          "I'm learning English for my career and travel. Every day, I practice shadowing and review vocabulary for twenty minutes.",
      sampleAnswerVi:
          'Mình học tiếng Anh cho công việc và du lịch. Mỗi ngày mình luyện shadowing và ôn từ vựng khoảng 20 phút.',
      usefulKeywords: ['career', 'travel', 'practice', 'every day', 'confident'],
    ),
    QaRapidFireItem(
      id: 'qa-a2-late',
      cefrLevel: 'A2',
      category: 'Xử lý tình huống',
      questionEn: 'You are ten minutes late for a meetup with a friend. What do you say?',
      questionVi: 'Bạn đến trễ 10 phút trong buổi hẹn với bạn. Bạn sẽ nói thế nào?',
      suggestedIdeasVi: [
        'Xin lỗi chân thành ngay lập tức',
        'Giải thích ngắn (kẹt xe / trời mưa)',
        'Cảm ơn bạn đã đợi mình',
      ],
      sentenceFrames: [
        "I'm so sorry I'm late! The traffic was...",
        'Thanks a lot for waiting for me.',
      ],
      sampleAnswerEn:
          "I'm so sorry I'm late! Traffic was terrible near the bridge. Thanks so much for waiting for me.",
      sampleAnswerVi:
          'Mình xin lỗi vì đến trễ nhé! Đoạn gần cầu kẹt xe kinh khủng. Cảm ơn bạn nhiều vì đã đợi mình.',
      usefulKeywords: ['sorry', 'late', 'traffic', 'waiting', 'thanks'],
    ),
    QaRapidFireItem(
      id: 'qa-a2-recommend',
      cefrLevel: 'A2',
      category: 'Ăn uống',
      questionEn: 'Can you recommend a good place to eat near here?',
      questionVi: 'Bạn có thể gợi ý một quán ăn ngon gần đây không?',
      suggestedIdeasVi: [
        'Gợi ý 1 quán quen (phở, cà phê, cơm tấm...)',
        'Mô tả khoảng cách đi bộ bao lâu',
        'Nêu món ngon nhất nên thử ở quán đó',
      ],
      sentenceFrames: [
        'Sure! There is a great place just... from here.',
        'You should definitely try their...',
      ],
      sampleAnswerEn:
          "Sure! There's a great noodle shop just five minutes away on foot. You should definitely try their grilled pork noodles.",
      sampleAnswerVi:
          'Chắc chắn rồi! Có một quán bún rất ngon cách đây chỉ 5 phút đi bộ. Bạn nhất định nên thử bún thịt nướng ở đó.',
      usefulKeywords: ['recommend', 'minutes away', 'definitely', 'try', 'delicious'],
    ),

    // --- B1 (6 items) ---
    QaRapidFireItem(
      id: 'qa-b1-interview-intro',
      cefrLevel: 'B1',
      category: 'Công việc',
      questionEn: 'Could you tell me a little bit about yourself and your background?',
      questionVi: 'Bạn có thể giới thiệu đôi chút về bản thân và kinh nghiệm của mình không?',
      suggestedIdeasVi: [
        'Hiện tại: vai trò + số năm kinh nghiệm',
        'Quá khứ: 1 thành tựu hoặc dự án nổi bật',
        'Tương lai: lý do quan tâm vị trí/cơ hội mới',
      ],
      sentenceFrames: [
        'Sure. Currently, I work as a... with... years of experience.',
        'Recently, I focused on..., and now I am looking to...',
      ],
      sampleAnswerEn:
          'Sure. Currently, I work as a product analyst with three years of experience. Recently I led a reporting redesign, and now I am looking to grow in a collaborative team.',
      sampleAnswerVi:
          'Vâng. Hiện tại mình là chuyên viên phân tích sản phẩm với 3 năm kinh nghiệm. Gần đây mình phụ trách thiết kế lại hệ thống báo cáo và đang muốn phát triển trong một đội ngũ gắn kết.',
      usefulKeywords: ['currently', 'experience', 'focused on', 'project', 'team'],
    ),
    QaRapidFireItem(
      id: 'qa-b1-wfh',
      cefrLevel: 'B1',
      category: 'Ý kiến',
      questionEn: 'Do you prefer working from home or working in an office?',
      questionVi: 'Bạn thích làm việc tại nhà hay làm việc ở văn phòng hơn?',
      suggestedIdeasVi: [
        'Nêu quan điểm rõ (tại nhà / văn phòng / kết hợp hybrid)',
        'Đưa 1 lợi ích chính (tiết kiệm thời gian đi lại / dễ trao đổi trực tiếp)',
        'Nhắc nhẹ 1 nhược điểm để câu nói tự nhiên, khách quan',
      ],
      sentenceFrames: [
        'To be honest, I prefer... because it saves...',
        'On the other hand, going to the office helps with...',
      ],
      sampleAnswerEn:
          'To be honest, I prefer a hybrid schedule. Working from home helps me focus and skip traffic, while office days are great for brainstorming with colleagues.',
      sampleAnswerVi:
          'Thật lòng mình thích lịch làm việc kết hợp. Làm ở nhà giúp tập trung và đỡ kẹt xe, còn lên văn phòng lại rất tiện trao đổi ý tưởng với đồng nghiệp.',
      usefulKeywords: ['prefer', 'focus', 'traffic', 'hybrid', 'colleagues'],
    ),
    QaRapidFireItem(
      id: 'qa-b1-stress',
      cefrLevel: 'B1',
      category: 'Đời sống',
      questionEn: 'How do you usually deal with stress after a long week?',
      questionVi: 'Bạn thường giải tỏa căng thẳng thế nào sau một tuần làm việc dài?',
      suggestedIdeasVi: [
        'Tạm rời màn hình điện thoại / máy tính',
        'Đi bộ, tập thể dục hoặc nghe nhạc nhẹ',
        'Trò chuyện với bạn bè hoặc nấu một bữa ngon',
      ],
      sentenceFrames: [
        'Whenever I feel stressed, I usually...',
        'That really helps me clear my mind and...',
      ],
      sampleAnswerEn:
          'Whenever I feel stressed, I put my phone away and go for a long walk. It really helps me clear my mind and reset for the next week.',
      sampleAnswerVi:
          'Mỗi khi thấy căng thẳng, mình thường cất điện thoại đi và đi bộ một vòng dài. Cách đó giúp đầu óc thoáng hẳn và nạp năng lượng cho tuần mới.',
      usefulKeywords: ['stressed', 'clear my mind', 'walk', 'disconnect', 'recharge'],
    ),
    QaRapidFireItem(
      id: 'qa-b1-deadline',
      cefrLevel: 'B1',
      category: 'Công việc',
      questionEn: 'We might miss Friday’s deadline. How should we handle this?',
      questionVi: 'Chúng ta có nguy cơ trễ hạn thứ Sáu. Theo bạn nên xử lý thế nào?',
      suggestedIdeasVi: [
        'Báo sớm cho quản lý / khách hàng thay vì đợi đến phút chót',
        'Ưu tiên các hạng mục quan trọng nhất giao trước',
        'Đề xuất lịch bàn giao phần còn lại cụ thể',
      ],
      sentenceFrames: [
        'I think we should let... know as early as possible.',
        'We can prioritize... first and deliver the rest by...',
      ],
      sampleAnswerEn:
          'I think we should inform the client early, prioritize the core features for Friday, and propose a realistic date for the remaining items.',
      sampleAnswerVi:
          'Mình nghĩ nên báo khách hàng sớm, ưu tiên giao các tính năng cốt lõi vào thứ Sáu và đề xuất mốc thời gian khả thi cho phần còn lại.',
      usefulKeywords: ['inform', 'prioritize', 'core', 'propose', 'realistic'],
    ),
    QaRapidFireItem(
      id: 'qa-b1-clarify',
      cefrLevel: 'B1',
      category: 'Xử lý tình huống',
      questionEn: 'The other person spoke too fast during a call. How do you politely ask them to repeat?',
      questionVi: 'Đối phương nói quá nhanh trong cuộc gọi. Bạn sẽ nhờ họ nhắc lại lịch sự thế nào?',
      suggestedIdeasVi: [
        'Xin lỗi nhẹ vì đường truyền hoặc tốc độ nhanh',
        'Nhờ họ nói chậm lại hoặc nhắc lại ý cuối',
        'Xác nhận lại thông tin cho chắc chắn',
      ],
      sentenceFrames: [
        "Sorry, I didn't quite catch that. Could you...",
        'Just to make sure I understood correctly, did you mean...?',
      ],
      sampleAnswerEn:
          "Sorry, I didn't quite catch the last part. Could you repeat that a bit more slowly, please?",
      sampleAnswerVi:
          'Xin lỗi, mình chưa nghe rõ đoạn cuối. Bạn có thể nhắc lại chậm hơn một chút được không?',
      usefulKeywords: ['sorry', 'catch', 'repeat', 'slowly', 'make sure'],
    ),
    QaRapidFireItem(
      id: 'qa-b1-skill',
      cefrLevel: 'B1',
      category: 'Học tập',
      questionEn: 'What is one skill you would like to improve this year?',
      questionVi: 'Có kỹ năng nào bạn muốn cải thiện trong năm nay không?',
      suggestedIdeasVi: [
        'Kỹ năng thuyết trình / giao tiếp tiếng Anh tự tin',
        'Quản lý thời gian hoặc kỹ năng chuyên môn',
        'Cách bạn đang rèn luyện mỗi tuần',
      ],
      sentenceFrames: [
        "This year, I'm really focusing on improving my...",
        'I plan to achieve this by...',
      ],
      sampleAnswerEn:
          "This year, I'm focusing on improving my public speaking in English. I plan to practice short talks every week and ask for feedback.",
      sampleAnswerVi:
          'Năm nay mình tập trung cải thiện kỹ năng nói trước đám đông bằng tiếng Anh. Mình dự định tập nói ngắn mỗi tuần và xin góp ý.',
      usefulKeywords: ['focusing on', 'improving', 'plan to', 'practice', 'feedback'],
    ),

    // --- B2 (6 items) ---
    QaRapidFireItem(
      id: 'qa-b2-disagree',
      cefrLevel: 'B2',
      category: 'Công việc',
      questionEn: 'Your teammate suggests cutting testing time to launch faster. How do you disagree politely?',
      questionVi: 'Đồng nghiệp đề xuất cắt thời gian kiểm thử để ra mắt sớm hơn. Bạn phản đối khéo thế nào?',
      suggestedIdeasVi: [
        'Ghi nhận mục tiêu chung trước ("I see your point about...")',
        'Chỉ ra rủi ro thực tế (lỗi nghiêm trọng tốn thời gian sửa hơn)',
        'Đưa giải pháp trung hòa (test nhanh các luồng quan trọng nhất)',
      ],
      sentenceFrames: [
        'I see where you are coming from, however...',
        'What if we... instead so we can balance speed and quality?',
      ],
      sampleAnswerEn:
          'I see where you are coming from about launching early, however skipping testing could cause costly bugs later. What if we run a focused check on critical flows first?',
      sampleAnswerVi:
          'Mình hiểu ý bạn muốn ra mắt sớm, tuy nhiên bỏ qua kiểm thử có thể gây lỗi tốn kém về sau. Hay là mình kiểm tra tập trung vào các luồng chính trước nhé?',
      usefulKeywords: ['where you are coming from', 'however', 'risk', 'balance', 'critical'],
    ),
    QaRapidFireItem(
      id: 'qa-b2-ai-work',
      cefrLevel: 'B2',
      category: 'Ý kiến',
      questionEn: 'How has technology changed the way people communicate today?',
      questionVi: 'Công nghệ đã thay đổi cách con người giao tiếp ngày nay như thế nào?',
      suggestedIdeasVi: [
        'Tích cực: kết nối tức thời xuyên biên giới, tiện làm việc từ xa',
        'Hạn chế: ít trò chuyện mặt đối mặt, dễ hiểu nhầm qua tin nhắn',
        'Kết luận ngắn: cần cân bằng giữa online và trực tiếp',
      ],
      sentenceFrames: [
        'On one hand, technology has made it effortless to...',
        'At the same time, it has reduced... so we need to...',
      ],
      sampleAnswerEn:
          'On one hand, technology makes it effortless to stay in touch across time zones. At the same time, quick text messages can easily cause misunderstandings compared to face-to-face talks.',
      sampleAnswerVi:
          'Một mặt, công nghệ giúp giữ liên lạc xuyên múi giờ cực dễ dàng. Mặt khác, tin nhắn ngắn dễ gây hiểu nhầm hơn so với trò chuyện trực tiếp.',
      usefulKeywords: ['on one hand', 'effortless', 'at the same time', 'misunderstandings', 'face-to-face'],
    ),
    QaRapidFireItem(
      id: 'qa-b2-mistake',
      cefrLevel: 'B2',
      category: 'Công việc',
      questionEn: 'Tell me about a time you made a mistake and what you learned from it.',
      questionVi: 'Hãy kể về một lần bạn mắc sai lầm và bài học bạn rút ra.',
      suggestedIdeasVi: [
        'Mô tả ngắn sự việc (hiểu nhầm yêu cầu / ước lượng thiếu thời gian)',
        'Cách bạn chủ động khắc phục ngay',
        'Quy trình bạn thay đổi sau đó để không lặp lại',
      ],
      sentenceFrames: [
        'A while ago, I misjudged... which led to...',
        'Since then, I always make sure to...',
      ],
      sampleAnswerEn:
          'A while ago, I underestimated how long a data migration would take. I immediately flagged the delay, fixed the bottleneck, and since then I always build buffer time into my estimates.',
      sampleAnswerVi:
          'Trước đây mình từng ước lượng thiếu thời gian chuyển đổi dữ liệu. Mình lập tức báo sớm, xử lý nút thắt, và từ đó luôn cộng thêm thời gian dự phòng.',
      usefulKeywords: ['underestimated', 'immediately', 'learned', 'since then', 'estimates'],
    ),
    QaRapidFireItem(
      id: 'qa-b2-salary',
      cefrLevel: 'B2',
      category: 'Công việc',
      questionEn: 'What are your expectations regarding compensation or career growth here?',
      questionVi: 'Bạn kỳ vọng gì về đãi ngộ hoặc lộ trình phát triển ở đây?',
      suggestedIdeasVi: [
        'Nêu sự hào hứng với vai trò trước',
        'Nhấn mạnh mức đãi ngộ tương xứng giá trị & thị trường',
        'Nêu rõ mong muốn học hỏi và đảm nhận trách nhiệm lớn hơn',
      ],
      sentenceFrames: [
        'Beyond a competitive package, what matters most to me is...',
        'Based on my experience, I am looking for a range around...',
      ],
      sampleAnswerEn:
          'Beyond a competitive salary aligned with market rates, what matters most to me is clear mentorship and the chance to take ownership of impactful projects.',
      sampleAnswerVi:
          'Ngoài mức lương cạnh tranh theo thị trường, điều quan trọng nhất với mình là được hướng dẫn rõ ràng và có cơ hội chủ động dẫn dắt các dự án tạo giá trị.',
      usefulKeywords: ['competitive', 'aligned', 'matters most', 'ownership', 'impactful'],
    ),
    QaRapidFireItem(
      id: 'qa-b2-city-life',
      cefrLevel: 'B2',
      category: 'Ý kiến',
      questionEn: 'What are the biggest pros and cons of living in a major city?',
      questionVi: 'Ưu và nhược điểm lớn nhất khi sống ở thành phố lớn là gì?',
      suggestedIdeasVi: [
        'Ưu: nhiều cơ hội việc làm, dịch vụ y tế/giáo dục, tiện ích',
        'Nhược: chi phí sinh hoạt cao, kẹt xe và ô nhiễm tiếng ồn',
        'Cá nhân bạn thấy đáng đánh đổi hay không',
      ],
      sentenceFrames: [
        'The main advantage is undoubtedly...',
        'The downside, however, is that...',
      ],
      sampleAnswerEn:
          'The main advantage is undoubtedly career opportunities and convenient services. The downside, however, is the rising cost of living and daily traffic congestion.',
      sampleAnswerVi:
          'Lợi thế lớn nhất chắc chắn là cơ hội nghề nghiệp và dịch vụ tiện lợi. Tuy nhiên, mặt trái là chi phí sinh hoạt ngày càng cao và cảnh kẹt xe mỗi ngày.',
      usefulKeywords: ['advantage', 'opportunities', 'downside', 'cost of living', 'congestion'],
    ),
    QaRapidFireItem(
      id: 'qa-b2-complaint',
      cefrLevel: 'B2',
      category: 'Xử lý tình huống',
      questionEn: 'Your hotel room is noisy and the air conditioner is broken. How do you talk to reception?',
      questionVi: 'Phòng khách sạn quá ồn và máy lạnh bị hỏng. Bạn trao đổi với lễ tân thế nào?',
      suggestedIdeasVi: [
        'Giữ thái độ lịch sự nhưng dứt khoát',
        'Nêu rõ cả 2 vấn đề cụ thể',
        'Yêu cầu giải pháp rõ ràng (đổi phòng hoặc sửa ngay)',
      ],
      sentenceFrames: [
        'Excuse me, I hate to bother you, but there seems to be an issue with...',
        'Would it be possible to switch to a quieter room?',
      ],
      sampleAnswerEn:
          'Excuse me, there seems to be an issue with my room—the air conditioner is not cooling and street noise is quite loud. Would it be possible to move to a quieter room?',
      sampleAnswerVi:
          'Xin lỗi, phòng mình đang có chút vấn đề—máy lạnh không mát và tiếng xe ngoài đường khá ồn. Khách sạn có thể đổi cho mình sang phòng yên tĩnh hơn được không?',
      usefulKeywords: ['issue', 'air conditioner', 'quieter', 'possible', 'move'],
    ),

    // --- C1 (6 items) ---
    QaRapidFireItem(
      id: 'qa-c1-tradeoff',
      cefrLevel: 'C1',
      category: 'Công việc',
      questionEn: 'How do you make decisions when stakeholders have conflicting priorities?',
      questionVi: 'Bạn ra quyết định thế nào khi các bên liên quan có ưu tiên trái ngược nhau?',
      suggestedIdeasVi: [
        'Đưa mọi người quay về mục tiêu chung đo lường được',
        'Trình bày minh bạch đánh đổi (trade-offs) dựa trên dữ liệu',
        'Chốt phương án thử nghiệm nhỏ nếu chưa đồng thuận hoàn toàn',
      ],
      sentenceFrames: [
        'I start by aligning everyone around the shared business goal...',
        'Once the trade-offs are transparent, it is much easier to...',
      ],
      sampleAnswerEn:
          'I start by aligning everyone around measurable user impact, then lay out the trade-offs transparently with data so the group can agree on a pragmatic path forward.',
      sampleAnswerVi:
          'Mình bắt đầu bằng việc thống nhất mục tiêu tác động tới người dùng có thể đo được, rồi trình bày minh bạch các đánh đổi bằng dữ liệu để cả nhóm chọn hướng khả thi nhất.',
      usefulKeywords: ['aligning', 'measurable', 'trade-offs', 'transparently', 'pragmatic'],
    ),
    QaRapidFireItem(
      id: 'qa-c1-lifelong',
      cefrLevel: 'C1',
      category: 'Ý kiến',
      questionEn: 'Why is adaptability often considered more valuable than static expertise today?',
      questionVi: 'Vì sao khả năng thích nghi thường được đánh giá cao hơn kiến thức cố định ngày nay?',
      suggestedIdeasVi: [
        'Công cụ và ngành nghề thay đổi quá nhanh',
        'Người biết tự học lại (unlearn & relearn) giữ được lợi thế lâu dài',
        'Kiến thức nền vẫn quan trọng, nhưng cần kết hợp tư duy linh hoạt',
      ],
      sentenceFrames: [
        'Given how rapidly industries evolve, ...',
        'While foundational expertise still matters, being able to... sets people apart.',
      ],
      sampleAnswerEn:
          'Given how rapidly tools and markets evolve, static skills can become outdated within years. While solid fundamentals still matter, the willingness to unlearn and adapt is what truly sustains long-term growth.',
      sampleAnswerVi:
          'Với tốc độ thay đổi chóng mặt của công cụ và thị trường, kỹ năng cố định rất nhanh lỗi thời. Dù nền tảng vững vẫn quan trọng, sự sẵn sàng học lại và thích nghi mới tạo đà phát triển bền vững.',
      usefulKeywords: ['rapidly', 'outdated', 'fundamentals', 'adapt', 'sustainable'],
    ),
    QaRapidFireItem(
      id: 'qa-c1-feedback',
      cefrLevel: 'C1',
      category: 'Công việc',
      questionEn: 'How do you deliver constructive criticism without demotivating a colleague?',
      questionVi: 'Bạn đưa góp ý mang tính xây dựng thế nào để không làm đồng nghiệp nản lòng?',
      suggestedIdeasVi: [
        'Trao đổi riêng tư, tập trung vào hành vi/sản phẩm thay vì cá nhân',
        'Dẫn ví dụ cụ thể và tác động của nó',
        'Hỏi góc nhìn của họ và cùng bàn bước cải thiện',
      ],
      sentenceFrames: [
        'I make sure to focus on specific observable outcomes rather than...',
        'Framing it as a joint problem to solve keeps the conversation...',
      ],
      sampleAnswerEn:
          'I keep feedback private, focus on specific observable outcomes rather than personality, and invite their perspective so we can co-create an actionable next step.',
      sampleAnswerVi:
          'Mình góp ý riêng tư, tập trung vào kết quả cụ thể thay vì đánh giá cá nhân, và lắng nghe góc nhìn của họ để cùng thống nhất bước cải thiện khả thi.',
      usefulKeywords: ['private', 'specific', 'outcomes', 'perspective', 'actionable'],
    ),
    QaRapidFireItem(
      id: 'qa-c1-privacy',
      cefrLevel: 'C1',
      category: 'Ý kiến',
      questionEn: 'Where should we draw the line between personalization and user privacy?',
      questionVi: 'Chúng ta nên vạch ranh giới giữa cá nhân hóa và quyền riêng tư người dùng ở đâu?',
      suggestedIdeasVi: [
        'Nguyên tắc tối thiểu hóa dữ liệu và đồng ý minh bạch (opt-in)',
        'Cá nhân hóa xử lý ngay trên thiết bị (on-device / offline) là hướng bền vững',
        'Người dùng phải kiểm soát và xóa dữ liệu dễ dàng',
      ],
      sentenceFrames: [
        'In my view, personalization should always be built on explicit consent...',
        'Whenever feasible, processing data locally strikes the right balance between...',
      ],
      sampleAnswerEn:
          'In my view, personalization should rely on explicit consent and minimal data collection. Whenever feasible, keeping computation local on the device strikes the right balance between usefulness and privacy.',
      sampleAnswerVi:
          'Theo mình, cá nhân hóa cần dựa trên sự đồng thuận minh bạch và thu thập tối thiểu. Khi có thể, xử lý ngay trên thiết bị là điểm cân bằng tốt nhất giữa tiện ích và quyền riêng tư.',
      usefulKeywords: ['explicit consent', 'minimal', 'locally', 'balance', 'privacy'],
    ),
    QaRapidFireItem(
      id: 'qa-c1-negotiate-scope',
      cefrLevel: 'C1',
      category: 'Xử lý tình huống',
      questionEn: 'A client asks for a major extra feature right before release at no extra cost. How do you respond?',
      questionVi: 'Khách hàng yêu cầu thêm tính năng lớn sát ngày phát hành mà không tăng phí. Bạn phản hồi ra sao?',
      suggestedIdeasVi: [
        'Ghi nhận giá trị ý tưởng của khách hàng',
        'Làm rõ ảnh hưởng đến tiến độ/rủi ro bản phát hành hiện tại',
        'Đề xuất đưa vào Phase 2 với báo giá/lịch trình rõ ràng',
      ],
      sentenceFrames: [
        'That is definitely a valuable addition; however, incorporating it now would...',
        'To protect the launch quality, I recommend scheduling it for...',
      ],
      sampleAnswerEn:
          'That is a valuable addition; however, incorporating it right before release would jeopardize our launch timeline and stability. To protect quality, I recommend scoping it as a fast-follow in Phase 2.',
      sampleAnswerVi:
          'Đó là bổ sung rất giá trị, tuy nhiên thêm ngay sát ngày ra mắt sẽ ảnh hưởng tiến độ và độ ổn định. Để đảm bảo chất lượng, mình đề xuất đưa nó vào Phase 2 ngay sau bản phát hành này.',
      usefulKeywords: ['valuable', 'jeopardize', 'timeline', 'stability', 'Phase 2'],
    ),
    QaRapidFireItem(
      id: 'qa-c1-burnout',
      cefrLevel: 'C1',
      category: 'Đời sống',
      questionEn: 'What practical boundaries help prevent burnout in a hyper-connected workplace?',
      questionVi: 'Những ranh giới thực tế nào giúp tránh kiệt sức trong môi trường luôn trực tuyến?',
      suggestedIdeasVi: [
        'Tắt thông báo công việc sau giờ làm và truyền thông rõ lịch phản hồi',
        'Tách biệt không gian làm việc và nghỉ ngơi',
        'Chủ động chặn khung giờ tập trung sâu (deep work)',
      ],
      sentenceFrames: [
        'Setting clear expectations around response times is essential...',
        'Equally important is protecting dedicated offline hours to...',
      ],
      sampleAnswerEn:
          'Setting clear expectations around after-hours messaging is essential. Equally important is muting work notifications in the evening and protecting uninterrupted blocks for deep focus during the day.',
      sampleAnswerVi:
          'Thiết lập kỳ vọng rõ ràng về nhắn tin ngoài giờ là điều thiết yếu. Quan trọng không kém là tắt thông báo công việc buổi tối và bảo vệ các khung giờ tập trung sâu trong ngày.',
      usefulKeywords: ['expectations', 'after-hours', 'notifications', 'uninterrupted', 'boundaries'],
    ),
  ];
}

class SurvivalChunk {
  final String en;
  final String vi;
  final String exampleEn;
  final String cefrLevel;

  const SurvivalChunk({
    required this.en,
    required this.vi,
    required this.exampleEn,
    this.cefrLevel = 'A2',
  });
}

class SurvivalChunkGroup {
  final String id;
  final String title;
  final String subtitle;
  final List<SurvivalChunk> chunks;

  const SurvivalChunkGroup({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.chunks,
  });

  static const List<SurvivalChunkGroup> groups = [
    SurvivalChunkGroup(
      id: 'repair',
      title: 'Hỏi lại khi nghe không rõ',
      subtitle: 'Cứu nguy ngay khi người bản xứ nói nhanh hoặc dùng từ lạ',
      chunks: [
        SurvivalChunk(
          en: "Sorry, I didn't quite catch that.",
          vi: 'Xin lỗi, tôi chưa nghe rõ câu vừa rồi.',
          exampleEn: "Sorry, I didn't quite catch that. Could you say it again?",
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'Could you speak a little more slowly, please?',
          vi: 'Bạn có thể nói chậm hơn một chút được không?',
          exampleEn: 'Excuse me, could you speak a little more slowly, please?',
          cefrLevel: 'A1',
        ),
        SurvivalChunk(
          en: 'What do you mean by...?',
          vi: 'Ý bạn là gì khi nói...?',
          exampleEn: 'What do you mean by a "soft launch"?',
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'Just to make sure I understood correctly...',
          vi: 'Để chắc chắn mình hiểu đúng ý bạn...',
          exampleEn:
              'Just to make sure I understood correctly, we meet at nine, right?',
          cefrLevel: 'B1',
        ),
      ],
    ),
    SurvivalChunkGroup(
      id: 'fillers',
      title: 'Câu giờ tự nhiên khi đang nghĩ (Fillers)',
      subtitle: 'Tránh im lặng ngập ngừng hay "à... ừm..." kiểu tiếng Việt',
      chunks: [
        SurvivalChunk(
          en: "That's a good question. Let me think...",
          vi: 'Câu hỏi hay đấy. Để mình nghĩ một chút...',
          exampleEn:
              "That's a good question. Let me think for a second about the best option.",
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'To be honest, ...',
          vi: 'Thật lòng mà nói thì...',
          exampleEn: "To be honest, I haven't tried that restaurant yet.",
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'How should I put this...',
          vi: 'Nên diễn đạt sao cho dễ hiểu nhỉ...',
          exampleEn: 'How should I put this—it is simple on paper, but tricky in practice.',
          cefrLevel: 'B2',
        ),
        SurvivalChunk(
          en: 'Well, it depends on...',
          vi: 'À, điều đó còn tùy vào...',
          exampleEn: 'Well, it depends on the weather and how much time we have.',
          cefrLevel: 'B1',
        ),
      ],
    ),
    SurvivalChunkGroup(
      id: 'polite-refusal',
      title: 'Từ chối & Phản đối lịch sự',
      subtitle: 'Nói "không" mà vẫn giữ thiện cảm trong đời sống và công việc',
      chunks: [
        SurvivalChunk(
          en: "I'd love to, but unfortunately...",
          vi: 'Mình rất muốn, nhưng tiếc là...',
          exampleEn: "I'd love to join, but unfortunately I have a family dinner tonight.",
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'I see your point, however...',
          vi: 'Mình hiểu ý bạn, tuy nhiên...',
          exampleEn: 'I see your point, however we need to check the budget first.',
          cefrLevel: 'B1',
        ),
        SurvivalChunk(
          en: "I'm afraid that won't be possible right now.",
          vi: 'Mình e là lúc này chưa làm được điều đó.',
          exampleEn:
              "I'm afraid that won't be possible right now, but we can revisit it next month.",
          cefrLevel: 'B2',
        ),
        SurvivalChunk(
          en: 'Could we take a rain check?',
          vi: 'Mình xin hẹn dịp khác được không?',
          exampleEn: "I'm swamped today—could we take a rain check for Friday?",
          cefrLevel: 'B2',
        ),
      ],
    ),
    SurvivalChunkGroup(
      id: 'small-talk',
      title: 'Mở chuyện & Kết thúc tự nhiên',
      subtitle: 'Giữ nhịp trò chuyện thân thiện và chào tạm biệt khéo',
      chunks: [
        SurvivalChunk(
          en: "How's your week going so far?",
          vi: 'Tuần này của bạn tới giờ thế nào rồi?',
          exampleEn: "Hey Alex! How's your week going so far?",
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'That sounds awesome! Tell me more.',
          vi: 'Nghe tuyệt quá! Kể thêm đi.',
          exampleEn: 'You went hiking in Da Lat? That sounds awesome! Tell me more.',
          cefrLevel: 'A2',
        ),
        SurvivalChunk(
          en: 'Anyway, I should get going.',
          vi: 'Thôi, mình phải đi rồi.',
          exampleEn: 'It was great catching up! Anyway, I should get going.',
          cefrLevel: 'B1',
        ),
        SurvivalChunk(
          en: "Let's stay in touch!",
          vi: 'Giữ liên lạc nhé!',
          exampleEn: "Thanks for the coffee today. Let's stay in touch!",
          cefrLevel: 'A2',
        ),
      ],
    ),
  ];
}
