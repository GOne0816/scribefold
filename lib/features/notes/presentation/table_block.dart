import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';
import '../domain/note_table.dart';
import '../domain/document_find.dart';
import 'document_find_highlights.dart';
import 'document_find_navigation.dart';
import 'block_drag_listener.dart';
import 'block_text_controller.dart';
import 'editor_selection_controls.dart';
import 'inline_presentation.dart';
import 'nexa_rich_text.dart';
import 'note_link_dialog.dart';
import 'block_copy_button.dart';
import 'table_calculations_sheet.dart';
import '../domain/table_calculations.dart';

// Delta map key order is not content. Comparing JSON strings here would save
// unchanged linked cells on selection, and could retire their live editor.
bool _sameCellDelta(List<dynamic> a, List<dynamic> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final left = Map.of(a[i] as Map), right = Map.of(b[i] as Map);
    final leftStyle = left.remove('attributes') as Map?;
    final rightStyle = right.remove('attributes') as Map?;
    if (!mapEquals(left, right) ||
        !mapEquals(leftStyle ?? const {}, rightStyle ?? const {})) {
      return false;
    }
  }
  return true;
}

class _CellEditor {
  String id;
  final BlockTextController controller;
  final focus = FocusNode();
  final scroll = ScrollController();
  final key = GlobalKey<q.EditorState>();
  final subtreeKey = GlobalKey();
  final selection = EditorSelectionControls();
  bool disposed = false;
  _CellEditor(NoteTableCell cell)
    : id = cell.id,
      controller = BlockTextController(
        NoteBlock(delta: cell.delta),
        prose: false,
        // Backspace at an empty cell boundary must never delete another cell.
        onBoundaryBackspace: () {},
      );
  void dispose() {
    if (disposed) return;
    disposed = true;
    controller.dispose();
    focus.dispose();
    scroll.dispose();
  }
}

/// Only the selected cell owns a rich-text editor. Every other cell is a cheap
/// read-only span, so adding a table doesn't recreate hundreds of controllers.
class TableBlock extends StatefulWidget {
  final NoteBlock block;
  final int? reorderIndex;
  final ValueChanged<NoteTable>? onChanged;
  final ValueChanged<bool>? onSelectionChanged;
  const TableBlock({
    super.key,
    required this.block,
    this.reorderIndex,
    this.onChanged,
    this.onSelectionChanged,
  });
  @override
  State<TableBlock> createState() => TableBlockState();
}

class TableBlockState extends State<TableBlock> {
  final horizontalScroll = ScrollController();
  final findCellKeys = <String, GlobalKey>{};
  _CellEditor? _editor;
  bool updating = false;
  // Keyboard messages can arrive back-to-back before the parent rebuilds.
  // Always build the next edit on the latest accepted table, not the previous
  // widget snapshot, so a second cell cannot overwrite the first cell's edit.
  late NoteTable _data;
  NoteTable get data => _data;
  BlockTextController? get controller => _editor?.controller;
  FocusNode? get focus => _editor?.focus;
  GlobalKey<q.EditorState>? get editorKey => _editor?.key;
  bool get hasCell => _editor != null;
  String? get selectedCellId => _editor?.id;
  int get row => data.rows.indexWhere((r) => r.any((c) => c.id == _editor?.id));
  int get column =>
      row < 0 ? -1 : data.rows[row].indexWhere((c) => c.id == _editor?.id);

  @override
  void initState() {
    super.initState();
    _data = widget.block.table!;
  }

  void _publish(NoteTable next) {
    if (widget.onChanged == null) return;
    _data = next;
    widget.onChanged!(next);
  }

  @override
  void didUpdateWidget(covariant TableBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    _data = widget.block.table!;
    final editor = _editor;
    if (editor == null) return;
    final cell = data.rows
        .expand((r) => r)
        .where((c) => c.id == editor.id)
        .firstOrNull;
    if (cell == null) {
      _editor = null;
      _retire(editor);
    } else if (!_sameCellDelta(cell.delta, editor.controller.contentDelta)) {
      // External restore/Undo normally remounts the block; also handle a direct
      // replacement without sending stale data back from a focused controller.
      _editor = null;
      _retire(editor);
    }
  }

  void _retire(_CellEditor editor) {
    editor.focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => editor.dispose());
  }

  void selectCell(int r, int c) {
    if (widget.onChanged == null || !mounted) return;
    if (data.isComputed(r, c)) return;
    final cell = data.rows[r][c];
    if (_editor?.id == cell.id) {
      focus?.requestFocus();
      widget.onSelectionChanged?.call(true);
      return;
    }
    final previous = _editor;
    // Reparent the same live editor with its GlobalKey. Replacing the focus node
    // closes Android's input connection and briefly hides the keyboard on Next.
    if (previous != null) {
      updating = true;
      previous.id = cell.id;
      final oldDocument = previous.controller.document;
      previous.controller.document = q.Document.fromJson([
        {'insert': BlockTextController.boundary},
        ...cell.delta,
      ]);
      previous.controller.updateSelection(
        TextSelection.collapsed(
          offset: previous.controller.document.length - 1,
        ),
        q.ChangeSource.local,
      );
      previous.controller.toggledStyle = q.Style();
      previous.key.currentState?.resetDocumentInput(newClient: true);
      WidgetsBinding.instance.addPostFrameCallback((_) => oldDocument.close());
      updating = false;
      setState(() {});
      widget.onSelectionChanged?.call(true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _editor == previous && previous.id == cell.id) {
          previous.key.currentState?.resetDocumentInput();
          previous.focus.requestFocus();
          _revealCell(previous);
        }
      });
      return;
    }
    final next = _CellEditor(cell);
    next.controller.updateSelection(
      TextSelection.collapsed(offset: next.controller.document.length - 1),
      q.ChangeSource.local,
    );
    next.controller.addListener(() {
      if (!mounted || updating || _editor != next) return;
      commitCell();
      widget.onSelectionChanged?.call(next.focus.hasFocus);
    });
    next.focus.addListener(() {
      if (!mounted || updating || _editor != next) return;
      if (!next.focus.hasFocus && !next.controller.selection.isCollapsed) {
        final ignored = next.controller.ignoreFocusOnTextChange;
        next.controller.ignoreFocusOnTextChange = true;
        next.controller.updateSelection(
          TextSelection.collapsed(
            offset: next.controller.selection.extentOffset,
          ),
          q.ChangeSource.local,
        );
        next.controller.ignoreFocusOnTextChange = ignored;
      }
      setState(() {});
      widget.onSelectionChanged?.call(next.focus.hasFocus);
    });
    setState(() => _editor = next);
    widget.onSelectionChanged?.call(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editor == next) {
        next.focus.requestFocus();
        _revealCell(next);
        widget.onSelectionChanged?.call(true);
      }
    });
  }

  void _revealCell(_CellEditor editor) {
    final target = editor.key.currentContext;
    if (target != null && horizontalScroll.hasClients) {
      // Move only the table's horizontal viewport. Parent caret reveal
      // handles vertical keyboard avoidance, without whole-block jumps.
      final render = target.findRenderObject();
      final viewport = horizontalScroll.position.context.storageContext
          .findRenderObject();
      if (render is RenderBox &&
          viewport is RenderBox &&
          render.hasSize &&
          viewport.hasSize) {
        final left = render.localToGlobal(Offset.zero).dx;
        final start = viewport.localToGlobal(Offset.zero).dx;
        final overflow = left < start + 12
            ? left - start - 12
            : left + render.size.width > start + viewport.size.width - 12
            ? left + render.size.width - start - viewport.size.width + 12
            : 0.0;
        if (overflow != 0) {
          horizontalScroll.jumpTo(
            (horizontalScroll.offset + overflow).clamp(
              0,
              horizontalScroll.position.maxScrollExtent,
            ),
          );
        }
      }
    }
  }

  void commitCell({bool flushStaged = false}) {
    if (updating || row < 0 || column < 0 || controller == null) return;
    final delta = controller!.contentDelta;
    final baseline = flushStaged
        ? widget.block.table!.rows
              .expand((r) => r)
              .where((c) => c.id == _editor!.id)
              .firstOrNull
        : data.rows[row][column];
    if (baseline == null || !_sameCellDelta(delta, baseline.delta)) {
      _publish(data.setCell(row, column, delta));
    }
  }

  Future<Rect?> revealFindCell(String id, int start, int end) async {
    final root = findCellKeys[id]?.currentContext?.findRenderObject();
    if (root == null || !horizontalScroll.hasClients) return null;
    await horizontalScroll.position.ensureVisible(root, alignment: .1);
    if (!mounted) return null;
    if (_editor?.id == id && editorKey?.currentState != null) {
      final render = editorKey!.currentState!.renderEditor;
      final local = render.getLocalRectForCaret(
        TextPosition(offset: start + 1),
      );
      return Rect.fromPoints(
        render.localToGlobal(local.topLeft),
        render.localToGlobal(local.bottomRight),
      );
    }
    final r = data.rows.indexWhere((row) => row.any((cell) => cell.id == id));
    final c = r < 0 ? -1 : data.rows[r].indexWhere((cell) => cell.id == id);
    final paragraph = findParagraph(
      root,
      text: r >= 0 && c >= 0 && data.isComputed(r, c)
          ? data.displayTextAt(r, c)
          : null,
    );
    return paragraph == null ? null : paragraphFindRect(paragraph, start, end);
  }

  void finishEditing() => focus?.unfocus();
  void _structure(NoteTable next, int r, int c) {
    if (identical(next, data)) return;
    _publish(next);
    // The staged table already contains the new cell. Switch immediately:
    // typing after Next on the final row must not reach the previous cell
    // while waiting for the parent's next layout frame.
    selectCell(r.clamp(0, data.rowCount - 1), c.clamp(0, data.columnCount - 1));
  }

  void addRow({bool before = false}) {
    if (row < 0) return;
    final at = row + (before ? 0 : 1);
    _structure(data.insertRow(at), at, column);
  }

  void addColumn({bool before = false}) {
    if (column < 0) return;
    final at = column + (before ? 0 : 1);
    _structure(data.insertColumn(at), row, at);
  }

  void deleteRow() {
    if (row >= 0) _structure(data.removeRow(row), row, column);
  }

  void deleteColumn() {
    if (column >= 0) _structure(data.removeColumn(column), row, column);
  }

  void toggleHeader() => _publish(data.toggleHeader());
  Future<void> configureCalculations() async {
    commitCell();
    focus?.unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final before = jsonEncode(data.toJson()),
        originalColumns = data.columnCount;
    final result = await showTableCalculations(context, data);
    if (!mounted || result == null) return;
    if (jsonEncode(data.toJson()) != before) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Table changed. Reopen calculations to apply your settings.',
          ),
        ),
      );
      return;
    }
    if (jsonEncode(result.toJson()) != before) _publish(result);
    if (result.columnCount > originalColumns) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && horizontalScroll.hasClients) {
          horizontalScroll.jumpTo(horizontalScroll.position.maxScrollExtent);
        }
      });
    }
  }

  void nextCell({bool backwards = false}) {
    if (row < 0) {
      selectCell(0, 0);
      return;
    }
    var index = row * data.columnCount + column + (backwards ? -1 : 1);
    while (index >= 0 &&
        index < data.rowCount * data.columnCount &&
        data.isComputed(index ~/ data.columnCount, index % data.columnCount)) {
      index += backwards ? -1 : 1;
    }
    if (index < 0) return;
    if (index >= data.rowCount * data.columnCount) {
      if (data.rowCount < NoteTable.maxRows) {
        _structure(data.insertRow(data.rowCount), data.rowCount, 0);
      }
    } else {
      selectCell(index ~/ data.columnCount, index % data.columnCount);
    }
  }

  void align(String value) {
    final c = controller;
    if (c == null) return;
    // One operation across all paragraphs aligns the cell, including new lines.
    c.formatText(
      1,
      c.document.length - 1,
      q.Attribute.fromKeyValue('align', value == 'left' ? null : value),
    );
    focus?.requestFocus();
  }

  @override
  void dispose() {
    _editor?.dispose();
    horizontalScroll.dispose();
    super.dispose();
  }

  Widget _editCell(BuildContext context, TextStyle style) {
    final editor = _editor!;
    final reading = !editor.focus.hasFocus;
    return GestureDetector(
      key: editor.subtreeKey,
      behavior: HitTestBehavior.opaque,
      onTapUp: reading
          ? (details) {
              if (hitsInlineOpenControl(
                editor.key.currentState?.renderEditor,
                details.globalPosition,
              )) {
                return;
              }
              if (openInlineLinkAt(
                context,
                editor.key.currentState?.renderEditor,
                details.globalPosition,
              )) {
                return;
              }
              final position = editor.key.currentState?.renderEditor
                  .getPositionForOffset(details.globalPosition);
              if (position != null) {
                editor.controller.placeCaret(position);
              }
              editor.focus.requestFocus();
            }
          : null,
      child: ReadingPointerGate(
        reading: reading,
        child: Stack(
          children: [
            if (editor.controller.contentText == '\n')
              IgnorePointer(
                child: Text(
                  data.hasHeader && row == 0
                      ? 'Heading ${column + 1}'
                      : 'Type…',
                  style: style.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant
                        .withValues(alpha: .6),
                  ),
                ),
              ),
            q.QuillEditor(
              controller: editor.controller,
              focusNode: editor.focus,
              scrollController: editor.scroll,
              config: q.QuillEditorConfig(
                editorKey: editor.key,
                paintCursorAboveText: true,
                customShortcuts: documentFindShortcuts,
                customActions: documentFindActions(context),
                scrollable: false,
                padding: EdgeInsets.zero,
                textInputAction: TextInputAction.next,
                onPerformAction: (action) {
                  if (action == TextInputAction.next) nextCell();
                },
                // Physical Tab follows the same row-major order as keyboard Next.
                // ignore: experimental_member_use
                onKeyPressed: (event, _) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.tab) {
                    nextCell(
                      backwards: HardwareKeyboard.instance.isShiftPressed,
                    );
                    return KeyEventResult.handled;
                  }
                  return null;
                },
                textSelectionControls:
                    Theme.of(context).platform == TargetPlatform.iOS
                    ? null
                    : editor.selection,
                onTapOutside: (event, node) {
                  final tableBox = this.context.findRenderObject();
                  final insideTable =
                      tableBox is RenderBox &&
                      (tableBox.localToGlobal(Offset.zero) & tableBox.size)
                          .contains(event.position);
                  if (!insideTable &&
                      node.hasFocus &&
                      !editor.selection.containsHandle(event.position)) {
                    node.unfocus();
                  }
                },
                onTapDown: (details, _) => hitsInlineOpenControl(
                  editor.key.currentState?.renderEditor,
                  details.globalPosition,
                ),
                onTapUp: (details, _) => hitsInlineOpenControl(
                  editor.key.currentState?.renderEditor,
                  details.globalPosition,
                ),
                onLaunchUrl: (url) => openNoteLink(context, url),
                textSpanBuilder:
                    (context, node, offset, text, spanStyle, recognizer) =>
                        inlinePresentationSpan(
                          context,
                          node,
                          offset,
                          text,
                          spanStyle,
                          recognizer,
                          findCellField(widget.block.id, editor.id),
                        ),
                customStyles: q.DefaultStyles(
                  paragraph: q.DefaultTextBlockStyle(
                    style,
                    const q.HorizontalSpacing(0, 0),
                    const q.VerticalSpacing(0, 0),
                    const q.VerticalSpacing(0, 0),
                    null,
                  ),
                  inlineCode: q.InlineCodeStyle(
                    style: style.copyWith(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 14,
                    ),
                    backgroundColor: Colors.transparent,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget content = NoteTableView(
      key: ValueKey('block-surface-${widget.block.id}'),
      table: data,
      blockId: widget.block.id,
      scrollController: horizontalScroll,
      selectedCellId: _editor?.id,
      cellKey: DocumentFindScope.maybeOf(context)?.result == null
          ? null
          : (id) => findCellKeys.putIfAbsent(id, () => GlobalKey()),
      onCellTap: widget.onChanged == null ? null : selectCell,
      cellBuilder: (context, cell, r, c, style) =>
          _editor?.id == cell.id ? _editCell(context, style) : null,
    );
    if (widget.reorderIndex != null) {
      content = BlockDragListener(
        index: widget.reorderIndex!,
        enabled: focus?.hasFocus != true,
        child: content,
      );
    }
    return content;
  }
}

/// Shared editor/history/card geometry; thumbnails show a bounded 3×3 sample.
class NoteTableView extends StatelessWidget {
  final NoteTable table;
  final bool compact;
  final String? blockId;
  final ScrollController? scrollController;
  final String? selectedCellId;
  final GlobalKey Function(String id)? cellKey;
  final void Function(int row, int column)? onCellTap;
  final Widget? Function(BuildContext, NoteTableCell, int, int, TextStyle)?
  cellBuilder;
  const NoteTableView({
    super.key,
    required this.table,
    this.compact = false,
    this.blockId,
    this.scrollController,
    this.selectedCellId,
    this.cellKey,
    this.onCellTap,
    this.cellBuilder,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final colors = Theme.of(context).colorScheme;
      final columns = compact
          ? math.min(3, table.columnCount)
          : table.columnCount;
      final rows = compact ? math.min(3, table.rowCount) : table.rowCount;
      final cellWidth = compact
          ? constraints.maxWidth / columns
          : math.max(
              MediaQuery.textScalerOf(context).scale(150),
              constraints.maxWidth / columns,
            );
      final border = colors.outlineVariant.withValues(
        alpha: compact ? .45 : .65,
      );
      Widget grid = Table(
        defaultColumnWidth: FixedColumnWidth(cellWidth),
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        border: TableBorder.symmetric(
          inside: BorderSide(color: border, width: .7),
        ),
        children: [
          for (var r = 0; r < rows; r++)
            TableRow(
              decoration: BoxDecoration(
                color: table.hasHeader && r == 0
                    ? colors.primary.withValues(alpha: compact ? .08 : .10)
                    : Colors.transparent,
              ),
              children: [
                for (var c = 0; c < columns; c++)
                  Builder(
                    builder: (context) {
                      final cell = table.rows[r][c];
                      final style = TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: compact ? 12 : 16,
                        height: 1.4,
                        color: colors.onSurface,
                        fontWeight: table.hasHeader && r == 0
                            ? FontWeight.w600
                            : FontWeight.w400,
                      );
                      final content =
                          cellBuilder?.call(context, cell, r, c, style) ??
                          _cellText(context, cell, style, r, c);
                      return Semantics(
                        label: 'Row ${r + 1}, column ${c + 1}',
                        selected: selectedCellId == cell.id,
                        child: GestureDetector(
                          key: ValueKey('table-cell-${cell.id}'),
                          behavior: HitTestBehavior.opaque,
                          onTapUp: onCellTap == null
                              ? null
                              : (details) {
                                  final root = context.findRenderObject();
                                  if (openInlineLinkAt(
                                    context,
                                    root is RenderBox ? root : null,
                                    details.globalPosition,
                                  )) {
                                    return;
                                  }
                                  onCellTap!(r, c);
                                },
                          child: Container(
                            key: cellKey?.call(cell.id),
                            constraints: BoxConstraints(
                              minHeight: compact ? 34 : 48,
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 7 : 12,
                              vertical: compact ? 7 : 11,
                            ),
                            foregroundDecoration: selectedCellId == cell.id
                                ? BoxDecoration(
                                    border: Border.all(
                                      color: colors.primary.withValues(
                                        alpha: .7,
                                      ),
                                      width: 1.2,
                                    ),
                                  )
                                : null,
                            child: content,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          if (!compact && table.calculations?.summaries.isNotEmpty == true)
            TableRow(
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: .055),
              ),
              children: [
                for (var c = 0; c < columns; c++) _summaryCell(context, c),
              ],
            ),
        ],
      );
      if (compact) {
        grid = SizedBox(width: constraints.maxWidth, child: grid);
      } else {
        grid = Scrollbar(
          controller: scrollController,
          notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
          child: SingleChildScrollView(
            controller: scrollController,
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: cellWidth * columns, child: grid),
          ),
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: grid),
      );
    },
  );

  Widget _summaryCell(BuildContext context, int column) {
    final kind = table.summaryKind(column);
    if (kind == null) return const SizedBox.shrink();
    final value = table.summaryAt(column),
        colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind == ColumnSummary.total ? 'Total' : 'Average',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  value.result ?? value.error ?? '—',
                  key: ValueKey('table-summary-$column'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 16,
                    color: colors.primary,
                  ),
                ),
              ),
              if (value.result != null)
                BlockCopyButton(
                  label:
                      'Copy ${kind == ColumnSummary.total ? 'total' : 'average'} column ${column + 1}',
                  value: value.result!,
                  compact: true,
                ),
            ],
          ),
          Text(
            '${value.numbers} numbers${value.ignored == 0 ? '' : ' · ${value.ignored} ignored'}',
            style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _cellText(
    BuildContext context,
    NoteTableCell cell,
    TextStyle style,
    int row,
    int column,
  ) {
    if (compact) {
      return Text(
        table.displayTextAt(row, column).isEmpty
            ? '—'
            : table.displayTextAt(row, column),
        textAlign: switch (cell.alignment) {
          'center' => TextAlign.center,
          'right' => TextAlign.right,
          _ => TextAlign.start,
        },
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    if (table.isComputed(row, column)) {
      final value = table.numberAt(row, column);
      return Tooltip(
        message:
            value.error ?? 'Calculated automatically from two input columns',
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              value.error == null
                  ? Icons.functions_rounded
                  : Icons.error_outline_rounded,
              size: 14,
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: .65),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: NexaRichText(
                textAlign: TextAlign.end,
                style: style.copyWith(fontFamily: 'JetBrainsMono'),
                text: TextSpan(
                  children: [
                    documentFindSpan(
                      context,
                      blockId == null ? '' : findCellField(blockId!, cell.id),
                      0,
                      table.displayTextAt(row, column).isEmpty
                          ? '—'
                          : table.displayTextAt(row, column),
                      (part, match, last) => presentedSpan(
                        context,
                        part,
                        style.copyWith(fontFamily: 'JetBrainsMono'),
                        const {},
                        findMatch: match,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (cell.text.isEmpty) {
      return Text(
        onCellTap == null
            ? ''
            : table.hasHeader && row == 0
            ? 'Heading ${column + 1}'
            : 'Type…',
        style: style.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant
              .withValues(alpha: .6),
        ),
      );
    }
    final values = cell.delta;
    var offset = 0;
    final spans = <InlineSpan>[];
    for (var i = 0; i < values.length; i++) {
      final attrs = values[i]['attributes'] as Map? ?? {};
      final raw = values[i]['insert'] as String;
      final text = i == values.length - 1
          ? raw.replaceFirst(RegExp(r'\n$'), '')
          : raw;
      final next = i + 1 < values.length
          ? values[i + 1]['attributes'] as Map?
          : null;
      final style = TextStyle(
        fontWeight: attrs['bold'] == true ? FontWeight.w700 : null,
        fontStyle: attrs['italic'] == true ? FontStyle.italic : null,
        decoration: TextDecoration.combine([
          if (attrs['underline'] == true) TextDecoration.underline,
          if (attrs['strike'] == true) TextDecoration.lineThrough,
        ]),
        color: attrs['link'] == null
            ? null
            : Theme.of(context).colorScheme.primary,
      );
      spans.add(
        documentFindSpan(
          context,
          blockId == null ? '' : findCellField(blockId!, cell.id),
          offset,
          text,
          (part, match, last) => presentedSpan(
            context,
            part,
            style,
            attrs,
            suffix: last && (next == null || next['link'] != attrs['link']),
            interactive: false,
            findMatch: match,
          ),
        ),
      );
      offset += raw.length;
    }
    return NexaRichText(
      style: style,
      textAlign: switch (cell.alignment) {
        'center' => TextAlign.center,
        'right' => TextAlign.right,
        _ => TextAlign.start,
      },
      text: TextSpan(children: spans),
    );
  }
}
