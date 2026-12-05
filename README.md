# VIEN — English Learning App

> **Ứng dụng học tiếng Anh offline** với từ điển CEFR (A1–C2), hệ thống ghi nhớ 3 giai đoạn kết hợp **FSRS**, thông báo trắc nghiệm gợi nhớ chủ động (A/B/C), luyện ngữ pháp, luyện nói / shadowing và quản lý cụm từ / thành ngữ.

---

## Tính năng chính

| Tính năng | Mô tả |
|-----------|-------|
| 📖 Từ điển CEFR | Gần 5.000 từ Oxford (A1–C1), nhiều nghĩa (`senses`), IPA, biến thể hình thái, lọc trạng thái học (*Chưa học / Đang học / Từ khó / Đã thuộc*) & đưa thẳng vào nhóm học |
| 📚 Đọc hiểu (A1–C1) | 20 bài đọc phân cấp theo chủ đề, **chạm từ tra ngay offline** (hỗ trợ cả dạng chia `inflections`), tự tô sáng từ đang học/từ khó, nghe TTS, dịch song ngữ & câu hỏi hiểu bài |
| 🎯 Học tập trung 3 giai đoạn | Nhóm cuốn chiếu **5–6 từ** (tự trộn từ đơn, phrasal verbs, collocations & idioms) qua các bậc khó dần + chế độ **Ôn nhanh (~8 thẻ)** + tự chấm điểm |
| 🧠 Lặp lại ngắt quãng **FSRS** | Thuật toán FSRS-4.5 ước lượng riêng độ bền (`stability`) và độ khó (`difficulty`) từng từ & từng bài ngữ pháp, tự chống dồn bài ôn |
| 🔍 Kiểm tra chéo & Từ khó | Chèn ~10% kiểm tra ngẫu nhiên từ đã thuộc; tự gắn cờ **Từ khó (Leech)** sau ≥ 4 lần quên kèm ghi chú **Mẹo nhớ (Mnemonic)** |
| 🔔 Thông báo trắc nghiệm | Ưu tiên 4 tầng, câu hỏi **trắc nghiệm 3 đáp án A / B / C** ngay trên thông báo (chọn nghĩa hoặc điền từ vào chỗ trống) kèm phản hồi đúng/sai tức thì (cả khi app đóng) và tùy chọn tạm nghỉ khi đạt mục tiêu ngày |
| 📊 Dự báo & Thống kê | Biểu đồ dự báo số từ cần ôn trong **7 ngày tới** và **tỷ lệ nhớ thực tế 30 ngày** trên màn hình chính |
| 🗣️ Luyện nói & Shadowing | Nghe mẫu, nhận diện giọng nói đánh giá phát âm từng từ, tích hợp tập nói ngay trên thẻ ôn tập |
| 📝 Ngữ pháp (A1–C1) | **40 bài học** & **320 bài tập** (điền từ, sắp xếp câu, tìm lỗi sai) theo lịch ôn FSRS |
| 💬 Cụm từ, Phrasal Verbs & Quiz | **529 idioms**, **239 phrasal verbs**, **150 collocations** (A2–C1) cùng ngân hàng quiz trắc nghiệm CEFR |
| 💾 Backup / Restore | Xuất nhập JSON offline (tương thích ngược schema v1/v2/v3), chế độ merge hoặc replace |
| 🌙 Dark mode | Material 3 tự động theo giao diện hệ thống, hỗ trợ cả mobile và màn hình rộng |

---

## Phương pháp ghi nhớ từ vựng (3 giai đoạn)

1. **Giai đoạn 1 — Nhóm học tập trung (Rolling Working Set):**
   - Mỗi lần chỉ tập trung tối đa **6 từ** (thuộc xong 1 từ mới kéo từ tiếp theo vào).
   - Mỗi từ đi qua 4 bậc khó dần: **Bậc 0** (Làm quen + tự đọc phát âm) → **Bậc 1** (Trắc nghiệm Anh → Việt) → **Bậc 2** (Trắc nghiệm Việt → Anh) → **Bậc 3** (Gõ từ theo nghĩa hoặc điền vào câu ví dụ, hỗ trợ dạng chia từ `inflections`, gợi ý chữ cái và dung sai 1 lỗi chính tả Damerau–Levenshtein).
   - Trả lời sai sẽ lùi bậc và quay lại sớm ngay trong phiên; bấm *"Tôi đã biết từ này"* sẽ kiểm tra nhanh 1 câu gõ từ trước khi chuyển sang *Thuần thục*.
2. **Giai đoạn 2 — Lặp lại ngắt quãng FSRS & Tự chấm điểm:**
   - App tự chấm điểm dựa trên đúng/sai, tốc độ trả lời và việc có dùng gợi ý hay không (không cần người dùng tự đánh giá chủ quan).
   - Quên khi ôn sẽ lập tức đưa từ về nhóm học tập trung từ **bậc 2** ngay trong phiên.
   - Khi lượng từ đến hạn tồn đọng cao, app tự giảm hạn mức từ mới để tránh dồn bài.
3. **Giai đoạn 3 — Kiểm tra chéo, Từ khó & Thông báo chủ động:**
   - Mỗi phiên học chèn thêm 1–2 thẻ **kiểm tra chéo ngẫu nhiên** các từ đã *Thuần thục* chưa đến hạn (ưu tiên từ lâu chưa gặp hoặc từng hay quên).
   - Từ sai ≥ 4 lần được gắn cờ **Từ khó (Leech)**, hiện thêm ngữ cảnh, có lối tắt ôn riêng và cho phép viết **Mẹo nhớ (Mnemonic)**.
   - **Thông báo nhắc học** (kênh xuất hiện thường xuyên nhất trong ngày) đồng bộ trực tiếp với tiến độ học: lần đầu giới thiệu nghĩa + ví dụ + mẹo nhớ; các lần lặp sau chuyển sang **trắc nghiệm 3 đáp án A / B / C** (chọn nghĩa đúng hoặc điền từ còn thiếu vào câu ví dụ) ngay trên thanh thông báo (cả khi app đóng), lập tức hiển thị phản hồi đúng/sai không tiếng chuông, tự cập nhật lịch FSRS hoặc đưa từ sai về nhóm học lại, và tự làm mới lịch nhắc sau mỗi phiên học.

---

## Kiến trúc

```
lib/
├── app/                         # App widget, routing, notification payload handling, theme
├── core/
│   ├── database/                # Drift SQLite schema (v3) + SeedService
│   ├── backup/                  # BackupService (export / restore v1-v3)
│   ├── notifications/           # NotificationService (active recall, 4-tier priority, actions) + CronParser
│   ├── speaking/                # SpeakingService (Android speech recognition / recording)
│   └── tts/                     # TtsService (US/UK pronunciation)
└── features/
    ├── home/                    # Dashboard, 7-day FSRS forecast, retention rate, leech shortcut
    ├── vocabulary/              # Headwords, senses, inflections, status filters, add-to-study
    ├── phrases/                 # Idioms, phrasal verbs, collocations
    ├── reading/                 # Graded reading passages (A1-C1), tap-to-lookup, highlights & quiz
    ├── review/
    │   ├── data/                # ReviewRepository (session planner, FSRS persistence, analytics)
    │   ├── domain/              # LearningSessionEngine, AutoGrader, FsrsScheduler, ClozeHelper
    │   └── presentation/        # ReviewScreen (working set, choices, cloze, dictation, mnemonic, speaking)
    ├── grammar/                 # Grammar lessons & sentence ordering practice
    ├── speaking/                # Shadowing & dialogue practice + SpeechEvaluator
    ├── quiz/                    # Multiple-choice quiz
    ├── tags/                    # Tag management
    └── settings/                # User preferences, reminder settings, backup UI
```

- **Pattern:** MVVM + Repository (Drift reactive streams `.watch()`)
- **Database:** SQLite via Drift (schema v3), `PRAGMA foreign_keys = ON`, cascade triggers
- **State:** `StreamBuilder` + `setState` (không dùng Provider/Bloc)

---

## Cài đặt & Chạy

```bash
flutter pub get
flutter run
```

### Sinh lại code Drift (sau khi sửa bảng DB)
```bash
dart run build_runner build
```

### Build APK Android
Xem hướng dẫn chi tiết tại [HUONG_DAN_BUILD_APK.md](HUONG_DAN_BUILD_APK.md) hoặc chạy nhanh:
```bash
flutter build apk --release
```

### Yêu cầu

- Flutter ≥ 3.x, Dart SDK ^3.13.5
- `sqlite3_flutter_libs` (bundled, không cần cài ngoài)

---

## Cấu trúc Seed Data

Dữ liệu từ vựng mặc định được quản lý bởi **manifest-based seed system** — chỉ load file thay đổi, không load lại toàn bộ.

```
assets/seed/
├── manifest.json              ← Index + version từng file
├── tags/
│   └── tags.json              ← Tất cả tags
├── headwords/
│   ├── oxford_a1.json         ← Từ vựng Oxford A1
│   ├── oxford_a2.json         ← Từ vựng Oxford A2
│   ├── oxford_b1.json         ← Từ vựng Oxford B1
│   ├── oxford_b2.json         ← Từ vựng Oxford B2
│   └── oxford_c1.json         ← Từ vựng Oxford C1
├── phrases/
│   ├── idioms.json            ← 529 thành ngữ
│   ├── phrasal_verbs.json     ← 239 cụm động từ (A2–C1)
│   └── collocations.json      ← 150 cụm từ cố định (A2–C1)
├── grammar/
│   └── lessons.json           ← 40 bài học ngữ pháp A1–C1 (load trực tiếp qua rootBundle)
├── reading/
│   └── passages.json          ← 20 bài đọc hiểu A1–C1 (load trực tiếp qua rootBundle)
├── speaking/
│   └── dialogues.json         ← Hội thoại luyện nói (load trực tiếp qua rootBundle)
└── questions/
    └── general.json           ← Câu hỏi quiz
```

### Cách thêm từ mới

**Bước 1 — Chỉnh sửa file seed phù hợp**

Mỗi headword có cấu trúc:

```jsonc
// assets/seed/headwords/oxford_b1.json
{
  "headwords": [
    {
      "id": "hw-achieve",               // ← unique, dạng hw-<word>
      "spelling": "achieve",
      "normalizedSpelling": "achieve",
      "homographNo": 1,
      "cefrLevel": "B1",
      "notes": null,
      "isArchived": 0,
      "createdAtMs": 1792000000000,
      "updatedAtMs": 1792000000000,
      "pronunciations": [
        { "id": "pron-achieve-uk", "accent": "uk", "ipa": "/əˈtʃiːv/" }
      ],
      "inflections": [
        { "id": "inf-achieve-1", "form": "third_person_singular", "value": "achieves" },
        { "id": "inf-achieve-2", "form": "past", "value": "achieved" },
        { "id": "inf-achieve-3", "form": "ing", "value": "achieving" }
      ],
      "senses": [
        {
          "id": "sense-achieve-v1",        // ← unique, dạng sense-<word>-<pos><n>
          "senseNumber": 1,
          "partOfSpeech": "verb",
          "definitionEn": "To succeed in doing something after a lot of effort.",
          "meaningVi": "Đạt được, hoàn thành sau nhiều nỗ lực.",
          "cefrLevel": "B1",
          "registerLabel": "neutral",      // neutral | formal | informal
          "domainLabel": "general",
          "grammarNote": "transitive",
          "usageNote": null,
          "isActive": 1,
          "tags": ["tag-business"],        // ← phải tồn tại trong tags.json
          "examples": [
            {
              "id": "ex-achieve-1",
              "englishText": "She worked hard to achieve her goals.",
              "vietnameseText": "Cô ấy làm việc chăm chỉ để đạt được mục tiêu.",
              "note": null,
              "sortOrder": 1
            }
          ]
        }
      ]
    }
  ]
}
```

**Bước 2 — Tăng version file đó trong `manifest.json`**

```jsonc
// assets/seed/manifest.json
{
  "manifest_version": 1,
  "files": [
    { "path": "headwords/oxford_b1.json", "version": 10 }  // ← 9 → 10
    // ...
  ]
}
```

Khi app khởi động lần tiếp theo, chỉ file `b1.json` được re-seed (idempotent — không mất progress học của người dùng).

### Thêm file level mới

1. Tạo file, ví dụ `assets/seed/headwords/b2.json`
2. Thêm entry vào `manifest.json`:
   ```json
   { "path": "headwords/b2.json", "version": 1 }
   ```
3. Khai báo thư mục trong `pubspec.yaml` nếu chưa có:
   ```yaml
   flutter:
     assets:
       - assets/seed/headwords/
   ```

### Quy ước đặt ID (bắt buộc unique)

| Loại | Pattern | Ví dụ |
|------|---------|-------|
| headword | `hw-<word>` | `hw-achieve` |
| sense | `sense-<word>-<pos><n>` | `sense-achieve-v1` |
| phrase | `phr-<slug>` | `phr-keep-in-mind` |
| phrase sense | `sense-phr-<slug>-<n>` | `sense-phr-keep-in-mind-1` |
| pronunciation | `pron-<word>-<accent>` | `pron-achieve-uk` |
| inflection | `inf-<word>-<n>` | `inf-achieve-1` |
| example | `ex-<word>-<n>` | `ex-achieve-1` |
| question | `q-<word>-<n>` | `q-achieve-1` |
| option | `opt-<abbr>-<n>` | `opt-ach-1` |

---

## Test

```bash
flutter analyze
flutter test
```

Bộ test bao gồm:
- **Database & Migrations** — Schema v1 → v2 → v3, foreign keys, idempotent seeding
- **Learning Engine & FSRS** — Working set cuốn chiếu, AutoGrader, FSRS stability/difficulty/retrievability, Cloze + inflections, Damerau–Levenshtein typo tolerance, mnemonic, 7-day forecast & retention analytics
- **Notifications** — Cron parser, chọn từ 4 tầng ưu tiên, active-recall formatting, xử lý nút **Nhớ rồi / Quên** trực tiếp trên DB
- **Repositories, Grammar, Speaking & Backup** — Round-trip backup/restore v1–v3, speech evaluation, widget flow tests

---

## Database Schema (v3)

Xem [`lib/core/database/app_database.dart`](lib/core/database/app_database.dart) để biết đầy đủ schema và migration.

Các bảng chính:

| Bảng | Mô tả |
|------|-------|
| `headwords` | Từ đầu mục với CEFR level |
| `senses` | Nghĩa của từ (1 từ có nhiều nghĩa) |
| `inflections` | Các dạng chia từ / bất quy tắc (dùng cho từ điển & bài điền từ Cloze) |
| `phrases` / `phrase_senses` | Cụm từ, thành ngữ và nghĩa tương ứng |
| `study_items` | Parent table cho `senses` + `phrase_senses` |
| `learning_progress` | Tiến độ học mỗi study item: trạng thái, FSRS (`fsrs_stability`, `fsrs_difficulty`), bậc nhóm học (`learning_step`), kiểm tra chéo (`last_spot_check_at_ms`), cờ từ khó (`is_leech`), mẹo nhớ (`mnemonic`) |
| `review_events` | Lịch sử mỗi lần ôn (dùng cho streak, mục tiêu ngày và tỷ lệ nhớ 30 ngày) |
| `questions` / `question_options` | Ngân hàng câu hỏi quiz |
| `tags` / `item_tags` | Tags chủ đề và quan hệ nhiều-nhiều |
| `user_settings` | Cài đặt người dùng, lịch sử thông báo và seed version tracking |

---

## License

MIT
