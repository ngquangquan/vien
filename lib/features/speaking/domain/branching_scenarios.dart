import 'dialogue_models.dart';

class BranchingChoice {
  final String id;
  final String intentVi;
  final String toneTag;
  final String expectedEn;
  final List<String> alternatives;
  final List<String> keywords;
  final String vi;
  final String nextNodeId;

  const BranchingChoice({
    required this.id,
    required this.intentVi,
    required this.toneTag,
    required this.expectedEn,
    this.alternatives = const [],
    this.keywords = const [],
    required this.vi,
    required this.nextNodeId,
  });
}

class BranchingNode {
  final String id;
  final String partnerEn;
  final String partnerVi;
  final List<BranchingChoice> choices;
  final String? endingTitleVi;
  final String? endingTipVi;

  const BranchingNode({
    required this.id,
    required this.partnerEn,
    required this.partnerVi,
    this.choices = const [],
    this.endingTitleVi,
    this.endingTipVi,
  });

  bool get isEnding => choices.isEmpty;
}

class BranchingScenario {
  final String id;
  final String cefrLevel;
  final String topicCategory;
  final String title;
  final String titleVi;
  final String partnerRole;
  final String userRole;
  final String situationVi;
  final String startNodeId;
  final Map<String, BranchingNode> nodes;

  const BranchingScenario({
    required this.id,
    required this.cefrLevel,
    required this.topicCategory,
    required this.title,
    required this.titleVi,
    required this.partnerRole,
    required this.userRole,
    required this.situationVi,
    required this.startNodeId,
    required this.nodes,
  });

  BranchingNode get startNode => nodes[startNodeId]!;

  int get totalEndings => nodes.values.where((n) => n.isEnding).length;

  static List<BranchingScenario> filtered({
    String? cefrLevel,
    String? topicCategory,
  }) {
    Iterable<BranchingScenario> list = scenarios;
    if (cefrLevel != null && cefrLevel.trim().isNotEmpty) {
      final target = cefrLevel.trim().toUpperCase();
      list = list.where((s) => s.cefrLevel == target);
    }
    if (topicCategory != null && topicCategory.trim().isNotEmpty) {
      list = list.where((s) => s.topicCategory == topicCategory);
    }
    return list.toList();
  }

  static const List<BranchingScenario> scenarios = [
    // 1. A1 - Café out of stock
    BranchingScenario(
      id: 'br-a1-cafe-out',
      cefrLevel: 'A1',
      topicCategory: DialogueTopicCategories.foodShopping,
      title: 'Sold Out at the Coffee Shop',
      titleVi: 'Quán cà phê hết món bạn muốn gọi',
      partnerRole: 'Barista',
      userRole: 'Khách hàng',
      situationVi:
          'Bạn định gọi iced latte nhưng quán vừa hết sữa tươi. Hãy xoay xở chọn món khác hoặc hỏi gợi ý.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              "I'm really sorry, we just ran out of fresh milk for the iced latte. Would you like something else?",
          partnerVi:
              'Xin lỗi bạn, quán vừa hết sữa tươi cho món latte đá rồi. Bạn có muốn gọi món khác không?',
          choices: [
            BranchingChoice(
              id: 'c-americano',
              intentVi: 'Đổi sang Americano đá ít đường',
              toneTag: 'Nhanh gọn',
              expectedEn: 'No problem! Can I have an iced Americano with a little sugar?',
              alternatives: [
                "That's okay. I'd like an iced Americano with less sugar, please.",
                'No worries, can I get an iced Americano instead?',
              ],
              keywords: ['iced', 'Americano', 'sugar'],
              vi: 'Không sao đâu! Cho mình một ly Americano đá ít đường nhé.',
              nextNodeId: 'size-upsell',
            ),
            BranchingChoice(
              id: 'c-recommend',
              intentVi: 'Hỏi nhân viên gợi ý món bán chạy',
              toneTag: 'Tự nhiên',
              expectedEn: 'What cold drink do you recommend instead?',
              alternatives: [
                'Could you recommend another cold drink?',
                "What's your most popular iced drink?",
              ],
              keywords: ['recommend', 'cold', 'drink'],
              vi: 'Bạn gợi ý giúp mình món đồ uống lạnh khác được không?',
              nextNodeId: 'barista-rec',
            ),
            BranchingChoice(
              id: 'c-leave',
              intentVi: 'Từ chối lịch sự và hẹn quay lại sau',
              toneTag: 'Từ chối khéo',
              expectedEn: "Oh, that's okay. I'll come back another time, thanks!",
              alternatives: [
                "No worries, I'll stop by next time. Thank you!",
              ],
              keywords: ['okay', 'another time', 'thanks'],
              vi: 'Ồ, không sao đâu. Để lúc khác mình ghé lại nhé, cảm ơn bạn!',
              nextNodeId: 'end-polite-leave',
            ),
          ],
        ),
        'size-upsell': BranchingNode(
          id: 'size-upsell',
          partnerEn:
              'Sure thing! Would you like medium or large, and any pastry to go with it?',
          partnerVi:
              'Vâng ạ! Bạn dùng cỡ vừa hay cỡ lớn, và có muốn thêm bánh ngọt ăn kèm không?',
          choices: [
            BranchingChoice(
              id: 'c-med-only',
              intentVi: 'Chỉ lấy cỡ vừa mang đi',
              toneTag: 'Gọn gàng',
              expectedEn: 'Just a medium to go, please. How much is that?',
              alternatives: [
                'Medium to go is fine, thanks. How much do I owe you?',
              ],
              keywords: ['medium', 'to go', 'how much'],
              vi: 'Chỉ một ly cỡ vừa mang đi thôi ạ. Hết bao nhiêu tiền vậy?',
              nextNodeId: 'end-fast-order',
            ),
            BranchingChoice(
              id: 'c-add-croissant',
              intentVi: 'Lấy cỡ lớn thêm 1 bánh sừng bò',
              toneTag: 'Thoải mái',
              expectedEn: "I'll take a large and one croissant, please.",
              alternatives: [
                'Can I get a large one and a croissant as well?',
              ],
              keywords: ['large', 'croissant'],
              vi: 'Cho mình một ly cỡ lớn và thêm một bánh sừng bò nhé.',
              nextNodeId: 'end-combo-order',
            ),
          ],
        ),
        'barista-rec': BranchingNode(
          id: 'barista-rec',
          partnerEn:
              'Our iced cold brew with oat milk is super popular today—it tastes smooth and slightly sweet.',
          partnerVi:
              'Món cold brew sữa yến mạch hôm nay rất chạy—vị êm và ngọt nhẹ ạ.',
          choices: [
            BranchingChoice(
              id: 'c-try-rec',
              intentVi: 'Đồng ý thử ngay món gợi ý',
              toneTag: 'Hào hứng',
              expectedEn: 'That sounds great! I will try the cold brew with oat milk.',
              alternatives: [
                "Sounds delicious! I'll have that one, please.",
              ],
              keywords: ['sounds great', 'try', 'cold brew'],
              vi: 'Nghe tuyệt đấy! Cho mình thử món cold brew sữa yến mạch nhé.',
              nextNodeId: 'end-new-favorite',
            ),
            BranchingChoice(
              id: 'c-no-oat',
              intentVi: 'Hỏi trà đào vì không hợp sữa yến mạch',
              toneTag: 'Lịch sự',
              expectedEn: "I'm not a big fan of oat milk. Do you have iced peach tea?",
              alternatives: [
                'Actually, do you have iced peach tea instead?',
              ],
              keywords: ['peach tea', 'have'],
              vi: 'Mình không hợp sữa yến mạch lắm. Quán có trà đào đá không?',
              nextNodeId: 'end-tea-order',
            ),
          ],
        ),
        'end-fast-order': BranchingNode(
          id: 'end-fast-order',
          partnerEn:
              "That's three dollars and fifty cents. Your iced Americano will be ready in a minute!",
          partnerVi: 'Tổng cộng 3 đô 50 xu ạ. Americano đá của bạn sẽ xong trong một phút!',
          endingTitleVi: 'Đổi món nhanh gọn',
          endingTipVi:
              'Cụm "No problem / Just a medium to go" giúp xử lý tình huống hết món tự nhiên và lịch sự.',
        ),
        'end-combo-order': BranchingNode(
          id: 'end-combo-order',
          partnerEn:
              'Awesome choice! Would you like me to warm up the croissant for you?',
          partnerVi: 'Lựa chọn tuyệt vời! Bạn có muốn mình hâm nóng bánh sừng bò không?',
          endingTitleVi: 'Gọi combo ăn sáng trọn vẹn',
          endingTipVi:
              'Dùng "I\'ll take..." khi chốt món nghe rất tự nhiên trong quán ăn/cửa hàng.',
        ),
        'end-new-favorite': BranchingNode(
          id: 'end-new-favorite',
          partnerEn:
              'Coming right up! Hope you love it—let me know if you want extra ice.',
          partnerVi: 'Có ngay đây ạ! Hy vọng bạn sẽ thích—cứ báo mình nếu cần thêm đá nhé.',
          endingTitleVi: 'Khám phá món mới qua gợi ý',
          endingTipVi:
              'Hỏi "What do you recommend?" và đáp "That sounds great!" là cặp câu giao tiếp cực kỳ ăn điểm.',
        ),
        'end-tea-order': BranchingNode(
          id: 'end-tea-order',
          partnerEn:
              'Yes, our iced peach tea is freshly brewed! One medium coming right up.',
          partnerVi: 'Có ạ, trà đào đá vừa pha mới luôn! Một ly cỡ vừa có ngay ạ.',
          endingTitleVi: 'Linh hoạt chọn đồ uống thay thế',
          endingTipVi:
              'Dùng "I\'m not a big fan of..." để từ chối món mình không thích một cách rất mềm mỏng.',
        ),
        'end-polite-leave': BranchingNode(
          id: 'end-polite-leave',
          partnerEn:
              'Totally understand! Sorry again, and have a wonderful day!',
          partnerVi: 'Mình hoàn toàn hiểu ạ! Xin lỗi bạn lần nữa và chúc bạn một ngày tốt lành!',
          endingTitleVi: 'Từ chối nhẹ nhàng & lịch sự',
          endingTipVi:
              'Khi rời đi mà không mua, câu "I\'ll come back another time, thanks!" giữ không khí rất thân thiện.',
        ),
      },
    ),

    // 2. A2 - Rescheduling plans with a friend
    BranchingScenario(
      id: 'br-a2-reschedule',
      cefrLevel: 'A2',
      topicCategory: DialogueTopicCategories.dailyLife,
      title: 'Rescheduling Dinner Last-Minute',
      titleVi: 'Đổi lịch hẹn ăn tối phút chót',
      partnerRole: 'Alex (Bạn thân)',
      userRole: 'Bạn',
      situationVi:
          'Bạn có hẹn ăn tối lúc 7 giờ với Alex nhưng công ty bất ngờ phát sinh việc gấp. Hãy xử lý khéo để bạn không buồn.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              "Hey! I'm about to head to the restaurant. Are we still on for seven o'clock?",
          partnerVi:
              'Này! Mình sắp ra nhà hàng rồi. Mình vẫn gặp nhau lúc 7 giờ chứ?',
          choices: [
            BranchingChoice(
              id: 'c-delay',
              intentVi: 'Xin lỗi và hỏi lùi lại 45 phút được không',
              toneTag: 'Chủ động',
              expectedEn:
                  "I'm so sorry, something urgent came up at work. Could we push it back to seven forty-five?",
              alternatives: [
                'Sorry! Work got busy. Can we meet at seven forty-five instead?',
              ],
              keywords: ['sorry', 'work', 'seven forty-five'],
              vi: 'Mình xin lỗi quá, công ty có việc gấp. Mình lùi sang 7 giờ 45 được không?',
              nextNodeId: 'alex-delay-ok',
            ),
            BranchingChoice(
              id: 'c-friday',
              intentVi: 'Xin hủy tối nay và hẹn bù vào thứ Sáu (mình mời)',
              toneTag: 'Chân thành',
              expectedEn:
                  "I feel terrible, but I have to work late tonight. Can we reschedule for Friday? Dinner is on me!",
              alternatives: [
                "I'm really sorry, I can't make it tonight. How about Friday instead? My treat!",
              ],
              keywords: ['sorry', 'tonight', 'Friday'],
              vi: 'Mình ngại quá, tối nay phải làm muộn rồi. Đổi sang thứ Sáu được không? Mình khao!',
              nextNodeId: 'alex-friday',
            ),
          ],
        ),
        'alex-delay-ok': BranchingNode(
          id: 'alex-delay-ok',
          partnerEn:
              "No problem at all! I'll wait at the café next door until you're done. Text me when you leave.",
          partnerVi:
              'Không sao đâu! Mình ngồi chờ ở quán cà phê kế bên tới khi bạn xong. Lúc nào đi thì nhắn mình nhé.',
          choices: [
            BranchingChoice(
              id: 'c-appreciate',
              intentVi: 'Cảm ơn và hứa khao ly cà phê',
              toneTag: 'Thân thiện',
              expectedEn:
                  "You're a lifesaver! Order whatever you want, coffee is on me.",
              alternatives: [
                "Thanks so much for understanding! I'll pay for your coffee.",
              ],
              keywords: ['thanks', 'coffee', 'on me'],
              vi: 'Cảm ơn bạn nhiều lắm! Cứ gọi thoải mái nhé, cà phê để mình trả.',
              nextNodeId: 'end-late-dinner',
            ),
          ],
        ),
        'alex-friday': BranchingNode(
          id: 'alex-friday',
          partnerEn:
              "Haha, don't worry about it! Friday at seven works great for me. Same restaurant?",
          partnerVi:
              'Haha, đừng lo! 7 giờ thứ Sáu rất ổn với mình. Vẫn nhà hàng cũ nhé?',
          choices: [
            BranchingChoice(
              id: 'c-same-place',
              intentVi: 'Chốt nhà hàng cũ và mình sẽ đặt bàn trước',
              toneTag: 'Chu đáo',
              expectedEn:
                  "Yes, same place! I'll book a table for seven so we don't have to wait.",
              alternatives: [
                'Sounds good! I will make a reservation for Friday at seven.',
              ],
              keywords: ['same place', 'book', 'seven'],
              vi: 'Ừ, chỗ cũ nhé! Mình sẽ đặt bàn lúc 7 giờ để đỡ phải chờ.',
              nextNodeId: 'end-friday-booked',
            ),
            BranchingChoice(
              id: 'c-new-place',
              intentVi: 'Đề xuất thử quán đồ Nhật mới mở gần nhà bạn',
              toneTag: 'Gợi ý mới',
              expectedEn:
                  'Actually, there is a new Japanese place near you. Want to try it on Friday?',
              alternatives: [
                'How about trying the new Japanese restaurant near your place?',
              ],
              keywords: ['new', 'Japanese', 'Friday'],
              vi: 'Thật ra gần nhà bạn mới mở quán Nhật ngon lắm. Thứ Sáu thử chỗ đó nhé?',
              nextNodeId: 'end-new-spot',
            ),
          ],
        ),
        'end-late-dinner': BranchingNode(
          id: 'end-late-dinner',
          partnerEn: 'Deal! Take your time and drive safely.',
          partnerVi: 'Chốt luôn! Cứ làm xong đi rồi lái xe cẩn thận nhé.',
          endingTitleVi: 'Lùi giờ thành công',
          endingTipVi:
              'Cụm "push it back to..." (lùi lịch sang...) và "...is on me" (để mình mời) dùng cực nhiều trong đời sống.',
        ),
        'end-friday-booked': BranchingNode(
          id: 'end-friday-booked',
          partnerEn: "Perfect, see you Friday! Good luck finishing up tonight.",
          partnerVi: 'Tuyệt vời, hẹn thứ Sáu nhé! Chúc tối nay xử lý xong việc sớm.',
          endingTitleVi: 'Đổi lịch gọn gàng & chu đáo',
          endingTipVi:
              'Khi phải hủy hẹn, đưa ngay ngày thay thế cụ thể cho thấy bạn thật sự trân trọng cuộc hẹn.',
        ),
        'end-new-spot': BranchingNode(
          id: 'end-new-spot',
          partnerEn:
              "Ooh, I've been wanting to try that place! See you there on Friday.",
          partnerVi: 'Ồ, mình cũng đang muốn thử quán đó! Hẹn gặp bạn ở đó thứ Sáu nhé.',
          endingTitleVi: 'Đổi lịch kèm bất ngờ thú vị',
          endingTipVi:
              'Chuyển hướng sang 1 gợi ý mới vui vẻ giúp xóa tan cảm giác ngại khi phải dời hẹn.',
        ),
      },
    ),

    // 3. A2 - Clothing exchange / refund
    BranchingScenario(
      id: 'br-a2-exchange',
      cefrLevel: 'A2',
      topicCategory: DialogueTopicCategories.foodShopping,
      title: 'Exchanging a Jacket at the Store',
      titleVi: 'Đổi trả áo khoác bị chật tại cửa hàng',
      partnerRole: 'Nhân viên bán hàng',
      userRole: 'Khách hàng',
      situationVi:
          'Bạn mới mua chiếc áo khoác hôm qua nhưng mặc hơi chật. Cửa hàng không còn cỡ L màu xanh bạn chọn.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              "I checked our stock, and we're out of the blue jacket in size large. We do have black in large, or I can issue a refund.",
          partnerVi:
              'Mình vừa kiểm tra kho, áo khoác xanh cỡ L hết mất rồi ạ. Bên mình còn màu đen cỡ L, hoặc mình có thể hoàn tiền cho bạn.',
          choices: [
            BranchingChoice(
              id: 'c-try-black',
              intentVi: 'Xin thử chiếc màu đen cỡ L xem có hợp không',
              toneTag: 'Linh hoạt',
              expectedEn: 'Could I try on the black one in large first?',
              alternatives: [
                'Can I try the large black jacket to see how it fits?',
              ],
              keywords: ['try', 'black', 'large'],
              vi: 'Cho mình thử chiếc màu đen cỡ L trước được không?',
              nextNodeId: 'try-black-result',
            ),
            BranchingChoice(
              id: 'c-refund',
              intentVi: 'Xin hoàn tiền lại vào thẻ vì thích đúng màu xanh',
              toneTag: 'Dứt khoát',
              expectedEn:
                  "I really wanted the blue one, so could I get a refund to my card please? Here's my receipt.",
              alternatives: [
                "I'd prefer a refund if possible. Here is my receipt.",
              ],
              keywords: ['refund', 'receipt'],
              vi: 'Mình thích đúng màu xanh hơn, nên cho mình xin hoàn tiền về thẻ nhé. Hóa đơn đây ạ.',
              nextNodeId: 'end-refund',
            ),
          ],
        ),
        'try-black-result': BranchingNode(
          id: 'try-black-result',
          partnerEn:
              'Of course! How does the large black jacket feel on you?',
          partnerVi: 'Tất nhiên ạ! Chiếc áo đen cỡ L mặc có vừa vặn không bạn?',
          choices: [
            BranchingChoice(
              id: 'c-keep-black',
              intentVi: 'Vừa in luôn, đồng ý đổi sang chiếc màu đen',
              toneTag: 'Hài lòng',
              expectedEn:
                  "It fits really well! I'll exchange it for this black one.",
              alternatives: [
                "This fits great, I'd like to swap for the black one please.",
              ],
              keywords: ['fits', 'exchange', 'black'],
              vi: 'Mặc vừa vặn lắm! Cho mình đổi sang chiếc màu đen này nhé.',
              nextNodeId: 'end-exchange',
            ),
            BranchingChoice(
              id: 'c-other-branch',
              intentVi: 'Hỏi xem chi nhánh khác có còn màu xanh cỡ L không',
              toneTag: 'Chủ động',
              expectedEn:
                  'It fits well, but do you know if another branch has the blue one in large?',
              alternatives: [
                'Could you check if another store has the blue jacket in large?',
              ],
              keywords: ['check', 'another', 'blue'],
              vi: 'Cỡ thì vừa rồi, nhưng bạn xem giúp chi nhánh khác có còn màu xanh cỡ L không?',
              nextNodeId: 'end-branch-hold',
            ),
          ],
        ),
        'end-exchange': BranchingNode(
          id: 'end-exchange',
          partnerEn:
              "Done! There's no price difference, and here is your updated receipt.",
          partnerVi: 'Xong rồi ạ! Không chênh lệch giá, đây là hóa đơn mới của bạn.',
          endingTitleVi: 'Đổi hàng nhanh chóng',
          endingTipVi:
              'Dùng "exchange it for..." hoặc "swap for..." khi đổi sản phẩm tương đương.',
        ),
        'end-branch-hold': BranchingNode(
          id: 'end-branch-hold',
          partnerEn:
              'Let me check... Yes! Our downtown store has two left. I can put one on hold under your name!',
          partnerVi: 'Để mình xem... Có ạ! Chi nhánh trung tâm còn 2 chiếc. Mình có thể giữ sẵn dưới tên bạn!',
          endingTitleVi: 'Tìm được đúng màu tại chi nhánh khác',
          endingTipVi:
              'Đừng ngại hỏi "check if another branch has..." — nhân viên thường giữ hàng ("put on hold") giúp bạn.',
        ),
        'end-refund': BranchingNode(
          id: 'end-refund',
          partnerEn:
              'No problem at all. The refund has been processed and should appear on your card within three days.',
          partnerVi: 'Không vấn đề gì ạ. Tiền hoàn đã được xử lý và sẽ về thẻ trong vòng 3 ngày.',
          endingTitleVi: 'Hoàn tiền lịch sự & rõ ràng',
          endingTipVi:
              'Nhớ đưa hóa đơn kèm câu "Here\'s my receipt" và nói rõ hình thức hoàn tiền ("to my card").',
        ),
      },
    ),

    // 4. B1 - Flight delay at the airport
    BranchingScenario(
      id: 'br-b1-flight-delay',
      cefrLevel: 'B1',
      topicCategory: DialogueTopicCategories.travel,
      title: 'Handling a Flight Delay',
      titleVi: 'Xử lý chuyến bay bị hoãn tại sân bay',
      partnerRole: 'Nhân viên hãng bay',
      userRole: 'Hành khách',
      situationVi:
          'Chuyến bay của bạn vừa thông báo hoãn 4 tiếng, có nguy cơ lỡ chuyến nối chuyến hoặc cuộc họp quan trọng.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              'Hello, I apologize for the inconvenience. Flight 204 is delayed by four hours due to weather. How can I assist you?',
          partnerVi:
              'Chào bạn, rất xin lỗi vì sự bất tiện. Chuyến bay 204 bị hoãn 4 tiếng do thời tiết. Tôi có thể hỗ trợ gì cho bạn?',
          choices: [
            BranchingChoice(
              id: 'c-rebook',
              intentVi: 'Hỏi chuyển sang chuyến bay sớm hơn vì có chuyến nối chuyến',
              toneTag: 'Khẩn cấp',
              expectedEn:
                  'I have a connecting flight to catch. Is there any earlier flight you could rebook me on?',
              alternatives: [
                'I might miss my connection. Could you put me on an earlier flight?',
              ],
              keywords: ['connecting', 'earlier flight', 'rebook'],
              vi: 'Tôi có chuyến nối chuyến cần kịp. Hãng có chuyến nào sớm hơn để đổi cho tôi không?',
              nextNodeId: 'rebook-offer',
            ),
            BranchingChoice(
              id: 'c-voucher',
              intentVi: 'Hỏi về phiếu ăn uống & phòng chờ trong lúc đợi',
              toneTag: 'Bình tĩnh',
              expectedEn:
                  'Since it is a four-hour delay, are meal vouchers or lounge access available while I wait?',
              alternatives: [
                'Could I get a meal voucher during this four-hour delay?',
              ],
              keywords: ['delay', 'meal voucher', 'wait'],
              vi: 'Vì hoãn tới 4 tiếng, hãng có hỗ trợ phiếu ăn uống hoặc phòng chờ trong lúc đợi không?',
              nextNodeId: 'end-voucher',
            ),
          ],
        ),
        'rebook-offer': BranchingNode(
          id: 'rebook-offer',
          partnerEn:
              'I see one seat left on a partner airline departing in fifty minutes, though it only has a middle seat.',
          partnerVi:
              'Tôi thấy còn 1 ghế trên hãng đối tác khởi hành sau 50 phút nữa, nhưng chỉ còn ghế giữa thôi ạ.',
          choices: [
            BranchingChoice(
              id: 'c-take-seat',
              intentVi: 'Chấp nhận ghế giữa ngay và hỏi hành lý ký gửi có tự chuyển không',
              toneTag: 'Quyết đoán',
              expectedEn:
                  "A middle seat is totally fine! Will my checked luggage be transferred automatically?",
              alternatives: [
                "I'll take it! Will my checked bag move to the new flight automatically?",
              ],
              keywords: ['fine', 'checked luggage', 'transferred'],
              vi: 'Ghế giữa hoàn toàn ổn! Hành lý ký gửi của tôi có được tự động chuyển sang chuyến mới không?',
              nextNodeId: 'end-rebooked',
            ),
            BranchingChoice(
              id: 'c-keep-orig',
              intentVi: 'Quá gấp để ra cổng — chọn giữ chuyến cũ và xin đổi chuyến nối chuyến sau',
              toneTag: 'An toàn',
              expectedEn:
                  'Fifty minutes feels too tight. Could I stay on this flight and have my connection rebooked instead?',
              alternatives: [
                'That seems too rushed. Can you rebook my connecting flight instead?',
              ],
              keywords: ['too tight', 'stay', 'connection'],
              vi: '50 phút hơi gấp quá. Tôi giữ chuyến này và nhờ hãng đổi giúp chuyến nối chuyến sau được không?',
              nextNodeId: 'end-connection-moved',
            ),
          ],
        ),
        'end-rebooked': BranchingNode(
          id: 'end-rebooked',
          partnerEn:
              "Yes, we'll tag it for priority transfer right away. Here is your new boarding pass—gate B12!",
          partnerVi:
              'Có ạ, bên tôi sẽ gắn thẻ chuyển ưu tiên ngay. Đây là thẻ lên máy bay mới của bạn—cổng B12!',
          endingTitleVi: 'Đổi chuyến thành công & kịp lịch trình',
          endingTipVi:
              'Luôn nhớ hỏi thêm về "checked luggage transfer" mỗi khi đổi chuyến bay gấp.',
        ),
        'end-connection-moved': BranchingNode(
          id: 'end-connection-moved',
          partnerEn:
              'Good call. I have confirmed you on the next connecting flight with no extra fee, plus a meal voucher.',
          partnerVi:
              'Rất hợp lý. Tôi đã xác nhận chuyến nối chuyến kế tiếp miễn phí kèm một phiếu ăn cho bạn.',
          endingTitleVi: 'Giữ lịch trình an toàn, không vội vã',
          endingTipVi:
              'Cụm "too tight" (quá sát giờ) là cách nói tự nhiên khi thời gian chuyển tiếp không đủ.',
        ),
        'end-voucher': BranchingNode(
          id: 'end-voucher',
          partnerEn:
              'Absolutely! Here is a twenty-dollar meal voucher valid at all terminal cafés, and we will text you any gate updates.',
          partnerVi:
              'Chắc chắn rồi ạ! Đây là phiếu ăn 20 đô dùng được tại mọi quán trong nhà ga, hãng cũng sẽ nhắn tin khi có cập nhật cổng.',
          endingTitleVi: 'Nhận quyền lợi hỗ trợ đầy đủ',
          endingTipVi:
              'Hỏi thẳng "Are meal vouchers available?" một cách lịch sự luôn hiệu quả khi chuyến bay hoãn trên 3 giờ.',
        ),
      },
    ),

    // 5. B1 - Hotel room issue
    BranchingScenario(
      id: 'br-b1-hotel-issue',
      cefrLevel: 'B1',
      topicCategory: DialogueTopicCategories.travel,
      title: 'Resolving a Hotel Room Issue',
      titleVi: 'Xử lý phòng khách sạn ồn & hỏng điều hòa',
      partnerRole: 'Lễ tân khách sạn',
      userRole: 'Khách lưu trú',
      situationVi:
          'Bạn vừa nhận phòng nhưng điều hòa không mát và tiếng xe ngoài đường rất ồn. Bạn xuống quầy lễ tân trao đổi.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              'Good evening! How is everything in room 405 so far?',
          partnerVi: 'Chào buổi tối! Phòng 405 tới giờ mọi thứ ổn cả chứ ạ?',
          choices: [
            BranchingChoice(
              id: 'c-switch-room',
              intentVi: 'Báo 2 vấn đề lịch sự và đề nghị đổi sang phòng yên tĩnh hơn',
              toneTag: 'Lịch sự',
              expectedEn:
                  "Actually, the air conditioner isn't cooling and street noise is quite loud. Would it be possible to switch to a quieter room?",
              alternatives: [
                'There is an issue with the AC and traffic noise. Could I move to a quieter room?',
              ],
              keywords: ['air conditioner', 'noise', 'quieter room'],
              vi: 'Thật ra điều hòa không mát và tiếng xe ngoài đường khá ồn. Tôi đổi sang phòng yên tĩnh hơn được không?',
              nextNodeId: 'room-options',
            ),
            BranchingChoice(
              id: 'c-send-tech',
              intentVi: 'Nhờ kỹ thuật lên kiểm tra điều hòa ngay trong tối nay',
              toneTag: 'Nhẹ nhàng',
              expectedEn:
                  'Could you send someone up to check the air conditioner? It does not seem to be cooling properly.',
              alternatives: [
                'The air conditioner is not working well. Can maintenance take a look tonight?',
              ],
              keywords: ['check', 'air conditioner', 'cooling'],
              vi: 'Bạn cử người lên kiểm tra điều hòa giúp tôi được không? Nó không làm mát được.',
              nextNodeId: 'end-tech-fixed',
            ),
          ],
        ),
        'room-options': BranchingNode(
          id: 'room-options',
          partnerEn:
              'I am so sorry about that! We have a quiet courtyard room on the eighth floor ready right now—shall I bring up the new key card?',
          partnerVi:
              'Tôi rất xin lỗi về việc này! Khách sạn còn một phòng hướng sân trong yên tĩnh ở tầng 8 sẵn sàng ngay—tôi mang thẻ phòng mới lên nhé?',
          choices: [
            BranchingChoice(
              id: 'c-accept-room',
              intentVi: 'Đồng ý ngay và hỏi có thể nhờ hỗ trợ chuyển hành lý không',
              toneTag: 'Chu đáo',
              expectedEn:
                  'That would be wonderful, thank you! Could someone help me move my luggage upstairs?',
              alternatives: [
                'Yes please! Could a bellhop help with my bags?',
              ],
              keywords: ['thank you', 'help', 'luggage'],
              vi: 'Tuyệt quá, cảm ơn bạn! Có ai hỗ trợ tôi chuyển hành lý lên tầng trên được không?',
              nextNodeId: 'end-upgraded',
            ),
            BranchingChoice(
              id: 'c-check-first',
              intentVi: 'Xin xem thử phòng mới trước khi chuyển đồ',
              toneTag: 'Cẩn thận',
              expectedEn:
                  'Thanks! Would you mind if I take a quick look at the new room before moving my things?',
              alternatives: [
                'Can I check out the room on the eighth floor first?',
              ],
              keywords: ['quick look', 'new room', 'before'],
              vi: 'Cảm ơn bạn! Tôi lên xem qua phòng mới một chút trước khi dọn đồ sang được không?',
              nextNodeId: 'end-inspected',
            ),
          ],
        ),
        'end-upgraded': BranchingNode(
          id: 'end-upgraded',
          partnerEn:
              'Of course! Our bellhop is on the way, and we have also added complimentary breakfast for tomorrow morning.',
          partnerVi:
              'Tất nhiên ạ! Nhân viên hành lý đang lên ngay, và khách sạn cũng tặng thêm bữa sáng miễn phí ngày mai ạ.',
          endingTitleVi: 'Đổi sang phòng yên tĩnh + tặng bữa sáng',
          endingTipVi:
              'Trình bày sự cố rõ ràng nhưng bình tĩnh ("Would it be possible to...") thường nhận được hỗ trợ tốt nhất.',
        ),
        'end-inspected': BranchingNode(
          id: 'end-inspected',
          partnerEn:
              'Not at all! Let me walk you up right now so you can make sure the AC and noise level are comfortable.',
          partnerVi:
              'Không phiền chút nào! Để tôi đưa bạn lên xem ngay cho yên tâm về điều hòa và độ yên tĩnh.',
          endingTitleVi: 'Kiểm tra kỹ trước khi đổi phòng',
          endingTipVi:
              'Cấu trúc "Would you mind if I..." cực kỳ lịch sự khi đưa yêu cầu cá nhân.',
        ),
        'end-tech-fixed': BranchingNode(
          id: 'end-tech-fixed',
          partnerEn:
              'Our technician will be there in ten minutes. If it cannot be fixed quickly, we will move you to another room right away.',
          partnerVi:
              'Kỹ thuật viên sẽ lên sau 10 phút. Nếu không sửa nhanh được, chúng tôi sẽ đổi phòng ngay cho bạn.',
          endingTitleVi: 'Xử lý nhanh ngay tại phòng',
          endingTipVi:
              'Cụm "It doesn\'t seem to be..." giúp phản ánh lỗi khách quan mà không gây căng thẳng.',
        ),
      },
    ),

    // 6. B2 - Team meeting pushback
    BranchingScenario(
      id: 'br-b2-team-pushback',
      cefrLevel: 'B2',
      topicCategory: DialogueTopicCategories.work,
      title: 'Pushing Back on Skipping QA',
      titleVi: 'Phản đối khéo việc bỏ qua kiểm thử để kịp deadline',
      partnerRole: 'PM / Đồng nghiệp',
      userRole: 'Thành viên dự án',
      situationVi:
          'Quản lý dự án đề xuất bỏ qua giai đoạn QA để kịp ra mắt vào thứ Sáu. Bạn cần bảo vệ chất lượng mà vẫn giữ tinh thần hợp tác.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              'If we skip the final QA cycle, we can launch on Friday as promised. What do you think?',
          partnerVi:
              'Nếu mình bỏ qua vòng QA cuối thì có thể ra mắt đúng thứ Sáu như đã hứa. Bạn thấy sao?',
          choices: [
            BranchingChoice(
              id: 'c-focused-qa',
              intentVi: 'Phản đối việc bỏ hẳn QA, đề xuất kiểm tra nhanh luồng cốt lõi trong 1 ngày',
              toneTag: 'Cân bằng',
              expectedEn:
                  'I see the urgency of Friday, however skipping QA altogether is risky. What if we run a focused check on critical flows tomorrow?',
              alternatives: [
                'I understand the deadline, but skipping QA could cause serious bugs. Can we test just the critical paths first?',
              ],
              keywords: ['risky', 'focused', 'critical'],
              vi: 'Mình hiểu thứ Sáu rất gấp, nhưng bỏ hẳn QA quá rủi ro. Hay ngày mai mình test tập trung các luồng cốt lõi?',
              nextNodeId: 'pm-compromise',
            ),
            BranchingChoice(
              id: 'c-delay-monday',
              intentVi: 'Đề xuất dời sang thứ Hai để đảm bảo chất lượng và báo trước cho khách',
              toneTag: 'Thẳng thắn',
              expectedEn:
                  'I think launching with untested code could hurt user trust. Would it make more sense to inform stakeholders and ship cleanly on Monday?',
              alternatives: [
                'Honestly, shipping without testing could backfire. Let us move the launch to Monday and communicate early.',
              ],
              keywords: ['trust', 'Monday', 'stakeholders'],
              vi: 'Ra mắt bản chưa kiểm thử có thể ảnh hưởng uy tín. Hay mình báo sớm cho các bên và phát hành chắc chắn vào thứ Hai?',
              nextNodeId: 'end-monday-launch',
            ),
          ],
        ),
        'pm-compromise': BranchingNode(
          id: 'pm-compromise',
          partnerEn:
              'A focused check sounds reasonable. Which areas would you prioritize so we still hit Friday afternoon?',
          partnerVi:
              'Test tập trung nghe hợp lý đấy. Bạn sẽ ưu tiên phần nào để vẫn kịp chiều thứ Sáu?',
          choices: [
            BranchingChoice(
              id: 'c-checkout-login',
              intentVi: 'Ưu tiên luồng đăng nhập & thanh toán, các lỗi giao diện nhỏ xử lý tuần sau',
              toneTag: 'Chuyên nghiệp',
              expectedEn:
                  'Let us prioritize login and payment flows, and log any minor UI polish for next week.',
              alternatives: [
                'We should focus on login and payments first, and push minor visual fixes to next week.',
              ],
              keywords: ['prioritize', 'login', 'payment', 'next week'],
              vi: 'Mình ưu tiên luồng đăng nhập và thanh toán, còn các chỉnh sửa giao diện nhỏ để tuần sau nhé.',
              nextNodeId: 'end-smart-compromise',
            ),
          ],
        ),
        'end-smart-compromise': BranchingNode(
          id: 'end-smart-compromise',
          partnerEn:
              'Perfect! That protects the core experience without missing our target. Let us align with QA right after this call.',
          partnerVi:
              'Tuyệt vời! Cách đó vừa bảo vệ trải nghiệm cốt lõi vừa kịp mục tiêu. Mình thống nhất với QA ngay sau cuộc họp nhé.',
          endingTitleVi: 'Đạt thỏa hiệp tối ưu giữa tốc độ & chất lượng',
          endingTipVi:
              'Công thức "I see your point, however... What if we...?" giúp phản biện chuyên nghiệp mà không đối đầu.',
        ),
        'end-monday-launch': BranchingNode(
          id: 'end-monday-launch',
          partnerEn:
              "You're right—one extra business day is much better than rolling back a broken release. I'll send the update to stakeholders today.",
          partnerVi:
              'Bạn nói đúng—thêm 1 ngày làm việc vẫn tốt hơn nhiều so với phải thu hồi bản lỗi. Hôm nay mình sẽ gửi cập nhật cho các bên.',
          endingTitleVi: 'Thuyết phục dời lịch phát hành an toàn',
          endingTipVi:
              'Gắn lý lẽ kỹ thuật với tác động kinh doanh ("user trust") giúp quản lý dễ đồng tình hơn hẳn.',
        ),
      },
    ),

    // 7. B2 - Interview negotiation
    BranchingScenario(
      id: 'br-b2-interview-salary',
      cefrLevel: 'B2',
      topicCategory: DialogueTopicCategories.work,
      title: 'Navigating a Salary Expectation Question',
      titleVi: 'Trả lời khéo câu hỏi mức lương kỳ vọng khi phỏng vấn',
      partnerRole: 'Nhà tuyển dụng (HR)',
      userRole: 'Ứng viên',
      situationVi:
          'Trong vòng phỏng vấn, HR bất ngờ hỏi sớm mức lương mong muốn của bạn. Hãy trả lời tự tin và chuyên nghiệp.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              'Before we wrap up, what salary range are you looking for in this role?',
          partnerVi:
              'Trước khi kết thúc, bạn đang kỳ vọng khoảng lương bao nhiêu cho vị trí này?',
          choices: [
            BranchingChoice(
              id: 'c-ask-budget',
              intentVi: 'Hỏi ngược lại khoảng ngân sách của công ty trước khi chốt con số',
              toneTag: 'Chiến lược',
              expectedEn:
                  "I'm really excited about the role. Could you share the budgeted salary range for this position first?",
              alternatives: [
                'I would love to learn what budget range the company has set for this role.',
              ],
              keywords: ['excited', 'budget', 'range'],
              vi: 'Mình rất hào hứng với vị trí này. Công ty có thể chia sẻ khoảng ngân sách dự kiến trước được không?',
              nextNodeId: 'hr-shares-range',
            ),
            BranchingChoice(
              id: 'c-give-range',
              intentVi: 'Đưa ra khoảng lương linh hoạt dựa trên kinh nghiệm và tổng đãi ngộ',
              toneTag: 'Tự tin',
              expectedEn:
                  'Based on my experience and market rates, I am targeting a competitive range, though I also consider the overall package and growth opportunities.',
              alternatives: [
                'I am looking for a competitive market rate, and I am open to discussing the total compensation package.',
              ],
              keywords: ['experience', 'competitive', 'package'],
              vi: 'Dựa trên kinh nghiệm và mặt bằng thị trường, mình hướng tới mức cạnh tranh và cũng cân nhắc tổng đãi ngộ cùng cơ hội phát triển.',
              nextNodeId: 'end-balanced-answer',
            ),
          ],
        ),
        'hr-shares-range': BranchingNode(
          id: 'hr-shares-range',
          partnerEn:
              'Of course—our range for this role is between two thousand and two thousand five hundred dollars per month, depending on experience.',
          partnerVi:
              'Tất nhiên—khung lương cho vị trí này từ 2.000 đến 2.500 đô mỗi tháng tùy kinh nghiệm ạ.',
          choices: [
            BranchingChoice(
              id: 'c-align-upper',
              intentVi: 'Xác nhận phù hợp và định vị ở nửa trên của khung lương nhờ kinh nghiệm thực chiến',
              toneTag: 'Thuyết phục',
              expectedEn:
                  'That range aligns well with my expectations. Given my track record leading projects, I would be aiming toward the upper half of that range.',
              alternatives: [
                'That sounds aligned! With my experience, I would aim for the higher end of that range.',
              ],
              keywords: ['aligns', 'experience', 'upper'],
              vi: 'Khung lương đó rất phù hợp. Với kinh nghiệm dẫn dắt dự án của mình, mình hướng tới nửa trên của khung đó.',
              nextNodeId: 'end-anchored-well',
            ),
          ],
        ),
        'end-anchored-well': BranchingNode(
          id: 'end-anchored-well',
          partnerEn:
              'That makes complete sense given your background. We will move you forward to the final round next week!',
          partnerVi:
              'Hoàn toàn hợp lý với kinh nghiệm của bạn. Chúng tôi sẽ đưa bạn vào vòng cuối tuần tới nhé!',
          endingTitleVi: 'Định vị mức lương xuất sắc',
          endingTipVi:
              'Cụm "aligns well with..." và "aiming toward the upper half" giúp đàm phán lương rất khéo léo.',
        ),
        'end-balanced-answer': BranchingNode(
          id: 'end-balanced-answer',
          partnerEn:
              'Great mindset! Once the hiring manager confirms the scope, we will share a detailed offer breakdown.',
          partnerVi:
              'Tư duy rất tốt! Khi quản lý tuyển dụng chốt phạm vi công việc, chúng tôi sẽ gửi chi tiết đãi ngộ.',
          endingTitleVi: 'Giữ thế chủ động trong vòng Offer',
          endingTipVi:
              'Nhắc đến "total compensation package" cho thấy bạn nhìn nhận toàn diện hơn ngoài lương cứng.',
        ),
      },
    ),

    // 8. C1 - Scope creep negotiation
    BranchingScenario(
      id: 'br-c1-scope-creep',
      cefrLevel: 'C1',
      topicCategory: DialogueTopicCategories.business,
      title: 'Handling Last-Minute Scope Creep',
      titleVi: 'Thương lượng khi khách hàng đòi thêm tính năng sát giờ G',
      partnerRole: 'Khách hàng (Enterprise)',
      userRole: 'Trưởng dự án',
      situationVi:
          'Chỉ còn 4 ngày nữa là bàn giao, khách hàng yêu cầu bổ sung bảng phân tích xuất PDF phức tạp mà không muốn tăng ngân sách hay lùi ngày.',
      startNodeId: 'start',
      nodes: {
        'start': BranchingNode(
          id: 'start',
          partnerEn:
              'Could your team also squeeze in custom PDF analytics exports before Monday’s launch? Our executives really want it in version one.',
          partnerVi:
              'Đội bạn có thể nhét thêm tính năng xuất báo cáo PDF tùy chỉnh trước khi ra mắt thứ Hai không? Ban lãnh đạo rất muốn có ở bản 1.',
          choices: [
            BranchingChoice(
              id: 'c-phase2',
              intentVi: 'Ghi nhận giá trị, bảo vệ chất lượng bản 1 và chốt làm ngay ở Phase 2',
              toneTag: 'Chuyên nghiệp',
              expectedEn:
                  'That is a valuable addition; however, adding it four days before launch would jeopardize stability. I recommend delivering it as our top priority in Phase 2.',
              alternatives: [
                'I appreciate why executives want it, but squeezing it in now risks our launch stability. Let us prioritize it right after launch in Phase 2.',
              ],
              keywords: ['valuable', 'stability', 'Phase 2'],
              vi: 'Đó là tính năng rất giá trị, nhưng thêm trước ngày ra mắt 4 ngày sẽ ảnh hưởng độ ổn định. Mình đề xuất ưu tiên số 1 cho Phase 2.',
              nextNodeId: 'client-pushes-back',
            ),
            BranchingChoice(
              id: 'c-tradeoff',
              intentVi: 'Đề xuất đổi ngang (trade-off): thêm PDF thì hoãn 1 tính năng phụ khác sang bản sau',
              toneTag: 'Thương lượng',
              expectedEn:
                  'We can explore fitting a basic PDF export in, provided we swap out a lower-priority feature of similar effort to protect Monday’s deadline.',
              alternatives: [
                'To keep Monday on track, we could include a basic PDF export if we defer another lower-priority item.',
              ],
              keywords: ['basic', 'swap', 'deadline'],
              vi: 'Chúng ta có thể cân nhắc bản xuất PDF cơ bản nếu đổi bằng việc dời 1 hạng mục ít ưu tiên hơn để giữ nguyên hạn thứ Hai.',
              nextNodeId: 'end-tradeoff-win',
            ),
          ],
        ),
        'client-pushes-back': BranchingNode(
          id: 'client-pushes-back',
          partnerEn:
              'Is there at least a lightweight workaround we can show the executives on Monday morning?',
          partnerVi:
              'Ít nhất có giải pháp tạm thời nào gọn nhẹ để trình bày với ban lãnh đạo sáng thứ Hai không?',
          choices: [
            BranchingChoice(
              id: 'c-csv-workaround',
              intentVi: 'Đề xuất xuất CSV có sẵn cho thứ Hai + trình diễn bản mẫu PDF cho Phase 2',
              toneTag: 'Giải pháp sáng tạo',
              expectedEn:
                  'Absolutely—we can enable clean CSV export for Monday and prepare an interactive mockup of the PDF dashboard for their review.',
              alternatives: [
                'Yes! We can provide CSV export on Monday along with a clear preview of the upcoming PDF report.',
              ],
              keywords: ['CSV', 'Monday', 'mockup'],
              vi: 'Chắc chắn rồi—thứ Hai ta bật sẵn xuất CSV gọn đẹp kèm bản mẫu giao diện PDF cho ban lãnh đạo duyệt.',
              nextNodeId: 'end-executive-win',
            ),
          ],
        ),
        'end-executive-win': BranchingNode(
          id: 'end-executive-win',
          partnerEn:
              'That solves our immediate need without putting Monday at risk. Thank you for thinking proactively!',
          partnerVi:
              'Cách đó giải quyết ngay nhu cầu trước mắt mà không gây rủi ro cho thứ Hai. Cảm ơn bạn đã rất chủ động!',
          endingTitleVi: 'Vừa bảo vệ tiến độ vừa làm hài lòng lãnh đạo',
          endingTipVi:
              'Đề xuất "lightweight workaround" (CSV + mockup) là đỉnh cao giao tiếp C1 trong quản trị kỳ vọng khách hàng.',
        ),
        'end-tradeoff-win': BranchingNode(
          id: 'end-tradeoff-win',
          partnerEn:
              'Fair point. Let us defer the custom theme settings to Phase 2 so the team can deliver the basic PDF export cleanly.',
          partnerVi:
              'Rất công bằng. Mình dời phần tùy chỉnh giao diện sang Phase 2 để đội bạn làm gọn tính năng xuất PDF cơ bản nhé.',
          endingTitleVi: 'Đàm phán Trade-off minh bạch thành công',
          endingTipVi:
              'Dùng "provided we..." (với điều kiện là...) thể hiện rõ nguyên tắc đánh đổi phạm vi một cách lịch sự và thuyết phục.',
        ),
      },
    ),
  ];
}
