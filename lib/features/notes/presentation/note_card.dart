import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../domain/note.dart';
import '../domain/calculation.dart';
import '../domain/search_query.dart';
import '../domain/note_search.dart';
import 'block_list_layout.dart';
import '../domain/note_structure.dart';
import 'search_highlight.dart';
import 'note_checkbox.dart';
import 'note_tile_layout.dart';
import 'inline_presentation.dart';
import 'nexa_rich_text.dart';
import 'table_block.dart';
import 'structured_block_frame.dart';
import '../../images/presentation/note_image_view.dart';

class NoteCard extends StatelessWidget {
  final Note note;
  final SearchQuery? searchQuery;
  final NoteSearchHit? searchHit;
  final bool selected, selectionMode;
  final List<String> visibleLockedLabels;
  final int? trashDaysLeft;
  final VoidCallback onTap, onLongPress;
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onLongPress,
    this.searchQuery,
    this.searchHit,
    this.selected = false,
    this.selectionMode = false,
    this.visibleLockedLabels = const [],
    this.trashDaysLeft,
  });
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    final accent = noteAccentOf(note.color);
    final corners = BorderRadius.circular(noteCardCornerRadius);
    final compact = NoteTileLayout.isCompact(note);
    final paper = notePaperTheme(
      note.color,
      brightness: scheme.brightness,
      amoled: isAmoledTheme(context),
      appAccent: appAccentOf(context),
    );
    final trailing = selectionMode
        ? Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 18,
            color: ink,
          )
        : note.isPinned
        ? Icon(Icons.push_pin_rounded, size: 14, color: ink)
        : null;
    final days = trashDaysLeft;
    final date = switch (days) {
      null => _date(context, note.updatedAt),
      0 => 'Deleting soon',
      1 => '1 day left',
      _ => '$days days left',
    };
    final labels = note.isLocked ? visibleLockedLabels : note.labels;
    final labelText = labels.isEmpty
        ? ''
        : note.isLocked
        ? labels.map((label) => '# $label').join(' · ')
        : '# ${searchHit?.matchedLabel ?? labels.first}';
    final taskCount = note.taskCount;
    final border = selected ? scheme.primary : scheme.outlineVariant;
    final marker = scheme.brightness == Brightness.dark
        ? accent
        : Color.lerp(accent, ink, .26)!;
    return Semantics(
      label: '${note.displayTitle}${note.isPinned ? ', pinned' : ''}',
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? scheme.surfaceContainer
            : Color.lerp(scheme.surfaceContainerLow, accent, .018),
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: BorderSide(color: border),
        ),
        child: InkWell(
          borderRadius: corners,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: compact ? 10 : 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (note.hasCardTitle) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              top: 3,
                              bottom: 3,
                              width: 3,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: marker,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 11),
                              child: searchQuery == null
                                  ? Text(
                                      note.displayTitle,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 17,
                                        height: 1.25,
                                        letterSpacing: -.3,
                                        color: ink,
                                      ),
                                    )
                                  : SearchHighlight(
                                      key: ValueKey('search-title-${note.id}'),
                                      text: note.displayTitle,
                                      query: searchQuery!,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 17,
                                        height: 1.25,
                                        letterSpacing: -.3,
                                        color: ink,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      if (trailing != null)
                        Padding(
                          padding: EdgeInsets.only(
                            left: 6,
                            top: selectionMode ? 0 : 2,
                          ),
                          child: trailing,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Expanded(
                  child: note.isLocked
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: NoteTileLayout.unlockIconExtent,
                                height: NoteTileLayout.unlockIconExtent,
                                decoration: BoxDecoration(
                                  color: marker.withValues(alpha: .12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.lock_outline_rounded,
                                  size: 17,
                                  color: marker,
                                ),
                              ),
                              const SizedBox(height: NoteTileLayout.unlockGap),
                              Text(
                                'Tap to unlock',
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: NoteTileLayout.unlockTextStyle.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Theme(
                          data: paper,
                          child: ClipRect(
                            child: LayoutBuilder(
                              builder: (context, viewport) => OverflowBox(
                                alignment: Alignment.topLeft,
                                minHeight: 0,
                                maxHeight: double.infinity,
                                child: searchHit != null
                                    ? SearchHighlight(
                                        key: ValueKey(
                                          'search-excerpt-${note.id}',
                                        ),
                                        text: searchHit!.excerpt,
                                        query: searchQuery!,
                                        style: TextStyle(
                                          fontSize: 13,
                                          height: 1.4,
                                          color: ink.withValues(alpha: .85),
                                          fontFamily: 'Roboto',
                                        ),
                                      )
                                    : Builder(
                                        builder: (context) {
                                          final layout =
                                              BlockListLayout.measure(
                                                context,
                                                note.blocks
                                                    .take(
                                                      NoteTileLayout
                                                          .previewBlockLimit,
                                                    )
                                                    .toList(),
                                                viewport.maxWidth,
                                                fontSize: 13,
                                              );
                                          return Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              for (
                                                var index = 0;
                                                index < note.blocks.length &&
                                                    index <
                                                        NoteTileLayout
                                                            .previewBlockLimit;
                                                index++
                                              )
                                                _preview(
                                                  context,
                                                  index,
                                                  layout,
                                                  (viewport.maxHeight /
                                                              MediaQuery.textScalerOf(
                                                                context,
                                                              ).scale(13) /
                                                              1.4)
                                                          .ceil() +
                                                      1,
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                              ),
                            ),
                          ),
                        ),
                ),
                if (taskCount > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: note.completedTasks / taskCount,
                            minHeight: 3,
                            backgroundColor: ink.withValues(alpha: .1),
                            color: ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${note.completedTasks}/$taskCount',
                        style: TextStyle(fontSize: 11, color: ink),
                      ),
                    ],
                  ),
                ],
                SizedBox(height: compact ? 6 : 12),
                Row(
                  children: [
                    if (!note.hasCardTitle && trailing != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: trailing,
                      ),
                    if (labelText.isNotEmpty)
                      Expanded(
                        child: searchQuery == null || note.isLocked
                            ? Text(
                                labelText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              )
                            : SearchHighlight(
                                key: ValueKey('search-label-${note.id}'),
                                text: labelText,
                                query: searchQuery!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                      )
                    else
                      const Spacer(),
                    Text(
                      date,
                      semanticsLabel: days == null
                          ? null
                          : days == 0
                          ? 'Permanent deletion due'
                          : '$date until permanent deletion',
                      style: TextStyle(
                        color: days == null
                            ? ink.withValues(alpha: .7)
                            : scheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(
    BuildContext context,
    int index,
    BlockListLayout layout,
    int maxLines,
  ) {
    final b = note.blocks[index];
    final ink = Theme.of(context).colorScheme.onSurface;
    if (b.kind == BlockKind.calendar) {
      return Padding(
        padding: EdgeInsets.only(left: layout.indents[index], bottom: 6),
        child: Text(
          b.text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    if (b.kind == BlockKind.calculation) {
      return Padding(
        padding: EdgeInsets.only(left: layout.indents[index], bottom: 6),
        child: Text(
          Calculation.preview(b.text),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 13,
            height: 1.4,
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: .85),
          ),
        ),
      );
    }
    if (b.kind == BlockKind.table) {
      return Padding(
        padding: EdgeInsets.only(left: layout.indents[index], bottom: 6),
        child: NoteTableView(table: b.table!, compact: true),
      );
    }
    if (b.kind == BlockKind.image) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: b.image == null
            ? const Icon(Icons.image_outlined)
            : NoteImageView(noteId: note.id, image: b.image!, thumbnail: true),
      );
    }
    if (b.kind == BlockKind.details) {
      final accent = Theme.of(context).colorScheme.primary;
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: layout.indents[index],
          bottom: 6,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: NoteTileLayout.detailsPreviewMaxWidth,
          ),
          child: DecoratedBox(
            key: ValueKey('details-preview-${b.id}'),
            decoration: BoxDecoration(
              border: Border.all(color: accent.withValues(alpha: .25)),
              color: accent.withValues(alpha: .075),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: NoteTileLayout.detailsPreviewPadding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.badge_outlined,
                    color: accent,
                    size: NoteTileLayout.detailsPreviewIcon,
                  ),
                  const SizedBox(width: NoteTileLayout.detailsPreviewGap),
                  Flexible(
                    child: Text(
                      b.details!.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: NoteTileLayout.detailsPreviewStyle.copyWith(
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (b.kind == BlockKind.login) {
      final data = b.login!;
      return Padding(
        padding: EdgeInsets.only(left: layout.indents[index], bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.key_rounded,
              size: 15,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.platform.trim().isEmpty
                        ? 'Login details'
                        : data.platform,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'SpaceGrotesk',
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (data.account.isNotEmpty)
                    Text(
                      data.account,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: 12,
                        height: 1.3,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (b.kind == BlockKind.divider) {
      return Divider(color: ink.withValues(alpha: .2));
    }
    final quote = b.kind == BlockKind.quote;
    final framed = quote || b.kind == BlockKind.callout;
    final style = TextStyle(
      fontStyle: quote ? FontStyle.italic : FontStyle.normal,
      fontSize: b.kind == BlockKind.heading1 ? 16 : 13,
      height: 1.4,
      color: ink.withValues(alpha: .85),
      fontFamily: b.kind == BlockKind.code ? 'JetBrainsMono' : 'Roboto',
    );
    var remaining = 1200;
    final previewDelta = <Map<String, dynamic>>[];
    for (final raw in b.delta) {
      if (remaining <= 0) break;
      final op = Map<String, dynamic>.from(raw as Map);
      final value = op['insert'];
      if (value is! String || value.isEmpty) continue;
      var end = value.length.clamp(0, remaining);
      // Preserve UTF-16 pairs at the preview boundary.
      if (end < value.length &&
          end > 0 &&
          value.codeUnitAt(end - 1) >= 0xd800 &&
          value.codeUnitAt(end - 1) <= 0xdbff) {
        end--;
      }
      if (end == 0) break;
      previewDelta.add({...op, 'insert': value.substring(0, end)});
      remaining -= end;
    }
    final spans = previewDelta.asMap().entries.map((entry) {
      final op = entry.value;
      final a = op['attributes'] as Map? ?? {};
      final next = entry.key + 1 < previewDelta.length
          ? previewDelta[entry.key + 1]['attributes']
          : null;
      return presentedSpan(
        context,
        (op['insert'] as String).replaceFirst(RegExp(r'\n$'), ''),
        TextStyle(
          color: a['link'] != null
              ? Theme.of(context).colorScheme.primary
              : null,
          fontWeight: a['bold'] == true ? FontWeight.w700 : null,
          fontStyle: a['italic'] == true ? FontStyle.italic : null,
          decoration: a['strike'] == true || b.checked
              ? TextDecoration.lineThrough
              : a['underline'] == true || a['link'] != null
              ? TextDecoration.underline
              : null,
          fontFamily: a['code'] == true ? 'JetBrainsMono' : null,
        ),
        a,
        suffix: next is! Map || next['link'] != a['link'],
        interactive: false,
        cardPreview: true,
      );
    }).toList();
    final preview = NexaRichText(
      text: TextSpan(children: spans),
      style: style,
      maxLines: framed && maxLines > QuoteCalloutFrame.previewMaxLines
          ? QuoteCalloutFrame.previewMaxLines
          : maxLines,
      overflow: TextOverflow.ellipsis,
    );
    if (framed) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: layout.indents[index],
          bottom: 6,
        ),
        child: QuoteCalloutFrame(
          key: ValueKey('structured-preview-${b.id}'),
          quote: quote,
          compact: true,
          child: preview,
        ),
      );
    }
    return Container(
      margin: EdgeInsets.only(
        top: b.kind == BlockKind.checklist
            ? BlockListLayout.checkboxSpacing(
                13,
                MediaQuery.textScalerOf(context),
              )
            : 0,
        bottom: b.kind == BlockKind.checklist
            ? BlockListLayout.checkboxSpacing(
                13,
                MediaQuery.textScalerOf(context),
              )
            : 4,
        left: layout.indents[index],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (b.kind == BlockKind.checklist)
            NoteCheckbox(
              checked: b.checked,
              width: BlockListLayout.checkboxGutter(
                13,
                MediaQuery.textScalerOf(context),
              ),
              size: BlockListLayout.checkboxSize(
                13,
                MediaQuery.textScalerOf(context),
              ),
              height: MediaQuery.textScalerOf(context).scale(13) * 1.4,
            ),
          if (b.kind == BlockKind.bullet || b.kind == BlockKind.numbered)
            BlockListMarker(
              block: b,
              number: blockNumber(note.blocks, index),
              gutter: layout.gutter,
              fontSize: 13,
            ),
          Expanded(child: preview),
        ],
      ),
    );
  }

  String _date(BuildContext context, int stamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(stamp), now = clock.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return 'Today';
    }
    return MaterialLocalizations.of(context).formatShortMonthDay(date);
  }
}
