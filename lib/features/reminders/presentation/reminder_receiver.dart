import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notes/application/notes_controller.dart';
import '../../notes/presentation/note_editor.dart';
import '../../security/application/vault_manager.dart';
import '../../security/presentation/password_dialog.dart';
import '../../settings/account_controller.dart';
import '../../settings/preferences.dart';
import '../application/reminder_service.dart';

/// Read notification taps after workspace and privacy routes are ready.
class ReminderReceiver extends ConsumerStatefulWidget {
  const ReminderReceiver({
    super.key,
    required this.navigatorKey,
    required this.child,
  });
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<ReminderReceiver> createState() => _ReminderReceiverState();
}

class _ReminderReceiverState extends ConsumerState<ReminderReceiver>
    with WidgetsBindingObserver {
  late final service = ref.read(reminderServiceProvider);
  bool scheduled = false, opening = false, again = false;
  String? refreshedOwner;
  bool get ready {
    final account = ref.read(accountProvider);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return mounted &&
        !account.busy &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        (account.user != null ||
            ref.read(preferencesProvider).getBool('welcomed') == true) &&
        !ref.read(vaultManagerProvider).obscured;
  }

  @override
  void initState() {
    super.initState();
    if (!service.available) return;
    WidgetsBinding.instance.addObserver(this);
    service.listen(
      _schedule,
      onSchedulesChanged: () {
        if (mounted) ref.read(reminderRevisionProvider.notifier).state++;
      },
    );
    _schedule();
  }

  void _schedule() {
    if (!mounted || scheduled) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (mounted) unawaited(_open());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  Future<void> _open() async {
    if (!ready) return;
    if (opening) {
      again = true;
      return;
    }
    final navigator = widget.navigatorKey.currentState;
    final overlay = navigator?.overlay;
    if (navigator == null || overlay == null) return;
    final manager = ref.read(vaultManagerProvider);
    final controller = ref.read(notesProvider.notifier);
    opening = true;
    final owner = controller.owner;
    if (refreshedOwner != owner && controller.notes.isNotEmpty) {
      refreshedOwner = owner;
      unawaited(_refreshText(owner));
    }
    VaultSession? session;
    try {
      final target = await service.takeOpened();
      if (target == null || !mounted) return;
      final note = controller.notes
          .where((n) => n.id == target.note && !n.isDeleted && !n.isPurged)
          .firstOrNull;
      if (controller.owner != target.owner || note == null) {
        if (overlay.mounted) {
          ScaffoldMessenger.maybeOf(overlay.context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'The reminder note is unavailable in this workspace.',
              ),
            ),
          );
        }
        return;
      }
      if (!overlay.mounted ||
          !ready ||
          manager.sessions.containsKey('${target.owner}/${note.id}')) {
        return;
      }
      if (note.isLocked) session = await unlockNote(overlay.context, ref, note);
      if (!mounted ||
          !navigator.mounted ||
          controller.owner != target.owner ||
          (note.isLocked && session?.open != true)) {
        return;
      }
      final live = controller.notes
          .where((n) => n.id == note.id && !n.isDeleted && !n.isPurged)
          .firstOrNull;
      if (live == null || live.isLocked != note.isLocked) return;
      final opened = session;
      unawaited(
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => NoteEditor(noteId: live.id, session: opened),
          ),
        ),
      );
      session = null;
    } catch (_) {
      if (mounted && overlay.mounted) {
        ScaffoldMessenger.maybeOf(overlay.context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open the reminder note. Open it from Library.',
            ),
          ),
        );
      }
    } finally {
      if (session != null) {
        try {
          await manager.close(session);
        } catch (_) {
          // The existing vault privacy cover handles a failed close.
        }
      }
      opening = false;
      if (again && mounted) {
        again = false;
        _schedule();
      }
    }
  }

  Future<void> _refreshText(String owner) async {
    try {
      final ids = await service.scheduledNotes(owner);
      if (!mounted) return;
      final controller = ref.read(notesProvider.notifier);
      for (final id in ids) {
        if (!mounted || controller.owner != owner) return;
        final note = controller.notes
            .where((note) => note.id == id && !note.isDeleted && !note.isPurged)
            .firstOrNull;
        if (note != null) await service.refreshText(owner, note);
      }
    } catch (_) {
      if (refreshedOwner == owner) refreshedOwner = null;
    }
  }

  @override
  void dispose() {
    if (service.available) {
      WidgetsBinding.instance.removeObserver(this);
      service.listen(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (service.available) {
      ref.listen(notesProvider, (_, _) {
        if (refreshedOwner != ref.read(notesProvider.notifier).owner) {
          _schedule();
        }
      });
      ref.listen(accountProvider, (_, next) {
        if (!next.busy) _schedule();
      });
      ref.listen(welcomeRevisionProvider, (_, _) => _schedule());
      ref.listen(vaultManagerProvider, (_, next) {
        if (!next.obscured) _schedule();
      });
    }
    return widget.child;
  }
}
