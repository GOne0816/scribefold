import 'package:flutter/material.dart';

import 'library_sheet_frame.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../application/notes_controller.dart';
import '../application/templates.dart';

Future<void> showManageLabels(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const ManageLabelsSheet(),
    );

class ManageLabelsSheet extends ConsumerStatefulWidget {
  const ManageLabelsSheet({super.key});
  @override
  ConsumerState<ManageLabelsSheet> createState() => _ManageLabelsSheetState();
}

class _ManageLabelsSheetState extends ConsumerState<ManageLabelsSheet> {
  late final owner = ref.read(notesProvider.notifier).owner;
  bool busy = false;
  String query = '';
  Future<void> change(String label, bool deleting) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _LabelDialog(label: label, deleting: deleting),
    );
    if (value == null ||
        !mounted ||
        ref.read(notesProvider.notifier).owner != owner) {
      return;
    }
    setState(() => busy = true);
    try {
      await ref
          .read(notesProvider.notifier)
          .changeLabel(label, deleting ? null : value);
      if (mounted) ref.invalidate(templatesProvider(owner));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save labels. Check storage and retry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    if (ref.read(notesProvider.notifier).owner != owner) {
      closeWorkspaceSheet(context);
      return const SizedBox.shrink();
    }
    final labels =
        notes
            .where((n) => !n.isLocked && !n.isPurged)
            .expand((n) => n.labels)
            .toSet()
            .where((l) => l.toLowerCase().contains(query.toLowerCase()))
            .toList()
          ..sort();
    return LibrarySheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Manage labels',
            subtitle: 'Changes include Archive and Trash.',
            closeLabel: 'Close label manager',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => query = v),
            decoration: NexaUi.fieldDecoration(
              context,
              hintText: 'Find a label',
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: labels.isEmpty
                ? const Center(
                    child: Text(
                      'No matching labels. Add labels to notes first.',
                    ),
                  )
                : ListView.builder(
                    itemCount: labels.length,
                    itemBuilder: (_, i) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.label_outline_rounded),
                      title: Text(labels[i]),
                      subtitle: Text(
                        '${notes.where((n) => !n.isPurged && n.labels.contains(labels[i])).length} notes',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Rename ${labels[i]}',
                            onPressed: busy
                                ? null
                                : () => change(labels[i], false),
                            icon: const Icon(Icons.edit_outlined, size: 20),
                          ),
                          IconButton(
                            tooltip: 'Delete ${labels[i]}',
                            onPressed: busy
                                ? null
                                : () => change(labels[i], true),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _LabelDialog extends StatefulWidget {
  final String label;
  final bool deleting;
  const _LabelDialog({required this.label, required this.deleting});
  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final input = TextEditingController(text: widget.label);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.deleting ? 'Delete label?' : 'Rename label'),
    content: widget.deleting
        ? const Text(
            'Removes this label from notes, including Archive and Trash. Your notes are kept. Private labels inside locked notes stay unchanged.',
          )
        : TextField(
            controller: input,
            autofocus: true,
            maxLength: 80,
            onChanged: (_) => setState(() {}),
            decoration: NexaUi.fieldDecoration(context, hintText: 'Label name'),
          ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: !widget.deleting && input.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, input.text.trim()),
        child: Text(widget.deleting ? 'Delete' : 'Rename'),
      ),
    ],
  );
}
