# Firebase setup

Scribefold can run as a local notes app. Configure your own Firebase project for Google sign-in, owner-scoped cloud sync and Google recovery.

1. Create or select your Firebase project. Enable **Authentication → Sign-in method → Google**, and choose the public project name and support email shown on Google's consent screen.
2. Register Android package `com.scribefold.notes`. Register the SHA-1 and SHA-256 fingerprints for the certificate that signs the APK you will install. Use the Play app signing certificate fingerprints for Play-distributed builds.
3. Download the updated Android configuration to `android/app/google-services.json`. Keep the file local. If you manage more than one project, confirm the filename belongs to the intended Android app and project before building.
4. Enable Cloud Firestore and review `firebase/firestore.rules` and `firebase/firestore.indexes.json`. Deploy the rules and indexes to your intended project.

```sh
firebase login
firebase deploy --only firestore:rules,firestore:indexes --project YOUR_FIREBASE_PROJECT_ID
flutter pub get --enforce-lockfile
flutter run
```

Check Google sign-in with a test account, make a disposable note and confirm it becomes **Synced**. On a second device with the same account, check that the note arrives. Verify the master PIN and Google recovery separately with a disposable locked note before production distribution. If Google sign-in reports a configuration problem, compare package ID, signing fingerprints, provider setup and Firebase project association.

The optional function in `firebase/functions/` handles expired Trash cleanup. Read its code and review billing and retention needs before enabling it. Keep provisioning configuration, signing keys, exports and user data outside Git.

[Firebase Android setup](https://firebase.google.com/docs/android/setup) · [Flutter Google authentication](https://firebase.google.com/docs/auth/flutter/federated-auth) · [Firestore rules](https://firebase.google.com/docs/firestore/security/get-started)
