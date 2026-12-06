import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:scribefold/features/security/application/vault_crypto.dart';
import 'package:scribefold/features/security/application/vault_account.dart';
import 'package:scribefold/features/security/application/vault_remote.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';

/// Boundary fake only: opaque tokens refer to fixture bytes in memory. Real
/// PBKDF2/AES-GCM, integrity, compression and revocation run in NoteVaultTest.
class FixtureVaultCrypto extends VaultCrypto {
  final keys = <String, String>{};
  final packets = <String, ({String key, String aad, Uint8List bytes})>{};
  int sequence = 0;
  bool secure = false;
  Completer<void>? nextBody, nextImageDecrypt;
  final accesses = <String, ({String pin, String key, bool biometric})>{};
  final backups = <String, String>{};
  final cardTags = <String, Map<String, List<String>>>{};

  @override
  Future<Map<String, List<String>>> readCardTags(String owner) async => {
    ...?cardTags[owner],
  };

  @override
  Future<void> saveCardTags(
    String owner,
    String noteId,
    String body,
    List<String> labels,
  ) async {
    final records = cardTags.putIfAbsent(owner, () => {});
    if (labels.isEmpty) {
      records.remove(noteId);
    } else {
      records[noteId] = [body, ...labels];
    }
  }

  @override
  Future<void> forgetCardTags(String owner, String noteId) async {
    cardTags[owner]?.remove(noteId);
  }

  bool failBackup = false, failMasterWrap = false, biometricsAvailable = false;
  bool failMasterVerificationMarker = false;
  void Function()? biometricAuthorized;
  String scope(String owner, String noteId, Uint8List salt) =>
      '$owner/$noteId/${base64Encode(salt)}';
  final masters = <String, ({String pin, String key, bool biometric})>{};
  final masterNotes = <String, ({String master, String key})>{};
  final verifiedMasters = <String, String>{};
  @override
  Future<bool> masterRecoveryVerified(String handle, String owner) async =>
      verifiedMasters[owner] == keys[handle];
  @override
  Future<void> verifyMasterRecovery(String handle, String owner) async {
    if (failMasterVerificationMarker) throw StateError('Could not save marker');
    verifiedMasters[owner] = keys[handle]!;
  }

  int masterScans = 0;
  bool cancelMasterScan = false;
  @override
  Future<VaultAccessStatus> masterStatus(String owner) async {
    final value = masters[owner];
    return VaultAccessStatus(
      pin: value != null,
      biometric: value?.biometric == true,
      available: biometricsAvailable,
    );
  }

  @override
  Future<VaultKey> createMaster(String owner) => create();
  @override
  Future<VaultKey> masterPin(String owner, String pin) async {
    final value = masters[owner];
    if (value == null || value.pin != pin) throw StateError('Incorrect PIN');
    return register(value.key, Uint8List(16));
  }

  @override
  Future<VaultKey> masterBiometric(String owner) async {
    masterScans++;
    if (cancelMasterScan) throw PlatformException(code: 'cancelled');
    final value = masters[owner];
    if (value?.biometric != true) throw StateError('Unavailable');
    biometricAuthorized?.call();
    return register(value!.key, Uint8List(16));
  }

  @override
  Future<void> configureMaster(
    String handle,
    String owner,
    String pin,
    bool biometric,
  ) async {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) throw StateError('PIN');
    masters[owner] = (pin: pin, key: keys[handle]!, biometric: biometric);
  }

  @override
  Future<void> wrapMasterNote(
    String masterHandle,
    String handle,
    String owner,
    String noteId,
    Uint8List salt,
  ) async {
    if (failMasterWrap) throw StateError('Could not save the master wrapper');
    masterNotes[scope(owner, noteId, salt)] = (
      master: keys[masterHandle]!,
      key: keys[handle]!,
    );
  }

  @override
  Future<VaultKey> openMasterNote(
    String masterHandle,
    String owner,
    String noteId,
    Uint8List salt,
  ) async {
    final value = masterNotes[scope(owner, noteId, salt)];
    if (value == null || value.master != keys[masterHandle]) {
      throw PlatformException(code: 'master_missing');
    }
    return register(value.key, salt);
  }

  @override
  Future<void> forgetMasterNote(
    String owner,
    String noteId,
    Uint8List salt,
  ) async {
    masterNotes.remove(scope(owner, noteId, salt));
  }

  @override
  Future<VaultKey> create() => derive('random-fixture-${sequence++}');
  @override
  Future<VaultAccessStatus> status(
    String owner,
    String noteId,
    Uint8List salt,
  ) async {
    final value = accesses[scope(owner, noteId, salt)];
    return VaultAccessStatus(
      pin: value != null,
      biometric: value?.biometric == true,
      available: biometricsAvailable,
    );
  }

  VaultKey register(String key, Uint8List salt) {
    final handle = 'fixture-${sequence++}';
    keys[handle] = key;
    return (handle: handle, salt: salt);
  }

  @override
  Future<VaultKey> unlockPin(
    String owner,
    String noteId,
    Uint8List salt,
    String pin,
  ) async {
    final value = accesses[scope(owner, noteId, salt)];
    if (value == null || value.pin != pin) throw StateError('Incorrect PIN');
    return register(value.key, salt);
  }

  @override
  Future<VaultKey> unlockBiometric(
    String owner,
    String noteId,
    Uint8List salt,
  ) async {
    final value = accesses[scope(owner, noteId, salt)];
    if (value == null || !value.biometric) {
      throw StateError('Fingerprint unavailable');
    }
    biometricAuthorized?.call();
    return register(value.key, salt);
  }

  @override
  Future<void> configure(
    String handle,
    String owner,
    String noteId,
    Uint8List salt,
    String pin,
    bool biometric,
  ) async {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) throw StateError('PIN');
    accesses[scope(owner, noteId, salt)] = (
      pin: pin,
      key: keys[handle]!,
      biometric: biometric,
    );
  }

  @override
  Future<void> backupAccount(
    String handle,
    String owner,
    String noteId,
    Uint8List salt,
    String project,
    String token,
  ) async {
    if (failBackup) throw StateError('Offline or denied');
    final path = scope(owner, noteId, salt), key = keys[handle]!;
    if (backups[path] != null && backups[path] != key) {
      throw StateError('Immutable backup');
    }
    backups[path] = key;
  }

  @override
  Future<VaultKey> recoverAccount(
    String owner,
    String noteId,
    Uint8List salt,
    String project,
    String token,
  ) async {
    if (failBackup) throw StateError('Offline');
    return register(backups[scope(owner, noteId, salt)]!, salt);
  }

  @override
  Future<void> forgetAccess(String owner, String noteId, Uint8List salt) async {
    accesses.remove(scope(owner, noteId, salt));
  }

  @override
  Future<({String handle, Uint8List salt})> derive(
    String password, {
    Uint8List? salt,
  }) async {
    salt ??= Uint8List.fromList(List.generate(16, (i) => (i + sequence) % 256));
    final handle = 'fixture-${sequence++}';
    keys[handle] = sha256.convert([
      ...utf8.encode(password),
      ...salt,
    ]).toString();
    return (handle: handle, salt: salt);
  }

  @override
  Future<Uint8List> crypt(
    String handle,
    String aad,
    Uint8List bytes, {
    bool decrypt = false,
    bool body = false,
  }) async {
    final key = keys[handle];
    if (key == null) throw StateError('Session closed');
    if (body && !decrypt && nextBody != null) {
      final gate = nextBody!;
      nextBody = null;
      await gate.future;
    }
    if (decrypt && !body && nextImageDecrypt != null) {
      final gate = nextImageDecrypt!;
      nextImageDecrypt = null;
      await gate.future;
    }
    if (decrypt) {
      final data = packets[base64Encode(bytes)];
      if (data == null || data.key != key || data.aad != aad) {
        throw const FormatException('Authentication failed');
      }
      return Uint8List.fromList(data.bytes).asUnmodifiableView();
    }
    final packet = Uint8List.fromList([
      ...sha256.convert(utf8.encode('opaque-${sequence++}')).bytes,
      ...sha256.convert(utf8.encode('tag-${sequence++}')).bytes,
    ]);
    packets[base64Encode(packet)] = (
      key: key,
      aad: aad,
      bytes: Uint8List.fromList(bytes),
    );
    return packet;
  }

  @override
  Future<void> close(String handle) async {
    keys.remove(handle);
  }

  @override
  Future<void> screen(bool value) async {
    secure = value;
  }
}

class FixtureVaultAccount extends VaultAccount {
  FixtureVaultAccount(super.account);
  bool fail = false;
  int authentications = 0;
  final forced = <bool>[];
  @override
  Future<RecoveryIdentity> reauthenticate(
    String owner, {
    bool forceVerification = true,
  }) async {
    authentications++;
    forced.add(forceVerification);
    if (fail || owner == 'guest') {
      throw StateError('Sign in to the same Google account');
    }
    return (
      owner: owner,
      project: 'demo-nexa-notes',
      token: 'fixture-token-never-real-credentials',
    );
  }
}

class FixtureVaultHistory implements VaultRemote {
  Object? connectionFailure;
  @override
  Future<void> checkLockConnection(String noteId) async {
    if (connectionFailure != null) throw connectionFailure!;
  }

  @override
  Future<List<NoteRevision>> historyForLock(String noteId) async => [];
}
