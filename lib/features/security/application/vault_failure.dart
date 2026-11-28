import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

enum VaultStage { connection, history, google, recovery, device, encryption }

/// Fixed, non-sensitive diagnostics. Never display/log native exception text,
/// tokens, note contents, PINs or server response bodies.
class VaultSetupFailure implements Exception {
  final VaultStage stage;
  final String code;
  const VaultSetupFailure(this.stage, this.code);

  factory VaultSetupFailure.from(VaultStage stage, Object error) {
    if (error is VaultSetupFailure) return error;
    final code = switch (error) {
      FirebaseException e => e.code,
      PlatformException e => e.code,
      GoogleSignInException e => e.code.name,
      TimeoutException() || SocketException() => 'network',
      FileSystemException() => 'storage',
      _ => 'failed',
    };
    // Only known error codes reach the UI; arbitrary platform strings do not.
    return VaultSetupFailure(stage, switch (code) {
      'network' ||
      'unavailable' ||
      'deadline-exceeded' ||
      'network-request-failed' ||
      'recovery_network' => 'offline',
      'permission-denied' || 'recovery_http_403' => 'denied',
      'unauthenticated' ||
      'user-token-expired' ||
      'invalid-user-token' ||
      'recovery_http_401' => 'authentication',
      'user-mismatch' => 'account',
      'canceled' || 'cancelled' => 'cancelled',
      'recovery_http_404' => 'missing',
      'recovery_integrity' => 'integrity',
      'storage' => 'storage',
      'biometric_key_invalidated' ||
      'biometric_auth_required' ||
      'biometric_integrity' ||
      'biometric_key_unavailable' ||
      'biometric_cipher_failed' ||
      'biometric_invalid_state' ||
      'biometric_unavailable' ||
      'biometric_failed' => code,
      _ => 'failed',
    });
  }

  String get message {
    if (code == 'changed') {
      return 'This note changed on another device. Reopen it before locking.';
    }
    if (code == 'cancelled') return 'Setup cancelled. Your note is unchanged.';
    if (code == 'offline') {
      return 'Lock setup needs internet to back up recovery and preserve history. '
          'Your note is unchanged. Reconnect and retry. [${stage.name}/offline]';
    }
    if (code == 'account') {
      return 'Choose the same Google account used in Scribefold. Your note is unchanged.';
    }
    if (code == 'storage') {
      return 'Could not save securely to this phone. Free some storage and retry.';
    }
    return switch (stage) {
      VaultStage.connection || VaultStage.history =>
        'Could not verify cloud history. Retry sync in Settings, then try again. '
            '[${stage.name}/$code]',
      VaultStage.google =>
        'Google verification did not finish. Retry with the same account. [google/$code]',
      VaultStage.recovery =>
        'Recovery backup could not be verified. Your note is unchanged. '
            'Retry online. [recovery/$code]',
      VaultStage.device =>
        'Could not configure secure PIN/fingerprint access. Retry with fingerprint off. '
            '[device/$code]',
      VaultStage.encryption =>
        'Could not encrypt this note. Your original note is retained. [encryption/$code]',
    };
  }
}

Future<T> vaultStep<T>(VaultStage stage, Future<T> Function() action) async {
  try {
    return await action();
  } catch (error) {
    throw VaultSetupFailure.from(stage, error);
  }
}
