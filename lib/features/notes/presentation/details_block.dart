import 'package:flutter/material.dart';

import '../domain/document_find.dart';
import '../domain/note.dart';
import '../domain/note_details.dart';
import '../../../app/motion.dart';
import 'details_card_surface.dart';
import 'details_value_row.dart';
import 'block_drag_listener.dart';
import 'document_find_highlights.dart';
import 'document_find_navigation.dart';
import 'editor_field_focus.dart';
import 'nexa_rich_text.dart';

/// A compact folded card; only an open card mounts its value rows. Editing
/// stays inline, with a value-only copy action and no extra dialogs.
class DetailsBlock extends StatefulWidget {
  final NoteBlock block;
  final ValueChanged<NoteDetails>? onChanged;
  final EditorFieldFocus? onFieldFocus;
  final bool autofocus;
  final int collapseToken;
  final int? reorderIndex;
  const DetailsBlock({
    super.key,
    required this.block,
    this.onChanged,
    this.onFieldFocus,
    this.autofocus = false,
    this.collapseToken = 0,
    this.reorderIndex,
  });
  @override
  State<DetailsBlock> createState() => _DetailsBlockState();
}

class _DetailsBlockState extends State<DetailsBlock> {
  late bool editing, expanded;
  bool restoredFold = false;
  int filledRows = 0;
  final groupFocus = FocusNode(debugLabel: 'details-block');
  TextEditingController? _name;
  FocusNode? _nameFocus;
  TextEditingController get name =>
      _name ??= (TextEditingController(text: data.name)
        ..addListener(_revealName));
  FocusNode get nameFocus =>
      _nameFocus ??= (FocusNode()..addListener(_revealName));
  final nameKey = GlobalKey();
  bool syncingName = false;
  void _revealName() {
    if (mounted && !syncingName && _nameFocus?.hasFocus == true) {
      widget.onFieldFocus?.call(nameKey, name, nameFocus);
    }
  }

  String? focusRow;
  int focusRequest = 0;
  late NoteDetails data;
  // IME edits can arrive before the parent rebuilds. Keep the latest full row
  // set immediately, so the following row action cannot restore stale values.
  void _change(NoteDetails next) {
    _readData(next);
    widget.onChanged!(next);
  }

  void _readData(NoteDetails next) {
    if (identical(next, _lastData)) return;
    data = next;
    _lastData = next;
    filledRows = next.rows.where((row) => !row.isEmpty).length;
  }

  NoteDetails? _lastData;

  bool get editable => widget.onChanged != null;
  @override
  void initState() {
    super.initState();
    _readData(widget.block.details!);
    editing = editable && (data.isEmpty || widget.autofocus);
    expanded = editing;
    if (widget.autofocus) focusRow = data.rows.first.id;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (restoredFold) return;
    restoredFold = true;
    final stored = PageStorage.maybeOf(context)
        ?.readState(context, identifier: 'details-fold-${widget.block.id}');
    if (!editing && stored is bool) expanded = stored;
  }

  void _rememberFold() => PageStorage.maybeOf(context)?.writeState(
    context,
    expanded,
    identifier: 'details-fold-${widget.block.id}',
  );

  @override
  void didUpdateWidget(covariant DetailsBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    _readData(widget.block.details!);
    syncingName = true;
    if (_name != null && name.text != data.name) {
      name.value = TextEditingValue(
        text: data.name,
        selection: TextSelection.collapsed(
          offset: name.selection.extentOffset.clamp(0, data.name.length),
        ),
      );
    }
    syncingName = false;
    if (widget.collapseToken != oldWidget.collapseToken) {
      editing = false;
      focusRow = null;
      _nameFocus?.unfocus();
    } else if (widget.autofocus &&
        !oldWidget.autofocus &&
        editable &&
        !groupFocus.hasFocus) {
      editing = true;
      expanded = true;
      focusRow = data.rows.first.id;
      focusRequest++;
    }
  }

  @override
  void dispose() {
    _name?.dispose();
    _nameFocus?.dispose();
    groupFocus.dispose();
    super.dispose();
  }

  void _add() {
    if (data.rows.length >= NoteDetails.maxRows) return;
    final next = data.add();
    setState(() {
      focusRow = next.rows.last.id;
      focusRequest++;
    });
    _change(next);
  }

  void _remove(String id) {
    final at = data.rows.indexWhere((r) => r.id == id);
    if (at < 0) return;
    final next = data.remove(id);
    // Focus a surviving row before the deleted field leaves the tree.
    setState(() {
      focusRow = next.rows[(at - 1).clamp(0, next.rows.length - 1)].id;
      focusRequest++;
    });
    _change(next);
  }

  void _toggle() {
    if (editing) return;
    setState(() => expanded = !expanded);
    _rememberFold();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final find = DocumentFindScope.maybeOf(context);
    final finding = find?.result != null;
    final edit = editing && editable && !finding;
    // Search reveals only the currently matched card's values. Nothing is
    // saved or unfolded in unrelated cards, and clearing Find restores folds.
    final matched = find?.current;
    final revealMatch =
        matched?.blockId == widget.block.id && matched?.cellId != null;
    final open = edit || expanded || revealMatch;
    final header = InkWell(
      excludeFromSemantics: true,
      onTap: !edit && !finding ? _toggle : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _nameField(colors, edit),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.credit_card_rounded,
                  size: 22,
                  color: colors.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '$filledRows ${filledRows == 1 ? 'field' : 'fields'}',
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 12,
                      height: 1.3,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (edit)
                  TextFieldTapRegion(
                    child: IconButton(
                      tooltip: 'Add detail',
                      onPressed: data.rows.length < NoteDetails.maxRows
                          ? _add
                          : null,
                      icon: const Icon(Icons.add_rounded, size: 20),
                    ),
                  ),
                if (editable)
                  TextFieldTapRegion(
                    child: IconButton(
                      tooltip: edit ? 'Done editing details' : 'Edit details',
                      onPressed: () {
                        if (edit) FocusManager.instance.primaryFocus?.unfocus();
                        setState(() {
                          editing = !edit;
                          expanded = true;
                          focusRequest++;
                          focusRow = edit ? null : data.rows.first.id;
                        });
                        _rememberFold();
                      },
                      icon: Icon(
                        edit ? Icons.check_rounded : Icons.edit_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                if (!edit)
                  Semantics(
                    expanded: open,
                    child: IconButton(
                      key: ValueKey('details-toggle-${widget.block.id}'),
                      tooltip: open ? 'Collapse details' : 'Expand details',
                      onPressed: finding ? null : _toggle,
                      icon: Icon(
                        open
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 24,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final card = DetailsCardSurface(
      key: ValueKey('block-surface-${widget.block.id}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          // Remove the body entirely when folded; don't use Offstage or
          // maintainState/opacity to retain hidden fields and copy controls.
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Divider(
                    height: 1,
                    endIndent: 8,
                    color: colors.primary.withValues(alpha: .18),
                  ),
                  for (var i = 0; i < data.rows.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        endIndent: 8,
                        color: colors.outlineVariant.withValues(alpha: .3),
                      ),
                    _entry(data.rows[i], i, edit),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
    // Only reading folds animate height; typing and Find get their final
    // geometry immediately for stable caret and match-reveal calculations.
    final content = edit || finding
        ? card
        : NexaAnimatedSize(alignment: Alignment.topCenter, child: card);
    return Focus(
      focusNode: groupFocus,
      canRequestFocus: false,
      child: widget.reorderIndex == null
          ? content
          : BlockDragListener(
              index: widget.reorderIndex!,
              enabled: !edit,
              child: content,
            ),
    );
  }

  Widget _nameField(ColorScheme colors, bool edit) {
    final style = TextStyle(
      fontFamily: 'SpaceGrotesk',
      fontSize: 15,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    );
    if (!edit) {
      return NexaRichText(
        key: ValueKey(findDetailsNameField(widget.block.id)),
        text: TextSpan(
          children: [
            plainFindSpan(
              context,
              findDetailsNameField(widget.block.id),
              data.displayName,
              style,
            ),
          ],
        ),
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Semantics(
      label: 'Details block name',
      child: TextField(
        key: nameKey,
        controller: name,
        focusNode: nameFocus,
        style: style,
        scrollPadding: EdgeInsets.zero,
        textCapitalization: TextCapitalization.words,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        onEditingComplete: () {},
        decoration: const InputDecoration(
          hintText: 'Details',
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 10),
        ),
        onChanged: (value) => _change(data.copyWith(name: value)),
        onTapOutside: (_) => nameFocus.unfocus(),
        onSubmitted: (_) => setState(() {
          focusRow = data.rows.first.id;
          focusRequest++;
        }),
      ),
    );
  }

  Widget _entry(DetailEntry row, int index, bool edit) {
    if (!edit) {
      return DetailsValueRow(
        key: ValueKey('detail-read-${row.id}'),
        blockId: widget.block.id,
        row: row,
      );
    }
    final nextId = index + 1 < data.rows.length
        ? data.rows[index + 1].id
        : null;
    return _DetailRow(
      key: ValueKey('detail-row-${row.id}'),
      blockId: widget.block.id,
      row: row,
      editing: edit,
      autofocus: focusRow == row.id,
      focusRequest: focusRequest,
      onChanged: (value) => _change(data.replace(value)),
      onFieldFocus: widget.onFieldFocus,
      onRemove: data.rows.length > 1 ? () => _remove(row.id) : null,
      onNext: nextId != null
          ? () => setState(() {
              focusRow = nextId;
              focusRequest++;
            })
          : data.rows.length < NoteDetails.maxRows
          ? _add
          : null,
    );
  }
}

class _DetailRow extends StatefulWidget {
  final String blockId;
  final DetailEntry row;
  final bool editing, autofocus;
  final int focusRequest;
  final ValueChanged<DetailEntry> onChanged;
  final EditorFieldFocus? onFieldFocus;
  final VoidCallback? onRemove, onNext;
  const _DetailRow({
    super.key,
    required this.blockId,
    required this.row,
    required this.editing,
    required this.autofocus,
    required this.focusRequest,
    required this.onChanged,
    required this.onFieldFocus,
    required this.onRemove,
    required this.onNext,
  });
  @override
  State<_DetailRow> createState() => _DetailRowState();
}

class _DetailRowState extends State<_DetailRow> {
  late final fields = [
    TextEditingController(text: widget.row.label),
    TextEditingController(text: widget.row.value),
  ];
  final focuses = [FocusNode(), FocusNode()];
  final keys = [GlobalKey(), GlobalKey()];
  bool syncing = false;
  void _reveal(int i) {
    if (mounted && !syncing && focuses[i].hasFocus) {
      widget.onFieldFocus?.call(keys[i], fields[i], focuses[i]);
    }
  }

  void _focus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.editing) {
        final i = fields.first.text.isEmpty ? 0 : 1;
        fields[i].selection = TextSelection.collapsed(
          offset: fields[i].text.length,
        );
        focuses[i].requestFocus();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < 2; i++) {
      focuses[i].addListener(() => _reveal(i));
      fields[i].addListener(() => _reveal(i));
    }
    if (widget.editing && widget.autofocus) _focus();
  }

  @override
  void didUpdateWidget(covariant _DetailRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    syncing = true;
    final values = [widget.row.label, widget.row.value];
    for (var i = 0; i < 2; i++) {
      if (fields[i].text != values[i]) {
        fields[i].value = TextEditingValue(
          text: values[i],
          selection: TextSelection.collapsed(
            offset: fields[i].selection.extentOffset.clamp(0, values[i].length),
          ),
        );
      }
      if (!widget.editing) focuses[i].unfocus();
    }
    syncing = false;
    if (widget.editing &&
        widget.autofocus &&
        (!oldWidget.autofocus ||
            !oldWidget.editing ||
            widget.focusRequest != oldWidget.focusRequest)) {
      _focus();
    }
  }

  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    for (final focus in focuses) {
      focus.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final row = widget.row;
    final labelStyle = TextStyle(
      fontFamily: 'Roboto',
      fontSize: 12,
      height: 1.25,
      color: colors.onSurfaceVariant,
    );
    final valueStyle = TextStyle(
      fontFamily: 'Roboto',
      fontSize: 15,
      height: 1.35,
      color: colors.onSurface,
    );
    Widget field(int i) => TextField(
      key: keys[i],
      controller: fields[i],
      focusNode: focuses[i],
      minLines: 1,
      maxLines: i == 0 ? 1 : null,
      autocorrect: false,
      enableSuggestions: false,
      scrollPadding: EdgeInsets.zero,
      style: i == 0 ? labelStyle : valueStyle,
      textInputAction: TextInputAction.next,
      // Keep the current connection until the requested row exists next frame.
      onEditingComplete: () {},
      decoration: InputDecoration(
        hintText: i == 0 ? 'Label' : 'Value',
        isDense: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 4),
      ),
      onChanged: (_) => widget.onChanged(
        row.copyWith(label: fields[0].text, value: fields[1].text),
      ),
      onTapOutside: (_) => focuses[i].unfocus(),
      onSubmitted: (_) {
        if (i == 0) {
          fields[1].selection = TextSelection.collapsed(
            offset: fields[1].text.length,
          );
          focuses[1].requestFocus();
        } else {
          widget.onNext?.call();
        }
      },
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [field(0), field(1)],
            ),
          ),
          detailsCopyButton(row),
          if (widget.editing)
            TextFieldTapRegion(
              child: IconButton(
                tooltip: row.label.isEmpty
                    ? 'Remove detail'
                    : 'Remove ${row.label}',
                onPressed: widget.onRemove,
                icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
              ),
            ),
        ],
      ),
    );
  }
}

/// Match a field by identity, not its text: two equal values in the same block
/// must scroll to their own row rather than the first matching paragraph.
Rect? detailsFindRect(BuildContext blockContext, DocumentFindMatch match) {
  Element? field;
  void visit(Element element) {
    if (field != null) return;
    if (element.widget.key == ValueKey(match.fieldId)) {
      field = element;
    } else {
      element.visitChildElements(visit);
    }
  }

  blockContext.visitChildElements(visit);
  final root = field?.findRenderObject();
  final paragraph = root == null ? null : findParagraph(root);
  return paragraph == null
      ? null
      : paragraphFindRect(paragraph, match.range.start, match.range.end);
}
