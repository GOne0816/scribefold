import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/visuals.dart';
import '../application/vault_account.dart';
import '../application/vault_crypto.dart';
import '../application/vault_manager.dart';
import '../application/vault_foreground.dart';
import 'access_dialog.dart';

Future<MasterGrant?> requestMasterAccess(
  BuildContext context,
  VaultManager manager, {
  bool? setBiometric,
  VaultSession? session,
}) => showDialog<MasterGrant>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _MasterDialog(
    manager: manager,
    setBiometric: setBiometric,
    session: session,
  ),
);

class VaultVerificationDialog extends StatelessWidget {
  const VaultVerificationDialog({super.key});

  @override
  Widget build(BuildContext context) => const PopScope(
    canPop: false,
    child: AlertDialog(
      title: Text('Waiting for verification…'),
      content: SizedBox(
        height: 40,
        child: Center(child: CircularProgressIndicator()),
      ),
    ),
  );
}

class _MasterDialog extends StatefulWidget {
  final VaultManager manager;
  final bool? setBiometric;
  final VaultSession? session;
  const _MasterDialog({required this.manager, this.setBiometric, this.session});
  @override
  State<_MasterDialog> createState() => _MasterDialogState();
}

class _MasterDialogState extends State<_MasterDialog> {
  late final String owner;
  bool get sameOwner => widget.manager.owner == owner;
  final pin = TextEditingController();
  final form = GlobalKey<FormState>();
  VaultAccessStatus? status;
  bool busy = false, pinMode = false, biometricPending = false;
  String? error;
  @override
  void initState() {
    super.initState();
    owner = widget.manager.owner;
    _load();
  }

  Future<T> _system<T>(Future<T> Function() action) {
    final session = widget.session;
    return session == null ? action() : session.external(action);
  }

  Future<void> _load() async {
    try {
      final value = await widget.manager.masterStatus();
      if (!mounted) return;
      if (!sameOwner) {
        Navigator.pop(context);
        return;
      }
      setState(() {
        status = value;
        pinMode = widget.setBiometric != null || !value.biometric;
      });
      if (!value.pin) {
        await _setup();
      } else if (!pinMode) {
        // Only once per opening; cancellation always exposes PIN, never loops.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !pinMode) _unlock(fingerprint: true);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = 'Sign in with Google in Settings to use the master lock.',
        );
      }
    }
  }

  Future<void> _setup({RecoveryIdentity? recovery}) async {
    final options = await noteAccessOptions(
      context,
      status: status!,
      creating: true,
      master: true,
    );
    if (!mounted) return;
    if (!sameOwner) {
      Navigator.pop(context);
      return;
    }
    if (options == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    MasterGrant? grant;
    try {
      grant = await _system(
        () => widget.manager.createMaster(
          options.pin,
          options.biometric,
          recovery: recovery,
        ),
      );
      if (mounted) {
        Navigator.pop(context, grant);
        grant = null;
      }
    } catch (_) {
      VaultAccessStatus? saved;
      try {
        saved = await widget.manager.masterStatus();
      } catch (_) {
        /* Keep retry available. */
      }
      if (mounted) {
        setState(() {
          status = saved ?? status;
          pinMode = true;
          error = 'Setup did not finish. Try your PIN or retry setup. Existing encrypted notes are preserved.';
        });
      }
    } finally {
      await grant?.close();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _unlock({bool fingerprint = false}) async {
    if (busy || status == null) return;
    if (!sameOwner) {
      Navigator.pop(context);
      return;
    }
    if (!fingerprint && !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      biometricPending = fingerprint;
      error = null;
    });
    MasterGrant? grant;
    try {
      final authorized = await _system<MasterGrant>(
        () => fingerprint
            ? widget.manager.masterBiometric()
            : widget.manager.masterPin(pin.text),
      );
      grant = authorized;
      if (widget.setBiometric != null) {
        await _system(
          () => widget.manager.changeMaster(
            authorized,
            pin.text,
            widget.setBiometric!,
          ),
        );
      }
      if (mounted) {
        Navigator.pop(context, grant);
        grant = null;
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          pinMode = true;
          error = e is PlatformException && e.code == 'cancelled'
              ? null
              : e is VaultUnlockInterrupted
              ? e.message
              : fingerprint
              ? 'Use your master PIN, or retry fingerprint.'
              : 'Could not verify master PIN. Check the PIN, wait if needed, or recover with Google.';
        });
      }
    } finally {
      await grant?.close();
      if (mounted) {
        setState(() {
          busy = false;
          biometricPending = false;
        });
      }
    }
  }

  Future<void> _recover() async {
    if (busy) return;
    if (!sameOwner) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final identity = await _system(widget.manager.verifyMasterRecovery);
      if (!mounted) return;
      setState(() => busy = false);
      await _setup(recovery: identity);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Google verification did not finish. Retry online with the same account. Your notes were not changed.';
        });
      }
    }
  }

  @override
  void dispose() {
    pin.clear();
    pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (biometricPending ||
        (status == null && error == null) ||
        (status?.pin == true && !pinMode)) {
      return const VaultVerificationDialog();
    }
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        icon: Icon(
          pinMode ? Icons.pin_outlined : Icons.fingerprint_rounded,
          size: 32,
        ),
        title: Text(
          widget.setBiometric == null
              ? 'Unlock notes'
              : widget.setBiometric!
              ? 'Enable fingerprint'
              : 'Turn off fingerprint',
        ),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (status?.pin == true && pinMode)
                Form(
                  key: form,
                  child: TextFormField(
                    key: const ValueKey('master-pin-input'),
                    controller: pin,
                    autofocus: !busy,
                    enabled: !busy,
                    obscureText: true,
                    obscuringCharacter: '●',
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    decoration: const InputDecoration(labelText: 'Master PIN'),
                    validator: (v) => RegExp(r'^[0-9]{4}$').hasMatch(v ?? '')
                        ? null
                        : 'Enter your 4-digit master PIN',
                    onFieldSubmitted: (_) => _unlock(),
                  ),
                ),
              if (busy)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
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
              if (!busy && status?.pin == false)
                TextButton(
                  onPressed: _setup,
                  child: const Text('Retry master lock setup'),
                ),
              if (status?.pin == true && widget.setBiometric == null)
                TextButton(
                  onPressed: busy ? null : _recover,
                  child: const Text('Forgot PIN? Recover with Google'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (status?.pin == true && pinMode)
            FilledButton(
              onPressed: busy ? null : () => _unlock(),
              child: const Text('Unlock'),
            ),
          if (status?.biometric == true && widget.setBiometric == null)
            IconButton(
              tooltip: 'Use fingerprint',
              onPressed: busy ? null : () => _unlock(fingerprint: true),
              icon: const Icon(Icons.fingerprint_rounded),
            ),
        ],
      ),
    );
  }
}

Future<void> showMasterLockSettings(
  BuildContext context,
  VaultManager manager, {
  VaultSession? session,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => MasterLockSettings(manager: manager, session: session),
  ),
);

class MasterLockSettings extends StatefulWidget {
  final VaultManager manager;
  final VaultSession? session;
  const MasterLockSettings({super.key, required this.manager, this.session});
  @override
  State<MasterLockSettings> createState() => _MasterLockSettingsState();
}

class _MasterLockSettingsState extends State<MasterLockSettings> {
  late final String owner;
  VaultAccessStatus? status;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    owner = widget.manager.owner;
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final value = await widget.manager.masterStatus();
      if (mounted) setState(() => status = value);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Sign in with Google to enable the master lock and recovery.',
        );
      }
    }
  }

  Future<void> _change({bool? biometric}) async {
    if (busy) return;
    if (widget.manager.owner != owner) {
      setState(
        () => error = 'Account changed. Close this page and reopen Settings.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    Future<void> action() async {
      MasterGrant? grant;
      try {
        final creating = status?.pin != true;
        grant = await requestMasterAccess(
          context,
          widget.manager,
          setBiometric: biometric,
          session: widget.session,
        );
        if (grant == null || !mounted) return;
        if (!creating && biometric == null) {
          final options = await noteAccessOptions(
            context,
            status: status!,
            master: true,
          );
          if (options == null) return;
          final authorized = grant;
          Future<void> change() => widget.manager.changeMaster(
            authorized,
            options.pin,
            options.biometric,
          );
          final session = widget.session;
          if (session == null) {
            await change();
          } else {
            await session.external(change);
          }
        }
        final session = widget.session;
        if (session != null && session.open) {
          await widget.manager.adoptMaster(session, grant);
        }
      } finally {
        await grant?.close();
      }
    }

    try {
      await action();
      await _refresh();
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not change master lock. Existing notes and recovery remain available. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Master PIN & fingerprint')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            Text(
              'One lock.\nAll your private notes.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            const Text(
              'Use the same master PIN for every locked note on this phone. Fingerprint is asked first; PIN is always available.',
            ),
            const SizedBox(height: 32),
            const NexaSectionLabel('Master PIN'),
            const SizedBox(height: 12),
            NexaPanel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.pin_outlined),
                title: Text(
                  status?.pin == true
                      ? 'Change master PIN'
                      : 'Set up master PIN',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: busy || status == null ? null : () => _change(),
              ),
            ),
            const SizedBox(height: 28),
            const NexaSectionLabel('Biometrics'),
            const SizedBox(height: 12),
            NexaPanel(
              padding: EdgeInsets.zero,
              child: SwitchListTile.adaptive(
                key: const ValueKey('master-fingerprint-toggle'),
                secondary: const Icon(Icons.fingerprint_rounded),
                title: const Text('Fingerprints'),
                subtitle: const Text(
                  'Open locked notes with your enrolled fingerprint',
                ),
                value: status?.biometric ?? false,
                onChanged:
                    busy ||
                        status == null ||
                        (!status!.available && !status!.biometric)
                    ? null
                    : (value) => _change(biometric: value),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Forgot your PIN? Choose Recover with Google on the unlock screen. After reinstalling or resetting the lock, verify Google once to reconnect existing notes. Older password-only notes need their original password once.',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
