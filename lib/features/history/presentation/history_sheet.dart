import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/visuals.dart';
import '../../notes/presentation/structured_block_frame.dart';
import '../../notes/presentation/block_list_layout.dart';
import '../../notes/presentation/login_block.dart';
import '../../notes/presentation/table_block.dart';
import '../../images/presentation/image_block.dart';
import '../../notes/presentation/note_checkbox.dart';
import '../../notes/presentation/inline_presentation.dart';
import '../../notes/presentation/nexa_rich_text.dart';
import '../../notes/application/notes_controller.dart';
import '../../notes/domain/note.dart';
import '../../notes/domain/note_structure.dart';
import '../data/version_remote_store.dart';
import '../domain/note_revision.dart';

/// Cloud history is loaded on demand; everything already seen remains on disk.
class HistorySheet extends ConsumerStatefulWidget {
  final String noteId;
  const HistorySheet({super.key, required this.noteId});
  @override
  ConsumerState<HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends ConsumerState<HistorySheet> {
  late String workspace;
  StreamSubscription<VersionSnapshot>? subscription;
  Future<void> work = Future.value();
  NoteRevision? selected;
  String? error;
  bool loading = false, cached = false, restoring = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    workspace = ref.read(notesProvider.notifier).owner;
    _watch();
  }

  void _watch() {
    final token = ++generation;
    unawaited(subscription?.cancel());
    final controller = ref.read(notesProvider.notifier);
    final remote = controller.historyRemote;
    setState(() {
      error = null;
      loading = remote != null;
    });
    if (remote == null) return;
    void failed() {
      if (!mounted || token != generation) return;
      setState(() {
        loading = false;
        error = 'Cloud history is unavailable. Saved versions on this device are still here.';
      });
    }

    try {
      subscription = remote
          .watchVersions(widget.noteId)
          .listen(
            (snapshot) {
              work = work.then((_) async {
                if (!mounted ||
                    token != generation ||
                    controller.owner != workspace) {
                  return;
                }
                try {
                  await controller.mergeVersions(
                    widget.noteId,
                    snapshot,
                    workspace,
                  );
                  if (!mounted || token != generation) return;
                  setState(() {
                    loading = false;
                    cached = snapshot.fromCache;
                    error = snapshot.unreadable > 0
                        ? 'Some versions could not be read. Other versions are available.'
                        : null;
                  });
                } catch (_) {
                  failed();
                }
              });
            },
            onError: (Object _) => failed(),
            onDone: () {
              if (mounted && token == generation) failed();
            },
          );
    } catch (_) {
      failed();
    }
  }

  Future<void> _restore() async {
    final revision = selected;
    if (revision == null || restoring) return;
    setState(() {
      restoring = true;
      error = null;
    });
    try {
      final note = await ref
          .read(notesProvider.notifier)
          .restoreVersion(widget.noteId, revision.id, workspace);
      if (mounted) Navigator.pop(context, note);
    } catch (_) {
      if (mounted) {
        setState(() {
          restoring = false;
          error = 'Could not restore. Check storage and try again.';
        });
      }
    }
  }

  @override
  void dispose() {
    generation++;
    unawaited(subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(historyEpochProvider);
    final notes = ref.watch(notesProvider);
    final controller = ref.read(notesProvider.notifier);
    final current = notes.where((n) => n.id == widget.noteId).firstOrNull;
    if (controller.owner != workspace || current == null || current.isPurged) {
      final route = ModalRoute.of(context);
      final navigator = Navigator.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && route?.isActive == true) navigator.removeRoute(route!);
      });
      return const SizedBox.shrink();
    }
    final versions = controller.history
        .versions(widget.noteId)
        .where((r) => r.contentHash != contentFingerprint(current))
        .take(30)
        .toList();
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NexaUi.pageInset,
            0,
            NexaUi.pageInset,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NexaSheetHeader(
                title: selected == null ? 'Version history' : 'Version preview',
                subtitle: selected == null
                    ? workspace == 'guest'
                          ? 'Saved on this device · Sign in to sync history'
                          : cached
                          ? 'Offline · Showing saved versions'
                          : 'Up to 30 versions · Synced with your account'
                    : _stamp(selected!.editedAt),
                closeLabel: 'Close history',
                backLabel: 'Back to versions',
                enabled: !restoring,
                onClose: () => Navigator.pop(context),
                onBack: selected == null
                    ? null
                    : () => setState(() => selected = null),
              ),
              if (loading)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          error!,
                          style: TextStyle(color: colors.error, fontSize: 12),
                        ),
                      ),
                      TextButton(onPressed: _watch, child: const Text('Retry')),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Expanded(
                child: selected == null
                    ? versions.isEmpty
                          ? const Center(
                              child: Text(
                                'No earlier versions yet.\nVersions appear as you edit this note.',
                                textAlign: TextAlign.center,
                              ),
                            )
                          : ListView.separated(
                              itemCount: versions.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final r = versions[i], n = r.applyTo(current);
                                return Material(
                                  color: colors.surfaceContainer,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      NexaUi.panelRadius,
                                    ),
                                    side: BorderSide(
                                      color: colors.outlineVariant.withValues(
                                        alpha: .45,
                                      ),
                                    ),
                                  ),
                                  child: ListTile(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        NexaUi.panelRadius,
                                      ),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    title: Text(
                                      n.displayTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${_stamp(r.editedAt)}${r.reason == RevisionReason.beforeRestore ? ' · Before restore' : ''}\n${n.preview}',
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 20,
                                    ),
                                    onTap: () => setState(() => selected = r),
                                  ),
                                );
                              },
                            )
                    : SingleChildScrollView(
                        child: RevisionPreview(
                          note: selected!.applyTo(current),
                        ),
                      ),
              ),
              if (selected != null) ...[
                const SizedBox(height: 14),
                Text(
                  'Your current content will be kept as a version.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: restoring ? null : _restore,
                  icon: restoring
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.restore_rounded),
                  label: Text(
                    restoring ? 'Restoring…' : 'Restore this version',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _stamp(int time) =>
    DateFormat('d MMM y · h:mm a')
        .format(DateTime.fromMillisecondsSinceEpoch(time));

/// No editing controller, network embeds or interactive links in old versions.
class RevisionPreview extends StatelessWidget {
  final Note note;
  const RevisionPreview({super.key, required this.note});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = BlockListLayout.measure(
          context,
          note.blocks,
          constraints.maxWidth,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              note.displayTitle,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (note.labels.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  note.labels.map((l) => '#$l').join('  '),
                  style: TextStyle(color: colors.primary),
                ),
              ),
            const SizedBox(height: 24),
            for (var i = 0; i < note.blocks.length; i++)
              _block(context, note.blocks[i], i, layout),
          ],
        );
      },
    );
  }

  Widget _block(
    BuildContext context,
    NoteBlock block,
    int index,
    BlockListLayout layout,
  ) {
    final colors = Theme.of(context).colorScheme;
    final task = block.kind == BlockKind.checklist;
    final taskSpacing = BlockListLayout.checkboxSpacing(
      16,
      MediaQuery.textScalerOf(context),
    );
    if (block.kind == BlockKind.calendar) {
      return Padding(
        padding: EdgeInsets.only(
          left: layout.indents[index],
          top: 4,
          bottom: 4,
        ),
        child: Text(block.copyText),
      );
    }
    if (block.kind == BlockKind.table) {
      return Padding(
        padding: EdgeInsets.only(
          left: layout.indents[index],
          top: 8,
          bottom:
              8 +
              (index == note.blocks.length - 1 ? 0 : block.gapAfter.toDouble()),
        ),
        child: NoteTableView(table: block.table!),
      );
    }
    if (block.kind == BlockKind.image) {
      return ImageBlock(
        noteId: note.id,
        block: block,
        isLast: index == note.blocks.length - 1,
      );
    }
    if (block.kind == BlockKind.login) {
      return Padding(
        padding: EdgeInsets.only(
          left: layout.indents[index],
          top: 2,
          bottom:
              (task ? 0.0 : 4.0) +
              (index == note.blocks.length - 1 ? 0 : block.gapAfter),
        ),
        child: LoginBlock(block: block),
      );
    }
    final heading = block.kind.name.startsWith('heading');
    if (block.kind == BlockKind.divider) return const Divider(height: 24);
    final size = switch (block.kind) {
      BlockKind.heading1 => 26.0,
      BlockKind.heading2 => 22.0,
      BlockKind.heading3 => 18.0,
      BlockKind.code => 14.0,
      _ => 16.0,
    };
    final textStyle = TextStyle(
      color: block.kind == BlockKind.checklist && block.checked
          ? colors.onSurfaceVariant
          : colors.onSurface,
      decoration: block.kind == BlockKind.checklist && block.checked
          ? TextDecoration.lineThrough
          : null,
      fontFamily: block.kind == BlockKind.code ? 'JetBrainsMono' : 'Roboto',
      fontSize: size,
      height: heading ? 1.25 : 1.4,
      fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
      fontStyle: block.kind == BlockKind.quote
          ? FontStyle.italic
          : FontStyle.normal,
    );
    Widget content = NexaRichText(
      text: TextSpan(
        children: [
          for (var i = 0; i < block.delta.length; i++)
            _span(
              context,
              block,
              block.delta[i] as Map,
              i == block.delta.length - 1,
              i,
            ),
        ],
      ),
      style: textStyle,
    );

    content = StructuredBlockFrame(block: block, child: content);
    if (task ||
        block.kind == BlockKind.bullet ||
        block.kind == BlockKind.numbered) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (task)
            NoteCheckbox(
              checked: block.checked,
              width: BlockListLayout.checkboxGutter(
                16,
                MediaQuery.textScalerOf(context),
              ),
              size: BlockListLayout.checkboxSize(
                16,
                MediaQuery.textScalerOf(context),
              ),
              height: MediaQuery.textScalerOf(context).scale(16) * 1.4,
            )
          else
            BlockListMarker(
              block: block,
              number: blockNumber(note.blocks, index),
              gutter: layout.gutter,
            ),
          Expanded(
            child: Padding(padding: EdgeInsets.zero, child: content),
          ),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(
        left: layout.indents[index],
        top: task
            ? taskSpacing
            : heading && index > 0
            ? 12
            : 2,
        bottom:
            (task ? taskSpacing : 4.0) +
            (index == note.blocks.length - 1 ? 0 : block.gapAfter),
      ),
      child: content,
    );
  }

  InlineSpan _span(
    BuildContext context,
    NoteBlock block,
    Map op,
    bool last,
    int index,
  ) {
    final colors = Theme.of(context).colorScheme;
    final attr = (op['attributes'] as Map?) ?? {};
    final insert = op['insert'];
    // Quill's one required terminal newline is not an extra blank paragraph.
    final text = insert is String
        ? (last ? insert.replaceFirst(RegExp(r'\n$'), '') : insert)
        : '[Embedded content]';
    final spanStyle = TextStyle(
      fontWeight: attr['bold'] == true ? FontWeight.w700 : null,
      fontStyle: attr['italic'] == true ? FontStyle.italic : null,
      fontFamily: attr['code'] == true || block.kind == BlockKind.code
          ? 'JetBrainsMono'
          : null,
      color: attr['link'] != null ? colors.primary : colors.onSurface,
      decoration: TextDecoration.combine([
        if (attr['underline'] == true || attr['link'] != null)
          TextDecoration.underline,
        if (attr['strike'] == true) TextDecoration.lineThrough,
      ]),
      decorationStyle: attr['link'] != null
          ? TextDecorationStyle.solid
          : TextDecorationStyle.solid,
      decorationColor: attr['link'] != null
          ? colors.primary.withValues(alpha: .7)
          : null,
      backgroundColor: attr['code'] == true
          ? colors.surfaceContainerHigh
          : attr['background'] != null
          ? colors.primary.withValues(alpha: .18)
          : null,
    );
    final next = index + 1 >= block.delta.length
        ? null
        : (block.delta[index + 1] as Map)['attributes'];
    return presentedSpan(
      context,
      text,
      spanStyle,
      attr,
      suffix: next is! Map || next['link'] != attr['link'],
      keyName: 'inline-history-${block.id}-$index',
    );
  }
}
