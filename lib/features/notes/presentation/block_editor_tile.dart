import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/preferences.dart';

import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';
import '../domain/note_calendar.dart';
import '../domain/calendar_entry.dart';
import 'calendar_block.dart';
import 'block_drag_listener.dart';
import 'block_text_controller.dart';
import 'structured_block_frame.dart';
import 'calculation_frame.dart';
import 'editor_selection_controls.dart';
import 'block_list_layout.dart';
import '../domain/login_details.dart';
import 'login_block.dart';
import 'details_block.dart';
import '../domain/note_details.dart';
import 'table_block.dart';
import 'document_find_highlights.dart';
import '../domain/note_table.dart';
import 'note_checkbox.dart';
import 'note_link_dialog.dart';
import 'inline_presentation.dart';
import '../../images/presentation/image_block.dart';

class BlockEditorTile extends StatelessWidget {
  final NoteBlock b;
  final String noteId;
  final bool imageBusy;
  final VoidCallback? onImagePick, onImageSelect;
  final GlobalKey<TableBlockState>? tableKey;
  final ValueChanged<NoteTable>? onTableChanged;
  final NoteCalendar? previousTiffin;
  final ValueChanged<NoteCalendar>? onCalendarChanged;
  final ValueChanged<CalendarEntry>? onCalendarReminder;
  final ValueChanged<bool>? onTableSelectionChanged;
  final int index, number;
  final Color color;
  final bool showPlaceholder, isLast, followsHeading;
  final BlockTextController controller;
  final FocusNode focusNode;
  final ScrollController scrollController;
  final GlobalKey<q.EditorState> editorKey;
  final EditorSelectionControls selectionControls;
  final double indent, markerGutter;
  final ValueChanged<LoginDetails> onLoginChanged;
  final ValueChanged<NoteDetails>? onDetailsChanged;
  final LoginFieldFocus onLoginFieldFocus;
  final bool loginAutofocus;
  final int loginCollapseToken;
  final ValueChanged<bool?> onChecked;
  final VoidCallback onTapOutside;
  const BlockEditorTile({
    super.key,
    required this.b,
    this.noteId = '',
    this.tableKey,
    this.onTableChanged,
    this.previousTiffin,
    this.onCalendarChanged,
    this.onCalendarReminder,
    this.onTableSelectionChanged,
    this.imageBusy = false,
    this.onImagePick,
    this.onImageSelect,
    required this.index,
    required this.number,
    required this.color,
    this.showPlaceholder = false,
    this.isLast = false,
    this.followsHeading = false,
    required this.controller,
    required this.focusNode,
    required this.scrollController,
    required this.editorKey,
    required this.selectionControls,
    required this.indent,
    required this.markerGutter,
    required this.onLoginChanged,
    this.onDetailsChanged,
    required this.onLoginFieldFocus,
    this.loginAutofocus = false,
    this.loginCollapseToken = 0,
    required this.onChecked,
    required this.onTapOutside,
  });
  Widget _frame(Widget child) => b.kind == BlockKind.calculation
      ? CalculationFrame(expression: b.text, child: child)
      : StructuredBlockFrame(block: b, child: child);
  @override
  Widget build(BuildContext context) {
    if (b.kind == BlockKind.calendar) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: indent,
          top: 8,
          bottom: 8 + (isLast ? 0 : b.gapAfter.toDouble()),
        ),
        child: TextFieldTapRegion(
          child: Consumer(
            builder: (context, ref, _) => CalendarBlock(
              calendar: b.calendar!,
              previousTiffin: previousTiffin,
              reorderIndex: index,
              onChanged: onCalendarChanged,
              onReminder: onCalendarReminder,
              onFieldFocus: onLoginFieldFocus,
              weekStartsOn: ref.watch(calendarWeekStartProvider),
            ),
          ),
        ),
      );
    }
    if (b.kind == BlockKind.table) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: indent,
          top: 8,
          bottom: 8 + (isLast ? 0 : b.gapAfter.toDouble()),
        ),
        child: TextFieldTapRegion(
          child: TableBlock(
            key: tableKey,
            block: b,
            reorderIndex: index,
            onChanged: onTableChanged,
            onSelectionChanged: onTableSelectionChanged,
          ),
        ),
      );
    }
    if (b.kind == BlockKind.image) {
      return Padding(
        padding: EdgeInsetsDirectional.only(start: indent),
        child: ImageBlock(
          noteId: noteId,
          block: b,
          index: index,
          busy: imageBusy,
          onPick: onImagePick,
          onSelect: onImageSelect,
          isLast: isLast,
        ),
      );
    }
    if (b.kind == BlockKind.details) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: indent,
          top: 4,
          bottom: 4 + (isLast ? 0 : b.gapAfter.toDouble()),
        ),
        child: DetailsBlock(
          block: b,
          onChanged: onDetailsChanged,
          onFieldFocus: onLoginFieldFocus,
          autofocus: loginAutofocus,
          reorderIndex: index,
          collapseToken: loginCollapseToken,
        ),
      );
    }
    if (b.kind == BlockKind.login) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: indent,
          top: 2,
          bottom: 4 + (isLast ? 0 : b.gapAfter.toDouble()),
        ),
        child: LoginBlock(
          block: b,
          onChanged: onLoginChanged,
          onFieldFocus: onLoginFieldFocus,
          autofocus: loginAutofocus,
          reorderIndex: index,
          collapseToken: loginCollapseToken,
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final level = b.kind.headingLevel;
    final heading = level != null;
    final headingTop = switch (level) {
      1 => followsHeading ? 12.0 : 20.0,
      2 => followsHeading ? 8.0 : 14.0,
      3 => followsHeading ? 6.0 : 10.0,
      _ => 2.0,
    };
    final bottom = switch (level) {
      1 => 4.0,
      2 => 3.0,
      3 => 2.0,
      _ => 4.0,
    };
    final task = b.kind == BlockKind.checklist;
    final quote = b.kind == BlockKind.quote;
    final size = switch (b.kind) {
      BlockKind.heading1 => 26.0,
      BlockKind.heading2 => 22.0,
      BlockKind.heading3 => 18.0,
      BlockKind.code => 14.0,
      _ => 16.0,
    };
    final style = TextStyle(
      color: task && b.checked ? scheme.onSurfaceVariant : scheme.onSurface,
      decoration: task && b.checked ? TextDecoration.lineThrough : null,
      fontSize: size,
      height: heading ? 1.25 : 1.4,
      fontFamily: [BlockKind.code, BlockKind.calculation].contains(b.kind)
          ? 'JetBrainsMono'
          : 'Roboto',
      fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
      fontStyle: quote ? FontStyle.italic : FontStyle.normal,
    );
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(size) * (heading ? 1.25 : 1.4);
    final taskSpacing = BlockListLayout.checkboxSpacing(
      size,
      MediaQuery.textScalerOf(context),
    );
    final inline = style.copyWith(
      fontFamily: 'JetBrainsMono',
      fontSize: size - 1,
      backgroundColor: Colors.transparent,
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: indent,
        top: task
            ? taskSpacing
            : index == 0
            ? 2
            : headingTop,
        // A trailing gap separates blocks; after the final block it should not
        // let the last line scroll above the comfortable end-of-document stop.
        bottom:
            (task ? taskSpacing : bottom) +
            (isLast ? 0 : b.gapAfter.toDouble()),
      ),
      child: Column(
        children: [
          BlockDragListener(
            index: index,
            enabled: !focusNode.hasFocus,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: focusNode.hasFocus
                  ? null
                  : (details) {
                      if (hitsInlineOpenControl(
                        editorKey.currentState?.renderEditor,
                        details.globalPosition,
                      )) {
                        return;
                      }
                      if (openInlineLinkAt(
                        context,
                        editorKey.currentState?.renderEditor,
                        details.globalPosition,
                      )) {
                        return;
                      }
                      final position = editorKey.currentState?.renderEditor
                          .getPositionForOffset(details.globalPosition);
                      if (position != null) {
                        controller.placeCaret(position);
                      }
                      focusNode.requestFocus();
                    },
              // ReadingPointerGate hides the unfocused Quill hit target. Keep
              // its outer surface in the text field group until tap-up.
              child: TapRegion(
                groupId: EditableText,
                enabled: b.kind != BlockKind.divider,
                behavior: HitTestBehavior.translucent,
                child: Container(
                  key: ValueKey('block-surface-${b.id}'),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (task)
                        NoteCheckbox(
                          key: ValueKey('checkbox-${b.id}'),
                          checked: b.checked,
                          onChanged: onChecked,
                          width: markerGutter,
                          trailingGap: BlockListLayout.checkboxGap(
                            size,
                            MediaQuery.textScalerOf(context),
                          ),
                          size: BlockListLayout.checkboxSize(
                            size,
                            MediaQuery.textScalerOf(context),
                          ),
                          height: lineHeight,
                        ),
                      if (b.kind == BlockKind.bullet ||
                          b.kind == BlockKind.numbered)
                        BlockListMarker(
                          block: b,
                          number: number,
                          gutter: markerGutter,
                        ),
                      Expanded(
                        child: b.kind == BlockKind.divider
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(height: 1),
                              )
                            : Padding(
                                padding: EdgeInsets.zero,
                                child: _frame(
                                  ReadingPointerGate(
                                    reading: !focusNode.hasFocus,
                                    child: Stack(
                                      children: [
                                        if (showPlaceholder ||
                                            (b.kind == BlockKind.calculation &&
                                                b.text.isEmpty))
                                          IgnorePointer(
                                            child: Text(
                                              heading
                                                  ? 'Heading ${b.kind == BlockKind.heading1
                                                        ? 1
                                                        : b.kind == BlockKind.heading2
                                                        ? 2
                                                        : 3}'
                                                  : b.kind ==
                                                        BlockKind.calculation
                                                  ? 'Calculate…'
                                                  : b.kind == BlockKind.code
                                                  ? 'Write code…'
                                                  : quote
                                                  ? 'Write a quote…'
                                                  : b.kind == BlockKind.callout
                                                  ? 'Add a thought…'
                                                  : 'Start writing or type / to add a block...',
                                              style: style.copyWith(
                                                color: scheme.onSurfaceVariant
                                                    .withValues(alpha: .65),
                                              ),
                                            ),
                                          ),
                                        q.QuillEditor(
                                          controller: controller,
                                          focusNode: focusNode,
                                          scrollController: scrollController,
                                          config: q.QuillEditorConfig(
                                            editorKey: editorKey,
                                            textCapitalization:
                                                controller.capitalization,
                                            paintCursorAboveText: true,
                                            customShortcuts:
                                                documentFindShortcuts,
                                            customActions: documentFindActions(
                                              context,
                                            ),
                                            onTapDown: (details, _) =>
                                                hitsInlineOpenControl(
                                                  editorKey
                                                      .currentState
                                                      ?.renderEditor,
                                                  details.globalPosition,
                                                ),
                                            onTapUp: (details, _) =>
                                                hitsInlineOpenControl(
                                                  editorKey
                                                      .currentState
                                                      ?.renderEditor,
                                                  details.globalPosition,
                                                ),
                                            textSelectionControls:
                                                Theme.of(context).platform ==
                                                        TargetPlatform.iOS ||
                                                    Theme.of(context)
                                                            .platform ==
                                                        TargetPlatform.macOS
                                                ? null
                                                : selectionControls,
                                            onTapOutside: (event, node) {
                                              if (node.hasFocus &&
                                                  !selectionControls
                                                      .containsHandle(
                                                        event.position,
                                                      )) {
                                                onTapOutside();
                                              }
                                            },
                                            scrollable: false,
                                            onLaunchUrl: (url) =>
                                                openNoteLink(context, url),
                                            textSpanBuilder:
                                                (
                                                  context,
                                                  node,
                                                  offset,
                                                  text,
                                                  style,
                                                  recognizer,
                                                ) => inlinePresentationSpan(
                                                  context,
                                                  node,
                                                  offset,
                                                  text,
                                                  style,
                                                  recognizer,
                                                  b.id,
                                                ),
                                            padding: EdgeInsets.zero,
                                            customStyles: q.DefaultStyles(
                                              paragraph:
                                                  q.DefaultTextBlockStyle(
                                                    style,
                                                    const q.HorizontalSpacing(
                                                      0,
                                                      0,
                                                    ),
                                                    const q.VerticalSpacing(
                                                      0,
                                                      0,
                                                    ),
                                                    const q.VerticalSpacing(
                                                      0,
                                                      0,
                                                    ),
                                                    null,
                                                  ),
                                              inlineCode: q.InlineCodeStyle(
                                                style: inline,
                                                header1: inline,
                                                header2: inline,
                                                header3: inline,
                                                // The shared span painter renders
                                                // code in editor/cards/history.
                                                backgroundColor:
                                                    Colors.transparent,
                                                radius: const Radius.circular(
                                                  4,
                                                ),
                                              ),
                                              link: TextStyle(
                                                color: scheme.primary,
                                                decoration:
                                                    TextDecoration.underline,
                                                decorationStyle:
                                                    TextDecorationStyle.solid,
                                                decorationColor: scheme.primary
                                                    .withValues(alpha: .7),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
