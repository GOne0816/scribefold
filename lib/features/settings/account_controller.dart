import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';

import 'preferences.dart';
import 'recovery_auth.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../notes/application/notes_controller.dart';
import '../notes/application/sync_engine.dart';
import '../notes/data/remote_store.dart';
import '../history/domain/history_ledger.dart';
import '../notes/application/sync_issue.dart';

final firebaseReadyProvider = Provider<bool>((ref) => false);
final accountProvider = StateNotifierProvider<AccountController, AccountState>(
  (ref) => AccountController(
    ref.read(notesProvider.notifier),
    ref.watch(firebaseReadyProvider),
    ref.read(preferencesProvider),
  ),
);

class AccountState {
  final bool configured, busy, retrying;
  final User? user;
  final SyncPhase phase;
  final String? message;
  final int? lastSyncedAt;
  const AccountState({
    this.configured = false,
    this.busy = false,
    this.retrying = false,
    this.user,
    this.phase = SyncPhase.local,
    this.message,
    this.lastSyncedAt,
  });
  String get status => switch (phase) {
    SyncPhase.local => 'Local',
    SyncPhase.syncing => 'Syncing',
    SyncPhase.synced => 'Synced',
    SyncPhase.offline => 'Offline',
    SyncPhase.error => 'Sync issue',
  };
  AccountState withRetrying(bool value) => AccountState(
    configured: configured,
    busy: busy,
    user: user,
    phase: phase,
    message: message,
    retrying: value,
    lastSyncedAt: lastSyncedAt,
  );
}

Future<bool> initializeFirebase() async {
  if (!Platform.isAndroid) return false;
  try {
    await Firebase.initializeApp();
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
    );
    return true;
  } catch (_) {
    return false;
  } // Absence of google-services.json intentionally enables local mode.
}

class AccountController extends StateNotifier<AccountState> {
  final NotesController notes;
  final bool ready;
  final SharedPreferences preferences;
  SyncEngine? engine;
  StreamSubscription<User?>? _auth;
  StreamSubscription<List<ConnectivityResult>>? _connection;
  Future<void> _switches = Future.value();
  bool _googleInitialized = false;
  Future<void>? _manualRetry;
  AccountController(this.notes, this.ready, this.preferences)
    : super(AccountState(configured: ready));
  Future<void> start() async {
    if (!ready) {
      await notes.load();
      return;
    }
    await _switch(FirebaseAuth.instance.currentUser);
    _auth = FirebaseAuth.instance.authStateChanges().listen((user) {
      _switch(user).catchError((Object _) {
        state = AccountState(
          configured: ready,
          user: state.user,
          lastSyncedAt: state.lastSyncedAt,
          phase: SyncPhase.error,
          message:
              'Could not open this account’s local storage. Retry signing in.',
        );
      });
    });
    _connection = Connectivity().onConnectivityChanged.listen(
      (results) =>
          engine?.connectivity(!results.contains(ConnectivityResult.none)),
    );
  }

  Future<void> _switch(User? user) {
    final operation = _switches.catchError((Object _) {}).then((_) async {
      final target = user?.uid ?? 'guest';
      if (notes.owner == target &&
          state.user?.uid == user?.uid &&
          (user == null || engine != null)) {
        if (notes.notes.isEmpty) await notes.load(target);
        return;
      }
      state = AccountState(
        configured: ready,
        busy: true,
        user: state.user,
        phase: state.phase,
        lastSyncedAt: state.lastSyncedAt,
      );
      await engine?.close();
      engine = null;
      await notes.flush();
      final guest = user != null ? await notes.store.read('guest') : null;
      final guestHistory = user != null
          ? HistoryLedger.decode(await notes.store.readHistory('guest'))
          : null;
      await notes.load(target);
      if (guest != null && guest.notes.isNotEmpty) {
        await notes.store.images.copyWorkspace('guest', target);
        if (guestHistory != null) notes.history.importGuest(guestHistory);
        await notes.merge(guest.notes);
        notes.pending.addAll(guest.notes.map((n) => n.id));
        await notes.persist();
        await notes.store.write('guest', [], {});
        await notes.store.writeHistory('guest', HistoryLedger().encode());
      }
      state = AccountState(
        configured: ready,
        user: user,
        phase: user == null ? SyncPhase.local : SyncPhase.syncing,
        lastSyncedAt: user == null
            ? null
            : preferences.getInt(
                'last_confirmed_sync_${Uri.encodeComponent(user.uid)}',
              ),
      );
      if (user != null) {
        engine = SyncEngine(
          notes,
          FirestoreStore(
            FirebaseFirestore.instance,
            user.uid,
            files: notes.store.images,
          ),
          (phase, message) {
            if (mounted && notes.owner == user.uid) {
              var last = state.lastSyncedAt;
              if (phase == SyncPhase.synced &&
                  state.phase != SyncPhase.synced) {
                last = clock.now().millisecondsSinceEpoch;
                // Local display metadata only. A preference failure must never
                // fail sync or discard an otherwise acknowledged write.
                unawaited(
                  preferences
                      .setInt(
                        'last_confirmed_sync_${Uri.encodeComponent(user.uid)}',
                        last,
                      )
                      .catchError((Object _) => false),
                );
              }
              state = AccountState(
                configured: ready,
                user: user,
                phase: phase,
                message: message,
                retrying: state.retrying,
                lastSyncedAt: last,
              );
            }
          },
        )..start();
        final results = await Connectivity().checkConnectivity();
        engine?.connectivity(!results.contains(ConnectivityResult.none));
      }
    });
    _switches = operation;
    return operation;
  }

  Future<void> signIn() async {
    if (!ready) {
      state = const AccountState(
        message: 'To enable Google sync, follow docs/FIREBASE_SETUP.md and rebuild the app.',
      );
      return;
    }
    state = AccountState(
      configured: ready,
      user: state.user,
      lastSyncedAt: state.lastSyncedAt,
      busy: true,
      phase: state.phase,
    );
    try {
      if (!_googleInitialized) {
        await GoogleSignIn.instance.initialize();
        _googleInitialized = true;
      }
      final google = await GoogleSignIn.instance.authenticate();
      final token = google.authentication.idToken;
      if (token == null) throw StateError('Google did not return an ID token.');
      final credential = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: token),
      );
      await _switch(credential.user);
      await preferences.setBool('welcomed', true);
    } catch (error) {
      final canceled =
          error is GoogleSignInException &&
          error.code == GoogleSignInExceptionCode.canceled;
      state = AccountState(
        configured: ready,
        user: state.user,
        lastSyncedAt: state.lastSyncedAt,
        phase: state.user == null ? SyncPhase.local : state.phase,
        message: canceled ? null : 'Google sign-in failed. Check your internet connection, SHA fingerprints, Google provider, and google-services.json.',
      );
    }
  }

  /// Actual recovery always prompts. Initial setup may reuse a recent Google
  /// authentication accepted by the unchanged five-minute server rules.
  Future<({String owner, String project, String token})> recoveryIdentity(
    String expectedOwner, {
    bool forceVerification = true,
  }) async {
    final user = ready ? FirebaseAuth.instance.currentUser : null;
    if (user == null ||
        user.uid != expectedOwner ||
        notes.owner != expectedOwner) {
      throw StateError(
        'Sign in to Google in Settings before enabling recovery.',
      );
    }
    bool sameOwner() =>
        FirebaseAuth.instance.currentUser?.uid == expectedOwner &&
        notes.owner == expectedOwner;
    final googleId = user.providerData
        .where((provider) => provider.providerId == 'google.com')
        .firstOrNull
        ?.uid;
    final token = await recoveryToken(
      forceVerification: forceVerification,
      sameOwner: sameOwner,
      token: (refresh) => user.getIdTokenResult(refresh),
      verify: () async {
        if (!_googleInitialized) {
          await GoogleSignIn.instance.initialize();
          _googleInitialized = true;
        }
        final signIn = GoogleSignIn.instance;
        final credential = await recoveryGoogleCredential(
          linkedGoogleId: googleId,
          sameOwner: sameOwner,
          lightweight:
              !forceVerification && Platform.isAndroid && googleId != null
              ? () async => await signIn.attemptLightweightAuthentication(
                  reportAllExceptions: true,
                )
              : null,
          prompt: signIn.authenticate,
        );
        if (!sameOwner()) throw StateError('Account changed.');
        await user.reauthenticateWithCredential(credential);
      },
    );
    return (
      owner: expectedOwner,
      project: Firebase.app().options.projectId,
      token: token,
    );
  }

  Future<void> signOut() async {
    state = AccountState(
      configured: ready,
      busy: true,
      user: state.user,
      lastSyncedAt: state.lastSyncedAt,
      phase: state.phase,
    );
    try {
      await notes.flush();
      await FirebaseAuth.instance.signOut();
      if (_googleInitialized) await GoogleSignIn.instance.signOut();
      await _switch(null);
    } catch (_) {
      state = AccountState(
        configured: ready,
        user: FirebaseAuth.instance.currentUser,
        phase: SyncPhase.error,
        message: 'Could not finish signing out. Please retry.',
      );
    }
  }

  Future<void> resumeSync() {
    if (!mounted || state.busy || _manualRetry != null) return Future.value();
    return _retryNow(forceReconnect: false);
  }

  Future<void> retry() {
    if (!mounted || state.busy) return Future.value();
    return _manualRetry ??= _retryNow(forceReconnect: true)
        .whenComplete(() => _manualRetry = null);
  }

  /// Refresh an existing session silently; Retry never opens a Google picker.
  Future<void> refreshSyncAuthentication() async {
    if (!ready) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != notes.owner) {
      throw FirebaseAuthException(code: 'unauthenticated');
    }
    await user.getIdToken(true).timeout(const Duration(seconds: 12));
  }

  Future<void> _retryNow({required bool forceReconnect}) async {
    final workspace = notes.owner;
    final syncing = engine;
    bool current() =>
        mounted &&
        !state.busy &&
        notes.owner == workspace &&
        identical(engine, syncing) &&
        (forceReconnect || _manualRetry == null);
    if (forceReconnect) state = state.withRetrying(true);
    try {
      if (notes.error != null) await notes.persist();
      if (!current()) return;
      await notes.purgeExpired();
      if (!current()) return;
      if (syncing != null) {
        if (forceReconnect) {
          await refreshSyncAuthentication();
          if (!current()) return;
        }
        await syncing.retry(forceReconnect: forceReconnect);
      }
      if (current() && syncing == null && state.user == null) {
        state = AccountState(configured: ready);
      }
    } catch (error) {
      if (current()) {
        final issue = SyncIssue.from(error, 'session');
        state = AccountState(
          configured: ready,
          user: state.user,
          lastSyncedAt: state.lastSyncedAt,
          phase: notes.error != null ? SyncPhase.error : issue.phase,
          message: notes.error ?? issue.message,
        );
      }
    } finally {
      if (forceReconnect && current()) state = state.withRetrying(false);
    }
  }

  @override
  void dispose() {
    _auth?.cancel();
    _connection?.cancel();
    engine?.close();
    super.dispose();
  }
}
