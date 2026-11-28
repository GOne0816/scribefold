import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notes/application/notes_controller.dart';
import '../../notes/domain/note.dart';
import '../../notes/presentation/note_editor.dart';
import '../../settings/account_controller.dart';
import '../../settings/preferences.dart';
import '../application/share_importer.dart';
import '../data/share_inbox.dart';

/// Above the Navigator so warm shares also work while an editor is open. The
/// existing editor remains in the stack, with its autosaved draft intact.
class ShareReceiver extends ConsumerStatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  const ShareReceiver({
    super.key,
    required this.navigatorKey,
    required this.child,
  });
  @override
  ConsumerState<ShareReceiver> createState() => _ShareReceiverState();
}

class _ShareReceiverState extends ConsumerState<ShareReceiver>
    with WidgetsBindingObserver {
  late final ShareInbox inbox;
  bool scheduled = false, working = false, again = false;
  String? error;
  bool get ready =>
      mounted &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed) &&
      !ref.read(accountProvider).busy &&
      ((ref.read(preferencesProvider).getBool('welcomed') ?? false) ||
          ref.read(accountProvider).user != null);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    inbox = ref.read(shareInboxProvider)..listen(_schedule);
    _schedule();
  }

  void _schedule() {
    if (!mounted || scheduled) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (mounted) unawaited(_drain());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _drain() async {
    if (working) {
      again = true;
      return;
    }
    if (!ready) return;
    working = true;
    Note? open;
    final notes = ref.read(notesProvider.notifier);
    final owner = notes.owner;
    bool current() => ready && notes.owner == owner;
    try {
      do {
        again = false;
        final items = await inbox.pending();
        for (final item in items) {
          if (!current()) break;
          final note = await ShareImporter(notes, inbox).import(item, current);
          open = note ?? open;
        }
      } while (again && current());
      if (mounted && error != null) setState(() => error = null);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Shared text is waiting. Try saving it again.');
      }
    } finally {
      working = false;
    }
    if (open != null && current()) {
      // Let stale-account routes finish their scheduled pops before adding the
      // shared editor; otherwise their cleanup could pop the new route instead.
      await WidgetsBinding.instance.endOfFrame;
      if (current()) {
        FocusManager.instance.primaryFocus?.unfocus();
        unawaited(_open(open, owner));
      }
    }
    // A workspace change during a disk write can have queued another check.
    if (again && mounted) _schedule();
  }

  Future<void> _open(Note note, String owner) async {
    await widget.navigatorKey.currentState?.push<void>(
      MaterialPageRoute(builder: (_) => NoteEditor(noteId: note.id)),
    );
    if (!mounted) return;
    final notes = ref.read(notesProvider.notifier);
    if (notes.owner != owner) return;
    final current = notes.notes.where((n) => n.id == note.id).firstOrNull;
    if (current != null &&
        !current.isDeleted &&
        !current.isPurged &&
        current.isEmpty) {
      try {
        await notes.trash(current);
      } catch (_) {
        if (mounted) {
          setState(() => error = 'Could not save this change. Please retry.');
        }
      }
    }
  }

  Future<void> _retry() async {
    await ref.read(accountProvider.notifier).retry();
    if (mounted) _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    inbox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(accountProvider, (_, next) {
      if (!next.busy) _schedule();
    });
    ref.listen(welcomeRevisionProvider, (_, _) => _schedule());
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (error != null)
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Material(
                  elevation: 4,
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16, right: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(error!)),
                        TextButton(
                          onPressed: _retry,
                          child: const Text('Retry'),
                        ),
                        Semantics(
                          label: 'Dismiss share message',
                          button: true,
                          child: IconButton(
                            onPressed: () => setState(() => error = null),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
