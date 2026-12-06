import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notes/domain/note.dart';
import '../../notes/application/notes_controller.dart';
import '../application/vault_manager.dart';
import '../application/vault_crypto.dart';
import '../application/vault_foreground.dart';
import 'access_dialog.dart';
import 'master_lock.dart';

Future<VaultSession?> unlockNote(
  BuildContext context,
  WidgetRef ref,
  Note note,
) async {
  final session = await _unlockNote(context, ref, note);
  if (session == null) return null;
  try {
    await session.revealCardName();
  } catch (_) {
    // A metadata-save failure must not strand a successfully decrypted note.
    // Subsequent ordinary autosave also carries the visible name.
    if (context.mounted && session.open) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 3),
          content: Text(
            'Note opened. Its card name will update when you save.',
          ),
        ),
      );
    }
  }
  if (!context.mounted ||
      !session.open ||
      ref.read(notesProvider.notifier).owner != session.owner) {
    await session.manager.close(session);
    return null;
  }
  return session;
}

Future<VaultSession?> _unlockNote(
  BuildContext context,
  WidgetRef ref,
  Note note,
) async {
  final manager = ref.read(vaultManagerProvider);
  final status = await manager.masterStatus();
  if (!context.mounted) return null;
  // Password-only legacy notes retain their proven unlock route until the user
  // sets a master lock. No existing key or credential is overwritten here.
  if (!status.pin &&
      note.sealed!.version == 1 &&
      !note.sealed!.googleRecovery) {
    return showDialog<VaultSession>(
      context: context,
      builder: (_) => _UnlockDialog(note: note, manager: manager),
    );
  }
  final grant = await requestMasterAccess(context, manager);
  if (grant == null) return null;
  try {
    if (!context.mounted) return null;
    return await showDialog<VaultSession>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _MasterNoteDialog(note: note, manager: manager, grant: grant),
    );
  } finally {
    await grant.close();
  }
}

class _MasterNoteDialog extends StatefulWidget {
  final Note note;
  final VaultManager manager;
  final MasterGrant grant;
  const _MasterNoteDialog({
    required this.note,
    required this.manager,
    required this.grant,
  });
  @override
  State<_MasterNoteDialog> createState() => _MasterNoteDialogState();
}

class _MasterNoteDialogState extends State<_MasterNoteDialog> {
  bool busy = true, legacy = false;
  bool _returningSession = false;
  String? error;
  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() {
      busy = true;
      legacy = false;
      error = null;
    });
    VaultSession? session;
    try {
      session = await widget.manager.unlockWithMaster(
        widget.note,
        widget.grant,
      );
      if (mounted) {
        _returningSession = true;
        Navigator.pop(context, session);
        session = null;
      }
    } on MasterLegacyRequired {
      if (mounted) setState(() => legacy = true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = switch (e) {
            VaultUnlockInterrupted() => e.message,
            PlatformException(code: 'recovery_http_404') => 'A Google backup could not be found. Try this note’s previous PIN or password on this phone.',
            _ => 'Could not unlock this note with the master lock. Retry online with the linked Google account or use the note’s previous access.',
          },
        );
      }
    } finally {
      if (session != null) await widget.manager.close(session);
      if (mounted && !_returningSession) setState(() => busy = false);
    }
  }

  Future<void> _legacy() async {
    if (busy) return;
    VaultSession? session;
    try {
      session = await showDialog<VaultSession>(
        context: context,
        builder: (_) => _UnlockDialog(
          note: widget.note,
          manager: widget.manager,
          migrating: true,
        ),
      );
      if (session == null) return;
      if (mounted) setState(() => busy = true);
      await widget.manager.connectAfterUnlock(session, widget.grant);
      if (mounted) {
        _returningSession = true;
        Navigator.pop(context, session);
        session = null;
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not open this note. Try its previous PIN or password again.',
        );
      }
    } finally {
      if (session != null) await widget.manager.close(session);
      if (mounted && !_returningSession) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.lock_outline_rounded),
      title: Text(
        busy
            ? 'Opening note…'
            : legacy
            ? 'Connect older note'
            : error != null
            ? 'Could not open note'
            : 'Opening note…',
      ),
      content: busy
          ? const SizedBox(
              height: 48,
              child: Center(child: CircularProgressIndicator()),
            )
          : Text(
              error ?? 'Use this note’s original password or PIN to open it on this phone.',
            ),
      actions: busy
          ? []
          : [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              if (!legacy && error != null)
                TextButton(
                  onPressed: _legacy,
                  child: const Text('Use previous note access'),
                ),
              FilledButton(
                onPressed: legacy ? _legacy : _open,
                child: Text(legacy ? 'Use existing access' : 'Retry'),
              ),
            ],
    ),
  );
}

class _UnlockDialog extends StatefulWidget {
  final Note note;
  final VaultManager manager;
  final bool migrating;
  const _UnlockDialog({
    required this.note,
    required this.manager,
    this.migrating = false,
  });
  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  final secret = TextEditingController();
  final form = GlobalKey<FormState>();
  VaultAccessStatus? status;
  String? error;
  bool busy = false,
      hidden = true,
      settingPin = false,
      biometricPending = false;
  bool get legacy => widget.note.sealed!.version == 1 && status?.pin != true;
  @override
  void initState() {
    super.initState();
    widget.manager
        .access(widget.note)
        .then(
          (value) {
            if (mounted) setState(() => status = value);
          },
          onError: (Object e) {
            if (mounted) setState(() => status = const VaultAccessStatus());
          },
        );
  }

  @override
  void dispose() {
    secret.clear();
    secret.dispose();
    super.dispose();
  }

  Future<void> submit(String method) async {
    if (busy || status == null) return;
    if (method == 'secret' && !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      biometricPending = method == 'fingerprint';
      error = null;
    });
    VaultSession? opened;
    try {
      opened = switch (method) {
        'fingerprint' => await widget.manager.unlockBiometric(widget.note),
        'google' => await widget.manager.recover(widget.note),
        _ =>
          legacy
              ? await widget.manager.unlock(widget.note, secret.text)
              : await widget.manager.unlockPin(widget.note, secret.text),
      };
      if (!mounted) {
        await widget.manager.close(opened);
        return;
      }
      if (method == 'google') {
        final recovered = opened;
        final access = await widget.manager.access(widget.note);
        if (!mounted) {
          await widget.manager.close(recovered);
          return;
        }
        setState(() => settingPin = true);
        final options = await noteAccessOptions(context, status: access);
        if (options == null) {
          await widget.manager.close(recovered);
          return;
        }
        await widget.manager.resetDeviceAccess(
          recovered,
          options.pin,
          options.biometric,
        );
      }
      if (mounted && opened.open) {
        Navigator.pop(context, opened);
        opened = null;
      }
    } catch (e) {
      if (opened != null && opened.open) await widget.manager.close(opened);
      if (mounted) {
        setState(
          () => error =
              method == 'fingerprint' &&
                  e is PlatformException &&
                  e.code == 'cancelled'
              ? null
              : e is VaultUnlockInterrupted
              ? e.message
              : method == 'google'
              ? 'Recovery needs internet and the same Google account. Retry sign-in; older notes need recovery enabled after unlocking once.'
              : legacy
              ? 'Incorrect password or damaged note. Please retry.'
              : e is PlatformException
              ? e.message ?? 'Could not unlock. Use Google recovery.'
              : 'Could not unlock. Use Google recovery.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          settingPin = false;
          biometricPending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => biometricPending
      ? const VaultVerificationDialog()
      : PopScope(
          canPop: !busy,
          child: AlertDialog(
            icon: Icon(
              legacy ? Icons.lock_outline_rounded : Icons.pin_outlined,
            ),
            title: Text(
              widget.migrating ? 'Previous note access' : 'Unlock note',
            ),
            content: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (status == null)
                      const Center(child: CircularProgressIndicator())
                    else if (legacy || status!.pin)
                      Form(
                        key: form,
                        child: TextFormField(
                          key: const ValueKey('unlock-note-secret'),
                          controller: secret,
                          autofocus: true,
                          enabled: !busy,
                          obscureText: hidden,
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: legacy
                              ? TextInputType.visiblePassword
                              : TextInputType.number,
                          inputFormatters: legacy
                              ? null
                              : [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(4),
                                ],
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: legacy
                                ? 'Existing note password'
                                : widget.migrating
                                ? 'Previous note PIN'
                                : '4-digit PIN',
                            suffixIcon: IconButton(
                              tooltip: hidden
                                  ? 'Show ${legacy ? 'password' : 'PIN'}'
                                  : 'Hide ${legacy ? 'password' : 'PIN'}',
                              onPressed: busy
                                  ? null
                                  : () => setState(() => hidden = !hidden),
                              icon: Icon(
                                hidden
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (s) => s == null || s.isEmpty
                              ? 'Enter your ${legacy ? 'password' : 'PIN'}'
                              : !legacy && !RegExp(r'^[0-9]{4}$').hasMatch(s)
                              ? 'Enter exactly 4 digits'
                              : null,
                          onFieldSubmitted: (_) => submit('secret'),
                        ),
                      )
                    else
                      Text(
                        widget.migrating
                            ? 'There is no previous note PIN on this phone. Go back and retry Google recovery.'
                            : 'Use Google recovery to set up a new PIN on this phone.',
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (status?.biometric == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => submit('fingerprint'),
                          icon: const Icon(Icons.fingerprint_rounded),
                          label: const Text('Use fingerprint'),
                        ),
                      ),
                    if (widget.note.sealed!.googleRecovery && !widget.migrating)
                      TextButton.icon(
                        onPressed: busy ? null : () => submit('google'),
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Forgot PIN? Recover with Google'),
                      )
                    else if (!widget.migrating)
                      const Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: Text(
                          'Unlock once, then use Master PIN & fingerprint to enable Google recovery for this older note.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              if (legacy || status?.pin == true)
                FilledButton(
                  onPressed: busy ? null : () => submit('secret'),
                  child: busy && !settingPin
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Unlock'),
                ),
            ],
          ),
        );
}
