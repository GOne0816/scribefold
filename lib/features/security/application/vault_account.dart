import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/account_controller.dart';

typedef RecoveryIdentity = ({String owner, String project, String token});

final vaultAccountProvider = Provider<VaultAccount>(
  (ref) => VaultAccount(ref.read(accountProvider.notifier)),
);

/// Only identity tokens cross this boundary; data keys stay native.
class VaultAccount {
  final AccountController account;
  VaultAccount(this.account);
  Future<RecoveryIdentity> reauthenticate(
    String owner, {
    bool forceVerification = true,
  }) => account.recoveryIdentity(owner, forceVerification: forceVerification);
}
