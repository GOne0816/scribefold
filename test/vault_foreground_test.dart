import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/security/application/vault_foreground.dart';

void main() {
  testWidgets(
    'foreground gate waits for resume and cancels on real backgrounding',
    (tester) async {
      final binding = tester.binding;
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      var completed = false;
      final resumed = waitForVaultForeground().then((_) => completed = true);
      await tester.pump();
      expect(completed, false);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await resumed;
      expect(completed, true);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      final cancelled = expectLater(
        waitForVaultForeground(),
        throwsA(isA<VaultUnlockInterrupted>()),
      );
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await cancelled;
      await expectLater(
        waitForVaultForeground(),
        throwsA(isA<VaultUnlockInterrupted>()),
      );
    },
  );

  testWidgets('foreground gate times out and removes the old waiter', (
    tester,
  ) async {
    final binding = tester.binding;
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final timeout = expectLater(
      waitForVaultForeground(timeout: const Duration(milliseconds: 200)),
      throwsA(isA<VaultUnlockInterrupted>()),
    );
    await tester.pump(const Duration(milliseconds: 201));
    await timeout;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waitForVaultForeground();
    expect(tester.takeException(), isNull);
  });
}
