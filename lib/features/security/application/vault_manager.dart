import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../notes/application/notes_controller.dart';
import '../../notes/application/block_clipboard.dart';
import '../../notes/domain/note.dart';
import '../../history/domain/note_revision.dart';
import '../../images/data/image_files.dart';
import '../../images/data/image_remote.dart';
import '../../images/domain/note_image.dart';
import '../../settings/account_controller.dart';
import '../domain/sealed_note.dart';
import 'locked_card_tags.dart';
import 'vault_crypto.dart';
import 'vault_account.dart';
import 'vault_remote.dart';
import 'vault_failure.dart';
import 'vault_foreground.dart';

final vaultManagerProvider = ChangeNotifierProvider<VaultManager>(
  (ref) => VaultManager(ref),
);

class VaultProtectionException implements Exception {
  final VaultSession session;
  const VaultProtectionException(this.session);
}

class VaultManager extends ChangeNotifier with WidgetsBindingObserver {
  final _masterGrants = <MasterGrant>{};
  final Ref ref;
  final sessions = <String, VaultSession>{};
  bool obscured = false;
  Timer? _screenReset;

  final VaultCrypto crypto;
  VaultManager(this.ref) : crypto = ref.read(vaultCryptoProvider) {
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      for (final grant in _masterGrants.toList()) {
        if (grant.externalActions == 0) unawaited(grant.close());
      }
    }
  }

  String get owner => ref.read(notesProvider.notifier).owner;

  Future<VaultAccessStatus> masterStatus() =>
      crypto.masterStatus(ref.read(notesProvider.notifier).owner);

  Future<MasterGrant> _masterKey(
    Future<VaultKey> Function(String) action,
  ) async {
    final owner = ref.read(notesProvider.notifier).owner;
    if (owner == 'guest') throw StateError('Sign in to enable recovery.');
    final key = await action(owner);
    try {
      await waitForVaultForeground();
      _owner(owner);
      final grant = MasterGrant._(this, owner, key.handle);
      _masterGrants.add(grant);
      return grant;
    } catch (_) {
      await crypto.close(key.handle);
      rethrow;
    }
  }

  Future<MasterGrant> masterPin(String pin) =>
      _masterKey((owner) => crypto.masterPin(owner, pin));
  Future<MasterGrant> masterBiometric() => _masterKey(crypto.masterBiometric);

  Future<MasterGrant> createMaster(
    String pin,
    bool biometric, {
    RecoveryIdentity? recovery,
  }) async {
    final owner = ref.read(notesProvider.notifier).owner;
    final key = await crypto.createMaster(owner);
    try {
      _owner(owner);
      await crypto.configureMaster(key.handle, owner, pin, biometric);
      await waitForVaultForeground();
      _owner(owner);
      if (recovery != null) {
        if (recovery.owner != owner) throw StateError('Account changed.');
        await crypto.verifyMasterRecovery(key.handle, owner);
      }
      final grant = MasterGrant._(this, owner, key.handle)..identity = recovery;
      _masterGrants.add(grant);
      return grant;
    } catch (_) {
      await crypto.close(key.handle);
      rethrow;
    }
  }

  Future<RecoveryIdentity> verifyMasterRecovery() async {
    final owner = ref.read(notesProvider.notifier).owner;
    final identity = await ref.read(vaultAccountProvider).reauthenticate(owner);
    _owner(owner);
    await waitForVaultForeground();
    return identity;
  }

  Future<void> changeMaster(
    MasterGrant grant,
    String pin,
    bool biometric,
  ) async {
    grant.check();
    await grant.external(
      () => crypto.configureMaster(grant.handle, grant.owner, pin, biometric),
    );
    await waitForVaultForeground();
    grant.check();
  }

  Future<RecoveryIdentity> _migrationIdentity(MasterGrant grant) async {
    grant.check();
    if (grant.identity case final identity?) return identity;
    // A marker is bound to this exact random master key, not just the account.
    // Verify once after setup/reset; subsequent old notes reuse the signed-in
    // account silently. No identity token or PIN is persisted in this marker.
    var verified = false;
    try {
      verified = await crypto.masterRecoveryVerified(grant.handle, grant.owner);
    } catch (_) {
      // Read failure requires interactive verification as on a fresh key.
    }
    grant.check();
    final identity = await grant.external<RecoveryIdentity>(
      () => ref
          .read(vaultAccountProvider)
          .reauthenticate(grant.owner, forceVerification: !verified),
    );
    await waitForVaultForeground();
    grant.check();
    if (!verified) {
      try {
        await crypto.verifyMasterRecovery(grant.handle, grant.owner);
      } catch (_) {
        // The token was verified. Only the shortcut for future opens is lost.
      }
    }
    grant.check();
    grant.identity = identity;
    return identity;
  }

  Future<VaultSession> unlockWithMaster(Note note, MasterGrant grant) async {
    grant.check();
    final salt = base64Decode(note.sealed!.salt);
    VaultKey key;
    var migrated = false;
    try {
      key = await crypto.openMasterNote(
        grant.handle,
        grant.owner,
        note.id,
        salt,
      );
    } on PlatformException catch (error) {
      if (error.code != 'master_missing') rethrow;
      if (!note.sealed!.googleRecovery) throw const MasterLegacyRequired();
      final identity = await _migrationIdentity(grant);
      key = await crypto.recoverAccount(
        grant.owner,
        note.id,
        salt,
        identity.project,
        identity.token,
      );
      migrated = true;
    }
    try {
      grant.check();
    } catch (_) {
      await crypto.close(key.handle);
      rethrow;
    }
    final session = await _open(note, grant.owner, key);
    try {
      if (migrated) await connectAfterUnlock(session, grant);
      grant.check();
      session._valid();
      return session;
    } catch (_) {
      await close(session);
      rethrow;
    }
  }

  /// An already verified note can be read when reconnecting access fails.
  /// Keep the previous credential available until a replacement is verified.
  Future<void> connectAfterUnlock(
    VaultSession session,
    MasterGrant grant,
  ) async {
    try {
      await adoptMaster(session, grant, enableRecovery: false);
    } catch (_) {
      await waitForVaultForeground();
      session._valid();
    }
  }

  /// Bind the verified data key without rewriting an existing backup. Explicit
  /// recovery setup may create a backup before retiring previous access.
  Future<void> adoptMaster(
    VaultSession session,
    MasterGrant grant, {
    bool enableRecovery = true,
  }) => session.external(() async {
    grant.check();
    session._valid();
    if (session.owner != grant.owner) throw StateError('Account changed.');
    if (enableRecovery && !session.googleRecovery) {
      final identity = await _migrationIdentity(grant);
      await crypto.backupAccount(
        session.handle,
        session.owner,
        session.current.id,
        session.salt,
        identity.project,
        identity.token,
      );
      session.googleRecovery = true;
      await session.save(session.current);
    }
    grant.check();
    session._valid();
    await crypto.wrapMasterNote(
      grant.handle,
      session.handle,
      session.owner,
      session.current.id,
      session.salt,
    );
    // Check a fresh opaque key before discarding the old device wrapper.
    final locked = ref
        .read(notesProvider)
        .firstWhere((n) => n.id == session.current.id);
    final probe = await crypto.openMasterNote(
      grant.handle,
      session.owner,
      session.current.id,
      session.salt,
    );
    await _verifyKey(session.owner, locked, probe);
    grant.check();
    session._valid();
    if (session.googleRecovery) {
      await crypto.forgetAccess(
        session.owner,
        session.current.id,
        session.salt,
      );
    }
  });

  Future<VaultSession> protectWithMaster(
    Note note,
    MasterGrant grant, {
    bool showLabel = false,
  }) async {
    grant.check();
    final owner = grant.owner;
    final remote = ref.read(vaultHistoryProvider)();
    if (remote == null) {
      throw const VaultSetupFailure(VaultStage.connection, 'offline');
    }
    await vaultStep(
      VaultStage.connection,
      () => remote.checkLockConnection(note.id),
    );
    grant.check();
    final identity = await grant.external(
      () => vaultStep(
        VaultStage.google,
        () => ref
            .read(vaultAccountProvider)
            .reauthenticate(owner, forceVerification: false),
      ),
    );
    await waitForVaultForeground();
    grant.check();
    final key = await crypto.create();
    try {
      await vaultStep(
        VaultStage.recovery,
        () => crypto.backupAccount(
          key.handle,
          owner,
          note.id,
          key.salt,
          identity.project,
          identity.token,
        ),
      );
      grant.check();
      await crypto.wrapMasterNote(
        grant.handle,
        key.handle,
        owner,
        note.id,
        key.salt,
      );
      grant.check();
      return await protect(
        note,
        '',
        preparedKey: key,
        googleRecovery: true,
        authorization: grant,
        showLabel: showLabel,
      );
    } on VaultProtectionException {
      rethrow;
    } catch (error) {
      await crypto.close(key.handle);
      await crypto.forgetMasterNote(owner, note.id, key.salt);
      throw VaultSetupFailure.from(VaultStage.encryption, error);
    }
  }

  VaultSession? session(String owner, String noteId) {
    final value = sessions['$owner/$noteId'];
    return value?.owner == owner && value!.open ? value : null;
  }

  static Future<void> cleanAbandoned(Directory root) async {
    final folder = Directory('${root.path}/vault-temporary');
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  void obscure(bool value) {
    if (obscured == value) return;
    obscured = value;
    notifyListeners();
  }

  Future<VaultSession> unlock(Note locked, String password) async {
    final owner = ref.read(notesProvider.notifier).owner;
    final envelope = locked.sealed!;
    final key = await crypto.derive(
      password,
      salt: base64Decode(envelope.salt),
    );
    return _open(locked, owner, key);
  }

  Future<Map<String, dynamic>> _decryptBody(Note locked, VaultKey key) async {
    final bytes = await crypto.crypt(
      key.handle,
      'nexa:v1:${locked.id}:body',
      base64Decode(locked.sealed!.payload),
      decrypt: true,
      body: true,
    );
    // Flutter delivers native platform-channel replies as read-only buffers.
    final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (data['version'] != 1 ||
        data['note'] is! Map ||
        (data['note'] as Map)['id'] != locked.id ||
        data['history'] is! List ||
        data['images'] is! Map) {
      throw const FormatException('Invalid encrypted content.');
    }
    return data;
  }

  Future<void> _rememberCardTags(
    String owner,
    Note locked,
    List<String> labels,
  ) async {
    try {
      await crypto.saveCardTags(
        owner,
        locked.id,
        lockedCardBody(locked),
        labels,
      );
      if (ref.mounted) ref.invalidate(lockedCardTagsProvider(owner));
    } catch (_) {
      // A card-display cache failure must not block secure note access.
    }
  }

  Future<VaultSession> _open(Note locked, String owner, VaultKey key) async {
    final envelope = locked.sealed!;
    VaultSession? value;
    try {
      _owner(owner);
      _screenReset?.cancel();
      await crypto.screen(true);
      final data = await _decryptBody(locked, key);
      final note = Note.fromJson(
        Map<String, dynamic>.from(data['note'] as Map),
      );
      if (note.id != locked.id || note.isLocked) {
        throw const FormatException('Note identity mismatch.');
      }
      final images = <String, NoteImage>{
        for (final entry in (data['images'] as Map).entries)
          entry.key as String: NoteImage.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          ),
      };
      if (images.length != envelope.images.length ||
          images.values.any((image) => !envelope.images.contains(image))) {
        throw const FormatException('Attachment identity mismatch.');
      }
      final history = (data['history'] as List)
          .map(
            (r) => NoteRevision.fromJson(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
      if (history.length > 1000 || history.any((r) => r.noteId != locked.id)) {
        throw const FormatException('Invalid encrypted history.');
      }
      value = VaultSession(
        this,
        owner,
        key.handle,
        key.salt,
        note.copyWith(
          color: locked.color,
          isPinned: locked.isPinned,
          isArchived: locked.isArchived,
          isDeleted: locked.isDeleted,
          updatedAt: locked.updatedAt,
        ),
        history,
        images,
        formatVersion: envelope.version,
        googleRecovery: envelope.googleRecovery,
        showLabel: envelope.label != null,
        sealedPayload: envelope.payload,
      );
      await value._folder.create(recursive: true);
      await waitForVaultForeground();
      // Recheck after the system-prompt wait. Account/note changes must not
      // publish an old decrypted result into a new workspace.
      _owner(owner);
      final live = ref
          .read(notesProvider)
          .where((n) => n.id == locked.id)
          .firstOrNull;
      if (live == null ||
          live.isPurged ||
          live.sealed?.payload != envelope.payload) {
        throw StateError('This note changed. Reopen and try again.');
      }
      sessions['$owner/${note.id}'] = value;
      await _rememberCardTags(owner, live, note.labels);
      notifyListeners();
      return value;
    } catch (_) {
      if (value != null) {
        value.open = false;
        final id = '$owner/${locked.id}';
        if (identical(sessions[id], value)) sessions.remove(id);
        try {
          if (await value._folder.exists()) {
            await value._folder.delete(recursive: true);
          }
        } catch (_) {
          /* Startup also cleans abandoned private folders. */
        }
      }
      await crypto.close(key.handle);
      if (sessions.isEmpty) {
        await crypto.screen(false);
      }
      rethrow;
    }
  }

  Future<VaultSession> protect(
    Note note,
    String password, {
    VaultKey? preparedKey,
    bool googleRecovery = false,
    MasterGrant? authorization,
    bool showLabel = false,
  }) async {
    final controller = ref.read(notesProvider.notifier),
        owner = ref.read(notesProvider.notifier).owner;
    final revisions = {
      for (final r in controller.history.versions(note.id)) r.id: r,
    };
    final remote = ref.read(vaultHistoryProvider)();
    if (owner != 'guest') {
      if (remote is! VaultRemote) {
        throw StateError('Connect to Google sync before locking this note.');
      }
      for (final r in await vaultStep(
        VaultStage.history,
        () => remote.historyForLock(note.id),
      )) {
        revisions[r.id] = r;
      }
    }
    final history = revisions.values.toList()
      ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    _owner(owner);
    if (history.length > 1000) {
      throw StateError(
        'This history is too large to encrypt. Nothing was removed.',
      );
    }
    authorization?.check();
    if (authorization != null) await waitForVaultForeground();
    final key = preparedKey ?? await crypto.derive(password);
    final value = VaultSession(
      this,
      owner,
      key.handle,
      key.salt,
      note,
      history,
      {},
      formatVersion: preparedKey == null ? 1 : 2,
      googleRecovery: googleRecovery,
      showLabel: showLabel,
    );
    try {
      _screenReset?.cancel();
      await crypto.screen(true);
      await value._folder.create(recursive: true);
      _owner(owner);
      authorization?.check();
      sessions['$owner/${note.id}'] = value;
      await value.save(note);
      try {
        await value._removeLegacyFiles();
      } catch (_) {
        /* Legacy caches are retried on the next successful save. */
      }
      notifyListeners();
      return value;
    } catch (_) {
      if (ref.read(notesProvider).any((n) => n.id == note.id && n.isLocked)) {
        notifyListeners();
        throw VaultProtectionException(value);
      }
      final sessionKey = '$owner/${note.id}';
      if (identical(sessions[sessionKey], value)) sessions.remove(sessionKey);
      await crypto.close(key.handle);
      if (sessions.isEmpty) {
        await crypto.screen(false);
      }
      rethrow;
    }
  }

  Future<VaultAccessStatus> access(Note note) => crypto.status(
    ref.read(notesProvider.notifier).owner,
    note.id,
    base64Decode(note.sealed!.salt),
  );
  Future<VaultSession> unlockPin(Note note, String pin) async {
    final owner = ref.read(notesProvider.notifier).owner;
    final key = await crypto.unlockPin(
      owner,
      note.id,
      base64Decode(note.sealed!.salt),
      pin,
    );
    return _open(note, owner, key);
  }

  Future<VaultSession> unlockBiometric(Note note) async {
    final owner = ref.read(notesProvider.notifier).owner;
    final key = await crypto.unlockBiometric(
      owner,
      note.id,
      base64Decode(note.sealed!.salt),
    );
    return _open(note, owner, key);
  }

  Future<VaultSession> recover(Note note) async {
    final owner = ref.read(notesProvider.notifier).owner;
    final identity = await ref.read(vaultAccountProvider).reauthenticate(owner);
    _owner(owner);
    final key = await crypto.recoverAccount(
      owner,
      note.id,
      base64Decode(note.sealed!.salt),
      identity.project,
      identity.token,
    );
    return _open(note, owner, key);
  }

  Future<VaultSession> protectWithPin(
    Note note,
    String pin,
    bool biometric,
  ) async {
    final owner = ref.read(notesProvider.notifier).owner;
    final remote = ref.read(vaultHistoryProvider)();
    if (remote == null) {
      throw const VaultSetupFailure(VaultStage.connection, 'offline');
    }
    // A failed server/history preflight must not launch Google or create keys.
    await vaultStep(
      VaultStage.connection,
      () => remote.checkLockConnection(note.id),
    );
    _owner(owner);
    final identity = await vaultStep(
      VaultStage.google,
      () => ref
          .read(vaultAccountProvider)
          .reauthenticate(owner, forceVerification: false),
    );
    _owner(owner);
    final key = await vaultStep(VaultStage.device, crypto.create);
    try {
      await vaultStep(
        VaultStage.recovery,
        () => crypto.backupAccount(
          key.handle,
          owner,
          note.id,
          key.salt,
          identity.project,
          identity.token,
        ),
      );
      _owner(owner);
      await vaultStep(
        VaultStage.device,
        () => crypto.configure(
          key.handle,
          owner,
          note.id,
          key.salt,
          pin,
          biometric,
        ),
      );
      _owner(owner);
      return await protect(note, '', preparedKey: key, googleRecovery: true);
    } on VaultProtectionException {
      rethrow;
    } catch (error) {
      await crypto.close(key.handle);
      await crypto.forgetAccess(owner, note.id, key.salt);
      throw VaultSetupFailure.from(VaultStage.encryption, error);
    }
  }

  Future<void> configureAccess(
    VaultSession session,
    String pin,
    bool biometric,
  ) => session.external(() async {
    session._valid();
    await session.flush();
    // Changing this device's PIN/fingerprint does not change a verified recovery
    // key. Keep that action offline and avoid an unnecessary Google prompt.
    if (!session.googleRecovery) {
      final identity = await vaultStep(
        VaultStage.google,
        () => ref
            .read(vaultAccountProvider)
            .reauthenticate(session.owner, forceVerification: false),
      );
      session._valid();
      await vaultStep(
        VaultStage.recovery,
        () => crypto.backupAccount(
          session.handle,
          session.owner,
          session.current.id,
          session.salt,
          identity.project,
          identity.token,
        ),
      );
    }
    session._valid();
    await vaultStep(
      VaultStage.device,
      () => crypto.configure(
        session.handle,
        session.owner,
        session.current.id,
        session.salt,
        pin,
        biometric,
      ),
    );
    session._valid();
    session.googleRecovery = true;
    await session.save(session.current);
  });
  Future<void> resetDeviceAccess(
    VaultSession session,
    String pin,
    bool biometric,
  ) => session.external(() async {
    session._valid();
    await crypto.configure(
      session.handle,
      session.owner,
      session.current.id,
      session.salt,
      pin,
      biometric,
    );
    session._valid();
  });

  void _owner(String owner) {
    if (ref.read(notesProvider.notifier).owner != owner) {
      throw StateError('Account changed.');
    }
  }

  Future<Uint8List> attachment(
    String owner,
    String noteId,
    NoteImage image,
  ) async {
    _owner(owner);
    final files = ref.read(localStoreProvider).images;
    var file = await files.existing(owner, image);
    if (file == null) {
      final remote = ref.read(accountProvider.notifier).engine?.remote;
      final bytes = remote is ImageRemote
          ? await (remote as ImageRemote).downloadImage(noteId, image)
          : null;
      _owner(owner);
      if (bytes == null) {
        throw StateError('Open this note online to download its images.');
      }
      file = await files.write(owner, image, bytes);
    }
    final bytes = await file.readAsBytes();
    if (bytes.length != image.byteLength ||
        sha256.convert(bytes).toString() != image.id) {
      throw const FormatException('Image is incomplete or damaged.');
    }
    return bytes;
  }

  Future<void> close(VaultSession session) =>
      session._closing ??= _closeSession(session)
          .whenComplete(() => session._closing = null);
  Future<void> _closeSession(VaultSession session) async {
    if (!session.open) return;
    session.accepting = false;
    // Do not dispose an encryption key or private image until queued saves finish.
    try {
      await session.flush();
    } catch (_) {
      if (ref.read(notesProvider.notifier).owner == session.owner) {
        session.accepting = true;
        rethrow;
      }
    }
    session.open = false;
    final sessionKey = '${session.owner}/${session.current.id}';
    if (identical(sessions[sessionKey], session)) sessions.remove(sessionKey);
    ref.read(blockClipboardProvider.notifier).clear();
    notifyListeners();
    await crypto.close(session.handle);
    if (await session._folder.exists()) {
      await session._folder.delete(recursive: true);
    }
    _scheduleScreenReset();
  }

  void _scheduleScreenReset() {
    _screenReset?.cancel();
    _screenReset = Timer(const Duration(milliseconds: 350), () async {
      if (sessions.isEmpty) {
        try {
          await crypto.screen(false);
        } catch (_) {}
      }
    });
  }

  Future<void> authenticate(VaultSession session, String password) async {
    _owner(session.owner);
    final note = ref
        .read(notesProvider)
        .firstWhere((n) => n.id == session.current.id);
    final envelope = note.sealed!;
    final master = await masterStatus();
    if (master.pin && RegExp(r'^[0-9]{4}$').hasMatch(password)) {
      final grant = await masterPin(password);
      try {
        final key = await crypto.openMasterNote(
          grant.handle,
          session.owner,
          note.id,
          base64Decode(envelope.salt),
        );
        await _verifyKey(session.owner, note, key);
      } finally {
        await grant.close();
      }
      return;
    }
    final key = RegExp(r'^[0-9]{4}$').hasMatch(password)
        ? await crypto.unlockPin(
            session.owner,
            note.id,
            base64Decode(envelope.salt),
            password,
          )
        : await crypto.derive(password, salt: base64Decode(envelope.salt));
    await _verifyKey(session.owner, note, key);
  }

  Future<void> authenticateWithGoogle(VaultSession session) => session.external(
    () async {
      session._valid();
      if (!session.googleRecovery) throw StateError('Recovery is not enabled.');
      final note = ref
          .read(notesProvider)
          .firstWhere((n) => n.id == session.current.id);
      final identity = await ref
          .read(vaultAccountProvider)
          .reauthenticate(session.owner);
      session._valid();
      final key = await crypto.recoverAccount(
        session.owner,
        note.id,
        session.salt,
        identity.project,
        identity.token,
      );
      await _verifyKey(session.owner, note, key);
    },
  );

  Future<void> _verifyKey(String owner, Note note, VaultKey key) async {
    try {
      await crypto.crypt(
        key.handle,
        'nexa:v1:${note.id}:body',
        base64Decode(note.sealed!.payload),
        decrypt: true,
        body: true,
      );
      _owner(owner);
    } finally {
      await crypto.close(key.handle);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final grant in _masterGrants.toList()) {
      unawaited(grant.close());
    }
    _screenReset?.cancel();
    for (final value in sessions.values) {
      value.open = false;
      unawaited(crypto.close(value.handle).catchError((Object _) {}));
      unawaited(
        value._folder
            .exists()
            .then((exists) async {
              if (exists) await value._folder.delete(recursive: true);
            })
            .catchError((Object _) {}),
      );
    }
    sessions.clear();
    super.dispose();
  }

  Future<void> closeAll() async {
    for (final value in sessions.values.toList()) {
      if (value.externalActions > 0 &&
          value.owner == ref.read(notesProvider.notifier).owner) {
        continue;
      }
      await close(value);
    }
  }
}

class VaultSession {
  final VaultManager manager;
  final String owner, handle;
  final Uint8List salt;
  Note current;
  List<NoteRevision> history;
  final Map<String, NoteImage> encryptedImages;
  final int formatVersion;
  bool googleRecovery;
  bool showLabel;
  String? sealedPayload;
  bool open = true, accepting = true;
  int externalActions = 0;
  int _checkpoint;
  Note? _pending;
  Future<void>? _saving, _closing;
  final Map<String, Future<File>> _images = {};
  final Map<String, List<NoteImage>> _versionImages = {};
  late final int historyLimit;
  final String _token = uuid.v4();
  late final String _root;
  VaultSession(
    this.manager,
    this.owner,
    this.handle,
    this.salt,
    this.current,
    this.history,
    this.encryptedImages, {
    this.formatVersion = 1,
    this.googleRecovery = false,
    this.showLabel = false,
    this.sealedPayload,
  }) : _checkpoint = clock.now().millisecondsSinceEpoch {
    _root = manager.ref.read(localStoreProvider).directory.path;
    historyLimit = history.length > 30 ? history.length : 30;
  }
  Directory get _folder => Directory('$_root/vault-temporary/$_token');
  ImageFiles get files => ImageFiles(_folder);
  Future<T> external<T>(Future<T> Function() action) async {
    externalActions++;
    try {
      return await action();
    } finally {
      externalActions--;
    }
  }

  void _valid() {
    manager._owner(owner);
    if (!open) throw StateError('Note is locked.');
  }

  Future<File> image(NoteImage plain) => _images
      .putIfAbsent(plain.id, () async {
        _valid();
        final existing = await files.existing('open', plain);
        _valid();
        if (existing != null) return existing;
        final encrypted = encryptedImages[plain.id];
        final bytes = encrypted == null
            ? await manager.attachment(owner, current.id, plain)
            : await manager.crypto.crypt(
                handle,
                'nexa:v1:${current.id}:image:${plain.id}',
                await manager.attachment(owner, current.id, encrypted),
                decrypt: true,
              );
        _valid();
        return _writePrivate(plain, bytes);
      })
      .catchError((Object e) {
        _images.remove(plain.id);
        throw e;
      });
  Future<File> importImage(NoteImage image, Uint8List bytes) async {
    _valid();
    final file = await _writePrivate(image, bytes);
    _images[image.id] = Future.value(file);
    return file;
  }

  Future<File> _writePrivate(NoteImage image, Uint8List bytes) async {
    final file = await files.write('open', image, bytes);
    try {
      // A picker/download may finish after background locking or account change.
      _valid();
      return file;
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }

  Future<void> save(Note draft) {
    _valid();
    if (!accepting) return Future.error(StateError('Note is closing.'));
    _pending = draft;
    return _saving ??= _drain().whenComplete(() => _saving = null);
  }

  /// Publish only a card name after interactive authentication. Existing body
  /// ciphertext/history is unchanged; no image or body re-encryption is needed.
  Future<void> revealCardName() async {
    _valid();
    showLabel = true;
    final notes = manager.ref.read(notesProvider.notifier);
    final live = notes.notes.where((n) => n.id == current.id).firstOrNull;
    if (live == null ||
        live.isPurged ||
        !live.isLocked ||
        live.sealed!.salt != base64Encode(salt) ||
        live.sealed!.payload != sealedPayload) {
      return;
    }
    final name = current.title.trim().isEmpty
        ? null
        : SealedNote.cardLabel(current.title);
    if (live.sealed!.label == name) return;
    await notes.put(live.copyWith(sealed: live.sealed!.withLabel(name)));
    _valid();
    final saved = notes.notes.where((n) => n.id == current.id).first;
    current = current.copyWith(updatedAt: saved.updatedAt);
  }

  Future<void> _drain() async {
    while (_pending != null) {
      final draft = _pending!;
      _pending = null;
      try {
        await _write(draft);
      } catch (_) {
        _pending ??= draft;
        rethrow;
      }
    }
  }

  NoteRevision checkpoint(Note note) => NoteRevision.capture(
    note,
    clock.now().millisecondsSinceEpoch,
    RevisionReason.beforeRestore,
  );
  Future<void> flush() async {
    if (_saving == null && _pending != null) {
      _saving = _drain().whenComplete(() => _saving = null);
    }
    await _saving;
  }

  Future<void> _write(Note draft) async {
    _valid();
    final now = clock.now().millisecondsSinceEpoch;
    final versions = [...history];
    final checkpointed =
        now - _checkpoint >= 120000 &&
        contentFingerprint(current) != contentFingerprint(draft);
    if (checkpointed) {
      versions.insert(
        0,
        NoteRevision.capture(current, now, RevisionReason.automatic),
      );
    }
    final kept = versions.take(historyLimit).toList();
    final allImages = <String, NoteImage>{
      for (final i in draft.images) i.id: i,
    };
    for (final version in kept) {
      for (final i in _versionImages.putIfAbsent(
        version.id,
        () => version.applyTo(Note(id: draft.id)).images.toList(),
      )) {
        allImages[i.id] = i;
      }
    }
    for (final plain in allImages.values) {
      if (encryptedImages.containsKey(plain.id)) continue;
      final bytes = await (await image(plain)).readAsBytes();
      final cipher = await manager.crypto.crypt(
        handle,
        'nexa:v1:${draft.id}:image:${plain.id}',
        bytes,
      );
      final encrypted = NoteImage(
        id: sha256.convert(cipher).toString(),
        width: 1,
        height: 1,
        byteLength: cipher.length,
        encrypted: true,
      );
      await manager.ref
          .read(localStoreProvider)
          .images
          .write(owner, encrypted, cipher);
      encryptedImages[plain.id] = encrypted;
    }
    final used = {for (final id in allImages.keys) id: encryptedImages[id]!};
    final json = await compute(_encodeBody, <String, dynamic>{
      'version': 1,
      'note': draft.toJson(),
      'history': kept.map((r) => r.toJson()).toList(),
      'images': used.map((id, image) => MapEntry(id, image.toJson())),
    });
    final payload = await manager.crypto.crypt(
      handle,
      'nexa:v1:${draft.id}:body',
      json,
      body: true,
    );
    if (payload.length > SealedNote.maxPayloadBytes) {
      throw StateError(
        'This note and history are too large to encrypt. Nothing was removed.',
      );
    }
    _valid();
    if (used.length > 200) {
      throw StateError(
        'This encrypted note has too many images. Nothing was removed.',
      );
    }
    final locked = draft.copyWith(
      title: '',
      blocks: [],
      labels: [],
      sealed: SealedNote(
        version: formatVersion,
        googleRecovery: googleRecovery,
        salt: base64Encode(salt),
        payload: base64Encode(payload),
        images: used.values.toList(),
        label: showLabel && draft.title.trim().isNotEmpty
            ? SealedNote.cardLabel(draft.title)
            : null,
      ),
    );
    final controller = manager.ref.read(notesProvider.notifier);
    await controller.put(locked);
    await controller.reconcileReminders?.call(owner, current, draft);
    await manager._rememberCardTags(owner, locked, draft.labels);
    sealedPayload = locked.sealed!.payload;
    current = draft;
    history = kept;
    if (checkpointed) _checkpoint = now;
    try {
      await _removeLegacyFiles();
    } catch (_) {}
  }

  Future<void> _removeLegacyFiles() async {
    final controller = manager.ref.read(notesProvider.notifier);
    final shared = <String>{
      for (final note in controller.notes.where((n) => !n.isLocked))
        for (final i in note.images) i.id,
    };
    for (final list in controller.history.entries.values) {
      for (final version in list) {
        for (final i in version.applyTo(Note(id: version.noteId)).images) {
          shared.add(i.id);
        }
      }
    }
    for (final id in encryptedImages.keys) {
      if (shared.contains(id)) continue;
      final file = File(
        '${manager.ref.read(localStoreProvider).directory.path}/images_${Uri.encodeComponent(owner)}/$id.jpg',
      );
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> removeLock() async {
    _valid();
    await flush();
    final images = <String, NoteImage>{for (final i in current.images) i.id: i};
    for (final r in history) {
      for (final i in r.applyTo(Note(id: current.id)).images) {
        images[i.id] = i;
      }
    }
    for (final plain in images.values) {
      await manager.ref
          .read(localStoreProvider)
          .images
          .write(owner, plain, await (await image(plain)).readAsBytes());
    }
    _valid();
    final controller = manager.ref.read(notesProvider.notifier);
    for (final r in history) {
      controller.history.merge(current.id, [r]);
    }
    controller.history.pending.addAll(
      history.map((r) => '${r.noteId}/${r.id}'),
    );
    controller.history.changed();
    await controller.put(
      current.copyWith(
        removeLock: true,
        unlockProof: base64Encode(salt),
        blocks: current.blocks.isEmpty
            ? [NoteBlock(id: 'unlock-receipt')]
            : current.blocks,
      ),
    );
    try {
      await manager.crypto.forgetMasterNote(owner, current.id, salt);
      await manager.crypto.forgetAccess(owner, current.id, salt);
    } catch (_) {}
  }
}

Uint8List _encodeBody(Map<String, dynamic> content) =>
    Uint8List.fromList(utf8.encode(jsonEncode(content)));

class MasterLegacyRequired implements Exception {
  const MasterLegacyRequired();
}

/// A short-lived native capability, owned by a single dialog or bulk action.
/// It is never cached as an app-wide unlocked state or written to Dart storage.
class MasterGrant {
  final VaultManager manager;
  final String owner, handle;
  bool open = true;
  int externalActions = 0;
  RecoveryIdentity? identity;
  MasterGrant._(this.manager, this.owner, this.handle);
  void check() {
    manager._owner(owner);
    if (!open) throw const VaultUnlockInterrupted();
  }

  Future<T> external<T>(Future<T> Function() action) async {
    check();
    externalActions++;
    try {
      return await action();
    } finally {
      externalActions--;
    }
  }

  Future<void> close() async {
    if (!open) return;
    open = false;
    identity = null;
    manager._masterGrants.remove(this);
    await manager.crypto.close(handle);
  }
}
