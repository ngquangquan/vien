class MinimalPairItem {
  final String wordA;
  final String ipaA;
  final String viA;
  final String wordB;
  final String ipaB;
  final String viB;
  final String tip;

  const MinimalPairItem({
    required this.wordA,
    required this.ipaA,
    required this.viA,
    required this.wordB,
    required this.ipaB,
    required this.viB,
    required this.tip,
  });
}

class MinimalPairGroup {
  final String id;
  final String label;
  final String title;
  final String guideVi;
  final List<MinimalPairItem> pairs;

  const MinimalPairGroup({
    required this.id,
    required this.label,
    required this.title,
    required this.guideVi,
    required this.pairs,
  });

  static const List<MinimalPairGroup> defaults = [
    MinimalPairGroup(
      id: 'i-short-long',
      label: '/ɪ/ – /iː/',
      title: 'Nguyên âm ngắn /ɪ/ vs dài /iː/',
      guideVi:
          '/ɪ/ ngắn, thả lỏng miệng (gần "i" pha "ê"); /iː/ kéo dài và căng khóe miệng như đang cười.',
      pairs: [
        MinimalPairItem(
          wordA: 'ship',
          ipaA: '/ʃɪp/',
          viA: 'con tàu',
          wordB: 'sheep',
          ipaB: '/ʃiːp/',
          viB: 'con cừu',
          tip: 'Kéo dài âm /iː/ ở "sheep" để tránh đọc nhầm thành "ship".',
        ),
        MinimalPairItem(
          wordA: 'live',
          ipaA: '/lɪv/',
          viA: 'sống',
          wordB: 'leave',
          ipaB: '/liːv/',
          viB: 'rời đi',
          tip: '"live" (động từ) đọc ngắn gọn /lɪv/, "leave" kéo dài /liːv/.',
        ),
        MinimalPairItem(
          wordA: 'sit',
          ipaA: '/sɪt/',
          viA: 'ngồi',
          wordB: 'seat',
          ipaB: '/siːt/',
          viB: 'chỗ ngồi',
          tip: '"sit down" đọc nhanh âm /ɪ/; "take a seat" kéo dài /iː/.',
        ),
        MinimalPairItem(
          wordA: 'fill',
          ipaA: '/fɪl/',
          viA: 'làm đầy',
          wordB: 'feel',
          ipaB: '/fiːl/',
          viB: 'cảm thấy',
          tip: 'Âm cuối /l/ uốn lưỡi nhẹ lên lợi trên ở cả hai từ.',
        ),
        MinimalPairItem(
          wordA: 'bit',
          ipaA: '/bɪt/',
          viA: 'một chút',
          wordB: 'beat',
          ipaB: '/biːt/',
          viB: 'nhịp điệu / đánh bại',
          tip: 'Phân biệt rõ độ dài nguyên âm trước âm bật /t/.',
        ),
      ],
    ),
    MinimalPairGroup(
      id: 'th-vs-s-t',
      label: '/θ/ – /s, t/',
      title: 'Âm đặt lưỡi /θ/ (th) vs /s/ & /t/',
      guideVi:
          'Với /θ/ (th), đặt đầu lưỡi chạm nhẹ giữa hai hàm răng và thổi hơi ra — không đọc thành "x" hay "thờ" tiếng Việt.',
      pairs: [
        MinimalPairItem(
          wordA: 'think',
          ipaA: '/θɪŋk/',
          viA: 'suy nghĩ',
          wordB: 'sink',
          ipaB: '/sɪŋk/',
          viB: 'bồn rửa / chìm',
          tip: 'Đặt lưỡi giữa hai răng cho "think", thu lưỡi vào trong cho "sink".',
        ),
        MinimalPairItem(
          wordA: 'thank',
          ipaA: '/θæŋk/',
          viA: 'cảm ơn',
          wordB: 'sank',
          ipaB: '/sæŋk/',
          viB: 'đã chìm',
          tip: '"thank you" bắt đầu bằng luồng hơi mềm qua kẽ răng /θ/.',
        ),
        MinimalPairItem(
          wordA: 'thick',
          ipaA: '/θɪk/',
          viA: 'dày',
          wordB: 'sick',
          ipaB: '/sɪk/',
          viB: 'bị ốm',
          tip: 'Chú ý không xì hơi mạnh kiểu /s/ khi nói "thick".',
        ),
        MinimalPairItem(
          wordA: 'three',
          ipaA: '/θriː/',
          viA: 'số ba',
          wordB: 'tree',
          ipaB: '/triː/',
          viB: 'cái cây',
          tip: '"three" thổi hơi /θ/ rồi cuộn lưỡi /r/; "tree" bật mạnh /t/.',
        ),
        MinimalPairItem(
          wordA: 'path',
          ipaA: '/pæθ/',
          viA: 'con đường nhỏ',
          wordB: 'pass',
          ipaB: '/pæs/',
          viB: 'đi qua / vượt qua',
          tip: 'Âm cuối /θ/ vẫn phải đưa đầu lưỡi ra nhẹ giữa hai răng.',
        ),
      ],
    ),
    MinimalPairGroup(
      id: 'sh-vs-s',
      label: '/ʃ/ – /s/',
      title: 'Âm chu môi /ʃ/ (sh) vs /s/',
      guideVi:
          '/ʃ/ cần chu tròn môi về phía trước (như khi ra hiệu suỵt "shhh"); /s/ kéo nhẹ khóe miệng sang hai bên.',
      pairs: [
        MinimalPairItem(
          wordA: 'she',
          ipaA: '/ʃiː/',
          viA: 'cô ấy',
          wordB: 'see',
          ipaB: '/siː/',
          viB: 'nhìn thấy',
          tip: 'Chu môi rõ khi nói "she" để tách biệt khỏi "see".',
        ),
        MinimalPairItem(
          wordA: 'short',
          ipaA: '/ʃɔːrt/',
          viA: 'ngắn / thấp',
          wordB: 'sort',
          ipaB: '/sɔːrt/',
          viB: 'loại / sắp xếp',
          tip: 'Giữ môi tròn khi bật "short".',
        ),
        MinimalPairItem(
          wordA: 'shoe',
          ipaA: '/ʃuː/',
          viA: 'chiếc giày',
          wordB: 'sue',
          ipaB: '/suː/',
          viB: 'kiện tụng',
          tip: 'Âm /ʃ/ dày và trầm hơn tiếng xì mảnh của /s/.',
        ),
        MinimalPairItem(
          wordA: 'wash',
          ipaA: '/wɑːʃ/',
          viA: 'rửa / giặt',
          wordB: 'was',
          ipaB: '/wʌz/',
          viB: 'đã là',
          tip: '"wash" kết thúc bằng âm vô thanh /ʃ/, không rung cổ họng.',
        ),
        MinimalPairItem(
          wordA: 'show',
          ipaA: '/ʃoʊ/',
          viA: 'trình diễn / chỉ cho',
          wordB: 'so',
          ipaB: '/soʊ/',
          viB: 'vì vậy / rất',
          tip: 'Rất nhiều người Việt nhầm "show" thành "so" khi nói nhanh.',
        ),
      ],
    ),
    MinimalPairGroup(
      id: 'voiced-voiceless',
      label: '/p–b, t–d/',
      title: 'Âm bật hơi vô thanh (/p, t/) vs hữu thanh (/b, d/)',
      guideVi:
          '/p, t/ bật mạnh luồng hơi (không rung dây thanh); /b, d/ rung rõ cổ họng, nhất là ở vị trí cuối từ.',
      pairs: [
        MinimalPairItem(
          wordA: 'pack',
          ipaA: '/pæk/',
          viA: 'đóng gói',
          wordB: 'back',
          ipaB: '/bæk/',
          viB: 'lưng / quay lại',
          tip: 'Đưa tay trước miệng: "pack" có luồng gió mạnh hơn "back".',
        ),
        MinimalPairItem(
          wordA: 'pet',
          ipaA: '/pet/',
          viA: 'thú cưng',
          wordB: 'bet',
          ipaB: '/bet/',
          viB: 'cá cược',
          tip: 'Bật gió ở đầu /p/ và chạm nhẹ đuôi /t/ ở cuối.',
        ),
        MinimalPairItem(
          wordA: 'time',
          ipaA: '/taɪm/',
          viA: 'thời gian',
          wordB: 'dime',
          ipaB: '/daɪm/',
          viB: 'đồng 10 xu',
          tip: '/t/ đầu từ trong tiếng Anh luôn có bật hơi nhẹ.',
        ),
        MinimalPairItem(
          wordA: 'write',
          ipaA: '/raɪt/',
          viA: 'viết',
          wordB: 'ride',
          ipaB: '/raɪd/',
          viB: 'đi xe / cưỡi',
          tip: 'Nguyên âm trước phụ âm hữu thanh /d/ ("ride") nghe dài hơn trước /t/ ("write").',
        ),
        MinimalPairItem(
          wordA: 'coat',
          ipaA: '/koʊt/',
          viA: 'áo khoác',
          wordB: 'code',
          ipaB: '/koʊd/',
          viB: 'mã lập trình / mật mã',
          tip: 'Kéo dài hơn một chút âm /oʊ/ ở "code" để người nghe phân biệt rõ.',
        ),
      ],
    ),
    MinimalPairGroup(
      id: 'ae-vs-e',
      label: '/æ/ – /e/',
      title: 'Âm bẹt /æ/ vs /e/',
      guideVi:
          '/æ/ hạ thấp cằm và mở rộng miệng (lai giữa "a" và "e"); /e/ mở miệng vừa như chữ "e" ngắn gọn.',
      pairs: [
        MinimalPairItem(
          wordA: 'bad',
          ipaA: '/bæd/',
          viA: 'tệ / xấu',
          wordB: 'bed',
          ipaB: '/bed/',
          viB: 'cái giường',
          tip: 'Hạ cằm sâu cho "bad", giữ miệng gọn cho "bed".',
        ),
        MinimalPairItem(
          wordA: 'man',
          ipaA: '/mæn/',
          viA: 'người đàn ông (số ít)',
          wordB: 'men',
          ipaB: '/men/',
          viB: 'những người đàn ông (số nhiều)',
          tip: 'Phân biệt số ít "man" /æ/ và số nhiều "men" /e/.',
        ),
        MinimalPairItem(
          wordA: 'pan',
          ipaA: '/pæn/',
          viA: 'cái chảo',
          wordB: 'pen',
          ipaB: '/pen/',
          viB: 'cây bút',
          tip: 'Mở hàm rộng khi nói "pan".',
        ),
        MinimalPairItem(
          wordA: 'bat',
          ipaA: '/bæt/',
          viA: 'con dơi / gậy bóng chày',
          wordB: 'bet',
          ipaB: '/bet/',
          viB: 'đặt cược',
          tip: '"bat" mở miệng to theo chiều dọc rõ rệt hơn "bet".',
        ),
        MinimalPairItem(
          wordA: 'sad',
          ipaA: '/sæd/',
          viA: 'buồn',
          wordB: 'said',
          ipaB: '/sed/',
          viB: 'đã nói',
          tip: '"said" đọc là /sed/ (âm /e/ ngắn), không đọc là /seɪd/.',
        ),
      ],
    ),
    MinimalPairGroup(
      id: 'l-n-r',
      label: '/l/ – /n, r/',
      title: 'Phân biệt /l/, /n/ và /r/',
      guideVi:
          '/l/ đặt đầu lưỡi chạm chân răng trên, hơi thoát hai bên lưỡi; /r/ cuộn đầu lưỡi vào trong, KHÔNG chạm vòm miệng.',
      pairs: [
        MinimalPairItem(
          wordA: 'light',
          ipaA: '/laɪt/',
          viA: 'ánh sáng / nhẹ',
          wordB: 'night',
          ipaB: '/naɪt/',
          viB: 'ban đêm',
          tip: '/n/ rung qua mũi (bịt mũi lại sẽ không nói được /n/), còn /l/ thoát hơi qua miệng.',
        ),
        MinimalPairItem(
          wordA: 'low',
          ipaA: '/loʊ/',
          viA: 'thấp',
          wordB: 'know',
          ipaB: '/noʊ/',
          viB: 'biết',
          tip: 'Chữ "k" trong "know" bị câm nên chỉ phát âm /noʊ/.',
        ),
        MinimalPairItem(
          wordA: 'right',
          ipaA: '/raɪt/',
          viA: 'đúng / bên phải',
          wordB: 'light',
          ipaB: '/laɪt/',
          viB: 'ánh sáng',
          tip: 'Chu nhẹ môi và cuộn lưỡi khi bắt đầu "right".',
        ),
        MinimalPairItem(
          wordA: 'read',
          ipaA: '/riːd/',
          viA: 'đọc',
          wordB: 'lead',
          ipaB: '/liːd/',
          viB: 'dẫn dắt',
          tip: 'Giữ lưỡi không chạm vòm miệng cho "read".',
        ),
        MinimalPairItem(
          wordA: 'grass',
          ipaA: '/ɡræs/',
          viA: 'bãi cỏ',
          wordB: 'glass',
          ipaB: '/ɡlæs/',
          viB: 'ly thủy tinh / kính',
          tip: 'Luyện cụm phụ âm /gr/ vs /gl/ thật chậm trước khi tăng tốc.',
        ),
      ],
    ),
  ];
}

enum EndingSoundFamily { ed, sEs }

class EndingSoundItem {
  final EndingSoundFamily family;
  final String baseWord;
  final String inflectedWord;
  final String ipa;

  /// One of `'/t/'`, `'/d/'`, `'/ɪd/'` for `-ed` OR `'/s/'`, `'/z/'`, `'/ɪz/'` for `-s/-es`.
  final String soundGroup;
  final String example;
  final String explanationVi;

  const EndingSoundItem({
    required this.family,
    required this.baseWord,
    required this.inflectedWord,
    required this.ipa,
    required this.soundGroup,
    required this.example,
    required this.explanationVi,
  });

  static const List<EndingSoundItem> edItems = [
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'want',
      inflectedWord: 'wanted',
      ipa: '/ˈwɑːntɪd/',
      soundGroup: '/ɪd/',
      example: 'She wanted to finish early.',
      explanationVi: 'Từ gốc kết thúc bằng âm /t/ → thêm -ed đọc thành thêm 1 âm tiết /ɪd/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'need',
      inflectedWord: 'needed',
      ipa: '/ˈniːdɪd/',
      soundGroup: '/ɪd/',
      example: 'We needed more time to prepare.',
      explanationVi: 'Từ gốc kết thúc bằng âm /d/ → -ed luôn đọc là /ɪd/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'decide',
      inflectedWord: 'decided',
      ipa: '/dɪˈsaɪdɪd/',
      soundGroup: '/ɪd/',
      example: 'They decided to move abroad.',
      explanationVi: 'Chữ "e" câm, âm cuối thực sự là /d/ → đọc /ɪd/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'start',
      inflectedWord: 'started',
      ipa: '/ˈstɑːrtɪd/',
      soundGroup: '/ɪd/',
      example: 'The meeting started on time.',
      explanationVi: 'Âm cuối từ gốc là /t/ → -ed đọc /ɪd/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'work',
      inflectedWord: 'worked',
      ipa: '/wɜːrkt/',
      soundGroup: '/t/',
      example: 'He worked late last night.',
      explanationVi: 'Âm cuối /k/ là âm vô thanh → -ed đọc bật gọn /t/ (KHÔNG đọc "guốc-kịt").',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'watch',
      inflectedWord: 'watched',
      ipa: '/wɑːtʃt/',
      soundGroup: '/t/',
      example: 'We watched a great documentary.',
      explanationVi: 'Âm cuối /tʃ/ (ch) là vô thanh → -ed đọc /t/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'stop',
      inflectedWord: 'stopped',
      ipa: '/stɑːpt/',
      soundGroup: '/t/',
      example: 'The rain finally stopped.',
      explanationVi: 'Âm cuối /p/ là vô thanh → -ed đọc /t/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'laugh',
      inflectedWord: 'laughed',
      ipa: '/læft/',
      soundGroup: '/t/',
      example: 'Everyone laughed at his joke.',
      explanationVi: '"gh" trong "laugh" phát âm là /f/ (vô thanh) → -ed đọc /t/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'play',
      inflectedWord: 'played',
      ipa: '/pleɪd/',
      soundGroup: '/d/',
      example: 'She played the piano beautifully.',
      explanationVi: 'Kết thúc bằng nguyên âm đôi /eɪ/ (hữu thanh) → -ed đọc /d/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'clean',
      inflectedWord: 'cleaned',
      ipa: '/kliːnd/',
      soundGroup: '/d/',
      example: 'I cleaned my desk this morning.',
      explanationVi: 'Âm cuối /n/ là âm hữu thanh → -ed đọc /d/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'love',
      inflectedWord: 'loved',
      ipa: '/lʌvd/',
      soundGroup: '/d/',
      example: 'They loved the local food.',
      explanationVi: 'Âm cuối /v/ rung dây thanh (hữu thanh) → -ed đọc /d/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.ed,
      baseWord: 'call',
      inflectedWord: 'called',
      ipa: '/kɔːld/',
      soundGroup: '/d/',
      example: 'My manager called ten minutes ago.',
      explanationVi: 'Âm cuối /l/ là âm hữu thanh → -ed đọc /d/.',
    ),
  ];

  static const List<EndingSoundItem> sEsItems = [
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'watch',
      inflectedWord: 'watches',
      ipa: '/ˈwɑːtʃɪz/',
      soundGroup: '/ɪz/',
      example: 'He watches the news every night.',
      explanationVi: 'Kết thúc bằng âm gió /tʃ/ (ch) → thêm -es đọc thành thêm 1 âm tiết /ɪz/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'wash',
      inflectedWord: 'washes',
      ipa: '/ˈwɑːʃɪz/',
      soundGroup: '/ɪz/',
      example: 'She washes her car on Sundays.',
      explanationVi: 'Kết thúc bằng âm gió /ʃ/ (sh) → đọc /ɪz/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'fix',
      inflectedWord: 'fixes',
      ipa: '/ˈfɪksɪz/',
      soundGroup: '/ɪz/',
      example: 'He fixes laptops very quickly.',
      explanationVi: 'Kết thúc bằng âm /ks/ (x) thuộc nhóm âm gió → đọc /ɪz/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'change',
      inflectedWord: 'changes',
      ipa: '/ˈtʃeɪndʒɪz/',
      soundGroup: '/ɪz/',
      example: 'The schedule changes every week.',
      explanationVi: 'Âm cuối /dʒ/ (ge) là âm gió → đọc /ɪz/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'book',
      inflectedWord: 'books',
      ipa: '/bʊks/',
      soundGroup: '/s/',
      example: 'She reads three books a month.',
      explanationVi: 'Âm cuối /k/ là vô thanh → -s đọc nhẹ /s/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'stop',
      inflectedWord: 'stops',
      ipa: '/stɑːps/',
      soundGroup: '/s/',
      example: 'The bus stops right outside.',
      explanationVi: 'Âm cuối /p/ là vô thanh → -s đọc /s/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'write',
      inflectedWord: 'writes',
      ipa: '/raɪts/',
      soundGroup: '/s/',
      example: 'He writes clear reports.',
      explanationVi: 'Âm cuối /t/ là vô thanh → -s đọc /s/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'laugh',
      inflectedWord: 'laughs',
      ipa: '/læfs/',
      soundGroup: '/s/',
      example: 'She always laughs loudly.',
      explanationVi: 'Âm cuối /f/ (gh) là vô thanh → -s đọc /s/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'play',
      inflectedWord: 'plays',
      ipa: '/pleɪz/',
      soundGroup: '/z/',
      example: 'He plays guitar after work.',
      explanationVi: 'Kết thúc bằng nguyên âm (hữu thanh) → -s đọc rung nhẹ /z/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'run',
      inflectedWord: 'runs',
      ipa: '/rʌnz/',
      soundGroup: '/z/',
      example: 'She runs every morning.',
      explanationVi: 'Âm cuối /n/ là hữu thanh → -s đọc /z/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'bag',
      inflectedWord: 'bags',
      ipa: '/bæɡz/',
      soundGroup: '/z/',
      example: 'Please carry these two bags.',
      explanationVi: 'Âm cuối /g/ là hữu thanh → -s đọc /z/.',
    ),
    EndingSoundItem(
      family: EndingSoundFamily.sEs,
      baseWord: 'live',
      inflectedWord: 'lives',
      ipa: '/lɪvz/',
      soundGroup: '/z/',
      example: 'My sister lives near the river.',
      explanationVi: 'Âm cuối /v/ là hữu thanh → -s đọc /z/.',
    ),
  ];
}
