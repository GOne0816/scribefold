import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../../settings/preferences.dart';
import '../application/notes_controller.dart';
import '../application/saved_views.dart';
import 'library_sheet_frame.dart';

Future<SavedView?> showSavedViews(BuildContext context, SavedView current) =>
    showModalBottomSheet<SavedView>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SavedViewsSheet(current: current),
    );

class _SavedViewsSheet extends ConsumerStatefulWidget {
  const _SavedViewsSheet({required this.current});
  final SavedView current;

  @override
  ConsumerState<_SavedViewsSheet> createState() => _SavedViewsSheetState();
}

class _SavedViewsSheetState extends ConsumerState<_SavedViewsSheet> {
  late final owner = ref.read(notesProvider.notifier).owner;
  late final store = SavedViews(ref.read(preferencesProvider), owner);
  late List<SavedView> views = store.read();
  bool busy = false;
  bool get _sameOwner => ref.read(notesProvider.notifier).owner == owner;

  Future<void> _save(List<SavedView> updated) async {
    if (!mounted || !_sameOwner || busy) return;
    setState(() => busy = true);
    try {
      await store.write(updated);
      if (mounted && _sameOwner) setState(() => views = updated);
    } catch (_) {
      if (mounted && _sameOwner) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save views. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _name([SavedView? existing]) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _ViewName(initial: existing?.name ?? ''),
    );
    if (name == null || !mounted || !_sameOwner) return;
    final named = (existing ?? widget.current).named(
      name,
      newId: existing == null,
    );
    await _save([
      for (final view in views)
        if (view.id != named.id) view else named,
      if (existing == null) named,
    ]);
  }

  String _summary(SavedView view) => [
    view.folder,
    if (view.pinned) 'Pinned',
    if (view.tasks) 'Tasks',
    ...view.labels,
    if (view.query.trim().isNotEmpty) '“${view.query.trim()}”',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    ref.listen(notesProvider, (_, _) {
      if (!_sameOwner) closeWorkspaceSheet(context);
    });
    return LibrarySheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Saved views',
            subtitle: _summary(widget.current),
            leadingIcon: Icons.bookmark_border_rounded,
            leadingIconSize: NexaUi.iconSize,
            closeLabel: 'Close saved views',
            closeStyle: NexaUi.toolbarIconStyle(
              foreground: Theme.of(context).colorScheme.onSurfaceVariant,
              fill: Theme.of(context).colorScheme.surfaceContainerHigh,
            ),
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: busy || views.length >= 50 ? null : () => _name(),
            icon: const Icon(Icons.add_rounded, size: NexaUi.iconSize),
            label: const Text('Save current view'),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: views.isEmpty
                ? const Center(child: Text('No saved views yet'))
                : ListView.separated(
                    itemCount: views.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final view = views[index];
                      return LibraryItemTile(
                        title: view.name,
                        subtitle: _summary(view),
                        enabled: !busy,
                        optionsLabel: 'Options for ${view.name}',
                        onTap: () => Navigator.pop(context, view),
                        onAction: (action) {
                          if (action == 'rename') {
                            _name(view);
                          } else {
                            _save(views.where((v) => v.id != view.id).toList());
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ViewName extends StatefulWidget {
  const _ViewName({required this.initial});
  final String initial;

  @override
  State<_ViewName> createState() => _ViewNameState();
}

class _ViewNameState extends State<_ViewName> {
  late final input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial.isEmpty ? 'Name this view' : 'Rename view'),
    content: TextField(
      controller: input,
      autofocus: true,
      maxLength: 48,
      textInputAction: TextInputAction.done,
      onChanged: (_) => setState(() {}),
      onSubmitted: (value) {
        if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
      },
      decoration: NexaUi.fieldDecoration(context, hintText: 'View name'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: input.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, input.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
}
