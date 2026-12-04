import 'package:clock/clock.dart';

import 'dart:io';

import '../../images/application/image_loader.dart';
import '../../images/application/image_importer.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/visuals.dart';
import '../../../app/motion.dart';
import '../../../app/theme.dart';
import '../../settings/settings_sheet.dart';
import '../../settings/account_controller.dart';
import '../../help/domain/help_guides.dart';
import '../application/notes_controller.dart';
import '../application/sync_engine.dart' show SyncPhase;
import '../data/markdown_export.dart';
import '../domain/note.dart';
import '../domain/note_labels.dart';
import '../domain/search_query.dart';
import '../domain/note_search.dart';
import 'note_editor.dart';
import '../../security/presentation/password_dialog.dart';
import '../../security/presentation/master_lock.dart';
import '../../security/application/vault_failure.dart';
import '../../security/application/vault_manager.dart';
import 'note_card.dart';
import 'lazy_bento_grid.dart';
import 'home_selection_pill.dart';
import 'note_labels_sheet.dart';
import 'templates_sheet.dart';
import 'manage_labels_sheet.dart';
import 'library_sheet_frame.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String query = '', section = 'Notes', filter = 'all';
  String? label;
  final selected = <String>{};
  final tileLayouts = NoteLayoutCache();
  bool editorOpen = false;
  List<Note> visibleNotes = const [];
  SelectionMenu selectionMenu = SelectionMenu.actions;
  bool selectionBusy = false, lockingNotes = false;
  final search = TextEditingController();
  final searchIndex = NoteSearchIndex();
  late String workspace;
  SearchQuery parsedQuery = SearchQuery('');
  Map<String, NoteSearchHit> searchHits = {};
  List<Note>? _preparedSource;
  Object? _preparedFilter;
  List<String> _labels = [];
  List<Note> _notes = [], _pinned = [], _rest = [];
  int _sectionCount = 0;
  static const _folders = ['Notes', 'Archive', 'Locked', 'Trash'];
  bool get _canCreate => section != 'Trash' && section != 'Locked';

  void _prepare(List<Note> all) {
    final key = (section, filter, label, parsedQuery);
    if (_preparedFilter == key && listEquals(_preparedSource, all)) return;
    if (!identical(_preparedSource, all)) {
      tileLayouts.retain({
        for (final n in all)
          if (!n.isPurged) n.id,
      });
      _labels = knownNoteLabels(all);
    }
    _preparedSource = all;
    _preparedFilter = key;
    final sectionNotes = all
        .where(
          (n) =>
              !n.isPurged &&
              (section == 'Trash'
                  ? n.isDeleted
                  : section == 'Locked'
                  ? !n.isDeleted && n.isLocked
                  : !n.isDeleted && n.isArchived == (section == 'Archive')),
        )
        .toList();
    _sectionCount = sectionNotes.length;
    final candidates =
        sectionNotes
            .where(
              (n) =>
                  (filter != 'important' || n.isPinned) &&
                  (filter != 'todo' || n.taskCount > 0) &&
                  (label == null || n.labels.contains(label)),
            )
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (!parsedQuery.isEmpty) {
      searchIndex.update(all);
      final hits = searchIndex.find(candidates, parsedQuery);
      searchHits = {for (final hit in hits) hit.note.id: hit};
      _notes = hits.map((hit) => hit.note).toList();
    } else {
      searchIndex.clear();
      searchHits = {};
      _notes = candidates;
    }
    _pinned = _notes.where((n) => n.isPinned).toList();
    _rest = _notes.where((n) => !n.isPinned).toList();
  }

  void _queryChanged(String value) {
    setState(() {
      query = value;
      parsedQuery = SearchQuery(value);
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    });
  }

  void _clearSearch() {
    search.clear();
    _queryChanged('');
  }

  void _filterChanged(VoidCallback change) {
    if (selectionBusy) return;
    setState(() {
      change();
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    });
  }

  @override
  void initState() {
    super.initState();
    workspace = ref.read(notesProvider.notifier).owner;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _discardEmptyNotes();
    });
  }

  Future<void> _discardEmptyNotes() => _run(() async {
    final controller = ref.read(notesProvider.notifier);
    final owner = controller.owner;
    final empty = controller.notes
        .where((n) => !n.isDeleted && !n.isPurged && n.isEmpty)
        .toList();
    for (final note in empty) {
      if (controller.owner != owner) return;
      final current = controller.notes
          .where((n) => n.id == note.id)
          .firstOrNull;
      if (current != null && current.isEmpty && !current.isDeleted) {
        await controller.trash(current);
      }
    }
  });

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ref.read(notesProvider.notifier).error ??
                  'Could not complete this action. Please retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() {});
    }
  }

  void _showFolder(String folder) {
    if (selectionBusy || folder == section) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (folder == 'Locked' || section == 'Locked') {
        search.clear();
        query = '';
        parsedQuery = SearchQuery('');
      }
      section = folder;
      label = null;
      filter = 'all';
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    });
  }

  Future<void> _showLibrary() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => LibrarySheetFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NexaSheetHeader(
              title: 'Library',
              closeLabel: 'Close library',
              onClose: () => Navigator.pop(sheet),
            ),
            Expanded(
              child: ListView(
                children: [
                  const SizedBox(height: 12),
                  const NexaSectionLabel('Folders'),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (_, constraints) => Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final folder in _folders)
                          SizedBox(
                            width: (constraints.maxWidth - 8) / 2,
                            child: _folderButton(sheet, folder),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const NexaSectionLabel('Create & organize'),
                  const SizedBox(height: 8),
                  NexaPanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        if (_canCreate) ...[
                          _libraryAction(
                            sheet,
                            'journal',
                            'New journal entry',
                            Icons.book_outlined,
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          _libraryAction(
                            sheet,
                            'templates',
                            'Templates',
                            Icons.dashboard_customize_outlined,
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                        ],
                        _libraryAction(
                          sheet,
                          'labels',
                          'Manage labels',
                          Icons.label_outline_rounded,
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
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'journal':
        await _newJournalEntry();
      case 'templates':
        await _fromTemplate();
      case 'labels':
        await showManageLabels(context);
        if (mounted) {
          setState(() {
            label = null;
            _preparedSource = null;
          });
        }
      default:
        _showFolder(choice);
    }
  }

  Widget _folderButton(BuildContext sheet, String folder) {
    final colors = Theme.of(sheet).colorScheme;
    final active = folder == section;
    return Semantics(
      selected: active,
      child: TextButton.icon(
        onPressed: () => Navigator.pop(sheet, folder),
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: active
              ? colors.onPrimaryContainer
              : colors.onSurface,
          backgroundColor: active
              ? colors.primaryContainer
              : colors.surfaceContainerHigh,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: Icon(switch (folder) {
          'Locked' => Icons.lock_outline_rounded,
          'Archive' => Icons.inventory_2_outlined,
          'Trash' => Icons.delete_outline_rounded,
          _ => Icons.notes_rounded,
        }, size: 18),
        label: Text(folder),
      ),
    );
  }

  Widget _libraryAction(
    BuildContext sheet,
    String action,
    String title,
    IconData icon,
  ) => ListTile(
    leading: Icon(icon, size: 20),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
    onTap: () => Navigator.pop(sheet, action),
  );

  Future<void> _fromTemplate() => _run(() async {
    final controller = ref.read(notesProvider.notifier),
        owner = ref.read(notesProvider.notifier).owner;
    final item = await showTemplates(context);
    if (item == null || !mounted || controller.owner != owner) return;
    final note = item.instantiate().copyWith(
      labels: {...item.labels, ?label}.toList(),
    );
    await controller.put(note, markEdited: false);
    if (mounted && controller.owner == owner) await _open(note);
  });

  Future<void> _newJournalEntry() => _run(() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final date = MaterialLocalizations.of(context).formatFullDate(clock.now());
    final controller = ref.read(notesProvider.notifier);
    final owner = controller.owner;
    final note = Note(title: date, labels: {'journal', ?label}.toList());
    await controller.put(note, markEdited: false);
    if (mounted && controller.owner == owner) await _open(note);
  });

  Future<void> _new() => _run(() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final note = await ref
        .read(notesProvider.notifier)
        .create(labels: label == null ? const [] : [label!]);
    HapticFeedback.lightImpact();
    if (mounted) await _open(note);
  });
  Future<void> _open(Note note) async {
    if (selected.isNotEmpty) {
      if (selectionBusy) return;
      setState(() {
        selected.contains(note.id)
            ? selected.remove(note.id)
            : selected.add(note.id);
      });
      return;
    }
    if (note.isDeleted) {
      _select(note);
      return;
    }
    if (editorOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final owner = ref.read(notesProvider.notifier).owner;
    setState(() {
      visibleNotes = ref.read(notesProvider);
      editorOpen = true;
    });
    try {
      final session = note.isLocked
          ? await unlockNote(context, ref, note)
          : null;
      if (!mounted ||
          ref.read(notesProvider.notifier).owner != owner ||
          (note.isLocked && session == null)) {
        return;
      }
      final route = PageRouteBuilder<void>(
        transitionDuration: NexaMotion.duration(context, NexaMotion.open),
        reverseTransitionDuration: NexaMotion.duration(
          context,
          NexaMotion.close,
        ),
        pageBuilder: (_, animation, _) =>
            NoteEditor(noteId: note.id, session: session),
        transitionsBuilder: (routeContext, a, _, child) {
          final theme = notePaperTheme(
            ref
                    .read(notesProvider)
                    .where((n) => n.id == note.id)
                    .firstOrNull
                    ?.color ??
                note.color,
            brightness: Theme.of(routeContext).brightness,
            amoled: isAmoledTheme(routeContext),
            appAccent: appAccentOf(routeContext),
          );
          return NotePageTransition(
            noteId: note.id,
            animation: a,
            color: theme.scaffoldBackgroundColor,
            child: child,
          );
        },
      );
      await Navigator.push(context, route);
      if (mounted && ref.read(notesProvider.notifier).owner == owner) {
        final current = ref
            .read(notesProvider)
            .where((n) => n.id == note.id)
            .firstOrNull;
        if (current != null && current.color != note.color) {
          setState(
            () => visibleNotes = [
              for (final entry in visibleNotes)
                entry.id == note.id
                    ? entry.copyWith(color: current.color)
                    : entry,
            ],
          );
        }
      }
      // push() resolves as soon as pop starts. Keep geometry/order frozen until
      // the page finishes closing, avoiding grid movement under the transition.
      await route.completed;
    } finally {
      if (mounted) setState(() => editorOpen = false);
    }
    if (!mounted) return;
    await _run(() async {
      final controller = ref.read(notesProvider.notifier);
      if (controller.owner != owner) return;
      final current = controller.notes
          .where((n) => n.id == note.id)
          .firstOrNull;
      if (current != null &&
          !current.isDeleted &&
          !current.isPurged &&
          current.isEmpty) {
        await controller.trash(current);
      }
    });
  }

  Future<void> _sample() => _run(() async {
    final controller = ref.read(notesProvider.notifier), owner = workspace;
    final note = practiceNote('writing');
    await controller.put(note, markEdited: false);
    if (mounted && controller.owner == owner) await _open(note);
  });

  void _select(Note note) {
    if (selectionBusy) return;
    HapticFeedback.mediumImpact();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      selected.contains(note.id)
          ? selected.remove(note.id)
          : selected.add(note.id);
      selectionMenu = SelectionMenu.actions;
    });
  }

  Future<void> _bulk(String action) async {
    if (selectionBusy) return;
    final controller = ref.read(notesProvider.notifier);
    final owner = controller.owner;
    final inTrash = section == 'Trash';
    final notes = ref
        .read(notesProvider)
        .where(
          (n) =>
              selected.contains(n.id) && !n.isPurged && n.isDeleted == inTrash,
        )
        .toList();
    if (notes.isEmpty) return;
    if (action == 'lock' && !inTrash) {
      await _lockSelection(notes, owner);
      return;
    }
    if (action == 'labels' && notes.any((n) => n.isLocked)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unlock encrypted notes to edit their labels.'),
        ),
      );
      return;
    }
    if (inTrash && action != 'restore' && action != 'purge') return;
    setState(() => selectionBusy = true);
    try {
      LabelEdits? edits;
      if (action == 'labels') {
        edits = await showNoteLabels(
          context,
          available: knownNoteLabels(controller.notes),
          notes: notes,
        );
        if (edits == null || edits.isEmpty) return;
      }
      if (action == 'purge' && !await _confirmPurge(notes.length)) return;
      if (!mounted || controller.owner != owner) return;
      await _run(() async {
        final pin = notes.any((n) => !n.isPinned);
        for (final snapshot in notes) {
          // Re-read after each disk write; never act on a restored/purged note or
          // apply a captured batch to another signed-in workspace.
          if (controller.owner != owner) return;
          final n = controller.notes
              .where((n) => n.id == snapshot.id)
              .firstOrNull;
          if (n == null || n.isPurged || n.isDeleted != inTrash) continue;
          if (action == 'labels' && edits != null) {
            final labels = edits.apply(n.labels);
            if (labels.length != n.labels.length ||
                labels.asMap().entries.any((e) => e.value != n.labels[e.key])) {
              await controller.put(n.copyWith(labels: labels));
            }
          }
          if (action == 'restore') {
            await controller.put(n.copyWith(isDeleted: false));
          }
          if (action == 'purge') await controller.purge(n);
          if (action == 'pin') await controller.put(n.copyWith(isPinned: pin));
          if (action == 'archive') {
            await controller.put(
              n.copyWith(isArchived: notes.any((entry) => !entry.isArchived)),
            );
          }
          if (action == 'delete') await controller.trash(n);
          if (action.startsWith('color:')) {
            await controller.put(n.copyWith(color: action.substring(6)));
          }
          if (action.startsWith('size:')) {
            await controller.put(
              n.copyWith(tileSize: TileSize.values.byName(action.substring(5))),
            );
          }
        }
        if (mounted) {
          setState(() {
            selected.clear();
            selectionMenu = SelectionMenu.actions;
          });
        }
      });
    } finally {
      if (mounted) setState(() => selectionBusy = false);
    }
  }

  Future<void> _lockSelection(List<Note> snapshots, String owner) async {
    if (owner == 'guest') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sign in with Google in Settings to enable master lock and recovery.',
          ),
        ),
      );
      return;
    }
    final plain = snapshots.where((n) => !n.isLocked).toList();
    if (plain.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selected notes are already locked.')),
      );
      return;
    }
    setState(() => selectionBusy = true);
    MasterGrant? grant;
    var count = 0;
    try {
      final manager = ref.read(vaultManagerProvider);
      grant = await requestMasterAccess(context, manager);
      if (grant == null || !mounted) return;
      setState(() => lockingNotes = true);
      final controller = ref.read(notesProvider.notifier);
      for (final snapshot in plain) {
        grant.check();
        if (!mounted || controller.owner != owner) break;
        final note = controller.notes
            .where((n) => n.id == snapshot.id)
            .firstOrNull;
        if (note == null || note.isLocked || note.isDeleted || note.isPurged) {
          continue;
        }
        VaultSession? session;
        try {
          session = await manager.protectWithMaster(
            note,
            grant,
            showLabel: true,
          );
          await manager.close(session);
          count++;
          if (mounted) setState(() => selected.remove(note.id));
        } on VaultProtectionException catch (failure) {
          // Retain the encrypted session on disk failure; normal privacy repair
          // can retry the save. Never discard a partially protected note.
          session = failure.session;
          await manager.close(session);
          rethrow;
        }
      }
      if (mounted) {
        setState(() => selected.clear());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$count ${count == 1 ? 'note' : 'notes'} locked with master PIN.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(
              '$count notes locked. Remaining notes were kept. ${VaultSetupFailure.from(VaultStage.encryption, e).message}',
            ),
          ),
        );
      }
    } finally {
      await grant?.close();
      if (mounted) {
        setState(() {
          selectionBusy = false;
          lockingNotes = false;
        });
      }
    }
  }

  Future<bool> _confirmPurge(int count) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            'Delete $count ${count == 1 ? 'note' : 'notes'} forever?',
          ),
          content: Text(
            count == 1
                ? 'This note cannot be recovered.'
                : 'These $count notes cannot be recovered.',
          ),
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
      ) ??
      false;

  Future<void> _export() => _run(() async {
    final notes = ref
        .read(notesProvider)
        .where((n) => !n.isPurged && !n.isDeleted)
        .toList();
    final markdown = notes.map(noteMarkdown).join('\n\n---\n\n');
    final media = <String, String>{};
    final owner = ref.read(notesProvider.notifier).owner;
    for (final note in notes) {
      for (final block in note.blocks) {
        if (block.image == null) continue;
        final file = await ref.read(
          noteImageFileProvider((
            owner: owner,
            noteId: note.id,
            image: block.image!,
          )).future,
        );
        if (file == null) {
          throw StateError('Open images online before exporting.');
        }
        media[block.image!.id] = file.path;
      }
    }
    if (ref.read(notesProvider.notifier).owner != owner) return;
    final file = File(
      '${(await getTemporaryDirectory()).path}/Scribefold-${DateTime.now().millisecondsSinceEpoch}.${media.isEmpty ? 'md' : 'zip'}',
    );
    if (media.isEmpty) {
      await file.writeAsString(markdown);
    } else {
      await ImageImporter.channel.invokeMethod('exportArchive', {
        'markdown': markdown,
        'output': file.path,
        'images': media,
      });
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType: media.isEmpty ? 'text/markdown' : 'application/zip',
          ),
        ],
        title: 'Scribefold · Markdown export',
      ),
    );
  });
  Future<void> _settings([
    SettingsSection section = SettingsSection.preferences,
  ]) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SettingsSheet(onExport: _export, initialSection: section),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen(notesProvider, (_, _) {
      final owner = ref.read(notesProvider.notifier).owner;
      if (owner == workspace) return;
      workspace = owner;
      searchIndex.clear();
      tileLayouts.clear();
      visibleNotes = const [];
      searchHits = {};
      search.clear();
      setState(() {
        query = '';
        parsedQuery = SearchQuery('');
        selected.clear();
        label = null;
        filter = 'all';
        section = 'Notes';
        selectionMenu = SelectionMenu.actions;
      });
    });
    // Autosave still persists every edit. The covered home route doesn't need
    // to measure and reorder the whole bento grid for every typed character.
    final all = editorOpen ? visibleNotes : ref.watch(notesProvider);
    if (!editorOpen) visibleNotes = all;
    _prepare(all);
    final labels = _labels, notes = _notes, pinned = _pinned, rest = _rest;
    final searching = !parsedQuery.isEmpty;
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: selected.isEmpty && section == 'Notes',
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || selectionBusy) return;
        if (selected.isNotEmpty) {
          setState(selected.clear);
        } else {
          _showFolder('Notes');
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final side = constraints.maxWidth > 700 ? 48.0 : 20.0;
              final inset =
                  side +
                  math.max(0.0, (constraints.maxWidth - side * 2 - 1160) / 2);
              return CustomScrollView(
                key: const ValueKey('home-scroll'),
                scrollCacheExtent: const ScrollCacheExtent.pixels(240),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(inset, 14, inset, 104),
                    sliver: SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (section != 'Notes')
                                    IconButton(
                                      tooltip: 'Back to notes',
                                      onPressed: () => _showFolder('Notes'),
                                      icon: const Icon(
                                        Icons.arrow_back_rounded,
                                      ),
                                    ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          section == 'Notes'
                                              ? 'My notes'
                                              : section == 'Locked'
                                              ? 'Locked notes'
                                              : section,
                                          style: TextStyle(
                                            fontSize: constraints.maxWidth < 360
                                                ? 28
                                                : 32,
                                            height: 1.1,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: -.8,
                                          ),
                                        ),
                                        Wrap(
                                          spacing: 12,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              '$_sectionCount ${_sectionCount == 1 ? 'note' : 'notes'}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                            _syncStatus(),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton.outlined(
                                    tooltip: 'Library tools',
                                    onPressed:
                                        selected.isEmpty &&
                                            !selectionBusy &&
                                            !editorOpen
                                        ? _showLibrary
                                        : null,
                                    icon: const Icon(Icons.folder_open_rounded),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton.filledTonal(
                                    tooltip: 'Settings and account',
                                    onPressed: _settings,
                                    icon: const Icon(Icons.settings_outlined),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: scheme.outlineVariant,
                                  ),
                                ),
                                child: TextField(
                                  key: const ValueKey('search'),
                                  controller: search,
                                  readOnly: selectionBusy,
                                  textInputAction: TextInputAction.search,
                                  onSubmitted: (_) => FocusManager
                                      .instance
                                      .primaryFocus
                                      ?.unfocus(),
                                  onChanged: _queryChanged,
                                  decoration: InputDecoration(
                                    prefixIcon: Icon(
                                      section == 'Locked'
                                          ? Icons.lock_outline_rounded
                                          : Icons.search_rounded,
                                      color: scheme.onSurfaceVariant,
                                      size: 20,
                                    ),
                                    hintText: section == 'Locked'
                                        ? 'Search locked note names'
                                        : 'Search notes',
                                    hintStyle: TextStyle(
                                      fontSize: 13,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 16,
                                    ),
                                    suffixIcon: query.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'Clear search',
                                            icon: const Icon(
                                              Icons.close,
                                              size: 20,
                                            ),
                                            onPressed: selectionBusy
                                                ? null
                                                : _clearSearch,
                                          ),
                                  ),
                                ),
                              ),

                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 8,
                                  bottom: 8,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: [
                                            ChoiceChip(
                                              showCheckmark: false,
                                              label: const Text('All'),
                                              selected:
                                                  filter == 'all' &&
                                                  label == null,
                                              onSelected: (_) =>
                                                  _filterChanged(() {
                                                    filter = 'all';
                                                    label = null;
                                                  }),
                                            ),
                                            const SizedBox(width: 8),
                                            ChoiceChip(
                                              showCheckmark: false,
                                              label: const Text('Pinned'),
                                              selected: filter == 'important',
                                              onSelected: (_) =>
                                                  _filterChanged(() {
                                                    filter = 'important';
                                                    label = null;
                                                  }),
                                            ),
                                            if (section != 'Locked') ...[
                                              const SizedBox(width: 8),
                                              ChoiceChip(
                                                showCheckmark: false,
                                                label: const Text('Tasks'),
                                                selected: filter == 'todo',
                                                onSelected: (_) =>
                                                    _filterChanged(() {
                                                      filter = 'todo';
                                                      label = null;
                                                    }),
                                              ),
                                              ...labels.map(
                                                (l) => Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 8,
                                                      ),
                                                  child: ChoiceChip(
                                                    showCheckmark: false,
                                                    label: Text(l),
                                                    selected: label == l,
                                                    onSelected: (v) =>
                                                        _filterChanged(() {
                                                          filter = 'all';
                                                          label = v ? l : null;
                                                        }),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (searching)
                          SliverToBoxAdapter(
                            child: _heading(
                              '${notes.length} ${notes.length == 1 ? 'result' : 'results'}',
                            ),
                          ),
                        if (notes.isEmpty)
                          SliverToBoxAdapter(child: _empty())
                        else if (searching)
                          _grid(notes)
                        else ...[
                          if (pinned.isNotEmpty) ...[
                            SliverToBoxAdapter(child: _heading('Pinned')),
                            _grid(pinned, packGaps: true),
                          ],
                          if (rest.isNotEmpty) ...[
                            if (pinned.isNotEmpty)
                              SliverToBoxAdapter(child: _heading('Recent')),
                            _grid(rest),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        floatingActionButton: NexaAnimatedSize(
          alignment: Alignment.centerRight,
          child: selected.isNotEmpty
              ? SizedBox(
                  width: math.min(
                    MediaQuery.sizeOf(context).width - 32,
                    section == 'Trash' ? 240 : 440,
                  ),
                  child: HomeSelectionPill(
                    count: selected.length,
                    menu: selectionMenu,
                    archived: section == 'Locked'
                        ? all
                              .where((n) => selected.contains(n.id))
                              .every((n) => n.isArchived)
                        : section == 'Archive',
                    lockedOnly: section == 'Locked',
                    trashed: section == 'Trash',
                    enabled: !selectionBusy,
                    working: lockingNotes,
                    allPinned: all
                        .where((n) => selected.contains(n.id))
                        .every((n) => n.isPinned),
                    color: _commonColor(all),
                    size: _commonSize(all),
                    onMenu: (menu) => setState(() => selectionMenu = menu),
                    onAction: _bulk,
                    onClear: () => setState(selected.clear),
                  ),
                )
              : !_canCreate
              ? const SizedBox.shrink()
              : FloatingActionButton.extended(
                  onPressed: _new,
                  tooltip: 'Create a note',
                  icon: const Icon(Icons.add_rounded, size: 22),
                  label: const Text('New note'),
                ),
        ),
      ),
    );
  }

  String? _commonColor(List<Note> notes) {
    final values = notes
        .where((n) => selected.contains(n.id))
        .map((n) => n.color)
        .toSet();
    return values.length == 1 ? values.single : null;
  }

  TileSize? _commonSize(List<Note> notes) {
    final values = notes
        .where((n) => selected.contains(n.id))
        .map((n) => n.tileSize)
        .toSet();
    return values.length == 1 ? values.single : null;
  }

  Widget _syncStatus() => _HomeSyncStatus(
    saveError: ref.read(notesProvider.notifier).error,
    onPressed: () => _settings(SettingsSection.account),
  );

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
  Widget _grid(List<Note> notes, {bool packGaps = false}) => LazyBentoGrid(
    notes: notes,
    packGaps: packGaps,
    cache: tileLayouts,
    layoutToken: parsedQuery,
    excerpt: (id) => searchHits[id]?.excerpt,
    cardBuilder: (context, note, index) => NoteCard(
      note: note,
      searchQuery: parsedQuery.isEmpty ? null : parsedQuery,
      searchHit: searchHits[note.id],
      selected: selected.contains(note.id),
      selectionMode: selected.isNotEmpty,
      onTap: () => _open(note),
      onLongPress: () => _select(note),
    ),
  );
  Widget _empty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Center(
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              !parsedQuery.isEmpty
                  ? Icons.search_off_rounded
                  : section == 'Locked'
                  ? Icons.lock_outline_rounded
                  : section == 'Trash'
                  ? Icons.delete_outline_rounded
                  : Icons.note_add_outlined,
              size: 32,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            !parsedQuery.isEmpty || label != null || filter != 'all'
                ? 'No matching notes'
                : section == 'Notes'
                ? 'No notes yet'
                : section == 'Locked'
                ? 'No locked notes yet'
                : section == 'Archive'
                ? 'No archived notes'
                : 'Trash is empty',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Text(
            !parsedQuery.isEmpty || label != null || filter != 'all'
                ? 'Try another search or label.'
                : section == 'Notes'
                ? 'Keep your writing and lists here.'
                : section == 'Locked'
                ? 'Select notes on Home and tap the lock to protect them.'
                : section == 'Trash'
                ? 'Deleted notes stay here for 30 days.'
                : 'Long-press a note to archive it.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (!parsedQuery.isEmpty || label != null || filter != 'all') ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                if (label != null || filter != 'all')
                  TextButton(
                    onPressed: selectionBusy
                        ? null
                        : () => _filterChanged(() {
                            label = null;
                            filter = 'all';
                          }),
                    child: const Text('Reset filters'),
                  ),
                if (!parsedQuery.isEmpty)
                  TextButton(
                    onPressed: selectionBusy ? null : _clearSearch,
                    child: const Text('Clear search'),
                  ),
              ],
            ),
          ] else if (section == 'Notes') ...[
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: selectionBusy ? null : _new,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create a note'),
                ),
                TextButton(
                  onPressed: _sample,
                  child: const Text('Try a sample note'),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

/// Sync notifications repaint only the indicator, not the measured bento grid.
class _HomeSyncStatus extends ConsumerWidget {
  final String? saveError;
  final VoidCallback onPressed;
  const _HomeSyncStatus({required this.saveError, required this.onPressed});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final message = saveError ?? account.message;
    final saveFailed = saveError != null;
    final scheme = Theme.of(context).colorScheme;
    final color = saveFailed || account.phase == SyncPhase.error
        ? scheme.error
        : scheme.onSurfaceVariant;
    return Tooltip(
      message:
          message ??
          (account.user == null
              ? 'Saved on this device. Sign in for cloud backup.'
              : 'Google account: ${account.user!.email}'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(30),
          child: Container(
            constraints: const BoxConstraints(minHeight: NexaUi.controlSize),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  account.phase == SyncPhase.synced
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_outlined,
                  size: 15,
                  color: color,
                ),
                const SizedBox(width: 6),
                Text(
                  saveFailed ? 'Save issue' : account.status,
                  style: TextStyle(fontSize: 12, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
