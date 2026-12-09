import 'package:clock/clock.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../settings/account_controller.dart';
import '../../history/presentation/history_sheet.dart';

import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../app/visuals.dart';
import '../../../app/motion.dart';
import '../application/notes_controller.dart';
import '../application/sync_issue.dart';
import '../application/block_split.dart';
import '../domain/note.dart';
import '../domain/note_calendar.dart';
import '../../settings/preferences.dart';
import '../domain/note_structure.dart';
import '../domain/block_merge.dart';
import '../../sharing/domain/imported_blocks.dart';
import 'block_tools.dart';
import 'slash_block_menu.dart';
import 'formatting_toolbar.dart';
import 'block_editor_tile.dart';
import 'details_block.dart';
import 'block_text_controller.dart';
import 'editor_selection_controls.dart';
import 'block_list_layout.dart';
import '../domain/login_details.dart';
import '../domain/note_details.dart';
import 'login_search_sheet.dart';
import 'note_link_dialog.dart';
import 'note_navigation.dart';
import 'inline_presentation.dart';
import '../../help/presentation/help_center.dart';
import '../../help/domain/help_guides.dart';
import 'templates_sheet.dart';
import '../application/block_clipboard.dart';
import 'block_copy_button.dart';
import 'block_drag_feedback.dart';
import 'note_labels_sheet.dart';
import 'table_block.dart';
import '../domain/note_table.dart';
import '../domain/note_labels.dart';
import '../domain/document_find.dart';
import 'document_find_highlights.dart';
import 'document_find_bar.dart';
import 'backlinks_sheet.dart';
import '../../reminders/application/reminder_service.dart';
import '../../reminders/domain/note_reminder.dart';
import '../../reminders/presentation/reminders_sheet.dart';
import 'document_find_navigation.dart';
import 'note_outline_sheet.dart';
import '../../images/application/image_importer.dart';
import '../../images/presentation/image_source_sheet.dart';
import '../../images/application/image_loader.dart';
import '../../security/application/vault_manager.dart';
import '../../security/application/vault_failure.dart';
import '../../security/presentation/master_lock.dart';
import '../../security/presentation/password_dialog.dart';
import '../../security/presentation/vault_history_sheet.dart';

class NoteEditor extends ConsumerStatefulWidget {
  final String noteId;
  final VaultSession? session;
  final int navigationDepth;
  final HomeSearchLine? homeSearchLine;
  const NoteEditor({
    super.key,
    required this.noteId,
    this.session,
    this.navigationDepth = 0,
    this.homeSearchLine,
  });
  @override
  ConsumerState<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends ConsumerState<NoteEditor>
    with WidgetsBindingObserver {
  late Note note;
  VaultSession? vaultSession;
  VaultManager? vaultManager;
  bool privacyBusy = false, leaving = false;
  late String workspace;
  late TextEditingController title;
  final titleFocus = FocusNode();
  final titleBoxKey = GlobalKey();
  BlockListLayout? _listLayout;
  List<NoteBlock> _layoutBlocks = const [];
  (double, TextScaler, TextDirection)? _layoutContext;
  final controllers = <String, BlockTextController>{};
  final focuses = <String, FocusNode>{};
  final scrolls = <String, ScrollController>{};
  final editorKeys = <String, GlobalKey<q.EditorState>>{};
  final selectionControls = <String, EditorSelectionControls>{};
  final tableKeys = <String, GlobalKey<TableBlockState>>{};
  TableBlockState? get tableEditor => tableKeys[active]?.currentState;
  BlockTextController? get editingController =>
      tableEditor?.controller ?? controllers[active];
  FocusNode? get editingFocus => tableEditor?.focus ?? focuses[active];
  GlobalKey<q.EditorState>? get editingKey =>
      tableEditor?.editorKey ?? editorKeys[active];
  final findInput = TextEditingController();
  final findFocus = FocusNode();
  final findBlockKeys = <String, GlobalKey>{};
  bool findOpen = false;
  String findLastQuery = '';
  DocumentFindIndex? findIndex;
  DocumentFindResult? homeSearchResult;
  DocumentFindResult findResults = DocumentFindResult(const []);
  int findSelected = 0, findGeneration = 0;
  Timer? findDebounce;
  DocumentFindMatch? get findCurrent =>
      findResults.matches.isEmpty ? null : findResults.matches[findSelected];
  final pageScroll = ScrollController();
  ({String id, double offset, int revision})? _outlineJump;
  final viewportKey = GlobalKey();
  bool revealScheduled = false;
  double keyboardInset = 0;
  Timer? keyboardRevealTimer;
  Future<void>? caretScroll;
  final undoStack = <Note>[], redoStack = <Note>[];
  String? active;
  String? selectedBlock;
  static const _selectBlockAction = CustomSemanticsAction(
    label: 'Select block',
  );
  ({String id, int start, int end, String query})? slash;
  final slashStackKey = GlobalKey();
  final slashAnchor = ValueNotifier<Rect?>(null);
  bool slashAnchorPending = false;
  bool changing = false, saving = false;
  bool linkTapMayOpen = true;
  PillMenu menu = PillMenu.root;
  final _menuHistory = <PillMenu>[];
  BlockTypeGroup? _pickerGroup;
  final toolbarKey = GlobalKey();
  final toolbarSurfaceKey = GlobalKey();
  final paperKey = GlobalKey();
  Size? viewSize;
  double revealTail = 0;
  String? draggingId;
  String? importingImage;
  bool choosingImage = false;
  bool deleteHover = false, droppingDelete = false;
  bool copyHover = false, droppingCopy = false;
  final dragMotion = ValueNotifier(const BlockDragMotion());
  Offset dragStart = Offset.zero;
  String blockNotice = '';
  bool blockNoticeCanPaste = false;
  Timer? blockNoticeTimer;
  bool showBlockNotice = false;
  String? saveError;
  int saveRevision = 0, epoch = 0;
  bool boundaryPending = false, selectionAtPointerDown = false;
  int loginCollapseToken = 0;
  ({
    String id,
    GlobalKey key,
    TextEditingController controller,
    FocusNode focus,
  })?
  loginCaret;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    pageScroll.addListener(_scheduleSlashAnchor);
    workspace = ref.read(notesProvider.notifier).owner;
    vaultSession = widget.session;
    if (vaultSession != null) vaultManager = ref.read(vaultManagerProvider);
    note =
        vaultSession?.current ??
        ref.read(notesProvider).firstWhere((n) => n.id == widget.noteId);
    ref.read(notesProvider.notifier).beginEditing(note.id);
    if (widget.homeSearchLine case final line? when vaultSession == null) {
      final match = DocumentFindIndex(note).resolveHomeLine(line);
      if (match != null) {
        homeSearchResult = DocumentFindResult([match]);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(
            _revealMatch(
              match,
              () =>
                  mounted &&
                  homeSearchResult != null &&
                  !findOpen &&
                  ref.read(notesProvider.notifier).owner == workspace,
              animate: false,
            ),
          );
        });
      }
    }
    title = FindTitleController(text: note.title);
    findInput.addListener(_queueFind);
    title.addListener(() {
      if (titleFocus.hasFocus) _scheduleCaretReveal();
      if (!changing && title.text != note.title) {
        _edit(note.copyWith(title: title.text));
      }
    });
    _setup();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && note.isEmpty && note.blocks.isNotEmpty) {
        if ([
          BlockKind.login,
          BlockKind.details,
          BlockKind.image,
          BlockKind.table,
          BlockKind.calendar,
        ].contains(note.blocks.first.kind)) {
          setState(() => active = note.blocks.first.id);
        } else {
          focuses[note.blocks.first.id]?.requestFocus();
        }
      }
    });
  }

  // Construct only a small initial window. Off-screen blocks create their
  // controller on demand, avoiding a burst of Quill documents on note opening.
  void _setup() {
    for (final block in note.blocks.take(8)) {
      _setupBlock(block);
    }
  }

  void _setupBlock(NoteBlock b) {
    if (controllers.containsKey(b.id)) return;
    final controller = BlockTextController(
      b,
      onBoundaryBackspace: () {
        if (boundaryPending) return;
        boundaryPending = true;
        scheduleMicrotask(() {
          boundaryPending = false;
          if (mounted) _backspaceAtStart(b.id);
        });
      },
    );
    if (b.kind == BlockKind.table) {
      tableKeys.putIfAbsent(b.id, () => GlobalKey<TableBlockState>());
    }
    controllers[b.id] = controller;
    selectionControls[b.id] = EditorSelectionControls();
    editorKeys[b.id] = GlobalKey<q.EditorState>(debugLabel: 'editor-${b.id}');
    focuses[b.id] = FocusNode()
      ..addListener(() {
        if (!mounted) return;
        setState(() {
          if (focuses[b.id]?.hasFocus == true) {
            if (selectedBlock != null) menu = PillMenu.root;
            active = b.id;
            selectedBlock = null;
          }
          if (slash?.id == b.id && focuses[b.id]?.hasFocus != true) {
            slash = null;
          }
        });
        if (focuses[b.id]?.hasFocus == true) {
          _scheduleCaretReveal();
        } else {
          _collapseSelection(controller);
        }
      });
    scrolls[b.id] = ScrollController();
    controller.addListener(() => _blockChanged(b.id));
    controller.onReplaceText = (index, length, data) {
      final current = note.blocks.where((x) => x.id == b.id).firstOrNull;
      // Shift+Enter stays inside the current block without the double-Enter exit.
      if (HardwareKeyboard.instance.isShiftPressed) {
        return true;
      }
      if (!changing &&
          current != null &&
          [
            BlockKind.paragraph,
            BlockKind.heading1,
            BlockKind.heading2,
            BlockKind.heading3,
            BlockKind.code,
            BlockKind.quote,
            BlockKind.callout,
          ].contains(current.kind) &&
          data == '\n') {
        final raw = controller.contentText;
        // An initially empty Text block can still make deliberate blank
        // space. Its next Enter exits just like a filled multiline block.
        if (raw == '\n' && current.kind == BlockKind.paragraph) return true;
        if (length == 0 &&
            index == controller.document.length - 1 &&
            (raw == '\n' || raw.endsWith('\n\n'))) {
          scheduleMicrotask(() {
            if (!mounted) return;
            if (raw == '\n') {
              _kind(b.id, BlockKind.paragraph);
              return;
            }
            final blocks = [...note.blocks];
            final at = blocks.indexWhere((x) => x.id == b.id);
            if (at < 0) return;
            final document = q.Document.fromJson(controller.contentDelta);
            // Remove only the trailing blank line used to request an exit.
            // Earlier blank lines, indentation and inline styles stay intact.
            blocks[at] = current.copyWith(
              delta: document.toDelta().slice(0, document.length - 1).toJson(),
            );
            final next = NoteBlock(depth: current.depth);
            blocks.insert(subtreeEnd(blocks, at), next);
            _rebuild(note.copyWith(blocks: blocks), focus: next.id);
          });
          return false;
        }
        return true;
      }
      if (!changing &&
          data == '\n' &&
          length == 0 &&
          current != null &&
          current.kind != BlockKind.code) {
        if (current.text.isEmpty &&
            [
              BlockKind.bullet,
              BlockKind.numbered,
              BlockKind.checklist,
            ].contains(current.kind)) {
          scheduleMicrotask(() {
            if (mounted) {
              if (current.depth > 0) {
                final at = note.blocks.indexWhere((x) => x.id == b.id);
                final parent = note.blocks
                    .take(at)
                    .where((x) => x.depth == current.depth - 1)
                    .lastOrNull;
                final blocks = changeDepth(note.blocks, at, -1).toList();
                blocks[at] = blocks[at].copyWith(
                  kind: parent?.kind ?? BlockKind.paragraph,
                );
                _rebuild(note.copyWith(blocks: blocks), focus: b.id);
              } else {
                _kind(b.id, BlockKind.paragraph);
              }
            }
          });
          return false;
        }
        // Split the delta, preserving inline formatting on both sides of the caret.
        scheduleMicrotask(() {
          if (!mounted) return;
          final delta = controller.document.toDelta().slice(1);
          final before = delta.slice(0, index - 1).toJson();
          before.add({'insert': '\n'});
          final after = delta.slice(index - 1).toJson();
          final next = NoteBlock(
            depth: current.depth,
            kind:
                [
                  BlockKind.bullet,
                  BlockKind.numbered,
                  BlockKind.checklist,
                ].contains(current.kind)
                ? current.kind
                : BlockKind.paragraph,
            delta: after,
          );
          final blocks = [...note.blocks];
          final at = blocks.indexWhere((x) => x.id == b.id);
          if (at < 0) return;
          blocks[at] = current.copyWith(delta: before);
          blocks.insert(subtreeEnd(blocks, at), next);
          _rebuild(note.copyWith(blocks: blocks), focus: next.id);
        });
        return false;
      }
      return true;
    };
  }

  void _collapseSelection(BlockTextController controller) {
    if (!mounted ||
        !controllers.containsValue(controller) ||
        controller.selection.isCollapsed) {
      return;
    }
    // Quill normally requests the keyboard on controller selection changes.
    // Dismissing a range must not focus its old block again or queue caret work.
    final ignored = controller.ignoreFocusOnTextChange;
    controller.ignoreFocusOnTextChange = true;
    try {
      controller.updateSelection(
        TextSelection.collapsed(offset: controller.selection.extentOffset),
        q.ChangeSource.local,
      );
    } finally {
      controller.ignoreFocusOnTextChange = ignored;
    }
  }

  void _blockChanged(String id) {
    if (changing || !mounted) return;
    if (focuses[id]?.hasFocus == true) _scheduleCaretReveal();
    final index = note.blocks.indexWhere((b) => b.id == id);
    if (index < 0) return;
    final controller = controllers[id]!;
    final delta = controller.contentDelta;
    if (jsonEncode(delta) == jsonEncode(note.blocks[index].delta)) {
      if (active == id) {
        // Keep the menu tied to the command line when the caret moves.
        setState(() {
          if (slash?.id == id && slash != _slashAt(id, controller)) {
            slash = null;
          }
        });
      }
      return;
    }
    final raw = controller.contentText;
    final shortcut = markdownKinds.entries
        .where((e) => raw == '${e.key}\n')
        .firstOrNull;
    if (shortcut != null && note.blocks[index].kind == BlockKind.paragraph) {
      final blocks = [...note.blocks];
      blocks[index] = blocks[index].copyWith(
        kind: shortcut.value,
        delta: [
          {'insert': '\n'},
        ],
      );
      scheduleMicrotask(() {
        if (mounted) _rebuild(note.copyWith(blocks: blocks), focus: id);
      });
      return;
    }
    final blocks = [...note.blocks];
    blocks[index] = blocks[index].copyWith(delta: delta);
    _edit(note.copyWith(blocks: blocks));
    if (focuses[id]?.hasFocus == true) {
      if (slash == null) slashAnchor.value = null;
      setState(() {
        slash = blocks[index].kind == BlockKind.paragraph
            ? _slashAt(id, controller)
            : null;
        if (slash != null) menu = PillMenu.root;
      });
      _scheduleSlashAnchor();
    }
  }

  ({String id, int start, int end, String query})? _slashAt(
    String id,
    BlockTextController controller,
  ) {
    final selection = controller.selection;
    final text = controller.contentText;
    final offset = selection.extentOffset - 1;
    if (!selection.isCollapsed || offset < 1 || offset >= text.length) {
      return null;
    }
    final start = text.lastIndexOf('\n', offset - 1) + 1;
    final end = text.indexOf('\n', offset);
    if (end != offset) return null;
    final command = text.substring(start, end);
    if (!RegExp(r'^/[a-zA-Z0-9-]*$').hasMatch(command)) return null;
    return (id: id, start: start, end: end, query: command.substring(1));
  }

  void _scheduleSlashAnchor() {
    if (slash == null || slashAnchorPending) return;
    slashAnchorPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      slashAnchorPending = false;
      if (mounted && slash != null) slashAnchor.value = _slashCaret();
    });
  }

  Rect? _slashCaret() {
    final id = slash?.id;
    final host = slashStackKey.currentContext?.findRenderObject();
    final render = editorKeys[id]?.currentState?.renderEditor;
    final selection = controllers[id]?.selection;
    if (host is! RenderBox ||
        render == null ||
        !render.attached ||
        !render.hasSize ||
        selection == null) {
      return null;
    }
    final caret = render.getLocalRectForCaret(selection.extent);
    return Rect.fromPoints(
      render.localToGlobal(caret.topLeft, ancestor: host),
      render.localToGlobal(caret.bottomRight, ancestor: host),
    );
  }

  void _insertSlashBlocks(
    ({String id, int start, int end, String query}) command,
    List<NoteBlock> inserted, {
    bool pickImage = false,
  }) {
    final index = note.blocks.indexWhere((b) => b.id == command.id);
    final controller = controllers[command.id];
    if (index < 0 ||
        controller == null ||
        _slashAt(command.id, controller) != command ||
        inserted.isEmpty) {
      return;
    }
    final source = note.blocks[index];
    final delta = controller.document.toDelta().slice(1);
    final text = controller.contentText;
    final before = command.start > 0;
    final after = command.end + 1 < text.length;
    final last = inserted.length - 1;
    final blocks = [...note.blocks]
      ..replaceRange(index, index + 1, [
        if (before)
          source.copyWith(
            delta: delta.slice(0, command.start).toJson(),
            gapAfter: 0,
          ),
        for (var i = 0; i < inserted.length; i++)
          if (!after && i == last && source.gapAfter != 0)
            inserted[i].copyWith(gapAfter: source.gapAfter)
          else
            inserted[i],
        if (after)
          NoteBlock(
            id: before ? null : source.id,
            depth: source.depth,
            gapAfter: source.gapAfter,
            delta: delta.slice(command.end + 1).toJson(),
          ),
      ]);
    final first = inserted.first;
    _rebuild(
      note.copyWith(blocks: blocks),
      focus: first.kind == BlockKind.divider
          ? blocks
                .skip(index + (before ? 1 : 0) + inserted.length)
                .firstOrNull
                ?.id
          : first.id,
    );
    if (pickImage) unawaited(_pickImage(first.id));
  }

  void _edit(Note next, {bool record = true}) {
    _dismissBlockNotice();
    if (record) {
      undoStack.add(note);
      if (undoStack.length > 100) undoStack.removeAt(0);
      redoStack.clear();
    }
    setState(
      () => note = next.copyWith(
        updatedAt: math.max(
          clock.now().millisecondsSinceEpoch,
          note.updatedAt + 1,
        ),
      ),
    );
    _save();
    if (findOpen) _queueFind(refreshIndex: true);
  }

  Future<void> _save() async {
    // An editor route can outlive an auth event. Never write its draft into a different account.
    if (ref.read(notesProvider.notifier).owner != workspace) return;
    final revision = ++saveRevision;
    setState(() {
      saving = true;
      saveError = null;
    });
    try {
      if (vaultSession != null) {
        await vaultSession!.save(note);
      } else {
        if (ref.read(notesProvider).any((n) => n.id == note.id && n.isLocked)) {
          throw StateError('Note was locked on another device.');
        }
        await ref.read(notesProvider.notifier).put(note);
      }
      if (mounted && revision == saveRevision) setState(() => saving = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveError = 'Device save failed. Tap to retry.';
        });
      }
    }
  }

  void _rebuild(
    Note next, {
    String? focus,
    int focusOffset = 1,
    bool record = true,
  }) {
    next = next.copyWith(unlockProof: note.unlockProof);
    _dismissBlockNotice();
    final oldControllers = controllers.values.toList(),
        oldFocuses = focuses.values.toList(),
        oldScrolls = scrolls.values.toList();
    changing = true;
    loginCaret = null;
    controllers.clear();
    focuses.clear();
    scrolls.clear();
    editorKeys.clear();
    selectionControls.clear();
    tableKeys.clear();
    findBlockKeys.clear();
    if (record) {
      undoStack.add(note);
      redoStack.clear();
    }
    note = next.copyWith(
      updatedAt: math.max(
        clock.now().millisecondsSinceEpoch,
        note.updatedAt + 1,
      ),
    );
    title.text = next.title;
    epoch++;
    _setup();
    if (focus != null) {
      final block = note.blocks.where((b) => b.id == focus).firstOrNull;
      if (block != null) _setupBlock(block);
    }
    changing = false;
    setState(() {
      slash = null;
      active = focus;
      selectedBlock = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in oldControllers) {
        c.dispose();
      }
      for (final f in oldFocuses) {
        f.dispose();
      }
      for (final s in oldScrolls) {
        s.dispose();
      }
      if (mounted &&
          focus != null &&
          ![
            BlockKind.login,
            BlockKind.details,
            BlockKind.image,
            BlockKind.divider,
            BlockKind.table,
            BlockKind.calendar,
          ].contains(
            note.blocks.where((b) => b.id == focus).firstOrNull?.kind,
          )) {
        controllers[focus]?.updateSelection(
          TextSelection.collapsed(offset: focusOffset),
          q.ChangeSource.local,
        );
        focuses[focus]?.requestFocus();
        _scheduleCaretReveal();
      }
    });
    _save();
    if (findOpen) _queueFind(refreshIndex: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    viewSize ??= View.of(context).physicalSize;
  }

  @override
  void didChangeMetrics() {
    _scheduleSlashAnchor();
    final view = View.of(context);
    final inset = view.viewInsets.bottom;
    final visible = inset > 0;
    final previousInset = keyboardInset;
    keyboardInset = inset;
    if (inset != previousInset) {
      if (!visible) {
        keyboardRevealTimer?.cancel();
        keyboardRevealTimer = null;
        _resetEditingTools();
        FocusManager.instance.primaryFocus?.unfocus();
      } else if (inset > previousInset || keyboardRevealTimer != null) {
        // An opening IME reports intermediate heights and can overshoot.
        // Measure the final caret target once the inset stops moving.
        keyboardRevealTimer?.cancel();
        keyboardRevealTimer = Timer(const Duration(milliseconds: 64), () {
          keyboardRevealTimer = null;
          _scheduleCaretReveal();
        });
      } else {
        _cancelCaretScroll();
      }
    }
    if (visible && findOpen && findCurrent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && findOpen && findCurrent != null) {
          unawaited(_revealFind(++findGeneration, onlyIfCovered: true));
        }
      });
    }
    if (viewSize != view.physicalSize) {
      viewSize = view.physicalSize;
      // Rotation starts a new geometry; keyboard closing never shrinks the tail.
      revealTail = 0;
      _scheduleCaretReveal();
    }
  }

  void _scheduleCaretReveal({int retries = 2}) {
    if (!mounted || revealScheduled || keyboardRevealTimer != null) return;
    revealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      revealScheduled = false;
      if (mounted && keyboardRevealTimer == null) _revealCaret(retries);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Non-scrollable block editors cannot scroll their outer sliver viewport.
  /// Reveal the actual caret (not the whole block), also for very long paragraphs.
  void _revealCaret(int retries) {
    if (!pageScroll.hasClients || findOpen || draggingId != null) return;
    final viewport = viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    late RenderBox render;
    late Rect caret;
    final login = loginCaret;
    if (titleFocus.hasFocus ||
        (login?.focus.hasFocus == true && login?.id == active)) {
      RenderEditable? editable;
      void locate(RenderObject object) {
        if (object is RenderEditable) {
          editable = object;
        } else {
          object.visitChildren(locate);
        }
      }

      final input = titleFocus.hasFocus ? title : login!.controller;
      final root = (titleFocus.hasFocus ? titleBoxKey : login!.key)
          .currentContext
          ?.findRenderObject();
      if (root == null) return;
      locate(root);
      if (editable == null || !editable!.hasSize) return;
      render = editable!;
      caret = editable!.getLocalRectForCaret(
        TextPosition(
          offset: input.selection.extentOffset.clamp(0, input.text.length),
          affinity: input.selection.affinity,
        ),
      );
    } else {
      if (active == null || editingFocus?.hasFocus != true) return;
      final state = editingKey?.currentState;
      if (state == null || !state.renderEditor.hasSize) return;
      render = state.renderEditor;
      final controller = editingController!;
      final selection = controller.selection;
      final offset = selection.extentOffset.clamp(
        1,
        controller.document.length - 1,
      );
      caret = state.renderEditor.getLocalRectForCaret(
        TextPosition(offset: offset, affinity: selection.affinity),
      );
    }
    final caretTop = render.localToGlobal(caret.topLeft).dy;
    final caretBottom = render.localToGlobal(caret.bottomRight).dy;
    final viewportTop = viewport.localToGlobal(Offset.zero).dy;
    final keyboardTop =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final bar = toolbarKey.currentContext?.findRenderObject();
    final surface = toolbarSurfaceKey.currentContext?.findRenderObject();
    var barTop = keyboardTop;
    if (bar is RenderBox && bar.hasSize) {
      barTop = bar.localToGlobal(Offset.zero).dy;
      if (surface is RenderBox && surface.hasSize) {
        // The child is already at its target height during the dock animation.
        // Reserve that height before the expanding panel reaches the caret.
        final barBottom = bar.localToGlobal(Offset(0, bar.size.height)).dy;
        barTop = math.min(
          barTop,
          barBottom -
              surface.size.height -
              MediaQuery.paddingOf(context).bottom,
        );
      }
    }
    final lowerEdge = math.min(
      viewportTop + viewport.size.height,
      math.min(keyboardTop, barTop),
    );
    final room = math.max(0.0, lowerEdge - viewportTop - caret.height);
    final top = viewportTop + math.min(12.0, room / 3);
    final bottom = lowerEdge - math.min(24.0, room * 2 / 3);
    // Leave a comfortable writing area below the active line. On short
    // landscape screens the toolbar takes precedence over the screen midpoint.
    final middle = math.max(
      top + caret.height,
      math.min(MediaQuery.sizeOf(context).height / 2, bottom),
    );
    if (caretBottom > bottom) {
      // Very tall IMEs/landscape may cover even the screen midpoint. Reserve
      // only the extra space needed to reveal that line, and retain it when the
      // IME closes so shrinking the scroll extent cannot move the document.
      final needed = math.max(
        0.0,
        viewportTop +
            viewport.size.height -
            middle -
            MediaQuery.sizeOf(context).height / 2,
      );
      if (needed > revealTail + .5) {
        setState(() => revealTail = needed);
        _scheduleCaretReveal(retries: retries);
        return;
      }
    }
    final delta = caretBottom > bottom
        ? caretBottom - middle
        : (caretTop < top ? caretTop - top : 0.0);
    if (delta.abs() < 1) return;
    final position = pageScroll.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final distance = (target - position.pixels).abs();
    if (distance < .5 ||
        caretScroll != null ||
        position.isScrollingNotifier.value) {
      return;
    }
    final duration = NexaMotion.duration(
      context,
      Duration(milliseconds: distance < 64 ? 90 : 150),
    );
    if (duration == Duration.zero) {
      position.jumpTo(target);
      if (retries > 0) _scheduleCaretReveal(retries: retries - 1);
      return;
    }
    final movement = position.animateTo(
      target,
      duration: duration,
      curve: NexaMotion.curve,
    );
    caretScroll = movement;
    unawaited(
      movement.whenComplete(() {
        if (!mounted || !identical(caretScroll, movement)) return;
        caretScroll = null;
        // Recheck the final geometry once the motion reaches its target. A user
        // drag can interrupt the animation and take control of the viewport.
        if (retries > 0 &&
            position.hasPixels &&
            (position.pixels - target).abs() < 1) {
          _scheduleCaretReveal(retries: retries - 1);
        }
      }),
    );
  }

  void _cancelCaretScroll() {
    if (caretScroll == null) return;
    caretScroll = null;
    if (pageScroll.hasClients) {
      final position = pageScroll.position;
      position.jumpTo(position.pixels);
    }
  }

  void _resetEditingTools() {
    _cancelCaretScroll();
    if (menu == PillMenu.root && slash == null) return;
    setState(() {
      menu = PillMenu.root;
      _menuHistory.clear();
      slash = null;
    });
  }

  void _history(bool undo) {
    _dismissBlockNotice();
    final source = undo ? undoStack : redoStack,
        target = undo ? redoStack : undoStack;
    if (source.isEmpty) return;
    target.add(note);
    _rebuild(source.removeLast(), record: false);
  }

  void _add([BlockKind kind = BlockKind.paragraph, bool child = false]) {
    final parent = note.blocks.where((b) => b.id == active).firstOrNull;
    final block = NoteBlock(
      kind: kind,
      depth: parent == null ? 0 : (parent.depth + (child ? 1 : 0)).clamp(0, 6),
    );
    final blocks = [...note.blocks];
    final index = active == null
        ? -1
        : blocks.indexWhere((b) => b.id == active);
    blocks.insert(
      index < 0
          ? blocks.length
          : (child ? index + 1 : subtreeEnd(blocks, index)),
      block,
    );
    HapticFeedback.selectionClick();
    _rebuild(note.copyWith(blocks: blocks), focus: block.id);
  }

  void _kind(String id, BlockKind kind) {
    if (note.blocks.where((b) => b.id == id).firstOrNull?.kind == kind) {
      return;
    }
    final blocks = note.blocks
        .map(
          (b) => b.id != id
              ? b
              : b.copyWith(
                  kind: kind,
                  delta: kind == BlockKind.login || kind == BlockKind.details
                      ? [
                          {'insert': '\n'},
                        ]
                      : b.delta,
                  details: kind == BlockKind.details
                      ? NoteDetails.fromLabelledText(b.copyText)
                      : null,
                  login: kind == BlockKind.login
                      ? LoginDetails.fromLabelledText(b.copyText)
                      : null,
                ),
        )
        .toList();
    _rebuild(
      note.copyWith(blocks: blocks),
      focus: kind == BlockKind.divider ? null : id,
    );
  }

  void _removeBlock(String id) {
    final at = note.blocks.indexWhere((b) => b.id == id);
    if (at < 0) return;
    final end = subtreeEnd(note.blocks, at);
    final count = end - at;
    final blocks = [...note.blocks]..removeRange(at, end);
    if (blocks.isEmpty) blocks.add(NoteBlock());
    _rebuild(note.copyWith(blocks: blocks));
    FocusManager.instance.primaryFocus?.unfocus();
    _showBlockNotice(count == 1 ? 'Block removed' : '$count blocks removed');
  }

  void _backspaceAtStart(String id) {
    final index = note.blocks.indexWhere((b) => b.id == id);
    if (index < 0) return;
    final current = note.blocks[index];
    if (current.depth > 0) {
      active = id;
      _indent(-1);
      return;
    }
    if (current.kind != BlockKind.paragraph && current.text.isNotEmpty) {
      _kind(id, BlockKind.paragraph);
      return;
    }
    if (index == 0) {
      if (current.text.isEmpty && note.blocks.length > 1) {
        final blocks = [...note.blocks]..removeAt(0);
        _rebuild(note.copyWith(blocks: blocks), focus: blocks.first.id);
        return;
      }
      if (current.kind != BlockKind.paragraph) {
        _kind(id, BlockKind.paragraph);
      } else {
        controllers[id]?.updateSelection(
          const TextSelection.collapsed(offset: 1),
          q.ChangeSource.local,
        );
      }
      return;
    }
    final blocks = [...note.blocks];
    final previous = blocks[index - 1];
    if (previous.kind == BlockKind.calculation ||
        current.kind == BlockKind.calculation ||
        previous.kind == BlockKind.details ||
        previous.kind == BlockKind.calendar ||
        previous.kind == BlockKind.login ||
        previous.kind == BlockKind.image ||
        previous.kind == BlockKind.table) {
      if (current.text.isEmpty) {
        blocks.removeAt(index);
        _rebuild(note.copyWith(blocks: blocks), focus: previous.id);
      }
      return;
    }
    if (previous.kind == BlockKind.divider) {
      blocks.removeAt(index - 1);
      _rebuild(note.copyWith(blocks: blocks), focus: id);
      return;
    }
    final previousDocument = q.Document.fromJson(previous.delta);
    final caret = previousDocument.length;
    final merged = [
      ...previousDocument
          .toDelta()
          .slice(0, previousDocument.length - 1)
          .toJson(),
      ...current.delta,
    ];
    blocks[index - 1] = previous.copyWith(delta: merged);
    blocks.removeAt(index);
    _rebuild(
      note.copyWith(blocks: blocks),
      focus: previous.id,
      focusOffset: caret,
    );
  }

  void _continueWriting() {
    // A tap that dismisses a range should not also insert an unwanted block.
    if (selectionAtPointerDown) return;
    if (note.blocks.isEmpty) {
      _add();
    } else if (note.blocks.last.kind == BlockKind.details) {
      active = note.blocks.last.id;
      if (note.blocks.last.details!.isEmpty) {
        setState(() {});
      } else {
        _add();
      }
    } else if (note.blocks.last.kind == BlockKind.login) {
      if (note.blocks.last.login!.isEmpty) {
        setState(() => active = note.blocks.last.id);
      } else {
        active = note.blocks.last.id;
        _add();
      }
    } else if (note.blocks.last.text.isEmpty &&
        note.blocks.last.kind != BlockKind.divider) {
      _setupBlock(note.blocks.last);
      focuses[note.blocks.last.id]?.requestFocus();
    } else {
      active = note.blocks.last.id;
      _add();
    }
  }

  void _format(q.Attribute attribute) {
    final c = editingController;
    if (c == null) return;
    final present = c.getSelectionStyle().attributes[attribute.key];
    c.formatSelection(
      present?.value == attribute.value
          ? q.Attribute.clone(attribute, null)
          : attribute,
    );
    if (editingFocus?.hasFocus != true) editingFocus?.requestFocus();
    setState(() {});
  }

  Future<void> _insertTemplate({
    ({String id, int start, int end, String query})? command,
  }) async {
    final generation = epoch;
    final item = await showTemplates(paperKey.currentContext ?? context);
    if (item == null ||
        !mounted ||
        epoch != generation ||
        ref.read(notesProvider.notifier).owner != workspace) {
      return;
    }
    final baseDepth =
        note.blocks
            .where((b) => b.id == (command?.id ?? active))
            .firstOrNull
            ?.depth ??
        0;
    final inserted = BlockCopy(
      workspace,
      jsonEncode(item.blocks.map((b) => b.toJson()).toList()),
    ).instantiate(baseDepth);
    if (inserted.isEmpty) return;
    if (command != null) {
      _insertSlashBlocks(command, inserted);
      return;
    }
    final blocks = [...note.blocks];
    var at = active == null
        ? blocks.length
        : blocks.indexWhere((b) => b.id == active);
    if (at < 0) at = blocks.length;
    if (at < blocks.length &&
        blocks[at].kind == BlockKind.paragraph &&
        blocks[at].text.trim().isEmpty) {
      blocks.removeAt(at);
    } else if (at < blocks.length) {
      at = subtreeEnd(blocks, at);
    }
    blocks.insertAll(at, inserted);
    setState(() => menu = PillMenu.root);
    _rebuild(note.copyWith(blocks: blocks), focus: inserted.first.id);
  }

  bool followingNote = false;
  Future<void> _followNote(String id) async {
    if (followingNote || id == note.id) return;
    followingNote = true;
    VaultSession? linkedSession;
    VaultManager? linkedManager;
    var handedOff = false;
    try {
      await _save();
      if (!mounted ||
          saveError != null ||
          ref.read(notesProvider.notifier).owner != workspace) {
        return;
      }
      final target = ref
          .read(notesProvider)
          .where((n) => n.id == id && !n.isDeleted && !n.isPurged)
          .firstOrNull;
      if (target == null || widget.navigationDepth >= 20) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(
              target == null
                  ? 'This note is unavailable or in Trash. Restore or sync it first.'
                  : 'Go back before opening more linked notes.',
            ),
          ),
        );
        return;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      if (target.isLocked) {
        linkedManager = ref.read(vaultManagerProvider);
      }
      final session = linkedSession = target.isLocked
          ? await unlockNote(context, ref, target)
          : null;
      if (!mounted ||
          ref.read(notesProvider.notifier).owner != workspace ||
          (target.isLocked && session == null)) {
        return;
      }
      final live = ref.read(notesProvider).where((n) => n.id == id).firstOrNull;
      if (live == null ||
          live.isDeleted ||
          live.isPurged ||
          live.isLocked != target.isLocked) {
        return;
      }
      final route = PageRouteBuilder<void>(
        transitionDuration: NexaMotion.duration(context, NexaMotion.open),
        reverseTransitionDuration: NexaMotion.duration(
          context,
          NexaMotion.close,
        ),
        pageBuilder: (_, _, _) => NoteEditor(
          noteId: id,
          session: session,
          navigationDepth: widget.navigationDepth + 1,
        ),
        transitionsBuilder: (ctx, a, _, child) => NotePageTransition(
          noteId: id,
          animation: a,
          color: notePaperTheme(
            target.color,
            brightness: Theme.of(ctx).brightness,
            amoled: isAmoledTheme(ctx),
            appAccent: appAccentOf(ctx),
          ).scaffoldBackgroundColor,
          child: child,
        ),
      );
      final navigation = Navigator.push(context, route);
      handedOff = true;
      await navigation;
      await route.completed;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open linked note. Retry.')),
        );
      }
    } finally {
      if (!handedOff && linkedSession != null) {
        await linkedManager?.close(linkedSession);
      }
      followingNote = false;
    }
  }

  Future<void> _link() async {
    final id = active;
    final c = editingController;
    final table = tableEditor;
    if (c == null || id == null) return;
    final original = c.selection;
    var range = original;
    if (range.isCollapsed) {
      var node = c.queryNode(range.start);
      if (node?.style.attributes['link'] == null && range.start > 1) {
        node = c.queryNode(range.start - 1);
      }
      if (node?.style.attributes['link'] != null) {
        final linked = q.getLinkRange(node!);
        range = TextSelection(
          baseOffset: linked.start.clamp(1, c.document.length - 1),
          extentOffset: linked.end.clamp(1, c.document.length - 1),
        );
      }
    }
    final text = c.document.toPlainText().substring(range.start, range.end);
    final existing =
        c.document
                .collectStyle(range.start, range.end - range.start)
                .attributes['link']
                ?.value
            as String?;
    final generation = epoch;
    final value = await showDialog<NoteLinkEdit>(
      context: paperKey.currentContext ?? context,
      builder: (_) =>
          NoteLinkDialog(text: text, url: existing, noteId: note.id),
    );
    if (!mounted ||
        epoch != generation ||
        (table?.controller ?? controllers[id]) != c ||
        ref.read(notesProvider.notifier).owner != workspace) {
      return;
    }
    // One dialog edit is one undo step, even when insertion and link formatting
    // both notify Quill listeners. The captured block/range survive focus loss.
    changing = true;
    try {
      if (value == null) {
        c.updateSelection(original, q.ChangeSource.local);
      } else if (value.remove) {
        c.formatText(
          range.start,
          range.end - range.start,
          const q.LinkAttribute(null),
        );
        c.updateSelection(range, q.ChangeSource.local);
      } else {
        if (value.text != text) {
          c.replaceText(range.start, range.end - range.start, value.text, null);
        }
        c.formatText(
          range.start,
          value.text.length,
          q.LinkAttribute(value.url),
        );
        c.updateSelection(
          TextSelection.collapsed(offset: range.start + value.text.length),
          q.ChangeSource.local,
        );
        // A zero-length LinkAttribute(null) removes the entire adjacent link
        // in Quill. Reset pending typing style without formatting the document.
        c.toggledStyle = c.toggledStyle.removeAll({q.Attribute.link});
      }
    } finally {
      changing = false;
    }
    if (table != null) {
      // The table stages each rich-text change locally while this grouped
      // transaction suppresses parent updates. Publish its final value once.
      table.commitCell(flushStaged: true);
    } else {
      _blockChanged(id);
    }
    (table?.focus ?? focuses[id])?.requestFocus();
  }

  Future<void> _versions() async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await vaultSession?.flush();
      await ref.read(notesProvider.notifier).persist();
      if (!mounted || ref.read(notesProvider.notifier).owner != workspace) {
        return;
      }
      final restored = await showModalBottomSheet<Note>(
        context: paperKey.currentContext ?? context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => vaultSession == null
            ? HistorySheet(noteId: note.id)
            : VaultHistorySheet(session: vaultSession!, current: note),
      );
      if (restored != null &&
          mounted &&
          ref.read(notesProvider.notifier).owner == workspace) {
        _rebuild(restored);
      }
    } catch (_) {
      if (mounted) setState(() => saveError = 'Could not save. Tap to retry.');
    }
  }

  Future<void> _protectNote() async {
    if (privacyBusy || vaultSession != null) return;
    if (workspace == 'guest') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sign in with Google in Settings to enable PIN and account recovery.',
          ),
        ),
      );
      return;
    }
    final manager = ref.read(vaultManagerProvider);
    final grant = await requestMasterAccess(
      paperKey.currentContext ?? context,
      manager,
    );
    if (grant == null) return;
    if (!mounted || ref.read(notesProvider.notifier).owner != workspace) {
      await grant.close();
      return;
    }
    setState(() => privacyBusy = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      vaultManager = ref.read(vaultManagerProvider);
      final value = await vaultManager!.protectWithMaster(
        note,
        grant,
        showLabel: true,
      );
      if (mounted) setState(() => vaultSession = value);
    } on VaultProtectionException catch (error) {
      if (mounted) {
        setState(() {
          vaultSession = error.session;
          saveError = 'Device save failed. Tap to retry.';
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(
              VaultSetupFailure.from(VaultStage.encryption, error).message,
            ),
          ),
        );
      }
    } finally {
      await grant.close();
      if (mounted) setState(() => privacyBusy = false);
    }
  }

  Future<void> _configureAccess() async {
    if (privacyBusy) return;
    await showMasterLockSettings(
      paperKey.currentContext ?? context,
      ref.read(vaultManagerProvider),
      session: vaultSession,
    );
  }

  Future<void> _removeLock() async {
    if (privacyBusy || vaultSession == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remove encryption?'),
        content: const Text(
          'This note and its history will return to ordinary note storage and Google sync.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove lock'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => privacyBusy = true);
    try {
      final value = vaultSession!;
      await value.removeLock();
      if (!mounted) return;
      setState(() {
        vaultSession = null;
        note = ref.read(notesProvider).firstWhere((n) => n.id == note.id);
      });
      await vaultManager!.close(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not remove lock. Please retry.')),
        );
      }
    } finally {
      if (mounted) setState(() => privacyBusy = false);
    }
  }

  Future<void> _leaveAfterSave() async {
    if (leaving) return;
    leaving = true;
    try {
      await vaultSession?.flush();
      if (mounted && saveError == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.maybePop(context);
        });
      }
    } catch (_) {
    } finally {
      leaving = false;
    }
  }

  Future<void> _backlinks(BuildContext context) async {
    final target = await showBacklinks(context, note.id, workspace);
    if (mounted && target != null) await _followNote(target);
  }

  Future<void> _labels() async {
    final controller = ref.read(notesProvider.notifier);
    final edits = await showNoteLabels(
      paperKey.currentContext ?? context,
      available: knownNoteLabels(controller.notes),
      notes: [note],
    );
    if (edits != null &&
        !edits.isEmpty &&
        mounted &&
        controller.owner == workspace &&
        controller.notes.any(
          (n) => n.id == note.id && !n.isDeleted && !n.isPurged,
        )) {
      final labels = edits.apply(note.labels);
      if (labels.length != note.labels.length ||
          labels.asMap().entries.any((e) => e.value != note.labels[e.key])) {
        _edit(note.copyWith(labels: labels));
      }
    }
  }

  @override
  void dispose() {
    if (vaultSession != null && vaultManager != null) {
      unawaited(vaultManager!.close(vaultSession!).catchError((Object _) {}));
    }
    blockNoticeTimer?.cancel();
    keyboardRevealTimer?.cancel();
    findDebounce?.cancel();
    findGeneration++;
    findInput.dispose();
    findFocus.dispose();
    dragMotion.dispose();
    WidgetsBinding.instance.removeObserver(this);
    pageScroll.dispose();
    slashAnchor.dispose();
    title.dispose();
    titleFocus.dispose();
    for (final c in controllers.values) {
      c.dispose();
    }
    for (final f in focuses.values) {
      f.dispose();
    }
    for (final s in scrolls.values) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(blockClipboardProvider);
    if (vaultSession != null) {
      ref.watch(vaultManagerProvider);
      if (!vaultSession!.open) {
        final navigator = Navigator.of(context), route = ModalRoute.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && route?.isActive == true) navigator.removeRoute(route!);
        });
        return const SizedBox.shrink();
      }
    }
    ref.listen(notesProvider, (_, notes) {
      final current = notes.where((n) => n.id == widget.noteId).firstOrNull;
      if (ref.read(notesProvider.notifier).owner != workspace ||
          current?.isPurged == true ||
          (current?.isLocked == true && vaultSession == null && !privacyBusy)) {
        final route = ModalRoute.of(context);
        final navigator = Navigator.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && route?.isActive == true) navigator.removeRoute(route!);
        });
      }
    });

    final color = noteAccentOf(note.color);
    return Theme(
      data: notePaperTheme(
        note.color,
        brightness: Theme.of(context).brightness,
        amoled: isAmoledTheme(context),
        appAccent: appAccentOf(context),
      ),
      child: Builder(
        builder: (context) => Stack(
          children: [
            AbsorbPointer(
              absorbing: privacyBusy,
              child: NoteNavigation(
                open: _followNote,
                child: InlineLinkScope(
                  canOpen: () => linkTapMayOpen,
                  child: _paperPage(context, color),
                ),
              ),
            ),
            if (privacyBusy)
              Positioned.fill(
                child: ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor
                      .withValues(alpha: .8),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openFind() {
    if (findOpen) {
      findInput.selection = TextSelection(
        baseOffset: 0,
        extentOffset: findInput.text.length,
      );
      findFocus.requestFocus();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _dismissBlockNotice();
    findIndex = DocumentFindIndex(note);
    findInput.clear();
    findLastQuery = '';
    setState(() {
      findOpen = true;
      homeSearchResult = null;
      slash = null;
      menu = PillMenu.root;
      loginCollapseToken++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && findOpen) findFocus.requestFocus();
    });
  }

  void _closeFind() {
    findDebounce?.cancel();
    findGeneration++;
    findFocus.unfocus();
    setState(() {
      findOpen = false;
      findResults = DocumentFindResult(const []);
      findIndex = null;
    });
    findInput.clear();
  }

  void _queueFind({bool refreshIndex = false}) {
    if (!mounted || !findOpen) return;
    if (!refreshIndex && findInput.text == findLastQuery) return;
    findLastQuery = findInput.text;
    findDebounce?.cancel();
    final generation = ++findGeneration;
    if (refreshIndex) findIndex = DocumentFindIndex(note);
    setState(() {
      findResults = DocumentFindResult(const []);
      findSelected = 0;
    });
    if (findInput.text.trim().isEmpty) return;
    findDebounce = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || !findOpen || generation != findGeneration) return;
      setState(() {
        findResults = findIndex!.find(findInput.text);
        findSelected = 0;
      });
      unawaited(_revealFind(generation));
    });
  }

  void _nextFind(int direction) {
    if (findResults.matches.isEmpty) return;
    setState(
      () => findSelected =
          (findSelected + direction) % findResults.matches.length,
    );
    unawaited(_revealFind(++findGeneration));
  }

  Future<void> _revealFind(int generation, {bool onlyIfCovered = false}) async {
    bool current() =>
        mounted &&
        findOpen &&
        generation == findGeneration &&
        ref.read(notesProvider.notifier).owner == workspace;
    final match = findCurrent;
    if (match == null) return;
    await _revealMatch(match, current, onlyIfCovered: onlyIfCovered);
  }

  Future<void> _revealMatch(
    DocumentFindMatch match,
    bool Function() current, {
    bool onlyIfCovered = false,
    bool animate = true,
  }) async {
    if (!current()) return;
    await findNextLayout();
    if (!current()) return;
    Rect? rect;
    if (match.kind == FindFieldKind.title) {
      RenderEditable? editable;
      void visit(RenderObject object) {
        if (object is RenderEditable) {
          editable = object;
        } else {
          object.visitChildren(visit);
        }
      }

      final root = titleBoxKey.currentContext?.findRenderObject();
      if (root != null) visit(root);
      if (editable?.hasSize == true) {
        final local = editable!.getLocalRectForCaret(
          TextPosition(offset: match.range.start),
        );
        rect = Rect.fromPoints(
          editable!.localToGlobal(local.topLeft),
          editable!.localToGlobal(local.bottomRight),
        );
      }
    } else {
      final index = note.blocks.indexWhere((b) => b.id == match.blockId);
      final target = await findBlockContext(
        scroll: pageScroll,
        ids: note.blocks.map((b) => b.id).toList(),
        keys: findBlockKeys,
        index: index,
        current: current,
      );
      if (target == null || !current()) return;
      await findNextLayout();
      if (!mounted || !current() || !target.mounted) return;
      if (match.kind == FindFieldKind.table) {
        rect = await tableKeys[match.blockId]?.currentState?.revealFindCell(
          match.cellId!,
          match.range.start,
          match.range.end,
        );
      } else if (match.kind == FindFieldKind.text) {
        final render = editorKeys[match.blockId]?.currentState?.renderEditor;
        if (render?.hasSize == true) {
          final local = render!.getLocalRectForCaret(
            TextPosition(offset: match.range.start + 1),
          );
          rect = Rect.fromPoints(
            render.localToGlobal(local.topLeft),
            render.localToGlobal(local.bottomRight),
          );
        }
      } else if (match.kind == FindFieldKind.details) {
        rect = detailsFindRect(target, match);
      } else {
        final block = note.blocks[index];
        final text = match.fieldId == findLoginField(block.id, true)
            ? block.login!.account
            : block.login!.platform;
        final root = target.findRenderObject();
        final paragraph = root == null ? null : findParagraph(root, text: text);
        if (paragraph != null) {
          rect = paragraphFindRect(
            paragraph,
            match.range.start,
            match.range.end,
          );
        }
      }
      if (rect == null && !animate && target.mounted) {
        final box = target.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          rect = box.localToGlobal(Offset.zero) & box.size;
        }
      }
    }
    if (rect == null || !mounted || !current() || !pageScroll.hasClients) {
      return;
    }
    final viewport = viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final top = viewport.localToGlobal(Offset.zero).dy + 16;
    final bottom =
        math.min(
          viewport.localToGlobal(Offset.zero).dy + viewport.size.height,
          MediaQuery.sizeOf(context).height -
              MediaQuery.viewInsetsOf(context).bottom,
        ) -
        20;
    if (onlyIfCovered && rect.top >= top && rect.bottom <= bottom) return;
    final center = math.max(
      top,
      math.min(MediaQuery.sizeOf(context).height / 2, bottom - rect.height),
    );
    final position = pageScroll.position;
    final offset = (position.pixels + rect.top - center).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (animate) {
      await pageScroll.animateTo(
        offset,
        duration: NexaMotion.duration(context, NexaMotion.quick),
        curve: NexaMotion.curve,
      );
    } else {
      pageScroll.jumpTo(offset);
    }
  }

  Future<void> _openOutline(BuildContext context) async {
    final headings = noteOutline(note.blocks);
    if (headings.isEmpty) return;
    final viewport = viewportKey.currentContext?.findRenderObject();
    var visibleIndex = 0;
    if (viewport is RenderBox && viewport.hasSize) {
      final readingTop =
          viewport.localToGlobal(Offset.zero).dy +
          math.max(28, viewport.size.height * .10);
      for (final (index, block) in note.blocks.indexed) {
        final render = findBlockKeys[block.id]?.currentContext
            ?.findRenderObject();
        if (render is RenderBox &&
            render.attached &&
            render.hasSize &&
            render.localToGlobal(Offset(0, render.size.height)).dy >
                readingTop) {
          visibleIndex = index;
          break;
        }
      }
    }
    final jump = _outlineJump;
    final position = pageScroll.hasClients ? pageScroll.position : null;
    if (position != null &&
        position.extentAfter < 1 &&
        position.extentBefore > 1) {
      visibleIndex = note.blocks.length - 1;
    }
    // A heading near the end may land well below the reading line when
    // there is too little content to scroll it all the way up.
    final explicitHeading =
        jump != null &&
            position != null &&
            jump.revision == note.updatedAt &&
            (jump.offset - position.pixels).abs() < 1
        ? headings.where((heading) => heading.id == jump.id).firstOrNull
        : null;
    final currentHeading =
        explicitHeading ??
        headings.lastWhere(
          (heading) => heading.blockIndex <= visibleIndex,
          orElse: () => headings.first,
        );
    final route = ModalRoute.of(context);
    FocusManager.instance.primaryFocus?.unfocus();
    _resetEditingTools();
    final id = await showNoteOutline(context, headings, currentHeading.id);
    bool current() =>
        mounted &&
        route?.isCurrent == true &&
        ref.read(notesProvider.notifier).owner == workspace;
    if (id == null || !current() || !context.mounted) return;
    final ids = note.blocks.map((block) => block.id).toList();
    final duration = NexaMotion.duration(context, NexaMotion.open);
    final destination = await findBlockContext(
      scroll: pageScroll,
      ids: ids,
      keys: findBlockKeys,
      index: ids.indexOf(id),
      current: current,
    );
    if (destination == null || !current() || !destination.mounted) return;
    await Scrollable.ensureVisible(
      destination,
      alignment: .06,
      duration: duration,
      curve: NexaMotion.curve,
    );
    if (current() && pageScroll.hasClients) {
      _outlineJump = (
        id: id,
        offset: pageScroll.offset,
        revision: note.updatedAt,
      );
    }
  }

  PreferredSizeWidget _noteAppBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loginSearch =
        note.blocks.where((b) => b.kind == BlockKind.login).length >= 2;
    final actionWidth = loginSearch && MediaQuery.sizeOf(context).width < 360
        ? 40.0
        : NexaUi.toolbarControlSize;
    Widget slot(Widget child) => Center(
      child: SizedBox(
        width: actionWidth,
        height: NexaUi.toolbarControlSize,
        child: child,
      ),
    );
    Widget action(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      bool prominent = false,
    }) => Center(
      child: NexaToolbarIconButton(
        label: label,
        icon: icon,
        foreground: prominent ? scheme.onSurface : scheme.onSurfaceVariant,
        width: actionWidth,
        onPressed: onPressed,
      ),
    );
    return AppBar(
      leading: action(
        'Back',
        Icons.arrow_back_rounded,
        () => Navigator.maybePop(context),
        prominent: true,
      ),
      actionsPadding: const EdgeInsetsDirectional.only(end: 6),
      titleSpacing: 4,
      title: Consumer(
        builder: (context, ref, _) {
          final problem = ref.watch(
            accountProvider.select(
              (state) => state.phase == SyncPhase.error
                  ? state.message ?? 'Could not sync with Google.'
                  : null,
            ),
          );
          final scheme = Theme.of(context).colorScheme;
          final localError = saveError;
          if (localError != null || problem != null) {
            final label = localError != null ? 'Save issue' : 'Sync issue';
            return Tooltip(
              message: localError ?? problem!,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: scheme.error,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: localError != null
                    ? _save
                    : () => _showSyncIssue(context, problem!),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            );
          }
          return Text(
            saving
                ? 'Saving…'
                : vaultSession == null
                ? 'Saved'
                : 'Encrypted',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          );
        },
      ),
      actions: [
        if (loginSearch)
          action(
            'Find login',
            Icons.manage_search_rounded,
            () => showModalBottomSheet<void>(
              context: paperKey.currentContext ?? context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => LoginSearchSheet(
                noteId: note.id,
                owner: workspace,
                draft: vaultSession == null ? null : note,
              ),
            ),
          ),
        action(
          'Undo',
          Icons.undo_rounded,
          undoStack.isEmpty ? null : () => _history(true),
        ),
        action(
          'Redo',
          Icons.redo_rounded,
          redoStack.isEmpty ? null : () => _history(false),
        ),
        action('Share note', Icons.ios_share_rounded, () {
          Future<void> share() async {
            await SharePlus.instance.share(
              ShareParams(text: '${note.displayTitle}\n\n${note.preview}'),
            );
          }

          if (vaultSession == null) {
            share();
          } else {
            vaultSession!.external(share);
          }
        }),
        slot(
          PopupMenuButton<String>(
            tooltip: 'Note options',
            icon: const Icon(Icons.more_horiz_rounded, size: NexaUi.iconSize),
            padding: EdgeInsets.zero,
            style: NexaUi.toolbarIconStyle(
              foreground: scheme.onSurface,
              fill: scheme.surfaceContainerHigh,
            ),
            position: PopupMenuPosition.under,
            offset: const Offset(0, 4),
            constraints: const BoxConstraints(minWidth: 258, maxWidth: 292),
            clipBehavior: Clip.antiAlias,
            menuPadding: const EdgeInsets.all(6),
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(noteCardCornerRadius),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            onSelected: (value) {
              if (value == 'help') {
                showHelpCenter(
                  context,
                  initialTopic: helpTopicFor(
                    note.blocks
                            .where((b) => b.id == active)
                            .firstOrNull
                            ?.kind ??
                        note.blocks.firstOrNull?.kind,
                  ),
                );
              } else if (value == 'template') {
                saveNoteTemplate(context, ref, note);
              } else if (value == 'today-title') {
                _useTodayAsTitle(context);
              } else if (value == 'find') {
                _openFind();
              } else if (value == 'lock') {
                _protectNote();
              } else if (value == 'lock-now') {
                Navigator.maybePop(context);
              } else if (value == 'access') {
                _configureAccess();
              } else if (value == 'remove-lock') {
                _removeLock();
              } else if (value == 'outline') {
                _openOutline(context);
              } else if (value == 'history') {
                _versions();
              } else if (value == 'backlinks') {
                _backlinks(context);
              } else if (value == 'reminders') {
                showNoteReminders(context, note, workspace);
              } else {
                _labels();
              }
            },
            itemBuilder: (menuContext) {
              final colors = Theme.of(menuContext).colorScheme;
              PopupMenuItem<String> item(
                String value,
                String label,
                IconData icon, {
                Color? emphasis,
              }) => PopupMenuItem(
                value: value,
                height: 44,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: emphasis ?? colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 11),
                    Flexible(
                      child: Text(
                        label,
                        style: const TextStyle(fontSize: 14, height: 1.3),
                      ),
                    ),
                  ],
                ),
              );

              return [
                _NoteOptionsGrid(
                  key: const ValueKey('note-options-shortcuts'),
                  remindersAvailable: ref
                      .read(reminderServiceProvider)
                      .available,
                ),
                const PopupMenuDivider(height: 10),
                if (note.blocks.any(
                  (block) =>
                      block.kind.headingLevel != null &&
                      block.text.trim().isNotEmpty,
                ))
                  item(
                    'outline',
                    'Note outline',
                    Icons.format_list_bulleted_rounded,
                  ),
                item('history', 'Version history', Icons.history_rounded),
                if (vaultSession == null)
                  item('lock', 'Lock & encrypt', Icons.lock_outline_rounded)
                else ...[
                  item('lock-now', 'Lock now', Icons.lock_outline_rounded),
                  item(
                    'access',
                    'Master PIN & fingerprint',
                    Icons.fingerprint_rounded,
                  ),
                  item(
                    'remove-lock',
                    'Remove lock',
                    Icons.lock_open_rounded,
                    emphasis: colors.error,
                  ),
                ],
                const PopupMenuDivider(height: 10),
                if (note.title.trim().isEmpty)
                  item(
                    'today-title',
                    'Use today as title',
                    Icons.today_outlined,
                  ),
                if (vaultSession == null)
                  item(
                    'template',
                    'Save as template',
                    Icons.dashboard_customize_outlined,
                  ),
                item('help', 'Help with this note', Icons.help_outline_rounded),
              ];
            },
          ),
        ),
      ],
    );
  }

  BlockListLayout _layoutFor(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final layoutContext = (width, scaler, direction);
    final blocks = note.blocks;
    if (_layoutContext == layoutContext &&
        _layoutBlocks.length == blocks.length) {
      var sameStructure = true;
      if (!identical(_layoutBlocks, blocks)) {
        for (var i = 0; i < blocks.length; i++) {
          if (_layoutBlocks[i].kind != blocks[i].kind ||
              _layoutBlocks[i].depth != blocks[i].depth) {
            sameStructure = false;
            break;
          }
        }
      }
      if (sameStructure) {
        _layoutBlocks = blocks;
        return _listLayout!;
      }
    }
    _layoutContext = layoutContext;
    _layoutBlocks = blocks;
    return _listLayout = BlockListLayout.forWidth(
      blocks,
      width,
      scaler: scaler,
      direction: direction,
    );
  }

  Future<void> _showSyncIssue(BuildContext context, String message) async {
    final retry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sync issue'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Retry sync'),
          ),
        ],
      ),
    );
    if (mounted && retry == true) {
      await ref.read(accountProvider.notifier).retry();
    }
  }

  Widget _paperPage(BuildContext context, Color color) {
    final scheme = Theme.of(context).colorScheme;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final field = loginCaret;
    final calendarKeyboard =
        inset > 0 &&
        field?.focus.hasFocus == true &&
        note.blocks.any(
          (block) => block.id == field?.id && block.kind == BlockKind.calendar,
        );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openFind,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openFind,
        if (findOpen)
          const SingleActivator(LogicalKeyboardKey.escape): _closeFind
        else if (slash != null || menu != PillMenu.root)
          const SingleActivator(LogicalKeyboardKey.escape): _resetEditingTools,
        if (findOpen)
          const SingleActivator(LogicalKeyboardKey.enter, shift: true): () =>
              _nextFind(-1),
      },
      child: DocumentFindScope(
        onOpenFind: _openFind,
        result: findOpen ? findResults : homeSearchResult,
        current: findOpen ? findCurrent : homeSearchResult?.matches.single,
        child: PopScope(
          canPop:
              saveError == null &&
              !findOpen &&
              slash == null &&
              menu == PillMenu.root &&
              !privacyBusy &&
              (vaultSession == null || !saving),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && findOpen) {
              _closeFind();
              return;
            }
            if (!didPop && slash != null) {
              _resetEditingTools();
              return;
            }
            if (!didPop && menu != PillMenu.root) {
              _backMenu();
              return;
            }
            if (!didPop &&
                vaultSession != null &&
                saving &&
                !privacyBusy &&
                saveError == null) {
              _leaveAfterSave();
              return;
            }
            if (!didPop) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Retry saving before leaving to keep your changes.',
                  ),
                ),
              );
            }
          },
          child: Scaffold(
            key: paperKey,
            // Keyboard insets move only the floating pill, never the document viewport.
            // A covered caret is revealed at mid-screen; closing the IME stays still.
            resizeToAvoidBottomInset: false,
            appBar: findOpen
                ? DocumentFindBar(
                    controller: findInput,
                    focus: findFocus,
                    count: findResults.matches.length,
                    current: findSelected,
                    truncated: findResults.truncated,
                    onClose: _closeFind,
                    onPrevious: () => _nextFind(-1),
                    onNext: () => _nextFind(1),
                  )
                : _noteAppBar(context),
            body: Listener(
              onPointerDown: (event) {
                if (homeSearchResult != null) {
                  setState(() => homeSearchResult = null);
                }
                if (selectedBlock case final id?) {
                  final tile = findBlockKeys[id]?.currentContext
                      ?.findRenderObject();
                  final tools = toolbarSurfaceKey.currentContext
                      ?.findRenderObject();
                  bool contains(RenderObject? box) =>
                      box is RenderBox &&
                      box.hasSize &&
                      (Offset.zero & box.size).contains(
                        box.globalToLocal(event.position),
                      );
                  if (!contains(tile) && !contains(tools)) {
                    setState(() {
                      selectedBlock = null;
                      menu = PillMenu.root;
                    });
                  }
                }
                linkTapMayOpen =
                    MediaQuery.viewInsetsOf(context).bottom == 0 &&
                    !titleFocus.hasFocus &&
                    !findFocus.hasFocus &&
                    !focuses.values.any((focus) => focus.hasFocus) &&
                    !tableKeys.values.any(
                      (key) => key.currentState?.focus?.hasFocus == true,
                    ) &&
                    loginCaret?.focus.hasFocus != true;
                dragStart = event.position;
                selectionAtPointerDown =
                    (loginCaret?.focus.hasFocus == true &&
                        loginCaret?.controller.selection.isCollapsed ==
                            false) ||
                    tableEditor?.controller?.selection.isCollapsed == false ||
                    controllers.values.any(
                      (controller) => !controller.selection.isCollapsed,
                    );
              },
              onPointerMove: (event) => _dragPointer(event.position),
              onPointerCancel: (_) {
                setState(() {
                  draggingId = null;
                  dragMotion.value = const BlockDragMotion();
                  deleteHover = false;
                  droppingDelete = false;
                  copyHover = false;
                  droppingCopy = false;
                });
              },
              onPointerUp: (event) {
                _dragPointer(event.position);
                droppingDelete = deleteHover;
                droppingCopy = copyHover;
              },
              child: RepaintBoundary(
                child: Material(
                  color: Colors.transparent,
                  child: Stack(
                    key: slashStackKey,
                    children: [
                      Positioned.fill(
                        bottom: calendarKeyboard ? inset : 0,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final horizontal = constraints.maxWidth > 748
                                ? (constraints.maxWidth - 700) / 2
                                : NexaUi.pageInset;
                            final listLayout = _layoutFor(
                              context,
                              constraints.maxWidth - 2 * horizontal,
                            );
                            return CustomScrollView(
                              key: viewportKey,
                              controller: pageScroll,
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              slivers: [
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    horizontal,
                                    22,
                                    horizontal,
                                    16,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        IgnorePointer(
                                          ignoring: findOpen,
                                          child: SizedBox(
                                            key: titleBoxKey,
                                            child: TextField(
                                              key: const ValueKey('note-title'),
                                              focusNode: titleFocus,
                                              controller: title,
                                              textCapitalization:
                                                  TextCapitalization.sentences,
                                              maxLines: null,
                                              style: const TextStyle(
                                                fontSize: 34,
                                                height: 1.18,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: -.8,
                                              ),
                                              decoration: InputDecoration(
                                                hintText: 'Untitled',
                                                isDense: true,
                                                contentPadding: EdgeInsets.only(
                                                  left: 0,
                                                ),
                                              ),
                                              scrollPadding:
                                                  const EdgeInsets.only(
                                                    bottom: 0,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: Text(
                                            '${note.updatedAt <= note.createdAt ? 'Created' : 'Updated'} ${_timestamp(context, note.updatedAt <= note.createdAt ? note.createdAt : note.updatedAt)}',
                                            key: const ValueKey(
                                              'note-timestamps',
                                            ),
                                            style: TextStyle(
                                              fontFamily: 'Roboto',
                                              fontSize: 11,
                                              height: 1.5,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        if (note.labels.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: note.labels
                                                  .map(
                                                    (l) => Chip(
                                                      label: Text(
                                                        '# $l',
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: horizontal,
                                  ),
                                  sliver: SliverReorderableList(
                                    key: ValueKey(epoch),
                                    onReorderStart: (index) {
                                      blockNoticeTimer?.cancel();
                                      setState(() {
                                        showBlockNotice = false;
                                        draggingId = note.blocks[index].id;
                                        deleteHover = false;
                                        droppingDelete = false;
                                        copyHover = false;
                                        droppingCopy = false;
                                        dragMotion.value =
                                            const BlockDragMotion();
                                        menu = PillMenu.root;
                                      });
                                      FocusManager.instance.primaryFocus
                                          ?.unfocus();
                                      HapticFeedback.selectionClick();
                                    },
                                    onReorderEnd: (_) => _endDrag(),
                                    proxyDecorator: (child, index, animation) =>
                                        BlockDragFeedback(
                                          motion: dragMotion,
                                          child: child,
                                        ),
                                    itemCount: note.blocks.length,
                                    onReorderItem: (oldIndex, newIndex) {
                                      if (oldIndex != newIndex &&
                                          !dragMotion.value.horizontal &&
                                          !deleteHover &&
                                          !droppingDelete &&
                                          !copyHover &&
                                          !droppingCopy) {
                                        _edit(
                                          note.copyWith(
                                            blocks: moveSubtree(
                                              note.blocks,
                                              oldIndex,
                                              newIndex,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    itemBuilder: (context, index) {
                                      final block = note.blocks[index];
                                      _setupBlock(block);
                                      return KeyedSubtree(
                                        key: ValueKey(note.blocks[index].id),
                                        child: KeyedSubtree(
                                          key: findBlockKeys.putIfAbsent(
                                            note.blocks[index].id,
                                            () => GlobalKey(),
                                          ),
                                          child: IgnorePointer(
                                            ignoring: findOpen,
                                            child: Semantics(
                                              selected:
                                                  selectedBlock == block.id
                                                  ? true
                                                  : null,
                                              customSemanticsActions: {
                                                _selectBlockAction: () =>
                                                    _selectBlock(block.id),
                                              },
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  color:
                                                      selectedBlock == block.id
                                                      ? scheme.primary
                                                            .withValues(
                                                              alpha: .12,
                                                            )
                                                      : Colors.transparent,
                                                ),
                                                child: BlockEditorTile(
                                                  b: note.blocks[index],
                                                  noteId: note.id,
                                                  onCalendarReminder:
                                                      ref
                                                          .read(
                                                            reminderServiceProvider,
                                                          )
                                                          .available
                                                      ? (entry) => editReminder(
                                                          context,
                                                          workspace,
                                                          note.id,
                                                          ReminderTarget.calendar(
                                                            block.id,
                                                            entry,
                                                            calendarTitle: block
                                                                .calendar!
                                                                .title,
                                                          ),
                                                        )
                                                      : null,
                                                  previousTiffin:
                                                      note.blocks[index].kind ==
                                                              BlockKind
                                                                  .calendar &&
                                                          note
                                                              .blocks[index]
                                                              .calendar!
                                                              .days
                                                              .isEmpty
                                                      ? _previousTiffin()
                                                      : null,
                                                  onCalendarChanged: (data) =>
                                                      _updateCalendar(
                                                        note.blocks[index].id,
                                                        data,
                                                      ),
                                                  tableKey:
                                                      tableKeys[note
                                                          .blocks[index]
                                                          .id],
                                                  onTableChanged: (data) =>
                                                      _updateTable(
                                                        note.blocks[index].id,
                                                        data,
                                                      ),
                                                  onTableSelectionChanged:
                                                      (activate) {
                                                        if (!mounted ||
                                                            changing) {
                                                          return;
                                                        }
                                                        final id = note
                                                            .blocks[index]
                                                            .id;
                                                        setState(() {
                                                          if (activate) {
                                                            active = id;
                                                            selectedBlock =
                                                                null;
                                                          }
                                                        });
                                                        _scheduleCaretReveal();
                                                      },
                                                  imageBusy:
                                                      importingImage ==
                                                      note.blocks[index].id,
                                                  onImagePick: () => _pickImage(
                                                    note.blocks[index].id,
                                                  ),
                                                  onImageSelect: () {
                                                    FocusManager
                                                        .instance
                                                        .primaryFocus
                                                        ?.unfocus();
                                                    setState(() {
                                                      active = block.id;
                                                      selectedBlock = block.id;
                                                      menu = PillMenu.root;
                                                    });
                                                  },
                                                  index: index,
                                                  followsHeading:
                                                      index > 0 &&
                                                      note
                                                              .blocks[index - 1]
                                                              .kind
                                                              .headingLevel !=
                                                          null,
                                                  isLast:
                                                      index ==
                                                      note.blocks.length - 1,
                                                  number: blockNumber(
                                                    note.blocks,
                                                    index,
                                                  ),
                                                  indent:
                                                      listLayout.indents[index],
                                                  markerGutter:
                                                      listLayout.gutter,
                                                  loginAutofocus:
                                                      active ==
                                                      note.blocks[index].id,
                                                  loginCollapseToken:
                                                      loginCollapseToken,
                                                  onDetailsChanged: (data) =>
                                                      _updateDetails(
                                                        note.blocks[index].id,
                                                        data,
                                                      ),
                                                  onLoginChanged: (data) =>
                                                      _updateLogin(
                                                        note.blocks[index].id,
                                                        data,
                                                      ),
                                                  onLoginFieldFocus:
                                                      (key, controller, focus) {
                                                        if (!mounted) return;
                                                        final id = note
                                                            .blocks[index]
                                                            .id;
                                                        loginCaret = (
                                                          id: id,
                                                          key: key,
                                                          controller:
                                                              controller,
                                                          focus: focus,
                                                        );
                                                        if (active != id ||
                                                            selectedBlock !=
                                                                null) {
                                                          setState(() {
                                                            active = id;
                                                            selectedBlock =
                                                                null;
                                                          });
                                                        }
                                                        _scheduleCaretReveal();
                                                      },
                                                  color: color,
                                                  showPlaceholder:
                                                      note
                                                          .blocks[index]
                                                          .text
                                                          .isEmpty &&
                                                      [
                                                        BlockKind.paragraph,
                                                        BlockKind.heading1,
                                                        BlockKind.heading2,
                                                        BlockKind.heading3,
                                                        BlockKind.code,
                                                        BlockKind.quote,
                                                        BlockKind.callout,
                                                      ].contains(
                                                        note.blocks[index].kind,
                                                      ),
                                                  controller:
                                                      controllers[note
                                                          .blocks[index]
                                                          .id]!,
                                                  focusNode:
                                                      focuses[note
                                                          .blocks[index]
                                                          .id]!,
                                                  scrollController:
                                                      scrolls[note
                                                          .blocks[index]
                                                          .id]!,
                                                  editorKey:
                                                      editorKeys[note
                                                          .blocks[index]
                                                          .id]!,
                                                  selectionControls:
                                                      selectionControls[note
                                                          .blocks[index]
                                                          .id]!,
                                                  onTapOutside: () {
                                                    final id =
                                                        note.blocks[index].id;
                                                    final controller =
                                                        controllers[id]!;
                                                    _collapseSelection(
                                                      controller,
                                                    );
                                                    focuses[id]?.unfocus();
                                                    _resetEditingTools();
                                                  },
                                                  onChecked: (value) {
                                                    final blocks = [
                                                      ...note.blocks,
                                                    ];
                                                    blocks[index] =
                                                        blocks[index].copyWith(
                                                          checked: value,
                                                        );
                                                    _edit(
                                                      note.copyWith(
                                                        blocks: blocks,
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: findOpen ? null : _continueWriting,
                                    child: SizedBox(
                                      // At the end, the last line stops near mid-screen, not the header.
                                      height:
                                          MediaQuery.sizeOf(context).height /
                                              2 +
                                          revealTail,
                                      width: double.infinity,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (!findOpen && !calendarKeyboard)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: inset,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (showBlockNotice) ...[
                                _blockNotice(context),
                                const SizedBox(height: 4),
                              ],
                              Container(
                                key: toolbarKey,
                                child: IgnorePointer(
                                  ignoring: draggingId != null,
                                  child: AnimatedOpacity(
                                    opacity: draggingId == null ? 1 : .18,
                                    duration: const Duration(milliseconds: 120),
                                    child: TextFieldTapRegion(
                                      child: _toolbar(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (slash case final command?
                          when !findOpen && draggingId == null)
                        Positioned.fill(
                          child: ValueListenableBuilder<Rect?>(
                            valueListenable: slashAnchor,
                            builder: (_, anchor, _) => anchor == null
                                ? const SizedBox.shrink()
                                : SlashBlockMenu(
                                    query: command.query,
                                    caret: anchor,
                                    bottomInset: inset + 88,
                                    onKind: (kind) {
                                      final source = note.blocks.firstWhere(
                                        (b) => b.id == command.id,
                                      );
                                      _insertSlashBlocks(command, [
                                        NoteBlock(
                                          kind: kind,
                                          depth: source.depth,
                                        ),
                                      ], pickImage: kind == BlockKind.image);
                                    },
                                    onTemplates: () =>
                                        _insertTemplate(command: command),
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Set<String> get _formats =>
      editingController
          ?.getSelectionStyle()
          .attributes
          .entries
          .where((e) => e.value.value != null)
          .map((e) => e.key)
          .toSet() ??
      {};

  Widget _toolbar() {
    final at = note.blocks.indexWhere((b) => b.id == active);
    final previous = at > 0 ? _previousSibling(at) : -1;
    final next = at < 0 ? note.blocks.length : subtreeEnd(note.blocks, at);
    final selection = editingController?.selection;
    return FormattingToolbar(
      surfaceKey: toolbarSurfaceKey,
      blockSelected: at >= 0 && selectedBlock == active,
      textSelected:
          editingFocus?.hasFocus == true &&
          selection != null &&
          selection.isValid &&
          !selection.isCollapsed,
      menu:
          menu.isTableMenu &&
              (at < 0 || note.blocks[at].kind != BlockKind.table)
          ? PillMenu.root
          : menu,
      onTemplates: _insertTemplate,
      onSaveTemplate: active == null || vaultSession != null
          ? null
          : () {
              final at = note.blocks.indexWhere((b) => b.id == active);
              if (at >= 0) {
                saveNoteTemplate(
                  paperKey.currentContext ?? context,
                  ref,
                  note,
                  blocks: note.blocks.sublist(at, subtreeEnd(note.blocks, at)),
                );
              }
            },
      tableCellSelected: tableEditor?.hasCell == true,
      tableActions: _tableActions(),
      onMenu: _showMenu,
      onBack: _backMenu,
      onClose: _resetEditingTools,
      pickerGroup: _pickerGroup,
      onPickerGroup: (group) => setState(() => _pickerGroup = group),
      enabled: at >= 0,
      activeKind: at < 0 ? null : note.blocks[at].kind,
      onKind: (kind) {
        final id = active;
        setState(() => menu = PillMenu.root);
        final block =
            note.blocks.where((b) => b.id == id).firstOrNull ??
            ([
                      BlockKind.image,
                      BlockKind.table,
                      BlockKind.calendar,
                    ].contains(kind) &&
                    note.blocks.length == 1 &&
                    note.blocks.single.kind == BlockKind.paragraph &&
                    note.blocks.single.text.trim().isEmpty
                ? note.blocks.single
                : null);
        if (kind == BlockKind.calendar) {
          if (block?.kind == BlockKind.paragraph &&
              block!.text.trim().isEmpty) {
            _kind(block.id, kind);
          } else {
            _add(kind);
          }
        } else if (block?.kind == BlockKind.calendar) {
          _add(kind);
          if (kind == BlockKind.image && active != null) _pickImage(active!);
        } else if (kind == BlockKind.calculation) {
          if (block != null &&
              block.kind == BlockKind.paragraph &&
              block.text.trim().isEmpty) {
            _kind(block.id, kind);
          } else {
            _add(kind);
          }
        } else if (block?.kind == BlockKind.calculation) {
          _add(kind);
          if (kind == BlockKind.image && active != null) _pickImage(active!);
        } else if (kind == BlockKind.details) {
          if (block != null &&
              block.kind == BlockKind.paragraph &&
              (block.text.trim().isEmpty ||
                  NoteDetails.fromLabelledText(block.copyText) != null)) {
            _kind(block.id, kind);
          } else {
            _add(kind);
          }
        } else if (block?.kind == BlockKind.details) {
          // Structured fields never disappear through a type change.
          _add(kind);
          if (kind == BlockKind.image && active != null) _pickImage(active!);
        } else if (kind == BlockKind.table) {
          if (block != null &&
              block.kind == BlockKind.paragraph &&
              block.text.trim().isEmpty) {
            _kind(block.id, kind);
          } else {
            _add(kind);
          }
        } else if (block?.kind == BlockKind.table) {
          // Type changes insert beside tables; existing cell contents stay intact.
          _add(kind);
          if (kind == BlockKind.image && active != null) _pickImage(active!);
        } else if (kind == BlockKind.image) {
          if (block != null &&
              block.kind == BlockKind.image &&
              block.image == null) {
            _pickImage(block.id);
          } else {
            if (block != null && block.text.trim().isEmpty) {
              _kind(block.id, kind);
            } else {
              _add(kind);
            }
            if (active != null) _pickImage(active!);
          }
        } else if (block?.kind == BlockKind.image && block?.image != null) {
          _add(kind);
        } else if (block == null) {
          _add(kind);
        } else if (kind == BlockKind.login &&
            block.kind == BlockKind.login &&
            !block.login!.isEmpty) {
          _add(kind);
        } else if (kind == BlockKind.login &&
            block.kind != BlockKind.login &&
            block.text.isNotEmpty &&
            LoginDetails.fromLabelledText(block.copyText) == null) {
          _add(kind);
        } else if (block.kind == BlockKind.login &&
            kind != BlockKind.login &&
            !block.login!.isEmpty) {
          _add(kind);
        } else if (kind == BlockKind.paragraph &&
            (block.text.trim().isNotEmpty || block.kind == BlockKind.divider)) {
          // Text is a single insert/reuse command. Filled blocks, including code,
          // stay intact; an empty block can be reused without another blank row.
          _add();
        } else {
          _kind(id!, kind);
          if (kind != BlockKind.divider &&
              kind != BlockKind.login &&
              kind != BlockKind.details &&
              kind != BlockKind.image &&
              kind != BlockKind.table) {
            focuses[id]?.requestFocus();
          }
        }
      },
      onCopyBlock: active == null ? null : () => _copyBlock(active!),
      onDuplicateBlock: at < 0 ? null : () => _duplicateBlock(at),
      onMergePrevious: canMergeBlocks(note.blocks, at - 1)
          ? () => _mergeBlock(at - 1)
          : null,
      onMergeRange:
          canMergeBlocks(note.blocks, at) && canMergeBlocks(note.blocks, at + 1)
          ? () => _chooseMergeEnd(at)
          : null,
      onMergeNext: canMergeBlocks(note.blocks, at)
          ? () => _mergeBlock(at)
          : null,
      onSplitBlock:
          at >= 0 &&
              controllers[active]?.selection.isCollapsed == true &&
              canSplitBlock(
                note.blocks[at],
                controllers[active]!.selection.baseOffset - 1,
              )
          ? _splitActiveBlock
          : null,
      onPasteFormatted: _pasteFormatted,
      onPasteBlock: ref.read(blockClipboardProvider)?.owner == workspace
          ? _pasteBlock
          : null,
      onFormat: _format,
      activeFormats: _formats,
      canIndent:
          at > 0 &&
          note.blocks[at].depth <= note.blocks[at - 1].depth &&
          note.blocks[at].depth < 6,
      canOutdent: at >= 0 && note.blocks[at].depth > 0,
      canMoveUp:
          previous >= 0 && note.blocks[previous].depth == note.blocks[at].depth,
      canMoveDown:
          at >= 0 &&
          next < note.blocks.length &&
          note.blocks[next].depth == note.blocks[at].depth,
      onUp: () => _moveBlock(-1),
      onDown: () => _moveBlock(1),
      onMoreSpace: () => _gap(12),
      onLessSpace: () => _gap(-12),
      onIndent: () => _indent(1),
      onOutdent: () => _indent(-1),
      onChild: () => _add(BlockKind.paragraph, true),
      onDone: () {
        _resetEditingTools();
        setState(() {
          selectedBlock = null;
          loginCollapseToken++;
          tableEditor?.finishEditing();
        });
        FocusManager.instance.primaryFocus?.unfocus();
      },
      onLink: _link,
    );
  }

  void _showMenu(PillMenu next) {
    if (next == menu) return;
    if (menu == PillMenu.root) {
      _menuHistory.clear();
      _pickerGroup = null;
    }
    _menuHistory.add(menu);
    setState(() {
      menu = next;
      slash = null;
    });
    if (next.isGridMenu) _scheduleCaretReveal();
  }

  void _backMenu() {
    if (menu == PillMenu.root) return;
    final previous = _menuHistory.isEmpty
        ? menu.parent
        : _menuHistory.removeLast();
    if (previous == PillMenu.root) {
      _resetEditingTools();
      return;
    }
    setState(() => menu = previous);
    if (previous.isGridMenu) _scheduleCaretReveal();
  }

  Future<void> _chooseMergeEnd(int first) async {
    final blocks = note.blocks;
    var last = first;
    while (canMergeBlocks(blocks, last)) {
      last++;
    }
    final end = await showModalBottomSheet<int>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Merge through block'),
              trailing: TextButton(
                onPressed: () => Navigator.pop(sheet, last),
                child: Text('All ${last - first + 1}'),
              ),
              subtitle: Text(
                'Start at block ${first + 1}. Choose the last block to include.',
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: last - first,
                itemBuilder: (_, index) {
                  final target = first + index + 1;
                  return ListTile(
                    leading: Text('${target + 1}'),
                    title: Text(
                      blocks[target].text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text('${index + 2} blocks'),
                    onTap: () => Navigator.pop(sheet, target),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted ||
        end == null ||
        privacyBusy ||
        vaultSession?.open == false ||
        ref.read(notesProvider.notifier).owner != workspace ||
        note.blocks.length <= end) {
      return;
    }
    for (var i = first; i <= end; i++) {
      if (note.blocks[i].id != blocks[i].id ||
          (i < end && !canMergeBlocks(note.blocks, i))) {
        return;
      }
    }
    _mergeBlock(first, through: end);
  }

  void _mergeBlock(int first, {int? through}) {
    if (!canMergeBlocks(note.blocks, first)) return;
    final caret = note.blocks[first].copyText.length + 2;
    final blocks = mergeBlocks(note.blocks, first, through: through);
    // Canonicalize before saving. Otherwise Quill's equivalent adjacent inserts
    // could register as a second edit on focus and require two Undo presses.
    final document = q.Document.fromJson(blocks[first].delta);
    try {
      blocks[first] = blocks[first].copyWith(
        delta: document.toDelta().toJson(),
      );
    } finally {
      document.close();
    }
    menu = PillMenu.root;
    _rebuild(
      note.copyWith(blocks: blocks),
      focus: blocks[first].id,
      focusOffset: caret,
    );
  }

  void _splitActiveBlock() {
    final controller = controllers[active];
    if (controller == null || !controller.selection.isCollapsed) return;
    final index = note.blocks.indexWhere((block) => block.id == active);
    final split = splitBlock(
      note.blocks,
      index,
      controller.selection.baseOffset - 1,
    );
    if (split == null) return;
    menu = PillMenu.root;
    _rebuild(note.copyWith(blocks: split.blocks), focus: split.nextId);
  }

  NoteCalendar? _previousTiffin() {
    final value = ref
        .read(preferencesProvider)
        .getString('tiffin_ledger_v1_$workspace');
    return value == null ? null : NoteCalendar.fromTiffinPreview(value);
  }

  void _updateCalendar(String id, NoteCalendar data) {
    if (changing || ref.read(notesProvider.notifier).owner != workspace) return;
    final at = note.blocks.indexWhere(
      (block) => block.id == id && block.kind == BlockKind.calendar,
    );
    if (at < 0 || identical(note.blocks[at].calendar, data)) return;
    final blocks = [...note.blocks];
    blocks[at] = blocks[at].copyWith(calendar: data);
    active = id;
    _edit(note.copyWith(blocks: blocks));
  }

  void _updateTable(String id, NoteTable data) {
    if (changing || ref.read(notesProvider.notifier).owner != workspace) return;
    final at = note.blocks.indexWhere(
      (b) => b.id == id && b.kind == BlockKind.table,
    );
    if (at < 0) return;
    final blocks = [...note.blocks];
    blocks[at] = blocks[at].copyWith(table: data);
    _edit(note.copyWith(blocks: blocks));
    _scheduleCaretReveal();
  }

  List<Widget> _tableActions() {
    final table = tableEditor;
    if (table == null) return const [];
    final data = note.blocks.where((b) => b.id == active).firstOrNull?.table;
    if (data == null) return const [];
    final cell = data.rows
        .expand((row) => row)
        .where((c) => c.id == table.selectedCellId)
        .firstOrNull;
    final selected = cell != null;
    Widget tool(
      String label,
      IconData icon,
      VoidCallback? action, {
      bool selected = false,
    }) => NexaToolButton(
      label: label,
      icon: icon,
      onPressed: action,
      selected: selected,
      danger: label == 'Remove row' || label == 'Remove column',
      disabledReason: action != null
          ? null
          : switch (label) {
              'Remove row' =>
                cell != null
                    ? 'A table must keep at least one row.'
                    : 'Select a table cell first.',
              'Remove column' =>
                cell != null
                    ? 'A table must keep at least one column.'
                    : 'Select a table cell first.',
              'Add row below' || 'Add row above' =>
                cell != null
                    ? 'This table has reached its ${NoteTable.maxRows}-row limit.'
                    : 'Select a table cell first.',
              'Add column right' || 'Add column left' =>
                cell != null
                    ? 'This table has reached its ${NoteTable.maxColumns}-column limit.'
                    : 'Select a table cell first.',
              _ => 'Select a table cell first.',
            },
    );
    final align = cell?.alignment ?? 'left';
    if (menu == PillMenu.tableAlignment) {
      return [
        for (final alignment in ['left', 'center', 'right'])
          tool(
            'Align cell $alignment',
            switch (alignment) {
              'center' => Icons.format_align_center,
              'right' => Icons.format_align_right,
              _ => Icons.format_align_left,
            },
            selected ? () => table.align(alignment) : null,
            selected: selected && align == alignment,
          ),
      ];
    }
    if (menu == PillMenu.tableStructure) {
      return [
        tool(
          'Header row',
          Icons.table_rows_outlined,
          table.toggleHeader,
          selected: data.hasHeader,
        ),
        tool(
          'Add row above',
          Icons.vertical_align_top_rounded,
          selected && data.rowCount < NoteTable.maxRows
              ? () => table.addRow(before: true)
              : null,
        ),
        tool(
          'Add column left',
          Icons.align_horizontal_left_rounded,
          selected && data.columnCount < NoteTable.maxColumns
              ? () => table.addColumn(before: true)
              : null,
        ),
        tool(
          'Remove row',
          Icons.playlist_remove_rounded,
          selected && data.rowCount > 1 ? table.deleteRow : null,
        ),
        tool(
          'Remove column',
          Icons.disabled_by_default_outlined,
          selected && data.columnCount > 1 ? table.deleteColumn : null,
        ),
      ];
    }
    return [
      tool('Next cell', Icons.navigate_next_rounded, table.nextCell),
      tool(
        'Previous cell',
        Icons.navigate_before_rounded,
        selected ? () => table.nextCell(backwards: true) : null,
      ),
      tool(
        'Add row below',
        Icons.playlist_add_rounded,
        selected && data.rowCount < NoteTable.maxRows ? table.addRow : null,
      ),
      tool(
        'Add column right',
        Icons.view_column_outlined,
        selected && data.columnCount < NoteTable.maxColumns
            ? table.addColumn
            : null,
      ),
      tool(
        'Table calculations',
        Icons.calculate_outlined,
        table.configureCalculations,
      ),
      tool(
        'Cell alignment',
        Icons.format_align_left,
        () => _showMenu(PillMenu.tableAlignment),
      ),
      tool(
        'Table structure',
        Icons.grid_on_rounded,
        () => _showMenu(PillMenu.tableStructure),
      ),
    ];
  }

  void _updateDetails(String id, NoteDetails data) {
    final at = note.blocks.indexWhere((b) => b.id == id);
    if (at < 0 || note.blocks[at].kind != BlockKind.details) return;
    final blocks = [...note.blocks];
    blocks[at] = blocks[at].copyWith(details: data);
    _edit(note.copyWith(blocks: blocks));
    _scheduleCaretReveal();
  }

  void _updateLogin(String id, LoginDetails data) {
    final at = note.blocks.indexWhere((b) => b.id == id);
    if (at < 0 || note.blocks[at].kind != BlockKind.login) return;
    final blocks = [...note.blocks];
    blocks[at] = blocks[at].copyWith(login: data);
    _edit(note.copyWith(blocks: blocks));
    _scheduleCaretReveal();
  }

  int _previousSibling(int at) {
    for (var i = at - 1; i >= 0; i--) {
      if (note.blocks[i].depth <= note.blocks[at].depth) return i;
    }
    return -1;
  }

  void _moveBlock(int direction) {
    final at = note.blocks.indexWhere((b) => b.id == active);
    if (at < 0) return;
    final target = direction < 0
        ? _previousSibling(at)
        : subtreeEnd(note.blocks, at);
    if (target < 0 ||
        target >= note.blocks.length ||
        note.blocks[target].depth != note.blocks[at].depth) {
      return;
    }
    final to = direction < 0 ? target : subtreeEnd(note.blocks, target) - 1;
    _edit(note.copyWith(blocks: moveSubtree(note.blocks, at, to)));
    _scheduleCaretReveal();
  }

  void _gap(int amount) {
    final at = note.blocks.indexWhere((b) => b.id == active);
    if (at < 0) return;
    if ((note.blocks[at].gapAfter + amount).clamp(0, 480) ==
        note.blocks[at].gapAfter) {
      return;
    }
    final blocks = [...note.blocks];
    blocks[at] = blocks[at].copyWith(
      gapAfter: (blocks[at].gapAfter + amount).clamp(0, 480),
    );
    _edit(note.copyWith(blocks: blocks));
  }

  void _indent(int delta) {
    final at = note.blocks.indexWhere((b) => b.id == active);
    if (at < 0) return;
    final blocks = changeDepth(note.blocks, at, delta);
    if (!identical(blocks, note.blocks)) _edit(note.copyWith(blocks: blocks));
  }

  void _useTodayAsTitle(BuildContext context) {
    if (title.text.trim().isNotEmpty) return;
    final date = MaterialLocalizations.of(context).formatFullDate(clock.now());
    title.value = TextEditingValue(
      text: date,
      selection: TextSelection.collapsed(offset: date.length),
    );
  }

  String _timestamp(BuildContext context, int milliseconds) {
    final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
    final l = MaterialLocalizations.of(context);
    return '${l.formatMediumDate(date)} ${date.year} · ${l.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }

  void _dragPointer(Offset point) {
    if (draggingId == null) return;
    final delta = point - dragStart;
    final axis = BlockDragMotion.resolveAxis(dragMotion.value.axis, delta);
    final next = BlockDragMotion(delta: delta, axis: axis);
    if (next.armed &&
        (!dragMotion.value.armed || next.copy != dragMotion.value.copy)) {
      HapticFeedback.selectionClick();
    }
    dragMotion.value = next;
    deleteHover = next.delete;
    copyHover = next.copy;
  }

  void _selectBlock(String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      active = id;
      selectedBlock = id;
      menu = PillMenu.root;
      slash = null;
    });
  }

  void _endDrag() {
    final id = draggingId;
    final hold = dragMotion.value.axis == BlockDragAxis.undecided;
    final remove = deleteHover || droppingDelete;
    final copy = !remove && (copyHover || droppingCopy);
    droppingDelete = remove;
    droppingCopy = copy;
    setState(() {
      draggingId = null;
      deleteHover = false;
      copyHover = false;
    });
    if (id == null) return;
    if (hold && !remove && !copy) {
      _selectBlock(id);
      return;
    }
    if (!remove && !copy) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (copy) {
        _copyBlock(id, copyPlainText: true);
      } else {
        _removeBlock(id);
      }
    });
  }

  Future<void> _copyBlock(String id, {bool copyPlainText = false}) async {
    final at = note.blocks.indexWhere((b) => b.id == id);
    if (at < 0 || ref.read(notesProvider.notifier).owner != workspace) return;
    final blocks = note.blocks.sublist(at, subtreeEnd(note.blocks, at));
    try {
      // A copied image must remain pasteable even if its source note is later
      // purged. Keep its bytes in this owner's private cache before copying.
      for (final block in blocks) {
        if (block.image != null) {
          final file = await ref.read(
            noteImageFileProvider((
              owner: workspace,
              noteId: note.id,
              image: block.image!,
            )).future,
          );
          if (file == null) throw StateError('Image is not downloaded.');
        }
      }
      if (!mounted || ref.read(notesProvider.notifier).owner != workspace) {
        return;
      }
      ref.read(blockClipboardProvider.notifier).copy(workspace, blocks);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Open this image online before copying it.'),
          ),
        );
      }
      return;
    }
    final text = copyPlainText
        ? blocks
              .where(
                (block) => !const {
                  BlockKind.details,
                  BlockKind.login,
                  BlockKind.image,
                  BlockKind.divider,
                }.contains(block.kind),
              )
              .map((block) => block.copyText)
              .where((value) => value.trim().isNotEmpty)
              .join('\n')
        : '';
    var notice = 'Block copied';
    if (text.isNotEmpty) {
      try {
        await NoteClipboard.copy(text, sensitive: vaultSession != null);
      } catch (_) {
        notice = 'Block copied in Scribefold';
      }
    }
    if (!mounted || ref.read(notesProvider.notifier).owner != workspace) return;
    _showBlockNotice(notice, canPaste: true);
  }

  Future<void> _pickImage(String id) async {
    if (importingImage != null || choosingImage) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      choosingImage = true;
      active = id;
      menu = PillMenu.root;
    });
    bool available() =>
        mounted &&
        ref.read(notesProvider.notifier).owner == workspace &&
        (vaultSession == null || vaultSession!.open) &&
        note.blocks.any((b) => b.id == id && b.kind == BlockKind.image);
    try {
      final source = await chooseImageSource(
        paperKey.currentContext ?? context,
      );
      if (source == null || !available()) return;
      setState(() {
        choosingImage = false;
        importingImage = id;
      });
      Future<dynamic> pick() =>
          ref.read(imageImporterProvider).pick(source: source);
      final picked = vaultSession == null
          ? await pick()
          : await vaultSession!.external(pick);
      if (picked == null || !available()) return;
      if (vaultSession != null) {
        await vaultSession!.importImage(picked.image, picked.bytes);
      } else {
        await ref
            .read(localStoreProvider)
            .images
            .write(workspace, picked.image, picked.bytes);
      }
      if (!available()) return;
      _edit(
        note.copyWith(
          blocks: [
            for (final block in note.blocks)
              block.id == id ? block.copyWith(image: picked.image) : block,
          ],
        ),
      );
    } catch (error) {
      if (mounted && available()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PlatformException && error.code == 'photos_unavailable'
                  ? 'Google Photos is not available. Choose Gallery or Files instead.'
                  : 'Could not add image. Try a JPG/PNG or check free storage.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          choosingImage = false;
          importingImage = null;
        });
      }
    }
  }

  void _duplicateBlock(int at) {
    final blocks = [...note.blocks];
    final end = subtreeEnd(blocks, at);
    final copies = BlockCopy(
      workspace,
      jsonEncode(
        blocks.sublist(at, end).map((block) => block.toJson()).toList(),
      ),
    ).instantiate(blocks[at].depth);
    blocks.insertAll(end, copies);
    _edit(note.copyWith(blocks: blocks));
    _selectBlock(copies.first.id);
    final id = copies.first.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || selectedBlock != id) return;
      final target = findBlockKeys[id]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 160),
        );
      }
    });
  }

  void _pasteBlock() {
    final copy = ref.read(blockClipboardProvider);
    if (copy == null ||
        copy.owner != workspace ||
        ref.read(notesProvider.notifier).owner != workspace) {
      return;
    }
    _insertClipboardBlocks(copy.instantiate);
  }

  Future<void> _pasteFormatted() async {
    final generation = epoch;
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Clipboard unavailable. Copy the text and try again.',
            ),
          ),
        );
      }
      return;
    }
    if (!mounted ||
        epoch != generation ||
        vaultSession?.open == false ||
        privacyBusy ||
        ref.read(notesProvider.notifier).owner != workspace) {
      return;
    }
    final text = data?.text;
    if (text == null ||
        text.trim().isEmpty ||
        text.length > 120000 ||
        '\n'.allMatches(text).length >= 1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Copy some text first, up to 120,000 characters and 1,000 lines.',
          ),
        ),
      );
      return;
    }
    final added = importedBlocks(text, null);
    _insertClipboardBlocks(
      (depth) => [
        for (final block in added)
          block.copyWith(depth: (depth + block.depth).clamp(0, 6)),
      ],
    );
  }

  void _insertClipboardBlocks(List<NoteBlock> Function(int) instantiate) {
    var at = note.blocks.indexWhere((b) => b.id == active);
    if (at < 0 &&
        note.blocks.length == 1 &&
        note.blocks.first.kind == BlockKind.paragraph &&
        note.blocks.first.copyText.isEmpty) {
      at = 0;
    }
    final depth = at < 0 ? 0 : note.blocks[at].depth;
    final added = instantiate(depth);
    final blocks = [...note.blocks];
    final empty =
        at >= 0 &&
        blocks[at].kind == BlockKind.paragraph &&
        blocks[at].copyText.isEmpty;
    final insertion = at < 0
        ? blocks.length
        : empty
        ? at
        : subtreeEnd(blocks, at);
    if (empty) blocks.removeAt(at);
    blocks.insertAll(insertion, added);
    _rebuild(note.copyWith(blocks: blocks), focus: added.first.id);
  }

  void _dismissBlockNotice() {
    blockNoticeTimer?.cancel();
    if (showBlockNotice && mounted) setState(() => showBlockNotice = false);
  }

  void _showBlockNotice(String message, {bool canPaste = false}) {
    blockNoticeTimer?.cancel();
    setState(() {
      blockNotice = message;
      blockNoticeCanPaste = canPaste;
      showBlockNotice = true;
    });
    // Unlike an action SnackBar, this notice always expires, including with
    // Android accessibility enabled. The permanent app-bar Undo stays available.
    blockNoticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => showBlockNotice = false);
    });
  }

  Widget _blockNotice(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Align(
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Material(
            key: const ValueKey('block-deleted-notice'),
            color: scheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(blockNotice),
                    ),
                  ),
                  TextButton(
                    onPressed: blockNoticeCanPaste
                        ? _pasteBlock
                        : () => _history(true),
                    child: Text(blockNoticeCanPaste ? 'Paste' : 'Undo'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteOptionsGrid extends PopupMenuEntry<String> {
  const _NoteOptionsGrid({super.key, required this.remindersAvailable});
  final bool remindersAvailable;

  @override
  double get height => 114;

  @override
  bool represents(String? value) => false;

  @override
  State<_NoteOptionsGrid> createState() => _NoteOptionsGridState();
}

class _NoteOptionsGridState extends State<_NoteOptionsGrid> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = TextButton.styleFrom(
      minimumSize: const Size(0, 52),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      backgroundColor: colors.surfaceContainer,
      disabledBackgroundColor: colors.surfaceContainer,
      foregroundColor: colors.onSurface,
      textStyle: theme.textTheme.labelMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    );

    Widget shortcut(
      String value,
      String title,
      IconData icon, {
      bool enabled = true,
    }) => TextButton(
      style: style,
      onPressed: enabled ? () => Navigator.pop(context, value) : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: enabled ? colors.primary : null),
          const SizedBox(height: 4),
          Text(title, textAlign: TextAlign.center),
        ],
      ),
    );

    Widget pair(Widget first, Widget second) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: first),
          const SizedBox(width: 6),
          Expanded(child: second),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          pair(
            shortcut('find', 'Find in note', Icons.search_rounded),
            shortcut('labels', 'Edit labels', Icons.label_outline_rounded),
          ),
          const SizedBox(height: 6),
          pair(
            shortcut(
              'reminders',
              'Reminders',
              Icons.notifications_none_rounded,
              enabled: widget.remindersAvailable,
            ),
            shortcut('backlinks', 'Backlinks', Icons.link_rounded),
          ),
        ],
      ),
    );
  }
}
