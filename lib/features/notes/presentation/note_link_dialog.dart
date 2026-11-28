import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/visuals.dart';
import '../domain/note_link.dart';
import '../application/notes_controller.dart';
import 'block_copy_button.dart';
import 'note_navigation.dart';
import 'note_picker.dart';

class NoteLinkEdit {
  final String text, url;
  final bool remove;
  const NoteLinkEdit(this.text, this.url, {this.remove = false});
}

Future<bool> _launch(String value) async {
  final normalized = normalizeNoteLink(value);
  if (normalized == null) return false;
  try {
    return await launchUrl(
      Uri.parse(normalized),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}

Future<void> openNoteLink(BuildContext context, String value) async {
  final id = linkedNoteId(value);
  if (id != null) {
    final navigation = NoteNavigation.maybeOf(context);
    if (navigation != null) {
      await navigation.open(id);
      return;
    }
  }
  if (id != null) return;
  final opened = await _launch(value);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open this link.'),
        duration: Duration(seconds: 2),
      ),
    );
  }
}

/// The dialog owns its fields so route transitions cannot use disposed input
/// controllers. Invalid destinations stay editable with inline error feedback.
class NoteLinkDialog extends StatefulWidget {
  final String text;
  final String? url;
  final String? noteId;
  const NoteLinkDialog({super.key, required this.text, this.url, this.noteId});
  @override
  State<NoteLinkDialog> createState() => _NoteLinkDialogState();
}

class _NoteLinkDialogState extends State<NoteLinkDialog> {
  late final label = TextEditingController(text: widget.text);
  late final destination = TextEditingController(text: widget.url ?? '');
  String? error;
  bool opening = false;
  String? get noteTarget => linkedNoteId(widget.url ?? '');
  @override
  void dispose() {
    label.dispose();
    destination.dispose();
    super.dispose();
  }

  void save() {
    final url = normalizeNoteLink(destination.text);
    if (url == null) {
      setState(() => error = 'Enter a website or email, e.g. example.com.');
      return;
    }
    Navigator.pop(
      context,
      NoteLinkEdit(
        label.text.isEmpty
            ? (linkedNoteId(url) == null ? url : 'Linked note')
            : label.text,
        url,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.url == null ? 'Add link' : 'Edit link'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.note_alt_outlined),
            label: const Text('Link to a note'),
            onPressed: () async {
              final note = await pickRelatedNote(
                context,
                excludeId: widget.noteId,
              );
              if (note == null || !context.mounted) return;
              Navigator.pop(
                context,
                NoteLinkEdit(
                  label.text.trim().isEmpty ? note.displayTitle : label.text,
                  noteDestination(note.id),
                ),
              );
            },
          ),
          TextField(
            key: const ValueKey('link-label'),
            controller: label,
            autofocus: noteTarget != null,
            textInputAction: TextInputAction.next,
            decoration: NexaUi.fieldDecoration(
              context,
              labelText: 'Text to display',
              hintText: 'Optional — uses the address',
            ),
          ),
          const SizedBox(height: 12),
          if (noteTarget != null)
            Consumer(
              builder: (context, ref, _) {
                final target = ref
                    .watch(notesProvider)
                    .where(
                      (n) => n.id == noteTarget && !n.isDeleted && !n.isPurged,
                    )
                    .firstOrNull;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.note_alt_outlined),
                  title: Text(target?.displayTitle ?? 'Unavailable note'),
                  subtitle: const Text('Opens inside Scribefold'),
                );
              },
            )
          else
            TextField(
              key: const ValueKey('link-destination'),
              controller: destination,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textCapitalization: TextCapitalization.none,
              textInputAction: TextInputAction.done,
              decoration: NexaUi.fieldDecoration(
                context,
                labelText: 'Website or email',
                hintText: 'example.com',
              ).copyWith(errorText: error, errorMaxLines: 3),
              onChanged: (_) => setState(() => error = null),
              onSubmitted: (_) => save(),
            ),
          if (widget.url != null && linkedNoteId(widget.url!) == null)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                BlockCopyButton(
                  label: 'Copy link',
                  value: destination.text,
                  compact: true,
                ),
                IconButton(
                  tooltip: 'Open link',
                  icon: const Icon(Icons.open_in_new_rounded, size: 20),
                  onPressed: opening
                      ? null
                      : () async {
                          final url = normalizeNoteLink(destination.text);
                          if (url == null) {
                            save();
                            return;
                          }
                          setState(() => opening = true);
                          final opened = await _launch(url);
                          if (mounted) {
                            setState(() {
                              opening = false;
                              if (!opened) {
                                error = 'No app could open this link.';
                              }
                            });
                          }
                        },
                ),
              ],
            ),
        ],
      ),
    ),
    actions: [
      if (widget.url != null)
        TextButton(
          onPressed: () =>
              Navigator.pop(context, const NoteLinkEdit('', '', remove: true)),
          child: const Text('Remove link'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: save, child: const Text('Save link')),
    ],
  );
}
