# Overstimulation Launcher for Android

Flutter app on the website's Next.js backend (`../web/app/api`). It works offline: every tap is stored on the phone, queued, and sent when there is a connection.

- `lib/engine.dart`, `lib/report.dart`: the launcher rules and the day report, the same as `web/lib/engine.ts` and `web/lib/report.ts`. Change both sides together; `flutter test` and `npm test` replay the same recordings (`web/tests/golden`).
- `lib/store.dart`, `lib/backend.dart`: the phone's database with the queue, and the sync.
- `android/.../AppOpener.kt`: opens an installed app, or its link.
- `assets/`: written by `python3 inventory.py` in the repository root.

Test: `flutter test`, `cd android && ./gradlew :app:testDebugUnitTest`. Against a real backend: `API_BASE=http://localhost:3100 flutter test test/sync_test.dart`.

Build: raise `version` in `pubspec.yaml`, put `key.properties` (storeFile, storePassword, keyAlias, keyPassword) in `android/`, then `flutter build apk --release --target-platform android-arm,android-arm64`. Use the same key every time, or the update won't install over the old version.
