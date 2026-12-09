import 'dart:async';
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
import '../../settings/preferences.dart';
import '../../settings/account_controller.dart';
import '../../help/domain/help_guides.dart';
import '../application/notes_controller.dart';
import '../application/trash_expiry.dart';
import '../application/sync_engine.dart' show SyncPhase;
import '../data/markdown_export.dart';
import '../domain/document_find.dart';
import '../domain/note.dart';
import '../domain/note_labels.dart';
import '../domain/search_query.dart';
import '../domain/note_search.dart';
import 'note_editor.dart';
import '../../security/presentation/password_dialog.dart';
import '../../security/presentation/master_lock.dart';
import '../../security/application/vault_failure.dart';
import '../../security/application/locked_card_tags.dart';
import '../../security/application/vault_manager.dart';
import 'note_card.dart';
import 'lazy_bento_grid.dart';
import 'home_selection_pill.dart';
import 'note_labels_sheet.dart';
import 'templates_sheet.dart';
import 'manage_labels_sheet.dart';
import 'library_menu_button.dart';
import '../application/saved_views.dart';
import 'saved_views_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String query = '', section = 'Notes';
  bool pinnedOnly = false, tasksOnly = false;
  Set<String> activeLabels = const {};
  SavedView? activeView;
  List<SavedView> savedViews = const [];
  bool get hasFilters => pinnedOnly || tasksOnly || activeLabels.isNotEmpty;
  final selected = <String>{};
  final tileLayouts = NoteLayoutCache();
  bool editorOpen = false;
  bool showNewNoteHint = false;
  static const newNoteHintSeen = 'new_note_hint_seen';
  List<Note> visibleNotes = const [];
  SelectionMenu selectionMenu = SelectionMenu.actions;
  bool selectionBusy = false, lockingNotes = false;
  final search = TextEditingController();
  final homeScroll = ScrollController();
  final searchIndex = NoteSearchIndex();
  late String workspace;
  SearchQuery parsedQuery = SearchQuery('');
  Map<String, NoteSearchHit> searchHits = {};
  List<Note>? _preparedSource;
  Object? _preparedFilter;
  List<String> _labels = [];
  Map<String, List<String>> _cardTags = const {};
  List<Note> _notes = [], _pinned = [], _rest = [];
  int _sectionCount = 0;
  bool get _canCreate => section != 'Trash' && section != 'Locked';

  void _prepare(List<Note> all) {
    final key = (
      section,
      pinnedOnly,
      tasksOnly,
      activeLabels,
      parsedQuery,
      _cardTags,
    );
    if (_preparedFilter == key && listEquals(_preparedSource, all)) return;
    if (!identical(_preparedSource, all)) {
      tileLayouts.retain({
        for (final n in all)
          if (!n.isPurged) n.id,
      });
    }
    _preparedSource = all;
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
    _labels = sectionNotes.expand(_labelsFor).toSet().toList()..sort();
    if (activeView == null &&
        activeLabels.any((tag) => !_labels.contains(tag))) {
      activeLabels = activeLabels.intersection(_labels.toSet());
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    }
    _preparedFilter = (
      section,
      pinnedOnly,
      tasksOnly,
      activeLabels,
      parsedQuery,
      _cardTags,
    );
    final candidates =
        sectionNotes
            .where(
              (n) =>
                  (!pinnedOnly || n.isPinned) &&
                  (!tasksOnly || n.taskCount > 0) &&
                  (activeLabels.isEmpty ||
                      activeLabels.every(_labelsFor(n).contains)),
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

  List<String> _labelsFor(Note note) {
    if (!note.isLocked) return note.labels;
    if (section == 'Trash') return const [];
    return labelsForLockedCard(note, _cardTags);
  }

  void _queryChanged(String value) {
    setState(() {
      query = value;
      showNewNoteHint = false;
      parsedQuery = SearchQuery(value);
      activeView = null;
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
      activeView = null;
      change();
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    });
  }

  @override
  void initState() {
    super.initState();
    workspace = ref.read(notesProvider.notifier).owner;
    savedViews = _readSavedViews();
    final preferences = ref.read(preferencesProvider);
    showNewNoteHint =
        preferences.getBool(newNoteHintSeen) != true &&
        ref.read(notesProvider).every((note) => note.isPurged);
    if (showNewNoteHint) unawaited(preferences.setBool(newNoteHintSeen, true));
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
    homeScroll.dispose();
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
      _resetFilters();
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    });
  }

  void _resetFilters() {
    pinnedOnly = tasksOnly = false;
    activeLabels = const {};
    activeView = null;
  }

  List<SavedView> _readSavedViews() =>
      SavedViews(ref.read(preferencesProvider), workspace).read();

  Future<void> _savedViews() async {
    final owner = workspace;
    final view = await showSavedViews(
      context,
      SavedView(
        folder: section,
        query: query,
        pinned: pinnedOnly,
        tasks: tasksOnly,
        labels: activeLabels,
      ),
    );
    if (!mounted || owner != workspace) return;
    setState(() => savedViews = _readSavedViews());
    if (view != null) _applySavedView(view);
  }

  void _applySavedView(SavedView view) {
    if (selectionBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      section = view.folder;
      query = view.query;
      search.text = view.query;
      parsedQuery = SearchQuery(view.query);
      pinnedOnly = view.pinned;
      tasksOnly = view.tasks;
      activeLabels = view.labels;
      activeView = view;
      selected.clear();
      selectionMenu = SelectionMenu.actions;
    });
  }

  Future<void> _openLibraryItem(String choice) async {
    if (!mounted || selectionBusy || editorOpen) return;
    switch (choice) {
      case 'views':
        await _savedViews();
      case 'templates':
        await _fromTemplate();
      case 'labels':
        await showManageLabels(context);
        if (mounted) {
          setState(() {
            activeLabels = const {};
            activeView = null;
            _preparedSource = null;
          });
        }
      default:
        _showFolder(choice);
    }
  }

  Future<void> _fromTemplate() => _run(() async {
    final controller = ref.read(notesProvider.notifier),
        owner = ref.read(notesProvider.notifier).owner;
    final item = await showTemplates(context);
    if (item == null || !mounted || controller.owner != owner) return;
    final note = item.instantiate().copyWith(
      labels: {...item.labels, ...activeLabels}.toList(),
    );
    await controller.put(note, markEdited: false);
    if (mounted && controller.owner == owner) await _open(note);
  });

  Future<void> _new() => _run(() async {
    if (showNewNoteHint) setState(() => showNewNoteHint = false);
    FocusManager.instance.primaryFocus?.unfocus();
    final note = await ref
        .read(notesProvider.notifier)
        .create(labels: activeLabels.toList());
    HapticFeedback.lightImpact();
    if (mounted) await _open(note, fromCreateButton: true);
  });

  Future<void> _open(
    Note note, {
    HomeSearchLine? searchLine,
    bool fromCreateButton = false,
  }) async {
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
    final returnOffset = homeScroll.hasClients ? homeScroll.offset : null;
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
        pageBuilder: (_, _, _) => NoteEditor(
          noteId: note.id,
          session: session,
          homeSearchLine: note.isLocked ? null : searchLine,
        ),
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
            fromCreateButton: fromCreateButton,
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
    if (returnOffset != null &&
        ref.read(notesProvider.notifier).owner == owner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            editorOpen ||
            !homeScroll.hasClients ||
            ref.read(notesProvider.notifier).owner != owner) {
          return;
        }
        final position = homeScroll.position;
        final offset = returnOffset.clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if (!position.isScrollingNotifier.value &&
            (position.pixels - offset).abs() > .5) {
          homeScroll.jumpTo(offset);
        }
      });
    }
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
    ref.listen(notesProvider, (_, next) {
      final owner = ref.read(notesProvider.notifier).owner;
      if (owner == workspace) {
        if (selected.isNotEmpty) {
          final available = {
            for (final note in next)
              if (!note.isPurged) note.id,
          };
          if (!available.containsAll(selected)) {
            setState(() => selected.retainAll(available));
          }
        }
        return;
      }
      workspace = owner;
      savedViews = _readSavedViews();
      searchIndex.clear();
      tileLayouts.clear();
      visibleNotes = const [];
      searchHits = {};
      search.clear();
      setState(() {
        query = '';
        parsedQuery = SearchQuery('');
        selected.clear();
        _resetFilters();
        section = 'Notes';
        selectionMenu = SelectionMenu.actions;
      });
    });
    // Autosave still persists every edit. The covered home route doesn't need
    // to measure and reorder the whole bento grid for every typed character.
    final all = editorOpen ? visibleNotes : ref.watch(notesProvider);
    if (!editorOpen) visibleNotes = all;
    _cardTags = section != 'Trash' && all.any((note) => note.isLocked)
        ? ref.watch(lockedCardTagsProvider(workspace)).value ?? const {}
        : const {};
    _prepare(all);
    final labels = {..._labels, ...activeLabels};
    final notes = _notes, pinned = _pinned, rest = _rest;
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
        resizeToAvoidBottomInset: !editorOpen,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final side = constraints.maxWidth > 700 ? 48.0 : 20.0;
              final titleSize = constraints.maxWidth < 360 ? 28.0 : 32.0;
              const titleLineHeight = 1.1;
              final titleHeight =
                  MediaQuery.textScalerOf(context).scale(titleSize) *
                  titleLineHeight;
              final inset =
                  side +
                  math.max(0.0, (constraints.maxWidth - side * 2 - 1160) / 2);
              return CustomScrollView(
                key: const ValueKey('home-scroll'),
                controller: homeScroll,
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
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          height: titleHeight,
                                          child: FittedBox(
                                            alignment:
                                                AlignmentDirectional.topStart,
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              section == 'Notes'
                                                  ? 'My notes'
                                                  : section == 'Locked'
                                                  ? 'Locked notes'
                                                  : section,
                                              maxLines: 1,
                                              style: TextStyle(
                                                fontSize: titleSize,
                                                height: titleLineHeight,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: -.8,
                                              ),
                                            ),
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
                                  if (section != 'Notes') ...[
                                    NexaToolbarIconButton(
                                      label: 'Back to notes',
                                      icon: Icons.arrow_back_rounded,
                                      foreground: scheme.onSurface,
                                      onPressed: () => _showFolder('Notes'),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  NexaToolbarIconButton(
                                    label: 'Settings and account',
                                    icon: Icons.settings_outlined,
                                    foreground: scheme.onSurface,
                                    fill: scheme.surfaceContainerHigh,
                                    onPressed: _settings,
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
                                      size: NexaUi.iconSize,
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
                                    suffixIcon: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 4,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (query.isNotEmpty)
                                            NexaToolbarIconButton(
                                              label: 'Clear search',
                                              icon: Icons.close_rounded,
                                              foreground:
                                                  scheme.onSurfaceVariant,
                                              onPressed: selectionBusy
                                                  ? null
                                                  : _clearSearch,
                                            ),
                                          SizedBox(
                                            height: 22,
                                            child: VerticalDivider(
                                              width: 1,
                                              thickness: 1,
                                              color: scheme.outlineVariant,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          LibraryMenuButton(
                                            activeFolder: section,
                                            canUseTemplates: _canCreate,
                                            enabled:
                                                selected.isEmpty &&
                                                !selectionBusy &&
                                                !editorOpen,
                                            onSelected: _openLibraryItem,
                                          ),
                                        ],
                                      ),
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
                                                  !hasFilters &&
                                                  activeView == null,
                                              onSelected: (_) =>
                                                  _filterChanged(_resetFilters),
                                            ),
                                            const SizedBox(width: 8),
                                            ChoiceChip(
                                              showCheckmark: false,
                                              label: const Text('Pinned'),
                                              selected: pinnedOnly,
                                              onSelected: (value) =>
                                                  _filterChanged(
                                                    () => pinnedOnly = value,
                                                  ),
                                            ),
                                            if (section != 'Locked') ...[
                                              const SizedBox(width: 8),
                                              ChoiceChip(
                                                showCheckmark: false,
                                                label: const Text('Tasks'),
                                                selected: tasksOnly,
                                                onSelected: (value) =>
                                                    _filterChanged(
                                                      () => tasksOnly = value,
                                                    ),
                                              ),
                                            ],
                                            for (final view in savedViews) ...[
                                              const SizedBox(width: 8),
                                              _HomeLabelChip(
                                                label: view.name,
                                                isSavedView: true,
                                                selected:
                                                    activeView?.id == view.id,
                                                onSelected: (_) =>
                                                    _applySavedView(view),
                                              ),
                                            ],
                                            for (final tag in labels) ...[
                                              const SizedBox(width: 8),
                                              _HomeLabelChip(
                                                label: tag,
                                                selected: activeLabels.contains(
                                                  tag,
                                                ),
                                                onSelected: (value) =>
                                                    _filterChanged(() {
                                                      activeLabels = value
                                                          ? {
                                                              ...activeLabels,
                                                              tag,
                                                            }
                                                          : activeLabels
                                                                .difference({
                                                                  tag,
                                                                });
                                                    }),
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
                    section == 'Trash'
                        ? 200
                        : selectionMenu == SelectionMenu.actions
                        ? 352
                        : 440,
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
              : Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomRight,
                  children: [
                    NexaNoteAction(onPressed: _new),
                    if (showNewNoteHint &&
                        section == 'Notes' &&
                        !searching &&
                        !editorOpen &&
                        all.every((note) => note.isPurged))
                      const Positioned(
                        right: 14,
                        bottom: 62,
                        child: _NewNoteHint(),
                      ),
                  ],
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
  Widget _grid(List<Note> notes, {bool packGaps = false}) {
    final inTrash = section == 'Trash';
    final now = inTrash ? ref.watch(trashClockProvider) : null;
    final retention = inTrash ? ref.watch(trashRetentionProvider) : 0;
    return LazyBentoGrid(
      notes: notes,
      packGaps: packGaps,
      cache: tileLayouts,
      layoutToken: parsedQuery,
      excerpt: (id) => searchHits[id]?.excerpt,
      cardBuilder: (context, note, index) => NoteCard(
        note: note,
        searchQuery: parsedQuery.isEmpty ? null : parsedQuery,
        searchHit: searchHits[note.id],
        visibleLockedLabels: note.isLocked
            ? [
                ..._labelsFor(note).where(activeLabels.contains),
                ..._labelsFor(note)
                    .where((value) => !activeLabels.contains(value)),
              ]
            : const [],
        selected: selected.contains(note.id),
        selectionMode: selected.isNotEmpty,
        trashDaysLeft: now == null
            ? null
            : note.trashDaysRemaining(now, retention),
        onTap: () => _open(note, searchLine: searchHits[note.id]?.line),
        onLongPress: () => _select(note),
      ),
    );
  }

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
            !parsedQuery.isEmpty || hasFilters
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
            !parsedQuery.isEmpty || hasFilters
                ? 'Try another search or label.'
                : section == 'Notes'
                ? 'Keep your writing and lists here.'
                : section == 'Locked'
                ? 'Select notes on Home and tap the lock to protect them.'
                : section == 'Trash'
                ? 'Deleted notes stay here for ${ref.watch(trashRetentionProvider)} days.'
                : 'Long-press a note to archive it.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (!parsedQuery.isEmpty || hasFilters) ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                if (hasFilters)
                  TextButton(
                    onPressed: selectionBusy
                        ? null
                        : () => _filterChanged(_resetFilters),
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

class _NewNoteHint extends StatelessWidget {
  const _NewNoteHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = colors.surfaceContainerHighest.withValues(alpha: .50);

    Widget dot(double size) => DecoratedBox(
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: SizedBox.square(dimension: size),
    );

    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        duration: NexaMotion.duration(context, NexaMotion.open),
        curve: NexaMotion.curve,
        tween: Tween(begin: 0, end: 1),
        builder: (context, value, child) => NexaAnchorReveal(
          animation: AlwaysStoppedAnimation(value),
          child: child!,
        ),
        child: Semantics(
          liveRegion: true,
          child: Column(
            key: const ValueKey('new-note-hint'),
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: fill,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  child: Text(
                    'Start your first note',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant.withValues(alpha: .80),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Padding(padding: const EdgeInsets.only(right: 20), child: dot(7)),
              const SizedBox(height: 2),
              Padding(padding: const EdgeInsets.only(right: 15), child: dot(4)),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeLabelChip extends StatelessWidget {
  const _HomeLabelChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.isSavedView = false,
  });

  final String label;
  final bool selected, isSavedView;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeView = isSavedView && selected;
    final foreground = activeView
        ? scheme.onPrimary
        : selected
        ? scheme.primary
        : scheme.onSurfaceVariant;
    final icon = isSavedView
        ? (selected ? Icons.bookmark_rounded : Icons.bookmark_border_rounded)
        : Icons.tag_rounded;
    return ChoiceChip(
      showCheckmark: false,
      color: WidgetStatePropertyAll(
        activeView ? scheme.primary : scheme.surfaceContainerLow,
      ),
      side: BorderSide(
        color: selected
            ? scheme.primary
            : scheme.outlineVariant.withValues(alpha: .65),
      ),
      avatar: Icon(icon, size: 14, color: foreground),
      avatarBoxConstraints: const BoxConstraints.tightFor(
        width: 14,
        height: 16,
      ),
      tooltip: isSavedView ? 'Saved view · $label' : 'Tag · $label',
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        color: foreground,
        fontWeight: activeView ? FontWeight.w600 : null,
      ),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 132),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      selected: selected,
      onSelected: onSelected,
    );
  }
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
