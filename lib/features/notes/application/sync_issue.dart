import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

enum SyncPhase { local, syncing, synced, offline, error }

/// Only fixed codes reach Settings. Backend exception text may contain paths or
/// user data, so it must never be used as the visible diagnostic.
class SyncIssue {
  final SyncPhase phase;
  final String message;
  final bool retryAutomatically;
  const SyncIssue(this.phase, this.message, {this.retryAutomatically = false});

  factory SyncIssue.from(Object? error, String operation) {
    final rawCode = switch (error) {
      FirebaseException e => e.code,
      SocketException() || TimeoutException() => 'unavailable',
      FormatException() || TypeError() => 'invalid-data',
      StateError e => e.message,
      null => 'listener-closed',
      _ => 'unknown',
    };
    final code = switch (rawCode) {
      'unavailable' ||
      'deadline-exceeded' ||
      'network-request-failed' => 'network',
      'permission-denied' => 'access',
      'unauthenticated' ||
      'invalid-user-token' ||
      'user-token-expired' ||
      'user-disabled' ||
      'user-not-found' => 'auth',
      'resource-exhausted' => 'quota',
      'failed-precondition' => 'configuration',
      'invalid-argument' || 'invalid-data' || 'data-loss' => 'data',
      'listener-closed' => 'listener',
      _ => 'unknown',
    };
    final detail = switch (code) {
      'network' => 'Cloud could not be reached. Your notes stay on this device. Sync retries automatically when connected.',
      'access' => 'Cloud access was denied. Your notes stay on this device. Retry sync; if it continues, report this code.',
      'auth' => 'Google session could not be verified. Retry sync to refresh it. Your local notes are retained.',
      'quota' =>
        'Cloud quota was reached. Your notes stay on this device; retry later.',
      'configuration' => 'Cloud setup needs attention. Your notes stay on this device. Report this code.',
      'data' => 'Some note data could not sync. Your local notes are retained. Report this code.',
      'listener' => 'Cloud updates stopped. Sync will try to reconnect automatically. Your notes stay on this device.',
      _ => 'Sync did not finish. Your notes stay on this device. Retry sync; if it continues, report this code.',
    };
    return SyncIssue(
      code == 'network' ? SyncPhase.offline : SyncPhase.error,
      '$detail [$operation/$code]',
      retryAutomatically: code == 'network' || code == 'listener',
    );
  }
}
