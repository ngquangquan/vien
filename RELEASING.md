# Hướng dẫn phát hành phiên bản mới (VIEN Release Runbook)

Tài liệu này quy định quy trình chuẩn để phát hành bản cập nhật mới cho ứng dụng **VIEN** (dành cho cả lập trình viên và AI coding agents).

---

## 1. Quy tắc bắt buộc

1. **KHÔNG BAO GIỜ commit file `.apk` hoặc `.aab` vào bất kỳ Git branch nào** (kể cả orphan branch như `apk/v*`).
   - Lý do: file binary làm phình lịch sử `.git` vĩnh viễn khi `clone`/`fetch` và dễ vượt giới hạn 100 MB của GitHub.
   - Đã khóa sẵn `*.apk` và `*.aab` trong `.gitignore`.
2. **Mọi file APK phát hành phải phân phối qua GitHub Releases**, gắn với Git tag dạng `vX.Y.Z` (ví dụ `v0.6.0`, `v1.0.0`).
3. **Luôn tăng cả `versionName` lẫn `versionCode`** trong `pubspec.yaml` (`version: X.Y.Z+N`) trước khi tag/build để Android cho phép cài đè nâng cấp.
4. **Đảm bảo ứng dụng 100% offline**: tuyệt đối không thêm API mạng/cloud vào `lib/`, toàn bộ `flutter analyze` (0 lỗi/cảnh báo) và `flutter test` phải pass 100% trước khi phát hành.

---

## 2. Quy trình phát hành tự động (Chuẩn — Khuyên dùng)

Repo đã cài sẵn GitHub Actions tại [`.github/workflows/release-apk.yml`](.github/workflows/release-apk.yml).

### Bước 1 — Kiểm tra chất lượng trước khi phát hành
```bash
flutter analyze --no-pub
flutter test --no-pub
```
Đảm bảo 0 lỗi, 0 cảnh báo và toàn bộ test pass.

### Bước 2 — Tăng phiên bản trong `pubspec.yaml`
Sửa dòng `version:` trong `pubspec.yaml`, tăng cả số phiên bản ngữ nghĩa lẫn build number (`+N`):
```yaml
version: 0.6.0+8   # bản tiếp theo: 0.6.1+9 hoặc 0.7.0+9 hoặc 1.0.0+9
```

### Bước 3 — Commit, gắn tag `vX.Y.Z` và push lên GitHub
```bash
git add .
git commit -m "Release v0.6.0: <tóm tắt ngắn các thay đổi>"
git tag -a v0.6.0 -m "VIEN v0.6.0"
git push origin master --tags
```

### Bước 4 — GitHub Actions tự build & đăng Release
Ngay khi nhận tag `v*`, workflow `.github/workflows/release-apk.yml` sẽ tự động:
1. Chạy `flutter test`.
2. Build 2 bản APK release:
   - `vien-<version>-arm64-v8a.apk` *(Khuyên dùng cho điện thoại 64-bit, nhẹ hơn ~60%)*
   - `vien-<version>-universal.apk` *(Cài cho mọi dòng máy Android)*
3. Tạo **GitHub Release** mang tên tag (ví dụ `VIEN v0.6.0 (Build 0.6.0+8)`), tự sinh changelog và đính kèm đủ 2 file APK.

> Bạn có thể theo dõi tiến độ build trong tab **Actions** trên GitHub, và tải APK trong tab **Releases**.

---

## 3. Quy trình phát hành thủ công (khi muốn build bằng máy cá nhân)

Dùng khi cần ký bằng keystore cục bộ trên máy cá nhân hoặc không chạy GitHub Actions:

```bash
# 1. Build 2 file APK
flutter build apk --release --split-per-abi --target-platform android-arm64
flutter build apk --release

# 2. Đổi tên file theo chuẩn
# build/app/outputs/flutter-apk/app-arm64-v8a-release.apk -> vien-0.6.0-arm64-v8a.apk
# build/app/outputs/flutter-apk/app-release.apk           -> vien-0.6.0-universal.apk

# 3. Gắn tag và push (nếu chưa push)
git tag -a v0.6.0 -m "VIEN v0.6.0"
git push origin master --tags
```

Sau đó mở trang GitHub → **Releases → Draft a new release** → chọn tag `v0.6.0` → kéo-thả 2 file `.apk` vào mục **Attach binaries** → bấm **Publish release** (hoặc dùng `gh release create v0.6.0 vien-0.6.0-arm64-v8a.apk vien-0.6.0-universal.apk`).

---

## 4. Lưu ý về chữ ký Android (Signing) & Nâng cấp máy thật

- Hiện `android/app/build.gradle.kts` đang ký `release` bằng `debug` keystore mặc định.
- Nếu trước đó cài APK build từ **máy cá nhân** và giờ cài APK build từ **GitHub Actions** (hoặc ngược lại), chữ ký debug khác nhau nên Android sẽ từ chối cài đè:
  - **Cách xử lý an toàn:** vào app cũ → **Cài đặt → Sao lưu & Khôi phục → Sao lưu nhanh tiến độ (Nhẹ)** → sao chép JSON → gỡ app cũ → cài APK mới → dán JSON khôi phục.
  - **Lâu dài (nếu muốn cài đè mãi giữa mọi lần build CI):** tạo 1 release keystore cố định (`.jks`), lưu dưới dạng GitHub Actions Secrets (`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`) và cấu hình trong `android/app/build.gradle.kts`.

---

## 5. Dọn nhánh lưu APK cũ (nếu còn)

Bản cũ `v0.5.0` trước đây từng được đặt tạm ở nhánh `origin/apk/v0.5.0`. Sau khi đã tải 2 file `v0.5.0` sang **GitHub Release `v0.5.0`** (hoặc không cần giữ nữa), chạy lệnh sau để xóa nhánh binary cũ cho nhẹ repo:

```bash
git push origin --delete apk/v0.5.0
```
