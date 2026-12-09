# Contributing to Scribefold

You can help by reporting a bug, suggesting a feature, improving the documentation, or sending a code change. The [README](README.md) explains what Scribefold does and how to install the Android app.

## Report a bug or suggest a change

Search [existing issues](https://github.com/GOne0816/scribefold/issues) before opening a new one. If you find a matching issue, add any new details there.

- **Bug reports** are easiest to reproduce when they include your Scribefold version, Android version, phone model, steps, and what you expected to happen. Use sample notes in screenshots or recordings and remove personal details from logs.
- **Feature suggestions** should describe what you're trying to do and where the current workflow gets in the way. For a larger change, discuss the idea in an issue before implementing it.

## Set up your development environment

Install Flutter 3.47.7 or newer with Dart 3.13.5 or newer. Set up the Android SDK and connect an Android device or start an emulator. The [developer guide](docs/DEVELOPMENT.md#run-locally) has the full SDK and Java setup.

Fork the repository, clone your fork, and create a branch for the change. From the root of the checkout, run:

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter devices
flutter run
```

Choose **Start on this device** in the app to develop without signing in. If your change needs Google sign-in or sync, follow the [Firebase setup guide](docs/FIREBASE_SETUP.md) with a separate development project. Keep local Firebase configuration and signing files out of commits.

## Check your changes

For code changes, run:

```sh
flutter analyze
flutter test
```

If you change Firestore rules, run the [Firebase emulator tests](docs/DEVELOPMENT.md#tests). For a visible UI change, try the affected flow on Android and review any changed screenshot test images before updating them.

## Open a pull request

1. Push your branch to your fork and open a [pull request](https://github.com/GOne0816/scribefold/pulls) against Scribefold's `main` branch.
2. Explain the problem, what changed, and how you verified it. Link the related issue if there is one.
3. Attach before and after screenshots or a short recording for visible changes. Use sample content.

Use the [architecture and data guide](docs/DEVELOPMENT.md#architecture-and-data) to find the code for the editor, local storage, sync, and Android integration.
