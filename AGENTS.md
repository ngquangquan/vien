# VIEN — Project & AI Agent Guidelines

## Core Architectural Invariants
- **100% Offline App**: Every feature must work with zero internet/network calls. Never add remote HTTP/cloud/AI API dependencies to `lib/`. On-device STT is strictly an optional enhancement with full offline fallback.
- **Tech Stack**: Flutter + Dart, Drift SQLite (schema v3), FSRS-4.5 spaced repetition, `flutter_tts`, `flutter_local_notifications`, native Android (`SpeakingBridge.kt`) and iOS (`SpeakingBridge.swift`) channels for offline recording, mic meter, and on-device STT.
- **CEFR Range**: Official offline Oxford vocabulary, grammar (50 lessons), reading (40 passages), and dialogues (45) cover **A1–C1** (do not add unused `C2` filter chips to browse screens).
- **Responsive UI**: All screens must render with zero `RenderFlex` overflow on narrow `360x780` phones as well as wide desktop/tablet screens (`ResponsiveContainer`).

## Verification Before Committing
Always verify both commands pass before committing or tagging:
```bash
flutter analyze --no-pub
flutter test --no-pub
```

## Release & APK Distribution Policy
Follow [`RELEASING.md`](RELEASING.md) strictly:
- **NEVER commit `.apk` or `.aab` files to any Git branch** (including orphan branches).
- Always distribute APKs via **GitHub Releases** attached to a `vX.Y.Z` Git tag.
- Pushing a `v*` tag triggers [`.github/workflows/release-apk.yml`](.github/workflows/release-apk.yml), which runs `flutter test`, builds `vien-<version>-arm64-v8a.apk` and `vien-<version>-universal.apk`, and publishes the GitHub Release automatically.
- Always bump `version: X.Y.Z+N` in `pubspec.yaml` before creating a release tag.
