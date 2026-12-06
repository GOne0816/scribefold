import 'package:flutter/material.dart';

import '../domain/document_find.dart';
import '../domain/note.dart';
import '../domain/note_details.dart';
import '../../../app/motion.dart';
import '../../../app/theme.dart';
import 'details_card_surface.dart';
import 'details_card_face.dart';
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
  NoteDetails? editStructure;
  final headerKey = GlobalKey();
  bool restoredFold = false;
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
  }

  NoteDetails? _lastData;

  bool get editable => widget.onChanged != null;
  @override
  void initState() {
    super.initState();
    _readData(widget.block.details!);
    editing = editable && (data.isEmpty || widget.autofocus);
    expanded = editing;
    if (editing) editStructure = data;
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
      editStructure = null;
      focusRow = null;
      _nameFocus?.unfocus();
    } else if (widget.autofocus &&
        !oldWidget.autofocus &&
        editable &&
        data.isEmpty &&
        !groupFocus.hasFocus) {
      editing = true;
      editStructure = data;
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

  static const _templates = {
    'ATM / debit card': [
      'Cardholder name',
      'Card number',
      'Expiry date',
      'CVV',
    ],
    'Credit card': ['Cardholder name', 'Card number', 'Expiry date', 'CVV'],
    'PAN card': ['Name', 'PAN number', 'Date of birth'],
    'Aadhaar card': ['Name', 'Aadhaar number', 'Date of birth'],
    'Bank account': [
      'Account holder',
      'Bank name',
      'Account number',
      'IFSC / routing code',
    ],
  };

  void _applyTemplate(String name) {
    if (!data.isEmpty) return;
    final next = NoteDetails(
      name: name,
      rows: [for (final label in _templates[name]!) DetailEntry(label: label)],
    );
    setState(() {
      editStructure = next;
      focusRow = next.rows.first.id;
      focusRequest++;
    });
    _change(next);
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

  Future<void> _showCardActions() async {
    final header = headerKey.currentContext?.findRenderObject();
    final overlay = Overlay.of(context).context.findRenderObject();
    if (header is! RenderBox || overlay is! RenderBox) return;
    final origin = header.localToGlobal(Offset.zero, ancestor: overlay);
    final colors = Theme.of(context).colorScheme;
    final bottom = origin.dy + header.size.height + 3;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final leading = origin.dx;
    final trailing = overlay.size.width - origin.dx - header.size.width;
    final edit = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromLTRB(
        rtl ? leading : leading + header.size.width,
        bottom,
        rtl ? trailing + header.size.width : trailing,
        overlay.size.height - bottom,
      ),
      color: colors.surfaceContainerHigh,
      elevation: 4,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(noteCardCornerRadius),
        side: BorderSide(color: colors.outlineVariant),
      ),
      menuPadding: const EdgeInsets.all(4),
      constraints: const BoxConstraints(minWidth: 152, maxWidth: 220),
      items: [
        PopupMenuItem(
          value: true,
          height: 44,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 17, color: colors.primary),
              const SizedBox(width: 10),
              const Flexible(child: Text('Edit details')),
            ],
          ),
        ),
      ],
    );
    if (!mounted || edit != true || !editable || !expanded || editing) return;
    setState(() {
      editStructure = data;
      editing = true;
      focusRow = null;
    });
  }

  void _finishEditing() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      editing = false;
      editStructure = null;
      expanded = true;
      focusRow = null;
    });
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
    final face = DetailsCardFace.fromDetails(
      widget.block.id,
      data,
      structure: edit ? editStructure : null,
      editField: edit ? _entry : null,
      matchedRow: revealMatch ? matched?.cellId : null,
    );
    final canToggle = !edit && !finding;
    final canShowActions = canToggle && open && editable;
    final title = Container(
      key: headerKey,
      constraints: const BoxConstraints(minHeight: 48),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
      child: _nameField(colors, edit),
    );
    final header = Row(
      children: [
        Expanded(
          child: canToggle
              ? Semantics(
                  key: ValueKey('details-toggle-${widget.block.id}'),
                  button: true,
                  expanded: open,
                  onTap: _toggle,
                  onLongPress: canShowActions ? _showCardActions : null,
                  child: Tooltip(
                    message: open ? 'Collapse details' : 'Expand details',
                    triggerMode: TooltipTriggerMode.manual,
                    excludeFromSemantics: true,
                    child: GestureDetector(
                      excludeFromSemantics: true,
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggle,
                      onLongPress: canShowActions ? _showCardActions : null,
                      onSecondaryTap: canShowActions ? _showCardActions : null,
                      child: title,
                    ),
                  ),
                )
              : title,
        ),
        if (edit && data.isEmpty)
          TextFieldTapRegion(
            child: PopupMenuButton<String>(
              tooltip: 'Choose a Details template',
              icon: const Icon(Icons.dashboard_customize_outlined, size: 19),
              onSelected: _applyTemplate,
              itemBuilder: (_) => [
                for (final template in _templates.keys)
                  PopupMenuItem(value: template, child: Text(template)),
              ],
            ),
          ),
        if (edit) ...[
          TextFieldTapRegion(
            child: IconButton(
              tooltip: 'Add detail',
              onPressed: data.rows.length < NoteDetails.maxRows ? _add : null,
              icon: const Icon(Icons.add_rounded, size: 20),
            ),
          ),
          TextFieldTapRegion(
            child: Tooltip(
              message: 'Done editing details',
              child: TextButton(
                onPressed: _finishEditing,
                child: const Text('Done'),
              ),
            ),
          ),
        ],
      ],
    );
    final body = open
        ? Padding(
            key: const ValueKey('details-open'),
            padding: const EdgeInsets.fromLTRB(12, 1, 12, 10),
            child: face ?? (edit ? _editingFields(colors) : _readingFields()),
          )
        : const SizedBox(
            key: ValueKey('details-folded'),
            width: double.infinity,
          );
    final content = Align(
      alignment: AlignmentDirectional.topStart,
      child: DetailsCardSurface(
        key: ValueKey('block-surface-${widget.block.id}'),
        cardFace: face != null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (edit || finding || MediaQuery.disableAnimationsOf(context))
              body
            else
              AnimatedSwitcher(
                duration: NexaMotion.quick,
                switchInCurve: NexaMotion.curve,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    for (final child in previous)
                      IgnorePointer(child: ExcludeSemantics(child: child)),
                    ?current,
                  ],
                ),
                transitionBuilder: (child, animation) => SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
                child: body,
              ),
          ],
        ),
      ),
    );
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
          contentPadding: EdgeInsets.zero,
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

  Widget _readingFields() => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= 264 &&
          MediaQuery.textScalerOf(context).scale(16) <= 20;
      const gap = 8.0;
      final rows = data.rows.where((r) => !r.isEmpty);
      final shortLabel = RegExp(
        r'^(expiry|expir(?:y|ation) date|cvv|cvc|valid thru|date of birth)$',
        caseSensitive: false,
      );
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final row in rows)
            SizedBox(
              width:
                  wide &&
                      shortLabel.hasMatch(row.label.trim()) &&
                      row.value.length <= 20 &&
                      !row.value.contains('\n')
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth,
              child: DetailsValueRow(
                key: ValueKey('detail-read-${row.id}'),
                blockId: widget.block.id,
                row: row,
              ),
            ),
        ],
      );
    },
  );

  Widget _editingFields(ColorScheme colors) => Column(
    children: [
      for (var i = 0; i < data.rows.length; i++) ...[
        Divider(height: 1, color: colors.outlineVariant.withValues(alpha: .45)),
        _entry(
          data.rows[i],
          DetailValueStyle.standard,
          data.rows.elementAtOrNull(i + 1)?.id,
        ),
      ],
    ],
  );

  Widget _entry(DetailEntry row, DetailValueStyle style, String? nextId) {
    return _DetailRow(
      key: ValueKey('detail-row-${row.id}'),
      blockId: widget.block.id,
      row: row,
      style: style,
      editing: true,
      autofocus: focusRow == row.id,
      focusRequest: focusRequest,
      onChanged: (value) => _change(data.replace(value)),
      onFieldFocus: widget.onFieldFocus,
      onRemove:
          data.rows.length > 1 &&
              (style == DetailValueStyle.standard ||
                  style == DetailValueStyle.cardExtra)
          ? () => _remove(row.id)
          : null,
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
  final DetailValueStyle style;
  final bool editing, autofocus;
  final int focusRequest;
  final ValueChanged<DetailEntry> onChanged;
  final EditorFieldFocus? onFieldFocus;
  final VoidCallback? onRemove, onNext;
  const _DetailRow({
    super.key,
    required this.blockId,
    required this.row,
    required this.style,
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
    final card = widget.style != DetailValueStyle.standard;
    final hero = widget.style == DetailValueStyle.identifier;
    final labelStyle = TextStyle(
      fontFamily: 'Roboto',
      fontSize: card ? 10 : 12,
      letterSpacing: card ? .7 : null,
      height: 1.25,
      color: colors.onSurfaceVariant,
    );
    final valueStyle = TextStyle(
      fontFamily: hero
          ? 'JetBrainsMono'
          : card
          ? 'SpaceGrotesk'
          : 'Roboto',
      fontSize: hero
          ? 20
          : card
          ? 13
          : 15,
      height: 1.35,
      letterSpacing: hero ? .25 : (card ? .1 : null),
      fontWeight: card ? FontWeight.w500 : null,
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

    final remove = widget.onRemove;
    return Padding(
      padding: card
          ? const EdgeInsets.symmetric(horizontal: 5, vertical: 2)
          : const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (remove == null)
            field(0)
          else
            Row(
              children: [
                Expanded(child: field(0)),
                TextFieldTapRegion(
                  child: IconButton(
                    tooltip: row.label.isEmpty
                        ? 'Remove detail'
                        : 'Remove ${row.label}',
                    onPressed: remove,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          field(1),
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
