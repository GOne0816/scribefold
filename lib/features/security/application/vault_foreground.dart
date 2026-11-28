import 'dart:async';

import 'package:flutter/widgets.dart';

class VaultUnlockInterrupted implements Exception {
  const VaultUnlockInterrupted();
  String get message =>
      'Unlock interrupted. Keep Scribefold open and try again.';
}

/// A biometric result can arrive while its system prompt still owns focus.
/// Publish no private session until resume; actually leaving the app cancels it.
Future<void> waitForVaultForeground({
  Duration timeout = const Duration(seconds: 10),
}) async {
  final binding = WidgetsBinding.instance;
  final state = binding.lifecycleState;
  if (state == null || state == AppLifecycleState.resumed) return;
  if (state != AppLifecycleState.inactive) {
    throw const VaultUnlockInterrupted();
  }
  final observer = _ForegroundWaiter();
  binding.addObserver(observer);
  try {
    await observer.result.future.timeout(timeout);
    if (binding.lifecycleState != AppLifecycleState.resumed) {
      throw const VaultUnlockInterrupted();
    }
  } on TimeoutException {
    throw const VaultUnlockInterrupted();
  } finally {
    binding.removeObserver(observer);
  }
}

class _ForegroundWaiter with WidgetsBindingObserver {
  final result = Completer<void>();
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (result.isCompleted || state == AppLifecycleState.inactive) return;
    if (state == AppLifecycleState.resumed) {
      result.complete();
    } else {
      result.completeError(const VaultUnlockInterrupted());
    }
  }
}
