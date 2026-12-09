import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../application/notes_controller.dart';
import '../domain/note.dart';
import '../domain/note_labels.dart';
import 'note_sheet_frame.dart';

Future<LabelEdits?> showNoteLabels(
  BuildContext context, {
  required List<String> available,
  required List<Note> notes,
}) => showEditorNoteSheet<LabelEdits>(
  context,
  builder: (_) => NoteLabelsSheet(available: available, notes: notes),
);

class NoteLabelsSheet extends ConsumerStatefulWidget {
  final List<String> available;
  final List<Note> notes;
  const NoteLabelsSheet({
    super.key,
    required this.available,
    required this.notes,
  });
  @override
  ConsumerState<NoteLabelsSheet> createState() => _NoteLabelsSheetState();
}

class _NoteLabelsSheetState extends ConsumerState<NoteLabelsSheet> {
  final input = TextEditingController();
  final changes = <String, bool>{};
  late final String workspace;
  late final Set<String> labels;
  String query = '';
  @override
  void initState() {
    super.initState();
    workspace = ref.read(notesProvider.notifier).owner;
    labels = {...widget.available, ...widget.notes.expand((n) => n.labels)};
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  bool? _membership(String label) {
    if (changes.containsKey(label)) return changes[label];
    final count = widget.notes.where((n) => n.labels.contains(label)).length;
    return count == 0
        ? false
        : count == widget.notes.length
        ? true
        : null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notesProvider, (_, _) {
      if (ref.read(notesProvider.notifier).owner == workspace) return;
      final route = ModalRoute.of(context);
      final navigator = Navigator.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && route?.isActive == true) navigator.removeRoute(route!);
      });
    });
    final choices =
        labels
            .where((l) => l.toLowerCase().contains(query.trim().toLowerCase()))
            .toList()
          ..sort();
    final typed = query
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    final fresh = typed.where((s) => !labels.contains(s)).toList();
    return NoteSheetFrame(
      title: widget.notes.length == 1
          ? 'Labels'
          : 'Label ${widget.notes.length} notes',
      icon: Icons.label_outline_rounded,
      closeLabel: 'Close labels',
      body: ListView(
        padding: EdgeInsets.zero,
        primary: false,
        shrinkWrap: true,
        children: [
          TextField(
            key: const ValueKey('label-search'),
            controller: input,
            onChanged: (value) => setState(() => query = value),
            decoration:
                NexaUi.fieldDecoration(
                  context,
                  hintText: 'Find or create a label',
                ).copyWith(
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear label search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            input.clear();
                            setState(() => query = '');
                          },
                        ),
                ),
          ),
          const SizedBox(height: 8),
          if (fresh.isNotEmpty)
            ListTile(
              key: const ValueKey('create-label'),
              leading: const Icon(
                Icons.add_rounded,
                size: NoteSheetFrame.rowIconSize,
              ),
              title: Text(
                fresh.length == 1
                    ? 'Create “${fresh.single}”'
                    : 'Create ${fresh.length} labels',
              ),
              onTap: () => setState(() {
                for (final label in typed) {
                  labels.add(label);
                  changes[label] = true;
                }
                query = '';
                input.clear();
              }),
            ),
          for (final label in choices)
            CheckboxListTile(
              key: ValueKey('label-choice-$label'),
              title: Text(label),
              subtitle: _membership(label) == null
                  ? const Text('On some selected notes')
                  : null,
              controlAffinity: ListTileControlAffinity.leading,
              tristate: true,
              value: _membership(label),
              onChanged: (_) =>
                  setState(() => changes[label] = _membership(label) != true),
            ),
          if (choices.isEmpty && fresh.isEmpty)
            NoteSheetMessage(
              labels.isEmpty
                  ? 'No labels yet. Type a name above to create one.'
                  : 'No matching labels.',
            ),
        ],
      ),
      footer: Row(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => Navigator.pop(context, LabelEdits(changes)),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }
}
