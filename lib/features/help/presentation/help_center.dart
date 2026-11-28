import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../../notes/application/notes_controller.dart';
import '../../notes/presentation/library_sheet_frame.dart';
import '../../notes/presentation/note_editor.dart';
import '../domain/help_guides.dart';

Future<void> showHelpCenter(BuildContext context, {String? initialTopic}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => HelpCenter(initialTopic: initialTopic),
    );

class HelpCenter extends ConsumerStatefulWidget {
  final String? initialTopic;
  const HelpCenter({super.key, this.initialTopic});
  @override
  ConsumerState<HelpCenter> createState() => _HelpCenterState();
}

class _HelpCenterState extends ConsumerState<HelpCenter> {
  final search = TextEditingController();
  String query = '';
  HelpGuide? guide;
  bool busy = false;
  late final String owner;
  @override
  void initState() {
    super.initState();
    owner = ref.read(notesProvider.notifier).owner;
    guide = helpGuides.where((g) => g.id == widget.initialTopic).firstOrNull;
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> practice() async {
    final selected = guide;
    if (busy || selected == null || !selected.practice) return;
    setState(() => busy = true);
    final notes = ref.read(notesProvider.notifier);
    try {
      if (notes.owner != owner) return;
      final sample = practiceNote(selected.id);
      await notes.put(sample, markEdited: false);
      if (!mounted || notes.owner != owner) return;
      FocusManager.instance.primaryFocus?.unfocus();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => NoteEditor(noteId: sample.id)),
      );
    } catch (_) {
      if (mounted && notes.owner == owner) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not create a sample. Check device storage and retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notesProvider, (_, next) {
      if (ref.read(notesProvider.notifier).owner != owner) {
        closeWorkspaceSheet(context);
      }
    });
    final colors = Theme.of(context).colorScheme;
    final matches = helpGuides.where((g) => g.matches(query)).toList();
    return PopScope(
      canPop: guide == null,
      onPopInvokedWithResult: (p, _) {
        if (!p) setState(() => guide = null);
      },
      child: LibrarySheetFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NexaSheetHeader(
              title: guide?.title ?? 'Help & guides',
              subtitle:
                  guide?.subtitle ??
                  'Find an answer. Try it in a separate note.',
              closeLabel: 'Close help',
              onClose: () => Navigator.pop(context),
              onBack: guide == null
                  ? null
                  : () {
                      setState(() => guide = null);
                    },
              backLabel: 'All guides',
            ),
            const SizedBox(height: 16),
            if (guide == null) ...[
              TextField(
                key: const ValueKey('help-search'),
                controller: search,
                onChanged: (v) => setState(() => query = v),
                textInputAction: TextInputAction.search,
                decoration:
                    NexaUi.fieldDecoration(
                      context,
                      hintText: 'Search guides, gestures, backup…',
                    ).copyWith(
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear guide search',
                              onPressed: () {
                                search.clear();
                                setState(() => query = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
              ),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: guide == null
                    ? [
                        if (matches.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No guides found. Try “table”, “copy” or “sync”.',
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ),
                        for (final item in matches)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 5,
                            ),
                            leading: Icon(switch (item.id) {
                              'tables' => Icons.table_chart_outlined,
                              'details' => Icons.key_rounded,
                              'links' => Icons.link_rounded,
                              'locked' => Icons.lock_outline_rounded,
                              'backup' => Icons.cloud_sync_outlined,
                              'gestures' => Icons.swipe_outlined,
                              'library' => Icons.dashboard_customize_outlined,
                              _ => Icons.edit_note_rounded,
                            }),
                            title: Text(item.title),
                            subtitle: Text(item.subtitle),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              setState(() => guide = item);
                            },
                          ),
                      ]
                    : [
                        for (var i = 0; i < guide!.steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: colors.primary.withValues(
                                      alpha: .12,
                                    ),
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        guide!.steps[i].title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        guide!.steps[i].body,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(height: 1.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
              ),
            ),
            if (guide?.practice == true) ...[
              const SizedBox(height: 10),
              Text(
                'Creates a separate sample note. Your other notes stay unchanged.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy ? null : practice,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(
                  busy ? 'Opening sample…' : 'Try it in a sample note',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
