# Developer setup

## Run locally

Install Flutter 3.47.7 or newer with Dart 3.13.5 or newer. Set up the Android SDK using Android Studio. Use the JDK reported by `flutter doctor -v` and a JDK compatible with the Gradle wrapper. Android source and JVM tests target Java 17. Connect an Android device or start an emulator.

```sh
flutter doctor -v
flutter doctor --android-licenses
flutter pub get --enforce-lockfile
flutter devices
flutter run
```

The Android app ID is `com.scribefold.notes`. Without Firebase configuration, use **Start on this device**. The Flutter Gradle plugin generates local SDK paths for the current machine. For Google sync, follow [Firebase setup](FIREBASE_SETUP.md).

## Tests

```sh
flutter analyze
flutter test
npm --prefix tool/firebase-tests ci
npm --prefix tool/firebase-tests test
```

The Firebase rules tests use a demo emulator project. Use the locked dependencies from `pubspec.lock` and the NPM lockfile. Golden images depend on the Flutter renderer and platform fonts. Review visual diffs before refreshing snapshots. The release notes describe the checks performed for the downloadable build.

## Architecture and data

| Location | Responsibility |
| --- | --- |
| `lib/app/` | Appearance and shared app UI |
| `lib/features/notes/` | Note and block models, editor, local persistence, and sync |
| `lib/features/settings/` | Google account, preferences and recovery verification |
| `lib/features/security/` | Protected note lifecycle and credential UI |
| `android/app/src/main/` | Android launcher, share integration and Keystore-backed security |
| `firebase/` | Owner-scoped Firestore rules, indexes and optional maintenance function |
| `third_party/flutter_quill/` | Local Flutter Quill integration and its license |

Editing writes to an atomic local store and a durable sync outbox. Firestore uses account-scoped notes, version and image data. Conflict resolution compares whole-note revisions and preserves purge markers. Protected notes use per-note encryption keys, and the Android vault wraps access with device credentials. Google-recoverable keys are backed up separately under the linked account. See the [security implementation history](MASTER_LOCK.md) for details.

## Build and distribute

Use your own private Android upload signing configuration at `android/key.properties`. Keep the keystore, its passwords and Firebase config outside version control. Register the actual signing certificate fingerprints in Firebase before building a connected APK. Do not reuse test signing keys for Play distribution.

```sh
flutter build apk --release
flutter build appbundle --release
```

The APK is under `build/app/outputs/flutter-apk/`. Test an APK upgrade with the same signing identity and a higher Android version code before distribution. The Android App Bundle is under `build/app/outputs/bundle/release/`.
