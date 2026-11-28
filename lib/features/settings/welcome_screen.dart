import '../../app/scribefold_mark.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'account_controller.dart';
import 'preferences.dart';

class WelcomeScreen extends ConsumerWidget {
  final VoidCallback onContinue;
  const WelcomeScreen({super.key, required this.onContinue});
  Future<void> _finish(WidgetRef ref) async {
    await ref.read(preferencesProvider).setBool('welcomed', true);
    onContinue();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider),
        scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ScribefoldMark(),
                  const SizedBox(height: 30),
                  const Text(
                    'Scribefold',
                    style: TextStyle(
                      fontSize: 40,
                      height: 1.08,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Notes & Journal',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: account.busy || !account.configured
                          ? null
                          : () async {
                              await ref.read(accountProvider.notifier).signIn();
                              if (!context.mounted) return;
                              if (ref.read(accountProvider).user != null) {
                                await _finish(ref);
                              }
                            },
                      icon: account.busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_sync_outlined, size: 20),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 15),
                        child: Text('Continue with Google'),
                      ),
                    ),
                  ),
                  if (account.message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        account.message!,
                        style: TextStyle(fontSize: 12, color: scheme.error),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton(
                      onPressed: account.busy ? null : () => _finish(ref),
                      child: const Text('Start on this device'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    account.configured
                        ? 'Sign in to restore your notes on Android. Local-only notes stay on this device until you sign in.'
                        : 'Google backup is unavailable in this build. You can still use notes and journal entries on this device.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
