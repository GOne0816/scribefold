import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/vault_manager.dart';
import '../../notes/application/notes_controller.dart';

/// Remove private routes without invoking PopScope/save or exit animations.
/// The privacy cover stays visible until every private route is disposed.
class PrivacyRoutes extends NavigatorObserver {
  final _routes = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.add(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0) {
      if (newRoute == null) {
        _routes.removeAt(index);
      } else {
        _routes[index] = newRoute;
      }
    }
  }

  void dismissPrivate() {
    for (final route in _routes.skip(1).toList().reversed) {
      if (route.isActive) navigator?.removeRoute(route);
    }
  }
}

/// Cover private routes before Android snapshots, and relock after durable
/// encrypted saves. Explicit system image/share pickers keep their session.
class PrivacyGuard extends ConsumerStatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;
  final PrivacyRoutes? routes;
  const PrivacyGuard({
    super.key,
    required this.child,
    this.navigatorKey,
    this.routes,
  });
  @override
  ConsumerState<PrivacyGuard> createState() => _PrivacyGuardState();
}

class _PrivacyGuardState extends ConsumerState<PrivacyGuard>
    with WidgetsBindingObserver {
  String? error;
  bool closing = false, repair = false, authenticating = false;
  final password = TextEditingController();
  String? authError;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    password.clear();
    password.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final manager = ref.read(vaultManagerProvider);
    if (manager.sessions.isEmpty) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      manager.obscure(true);
    }
    if (state == AppLifecycleState.paused) unawaited(_close());
    if (state == AppLifecycleState.resumed && !closing) {
      if (manager.sessions.values.every((s) => s.externalActions > 0)) {
        manager.obscure(false);
      } else {
        manager.obscure(true);
        unawaited(_close());
      }
    }
  }

  Future<void> _close() async {
    if (closing) return;
    closing = true;
    try {
      await ref.read(vaultManagerProvider).closeAll();
      if (mounted) {
        error = null;
        if (ref.read(vaultManagerProvider).sessions.isEmpty) {
          widget.routes?.dismissPrivate();
          await Future<void>.delayed(const Duration(milliseconds: 360));
        }
        if (mounted) ref.read(vaultManagerProvider).obscure(false);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not save encrypted changes. Free storage, then retry locking.',
        );
      }
    } finally {
      closing = false;
    }
  }

  Future<void> _repair({bool google = false}) async {
    if (authenticating || (!google && password.text.isEmpty)) return;
    setState(() {
      authenticating = true;
      authError = null;
    });
    try {
      final manager = ref.read(vaultManagerProvider);
      if (google) {
        await manager.authenticateWithGoogle(manager.sessions.values.first);
      } else {
        await manager.authenticate(
          manager.sessions.values.first,
          password.text,
        );
      }
      if (mounted) {
        password.clear();
        setState(() {
          repair = false;
          error = null;
        });
        manager.obscure(false);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => authError = google
              ? 'Google verification failed. Retry online with the same account.'
              : 'Could not verify PIN or password. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => authenticating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final manager = ref.watch(vaultManagerProvider);
    ref.listen(notesProvider, (_, _) {
      final owner = ref.read(notesProvider.notifier).owner;
      for (final value in manager.sessions.values.toList()) {
        if (value.owner != owner) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              manager.obscure(true);
              unawaited(_close());
            }
          });
          break;
        }
      }
    });
    return Stack(
      children: [
        widget.child,
        if (manager.obscured)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 32),
                      const SizedBox(height: 16),
                      Text(
                        error ?? 'Locking encrypted note…',
                        textAlign: TextAlign.center,
                      ),
                      if (error != null)
                        TextButton(
                          onPressed: authenticating ? null : _close,
                          child: const Text('Retry locking'),
                        ),
                      if (error != null && !repair)
                        TextButton(
                          onPressed: () => setState(() => repair = true),
                          child: const Text('Unlock to fix'),
                        ),
                      if (repair) ...[
                        if (manager.sessions.values.any(
                          (s) => s.googleRecovery,
                        ))
                          TextButton.icon(
                            onPressed: authenticating
                                ? null
                                : () => _repair(google: true),
                            icon: const Icon(Icons.account_circle_outlined),
                            label: const Text('Verify with Google'),
                          ),
                        TextField(
                          controller: password,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            labelText: 'Note PIN or existing password',
                            errorText: authError,
                          ),
                          onSubmitted: (_) => _repair(),
                        ),
                        TextButton(
                          onPressed: authenticating ? null : () => _repair(),
                          child: const Text('Unlock to fix'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
