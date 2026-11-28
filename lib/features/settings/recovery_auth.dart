import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

Future<OAuthCredential> recoveryGoogleCredential({
  required String? linkedGoogleId,
  required bool Function() sameOwner,
  required Future<GoogleSignInAccount?> Function()? lightweight,
  required Future<GoogleSignInAccount> Function() prompt,
}) async {
  void checkOwner() {
    if (!sameOwner()) throw StateError('Account changed.');
  }

  checkOwner();
  var account = await lightweight?.call();
  checkOwner();
  if (account == null ||
      account.id != linkedGoogleId ||
      account.authentication.idToken?.isNotEmpty != true) {
    account = await prompt();
    checkOwner();
  }
  if (linkedGoogleId != null && account.id != linkedGoogleId) {
    throw FirebaseAuthException(code: 'user-mismatch');
  }
  final idToken = account.authentication.idToken;
  if (idToken == null || idToken.isEmpty) {
    throw StateError('Google did not return an ID token.');
  }
  return GoogleAuthProvider.credential(idToken: idToken);
}

/// Reuse a recent Google authentication for setup, but always verify explicitly
/// when recovering an existing key. Server rules still verify the token claims;
/// this client check only decides whether another account prompt is necessary.
Future<String> recoveryToken({
  required Future<IdTokenResult> Function(bool refresh) token,
  required Future<void> Function() verify,
  required bool Function() sameOwner,
  required bool forceVerification,
}) async {
  void checkOwner() {
    if (!sameOwner()) {
      throw StateError('Account changed. Reopen the note and retry.');
    }
  }

  checkOwner();
  if (!forceVerification) {
    final cached = await token(false);
    checkOwner();
    final now = clock.now();
    final authenticated = cached.authTime;
    final expires = cached.expirationTime;
    if (cached.signInProvider == 'google.com' &&
        authenticated != null &&
        !authenticated.isAfter(now) &&
        now.difference(authenticated) < const Duration(minutes: 4) &&
        expires != null &&
        expires.isAfter(now.add(const Duration(seconds: 30))) &&
        cached.token?.isNotEmpty == true) {
      return cached.token!;
    }
  }
  await verify();
  checkOwner();
  final fresh = await token(true);
  checkOwner();
  if (fresh.token?.isNotEmpty != true) {
    throw StateError('Google did not return an authentication token.');
  }
  return fresh.token!;
}
