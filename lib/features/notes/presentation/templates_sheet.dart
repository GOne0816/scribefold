import 'package:flutter/material.dart';

import 'library_sheet_frame.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../application/notes_controller.dart';
import '../application/templates.dart';
import '../domain/note.dart';
import '../domain/note_template.dart';

Future<String?> templateNameDialog(
  BuildContext context, {
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _TemplateName(initial: initial),
);

class _TemplateName extends StatefulWidget {
  final String initial;
  const _TemplateName({required this.initial});
  @override
  State<_TemplateName> createState() => _TemplateNameState();
}

class _TemplateNameState extends State<_TemplateName> {
  late final input = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void save() {
    if (input.text.trim().isNotEmpty) Navigator.pop(context, input.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Template name'),
    content: TextField(
      controller: input,
      autofocus: true,
      maxLength: 80,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => save(),
      onChanged: (_) => setState(() {}),
      decoration: NexaUi.fieldDecoration(context, hintText: 'e.g. Bank card'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: input.text.trim().isEmpty ? null : save,
        child: const Text('Save'),
      ),
    ],
  );
}

Future<void> saveNoteTemplate(
  BuildContext context,
  WidgetRef ref,
  Note note, {
  List<NoteBlock>? blocks,
}) async {
  final controller = ref.read(notesProvider.notifier),
      store = ref.read(localStoreProvider);
  final owner = controller.owner;
  if ((blocks ?? note.blocks).every((b) => b.kind == BlockKind.image)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Templates need a text or field block. Images are excluded.',
        ),
        duration: Duration(seconds: 3),
      ),
    );
    return;
  }
  final name = await templateNameDialog(context);
  if (name == null || !context.mounted || controller.owner != owner) return;
  try {
    final item = NoteTemplate.capture(note, name, blocks: blocks);
    await store.updateTemplates(owner, (items) {
      if (items.length >= 100) throw StateError('Template limit reached.');
      items.add(item);
    });
    if (!context.mounted || controller.owner != owner) return;
    ref.invalidate(templatesProvider(owner));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 3),
        content: Text(
          'Template saved on this device. Field values and images excluded.',
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save template. Check storage and the 100-template limit.',
          ),
        ),
      );
    }
  }
}

Future<NoteTemplate?> showTemplates(BuildContext context) =>
    showModalBottomSheet<NoteTemplate>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const TemplatesSheet(),
    );

class TemplatesSheet extends ConsumerStatefulWidget {
  const TemplatesSheet({super.key});
  @override
  ConsumerState<TemplatesSheet> createState() => _TemplatesSheetState();
}

class _TemplatesSheetState extends ConsumerState<TemplatesSheet> {
  late final owner = ref.read(notesProvider.notifier).owner;
  String query = '';
  bool busy = false;
  Future<void> change(NoteTemplate item, String action) async {
    String? name;
    if (action == 'rename') {
      name = await templateNameDialog(context, initial: item.name);
      if (name == null) return;
    } else {
      final yes = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Delete template?'),
          content: const Text('Notes created from it stay unchanged.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    if (!mounted || ref.read(notesProvider.notifier).owner != owner) return;
    setState(() => busy = true);
    try {
      await ref.read(localStoreProvider).updateTemplates(owner, (items) {
        final at = items.indexWhere((t) => t.id == item.id);
        if (at < 0) return;
        if (action == 'rename') {
          items[at] = NoteTemplate.fromJson({
            ...items[at].toJson(),
            'name': name!,
          });
        } else {
          items.removeAt(at);
        }
      });
      ref.invalidate(templatesProvider(owner));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update template. Retry.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notesProvider, (_, _) {
      if (ref.read(notesProvider.notifier).owner != owner) {
        closeWorkspaceSheet(context);
      }
    });
    return LibrarySheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Templates',
            subtitle: 'Saved on this device for this account.',
            closeLabel: 'Close templates',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => query = v),
            decoration: NexaUi.fieldDecoration(
              context,
              hintText: 'Find a template',
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ref
                .watch(templatesProvider(owner))
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(templatesProvider(owner)),
                      child: const Text('Could not load. Retry'),
                    ),
                  ),
                  data: (items) {
                    final visible = items
                        .where(
                          (t) => t.name.toLowerCase().contains(
                            query.toLowerCase(),
                          ),
                        )
                        .toList();
                    if (visible.isEmpty) {
                      return const Center(
                        child: Text(
                          'Save a note or block as a template to reuse it here.',
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (_, i) {
                        final item = visible[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.dashboard_customize_outlined,
                          ),
                          title: Text(item.name),
                          subtitle: Text(
                            '${item.blocks.length} ${item.blocks.length == 1 ? 'block' : 'blocks'}',
                          ),
                          onTap: busy
                              ? null
                              : () => Navigator.pop(context, item),
                          trailing: PopupMenuButton<String>(
                            enabled: !busy,
                            tooltip: 'Template options',
                            onSelected: (action) => change(item, action),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Rename'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        );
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
