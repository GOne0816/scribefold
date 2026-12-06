import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef VaultKey = ({String handle, Uint8List salt});

class VaultAccessStatus {
  final bool pin, biometric, available;
  const VaultAccessStatus({
    this.pin = false,
    this.biometric = false,
    this.available = false,
  });
}

final vaultCryptoProvider = Provider<VaultCrypto>((ref) => const VaultCrypto());

/// Android's authenticated encryption runs on a worker. Only an opaque session
/// handle crosses into Dart. Opted-in Google recovery transports the data key
/// directly between the native worker and an owner-scoped Firebase record.
class VaultCrypto {
  static const channel = MethodChannel('com.scribefold.notes/vault');
  const VaultCrypto();
  Future<({String handle, Uint8List salt})> derive(
    String password, {
    Uint8List? salt,
  }) async {
    final data = await channel.invokeMapMethod<String, dynamic>('derive', {
      'password': password,
      'salt': ?salt,
    });
    return (handle: data!['handle'] as String, salt: data['salt'] as Uint8List);
  }

  Future<Uint8List> crypt(
    String handle,
    String aad,
    Uint8List bytes, {
    bool decrypt = false,
    bool body = false,
  }) async => (await channel.invokeMethod<Uint8List>(
    body
        ? (decrypt ? 'openBody' : 'sealBody')
        : (decrypt ? 'decrypt' : 'encrypt'),
    {'handle': handle, 'aad': aad, 'bytes': bytes},
  ))!;
  Future<VaultKey> _key(
    String method, [
    Map<String, dynamic> args = const {},
  ]) async {
    final data = (await channel.invokeMapMethod<String, dynamic>(
      method,
      args,
    ))!;
    return (handle: data['handle'] as String, salt: data['salt'] as Uint8List);
  }

  Map<String, dynamic> _scope(String owner, String noteId, Uint8List salt) => {
    'owner': owner,
    'noteId': noteId,
    'salt': salt,
  };
  Future<VaultKey> create() => _key('create');
  Future<VaultAccessStatus> status(
    String owner,
    String noteId,
    Uint8List salt,
  ) async {
    final data = (await channel.invokeMapMethod<String, dynamic>(
      'accessStatus',
      _scope(owner, noteId, salt),
    ))!;
    return VaultAccessStatus(
      pin: data['pin'] == true,
      biometric: data['biometric'] == true,
      available: data['available'] == true,
    );
  }

  Future<VaultKey> unlockPin(
    String owner,
    String noteId,
    Uint8List salt,
    String pin,
  ) => _key('pin', {..._scope(owner, noteId, salt), 'pin': pin});
  Future<VaultKey> unlockBiometric(
    String owner,
    String noteId,
    Uint8List salt,
  ) => _key('biometric', _scope(owner, noteId, salt));
  Future<void> configure(
    String handle,
    String owner,
    String noteId,
    Uint8List salt,
    String pin,
    bool biometric,
  ) => channel.invokeMethod<void>('configureAccess', {
    ..._scope(owner, noteId, salt),
    'handle': handle,
    'pin': pin,
    'biometric': biometric,
  });
  Future<void> backupAccount(
    String handle,
    String owner,
    String noteId,
    Uint8List salt,
    String project,
    String token,
  ) => channel.invokeMethod<void>('backupAccount', {
    ..._scope(owner, noteId, salt),
    'handle': handle,
    'project': project,
    'token': token,
  });
  Future<VaultKey> recoverAccount(
    String owner,
    String noteId,
    Uint8List salt,
    String project,
    String token,
  ) => _key('recoverAccount', {
    ..._scope(owner, noteId, salt),
    'project': project,
    'token': token,
  });
  Future<void> forgetAccess(String owner, String noteId, Uint8List salt) =>
      channel.invokeMethod<void>('forgetAccess', _scope(owner, noteId, salt));

  Future<VaultAccessStatus> masterStatus(String owner) async {
    final data = (await channel.invokeMapMethod<String, dynamic>(
      'masterStatus',
      {'owner': owner},
    ))!;
    return VaultAccessStatus(
      pin: data['pin'] == true,
      biometric: data['biometric'] == true,
      available: data['available'] == true,
    );
  }

  Future<VaultKey> createMaster(String owner) =>
      _key('createMaster', {'owner': owner});
  Future<VaultKey> masterPin(String owner, String pin) =>
      _key('masterPin', {'owner': owner, 'pin': pin});
  Future<VaultKey> masterBiometric(String owner) =>
      _key('masterBiometric', {'owner': owner});
  Future<void> configureMaster(
    String handle,
    String owner,
    String pin,
    bool biometric,
  ) => channel.invokeMethod<void>('configureMaster', {
    'masterHandle': handle,
    'owner': owner,
    'pin': pin,
    'biometric': biometric,
  });
  Future<void> wrapMasterNote(
    String masterHandle,
    String handle,
    String owner,
    String noteId,
    Uint8List salt,
  ) => channel.invokeMethod<void>('wrapMasterNote', {
    ..._scope(owner, noteId, salt),
    'masterHandle': masterHandle,
    'handle': handle,
  });
  Future<VaultKey> openMasterNote(
    String masterHandle,
    String owner,
    String noteId,
    Uint8List salt,
  ) => _key('openMasterNote', {
    ..._scope(owner, noteId, salt),
    'masterHandle': masterHandle,
  });
  Future<bool> masterRecoveryVerified(String handle, String owner) async =>
      await channel.invokeMethod<bool>('masterRecoveryVerified', {
        'masterHandle': handle,
        'owner': owner,
      }) ??
      false;
  Future<void> verifyMasterRecovery(String handle, String owner) =>
      channel.invokeMethod<void>('verifyMasterRecovery', {
        'masterHandle': handle,
        'owner': owner,
      });
  Future<void> forgetMasterNote(String owner, String noteId, Uint8List salt) =>
      channel.invokeMethod<void>(
        'forgetMasterNote',
        _scope(owner, noteId, salt),
      );

  Future<Map<String, List<String>>> readCardTags(String owner) async {
    final data = await channel.invokeMapMethod<String, List<Object?>>(
      'readCardTags',
      {'owner': owner},
    );
    return {
      for (final entry in (data ?? const <String, List<Object?>>{}).entries)
        entry.key: List<String>.from(entry.value),
    };
  }

  Future<void> saveCardTags(
    String owner,
    String noteId,
    String body,
    List<String> labels,
  ) => channel.invokeMethod<void>('saveCardTags', {
    'owner': owner,
    'noteId': noteId,
    'body': body,
    'labels': labels,
  });

  Future<void> forgetCardTags(String owner, String noteId) => channel
      .invokeMethod<void>('forgetCardTags', {'owner': owner, 'noteId': noteId});

  Future<void> close(String handle) =>
      channel.invokeMethod<void>('close', {'handle': handle});
  Future<void> screen(bool secure) =>
      channel.invokeMethod<void>('screen', {'secure': secure});
}
