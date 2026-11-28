import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../application/vault_crypto.dart';

class AccessOptions {
  final String pin;
  final bool biometric;
  const AccessOptions(this.pin, this.biometric);
}

Future<AccessOptions?> noteAccessOptions(
  BuildContext context, {
  required VaultAccessStatus status,
  bool creating = false,
  bool master = false,
}) => showDialog<AccessOptions>(
  context: context,
  builder: (_) =>
      _AccessDialog(status: status, creating: creating, master: master),
);

class _AccessDialog extends StatefulWidget {
  final VaultAccessStatus status;
  final bool creating, master;
  const _AccessDialog({
    required this.status,
    required this.creating,
    required this.master,
  });
  @override
  State<_AccessDialog> createState() => _AccessDialogState();
}

class _AccessDialogState extends State<_AccessDialog> {
  final pin = TextEditingController(), confirm = TextEditingController();
  final form = GlobalKey<FormState>();
  late bool biometric = widget.status.biometric || widget.status.available;
  @override
  void dispose() {
    pin.clear();
    confirm.clear();
    pin.dispose();
    confirm.dispose();
    super.dispose();
  }

  void submit() {
    if (form.currentState!.validate()) {
      Navigator.pop(context, AccessOptions(pin.text, biometric));
    }
  }

  Widget field(TextEditingController controller, bool confirmation) =>
      TextFormField(
        key: ValueKey(confirmation ? 'confirm-note-pin' : 'new-note-pin'),
        controller: controller,
        autofocus: !confirmation,
        obscureText: true,
        obscuringCharacter: '●',
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.number,
        textInputAction: confirmation
            ? TextInputAction.done
            : TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        autovalidateMode: AutovalidateMode.onUserInteraction,
        style: const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 24,
          letterSpacing: 10,
        ),
        decoration: InputDecoration(
          labelText: confirmation ? 'Confirm PIN' : '4-digit PIN',
        ),
        validator: (value) => !RegExp(r'^[0-9]{4}$').hasMatch(value ?? '')
            ? 'Enter exactly 4 digits'
            : confirmation && value != pin.text
            ? 'PINs do not match'
            : null,
        onFieldSubmitted: (_) {
          if (confirmation) submit();
        },
      );
  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.lock_outline_rounded),
    title: Text(
      widget.master
          ? (widget.creating ? 'Create master PIN' : 'Change master PIN')
          : widget.creating
          ? 'Lock & protect note'
          : 'PIN & fingerprint',
    ),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.master
                    ? 'One PIN for all locked notes on this phone. Google recovery keeps your existing notes accessible if you forget it.'
                    : 'Choose a PIN for this phone. Google recovery lets you reset it after forgetting it or changing phones.',
              ),
              const SizedBox(height: 18),
              field(pin, false),
              const SizedBox(height: 12),
              field(confirm, true),
              const SizedBox(height: 16),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: biometric,
                onChanged: widget.status.available || widget.status.biometric
                    ? (value) => setState(() => biometric = value)
                    : null,
                secondary: const Icon(Icons.fingerprint_rounded),
                title: const Text('Fingerprint unlock'),
                subtitle: Text(
                  widget.status.available
                      ? 'Use an enrolled strong biometric'
                      : widget.status.biometric
                      ? 'Temporarily unavailable. Use PIN and try again.'
                      : 'Add a fingerprint in Android Settings to enable this.',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Internet is needed to verify your recovery backup. Google may ask you to confirm your account. Your PIN and fingerprint stay on this phone.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: submit,
        child: Text(
          widget.master
              ? (widget.creating ? 'Create master lock' : 'Save master PIN')
              : widget.creating
              ? 'Enable lock'
              : 'Save unlock',
        ),
      ),
    ],
  );
}
