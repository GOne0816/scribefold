import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:scribefold/features/settings/recovery_auth.dart';

class _Token extends Fake implements IdTokenResult {
  @override
  final DateTime? authTime, expirationTime;
  @override
  final String? signInProvider, token;
  _Token({
    required this.authTime,
    required this.expirationTime,
    this.signInProvider = 'google.com',
    this.token = 'fixture-not-a-real-token',
  });
}

class _GoogleAccount extends Fake implements GoogleSignInAccount {
  @override
  final String id;

  _GoogleAccount(this.id);

  @override
  GoogleSignInAuthentication get authentication =>
      const GoogleSignInAuthentication(idToken: 'fixture-id-token');
}

void main() {
  test('an available linked Google account skips the account picker', () async {
    var prompts = 0;
    await recoveryGoogleCredential(
      linkedGoogleId: 'linked',
      sameOwner: () => true,
      lightweight: () async => _GoogleAccount('linked'),
      prompt: () async {
        prompts++;
        return _GoogleAccount('linked');
      },
    );
    expect(prompts, 0);
  });

  test('a different lightweight account cannot authorize recovery', () async {
    var prompts = 0;
    await expectLater(
      recoveryGoogleCredential(
        linkedGoogleId: 'linked',
        sameOwner: () => true,
        lightweight: () async => _GoogleAccount('other'),
        prompt: () async {
          prompts++;
          return _GoogleAccount('other');
        },
      ),
      throwsA(
        isA<FirebaseAuthException>().having(
          (error) => error.code,
          'code',
          'user-mismatch',
        ),
      ),
    );
    expect(prompts, 1);
  });

  test(
    'cancelled lightweight verification does not bring up a second picker',
    () async {
      var prompts = 0;
      await expectLater(
        recoveryGoogleCredential(
          linkedGoogleId: 'linked',
          sameOwner: () => true,
          lightweight: () async => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
          ),
          prompt: () async {
            prompts++;
            return _GoogleAccount('linked');
          },
        ),
        throwsA(isA<GoogleSignInException>()),
      );
      expect(prompts, 0);
    },
  );

  test(
    'workspace switches while choosing an account abort verification',
    () async {
      var current = true;
      var prompts = 0;
      await expectLater(
        recoveryGoogleCredential(
          linkedGoogleId: 'linked',
          sameOwner: () => current,
          lightweight: () async {
            current = false;
            return _GoogleAccount('other');
          },
          prompt: () async {
            prompts++;
            return _GoogleAccount('linked');
          },
        ),
        throwsStateError,
      );
      expect(prompts, 0);
    },
  );

  final now = DateTime.utc(2026, 11, 8, 12);
  _Token recent() => _Token(
    authTime: now.subtract(const Duration(minutes: 1)),
    expirationTime: now.add(const Duration(minutes: 50)),
  );
  test(
    'initial setup reuses a recent Google login without another prompt',
    () async {
      var prompts = 0;
      final refreshes = <bool>[];
      final result = await withClock(
        Clock.fixed(now),
        () => recoveryToken(
          token: (refresh) async {
            refreshes.add(refresh);
            return recent();
          },
          verify: () async {
            prompts++;
          },
          sameOwner: () => true,
          forceVerification: false,
        ),
      );
      expect(result, 'fixture-not-a-real-token');
      expect(prompts, 0);
      expect(refreshes, [false]);
    },
  );
  test('old auth time, wrong provider, future time and expiry never reuse a session', () async {
    final cases = [
      _Token(
        authTime: now.subtract(const Duration(minutes: 10)),
        expirationTime: now.add(const Duration(hours: 1)),
      ),
      _Token(
        authTime: now,
        expirationTime: now.add(const Duration(hours: 1)),
        signInProvider: 'password',
      ),
      _Token(
        authTime: now.add(const Duration(seconds: 10)),
        expirationTime: now.add(const Duration(hours: 1)),
      ),
      _Token(
        authTime: now,
        expirationTime: now.add(const Duration(seconds: 20)),
      ),
      _Token(authTime: null, expirationTime: now.add(const Duration(hours: 1))),
    ];
    cases.add(
      _Token(
        authTime: now,
        expirationTime: now.add(const Duration(hours: 1)),
        token: null,
      ),
    );
    for (final cached in cases) {
      var prompts = 0;
      final refreshes = <bool>[];
      await withClock(
        Clock.fixed(now),
        () => recoveryToken(
          token: (refresh) async {
            refreshes.add(refresh);
            return refresh ? recent() : cached;
          },
          verify: () async {
            prompts++;
          },
          sameOwner: () => true,
          forceVerification: false,
        ),
      );
      expect(prompts, 1);
      expect(refreshes, [false, true]);
    }
  });
  test(
    'actual recovery always verifies even with a recent cached login',
    () async {
      var prompts = 0;
      final refreshes = <bool>[];
      await withClock(
        Clock.fixed(now),
        () => recoveryToken(
          token: (refresh) async {
            refreshes.add(refresh);
            return recent();
          },
          verify: () async {
            prompts++;
          },
          sameOwner: () => true,
          forceVerification: true,
        ),
      );
      expect(prompts, 1);
      expect(refreshes, [true]);
    },
  );
  test(
    'account switches during cache lookup or Google verification are rejected',
    () async {
      for (final force in [false, true]) {
        var sameOwner = true;
        await expectLater(
          withClock(
            Clock.fixed(now),
            () => recoveryToken(
              token: (refresh) async {
                sameOwner = false;
                return recent();
              },
              verify: () async {
                sameOwner = false;
              },
              sameOwner: () => sameOwner,
              forceVerification: force,
            ),
          ),
          throwsStateError,
        );
      }
    },
  );
}
