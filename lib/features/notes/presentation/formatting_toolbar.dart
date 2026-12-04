import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';
import '../../../app/visuals.dart';
import '../../../app/motion.dart';
import 'block_tools.dart';
import 'editor_pill_surface.dart';

enum PillMenu {
  root,
  types,
  format,
  block,
  layout,
  clipboard,
  merge,
  table,
  tableAlignment,
  tableStructure,
}

/// Leaf menus return to their own group, without a second copy of any tool.
extension PillMenuNavigation on PillMenu {
  bool get isTableMenu => switch (this) {
    PillMenu.table ||
    PillMenu.tableAlignment ||
    PillMenu.tableStructure => true,
    _ => false,
  };

  String? get gridTitle => switch (this) {
    PillMenu.format => 'Text formatting',
    PillMenu.block => 'Block actions',
    PillMenu.clipboard => 'Clipboard',
    PillMenu.layout => 'Nesting and spacing',
    PillMenu.merge => 'Merge blocks',
    _ => null,
  };

  bool get isGridMenu => this == PillMenu.types || gridTitle != null;

  PillMenu get parent => switch (this) {
    PillMenu.merge || PillMenu.layout || PillMenu.clipboard => PillMenu.block,
    PillMenu.tableAlignment || PillMenu.tableStructure => PillMenu.table,
    _ => PillMenu.root,
  };
}

/// A short labeled dock groups the writing tools and keeps context controls fixed.
class FormattingToolbar extends StatelessWidget {
  final bool enabled, canIndent, canOutdent, canMoveUp, canMoveDown;
  final PillMenu menu;
  final Key? surfaceKey;
  final List<Widget> tableActions;
  final bool tableCellSelected;
  final ValueChanged<PillMenu> onMenu;
  final ValueChanged<BlockKind> onKind;
  final BlockKind? activeKind;
  final String query;
  final VoidCallback onIndent,
      onOutdent,
      onChild,
      onDone,
      onUp,
      onDown,
      onMoreSpace,
      onLessSpace,
      onLink;
  final ValueChanged<q.Attribute> onFormat;
  final Set<String> activeFormats;
  final VoidCallback? onTemplates, onSaveTemplate;
  final VoidCallback? onCopyBlock,
      onPasteBlock,
      onMergePrevious,
      onMergeNext,
      onMergeRange,
      onPasteFormatted,
      onSplitBlock;
  const FormattingToolbar({
    super.key,
    required this.enabled,
    required this.menu,
    this.surfaceKey,
    this.tableActions = const [],
    this.tableCellSelected = false,
    required this.onMenu,
    required this.onKind,
    required this.activeKind,
    this.query = '',
    required this.onIndent,
    required this.onOutdent,
    required this.onChild,
    required this.onDone,
    required this.onUp,
    required this.onDown,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoreSpace,
    required this.onLessSpace,
    required this.onLink,
    required this.onFormat,
    required this.canIndent,
    required this.canOutdent,
    this.activeFormats = const {},
    this.onTemplates,
    this.onSaveTemplate,
    this.onCopyBlock,
    this.onPasteBlock,
    this.onMergePrevious,
    this.onMergeNext,
    this.onMergeRange,
    this.onPasteFormatted,
    this.onSplitBlock,
  });
  Widget _group(
    BuildContext context, {
    required String caption,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    String? disabledReason,
    Key? key,
    bool primary = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final button = SizedBox(
      key: key,
      width: 56,
      height: NexaUi.controlSize,
      child: Tooltip(
        message: tooltip,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: primary
                ? colors.onPrimaryContainer
                : colors.onSurface,
            backgroundColor: primary ? colors.primaryContainer : null,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: onPressed,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17),
              const SizedBox(height: 2),
              Flexible(
                child: Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, height: 1.1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return onPressed == null && disabledReason != null
        ? Tooltip(
            message: '$tooltip: $disabledReason',
            triggerMode: TooltipTriggerMode.tap,
            child: button,
          )
        : button;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final formatEnabled =
        enabled &&
        activeKind != BlockKind.login &&
        activeKind != BlockKind.details &&
        activeKind != BlockKind.calculation &&
        activeKind != BlockKind.calendar &&
        activeKind != BlockKind.image &&
        activeKind != BlockKind.divider &&
        (activeKind != BlockKind.table || tableCellSelected);
    Widget action(
      String label,
      IconData icon,
      VoidCallback? callback, {
      String? caption,
      bool selected = false,
    }) {
      final reason = callback != null
          ? null
          : switch (label) {
              'Paste block' => 'Copy a block in this workspace first.',
              'Move block up' => 'Select a block with another block above it.',
              'Move block down' =>
                'Select a block with another block below it.',
              'Split block at cursor' =>
                'Place the cursor inside text, with content on both sides.',
              'Merge blocks' ||
              'Merge with previous block' ||
              'Merge with next block' => 'Select text, quote or callout blocks with a compatible neighbour.',
              _ => 'Select an editable text block first.',
            };
      return menu.isGridMenu
          ? _PickerTool(
              label: label,
              icon: icon,
              onPressed: callback,
              selected: selected,
              caption: caption,
              disabledReason: reason,
            )
          : NexaToolButton(
              label: label,
              icon: icon,
              onPressed: callback,
              selected: selected,
              disabledReason: reason,
            );
    }

    Widget format(String label, IconData icon, q.Attribute attr) => action(
      label,
      icon,
      formatEnabled ? () => onFormat(attr) : null,
      selected: activeFormats.contains(attr.key),
    );
    final commands = switch (menu) {
      PillMenu.table ||
      PillMenu.tableAlignment ||
      PillMenu.tableStructure => tableActions,
      PillMenu.merge => <Widget>[
        action(
          'Merge with previous block',
          Icons.vertical_align_top_rounded,
          onMergePrevious,
        ),
        action(
          'Merge with next block',
          Icons.vertical_align_bottom_rounded,
          onMergeNext,
        ),
        action(
          'Merge through block',
          Icons.playlist_add_check_rounded,
          onMergeRange,
          caption: 'Range',
        ),
      ],
      PillMenu.root => <Widget>[
        _group(
          context,
          caption: 'Format',
          tooltip: 'Text formatting',
          disabledReason:
              'Tap ordinary text or select an editable table cell first.',
          icon: Icons.format_color_text_rounded,
          onPressed: formatEnabled ? () => onMenu(PillMenu.format) : null,
        ),
        _group(
          context,
          caption: 'More',
          tooltip: 'Block actions',
          icon: Icons.more_horiz_rounded,
          onPressed: enabled || onPasteBlock != null || onPasteFormatted != null
              ? () => onMenu(PillMenu.block)
              : null,
        ),
      ],
      PillMenu.block => <Widget>[
        action(
          'Move block up',
          Icons.arrow_upward_rounded,
          canMoveUp ? onUp : null,
          caption: 'Move up',
        ),
        action(
          'Move block down',
          Icons.arrow_downward_rounded,
          canMoveDown ? onDown : null,
          caption: 'Move down',
        ),
        action(
          'Nesting and spacing',
          Icons.format_indent_increase_rounded,
          enabled ? () => onMenu(PillMenu.layout) : null,
          caption: 'Layout',
        ),
        action(
          'Split block at cursor',
          Icons.call_split_rounded,
          onSplitBlock,
          caption: 'Split',
        ),
        action(
          'Merge blocks',
          Icons.call_merge_rounded,
          onMergePrevious != null || onMergeNext != null
              ? () => onMenu(PillMenu.merge)
              : null,
          caption: 'Merge',
        ),
        action(
          'Copy and paste',
          Icons.content_paste_rounded,
          onCopyBlock != null ||
                  onPasteBlock != null ||
                  onPasteFormatted != null
              ? () => onMenu(PillMenu.clipboard)
              : null,
          caption: 'Clipboard',
        ),
      ],
      PillMenu.clipboard => <Widget>[
        action(
          'Paste formatted text',
          Icons.paste_rounded,
          onPasteFormatted,
          caption: 'Import',
        ),
        action('Copy block', Icons.copy_rounded, onCopyBlock),
        action('Paste block', Icons.content_paste_rounded, onPasteBlock),
        if (onSaveTemplate != null)
          action(
            'Save block as template',
            Icons.bookmark_add_outlined,
            onSaveTemplate,
          ),
      ],
      PillMenu.layout => <Widget>[
        action(
          'Add child block',
          Icons.subdirectory_arrow_right_rounded,
          enabled ? onChild : null,
        ),
        action(
          'Indent block',
          Icons.format_indent_increase,
          canIndent ? onIndent : null,
        ),
        action(
          'Outdent block',
          Icons.format_indent_decrease,
          canOutdent ? onOutdent : null,
        ),
        action(
          'More spacing',
          Icons.unfold_more_rounded,
          enabled ? onMoreSpace : null,
        ),
        action(
          'Less spacing',
          Icons.unfold_less_rounded,
          enabled ? onLessSpace : null,
        ),
      ],
      PillMenu.types => const <Widget>[],
      PillMenu.format => <Widget>[
        format('Bold', Icons.format_bold, q.Attribute.bold),
        format('Italic', Icons.format_italic, q.Attribute.italic),
        format('Underline', Icons.format_underlined, q.Attribute.underline),
        format('Strike', Icons.strikethrough_s, q.Attribute.strikeThrough),
        format(
          'Highlight',
          Icons.highlight,
          const q.BackgroundAttribute('#7562a8'),
        ),
        format('Inline code', Icons.code, q.Attribute.inlineCode),
        action(
          'Link',
          Icons.link_rounded,
          formatEnabled ? onLink : null,
          selected: activeFormats.contains('link'),
        ),
      ],
    };
    final gridTitle = menu.gridTitle;
    return SafeArea(
      top: false,
      child: Align(
        heightFactor: 1,
        child: NexaAnimatedSize(
          // Keep the leading control visible while the picker expands.
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            key: surfaceKey,
            constraints: BoxConstraints(
              // The root keeps a stable footprint and context tools use
              // the trailing slot. The picker can use the full dock width.
              maxWidth: switch (menu) {
                PillMenu.root => 326,
                _ when menu.isGridMenu => 420,
                _ => (commands.length + 1) * NexaUi.controlSize + 71,
              },
            ),
            child: EditorPillSurface(
              child: menu == PillMenu.types
                  ? _BlockTypePicker(
                      activeKind: activeKind,
                      query: query,
                      onKind: onKind,
                      onTemplates: onTemplates,
                      onBack: () => onMenu(PillMenu.root),
                    )
                  : gridTitle != null
                  ? _PickerPanel(
                      heading: NexaSectionLabel(gridTitle),
                      onBack: () => onMenu(menu.parent),
                      gridKey: ValueKey('pill-${menu.name}'),
                      columns: menu == PillMenu.format ? 4 : 3,
                      items: commands,
                    )
                  : Row(
                      children: [
                        if (menu == PillMenu.root)
                          _group(
                            context,
                            key: const ValueKey('pill-add'),
                            caption: 'Block',
                            tooltip: 'Block type',
                            icon: Icons.add_rounded,
                            primary: true,
                            onPressed: () => onMenu(PillMenu.types),
                          )
                        else
                          action(
                            'Back to tools',
                            Icons.arrow_back_rounded,
                            () => onMenu(menu.parent),
                          ),
                        Container(
                          width: 1,
                          height: 22,
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          color: scheme.outlineVariant,
                        ),
                        Expanded(
                          child: PillMenuTransition(
                            child: _PillToolRail(
                              key: ValueKey(menu),
                              menu: menu,
                              commands: commands,
                            ),
                          ),
                        ),
                        if (menu == PillMenu.root &&
                            activeKind == BlockKind.table)
                          action(
                            'Table tools',
                            Icons.table_chart_outlined,
                            () => onMenu(PillMenu.table),
                            selected: true,
                          ),
                        if (menu == PillMenu.root)
                          action('Finish editing', Icons.check_rounded, onDone),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockTypePicker extends StatefulWidget {
  final BlockKind? activeKind;
  final String query;
  final ValueChanged<BlockKind> onKind;
  final VoidCallback? onTemplates;
  final VoidCallback onBack;

  const _BlockTypePicker({
    required this.activeKind,
    required this.query,
    required this.onKind,
    required this.onTemplates,
    required this.onBack,
  });

  @override
  State<_BlockTypePicker> createState() => _BlockTypePickerState();
}

class _BlockTypePickerState extends State<_BlockTypePicker> {
  late BlockTypeGroup group =
      BlockTypeGroup.values
          .where((group) => group.kinds.contains(widget.activeKind))
          .firstOrNull ??
      BlockTypeGroup.writing;

  @override
  Widget build(BuildContext context) {
    final query = widget.query.trim().toLowerCase();
    final matching = query.isNotEmpty;
    final kinds = matching
        ? blockNames.keys.where((kind) {
            return blockNames[kind]!.toLowerCase().contains(query) ||
                (kind == BlockKind.calculation && 'calculate'.contains(query));
          })
        : group.kinds;
    final showTemplates =
        widget.onTemplates != null &&
        (matching
            ? 'templates'.contains(query)
            : group == BlockTypeGroup.insert);
    final items = [
      for (final kind in kinds)
        _PickerTool(
          label: blockNames[kind]!,
          icon: blockIcons[kind]!,
          onPressed: () => widget.onKind(kind),
          caption: kind == BlockKind.calculation ? 'Calculate' : null,
          selected: (widget.activeKind ?? BlockKind.paragraph) == kind,
        ),
      if (showTemplates)
        _PickerTool(
          label: 'Templates',
          icon: Icons.dashboard_customize_outlined,
          onPressed: widget.onTemplates,
        ),
    ];
    return _PickerPanel(
      onBack: widget.onBack,
      heading: matching
          ? const NexaSectionLabel('Matching blocks')
          : Padding(
              padding: const EdgeInsets.only(right: 4),
              child: SegmentedButton<BlockTypeGroup>(
                expandedInsets: EdgeInsets.zero,
                showSelectedIcon: false,
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 4),
                  ),
                ),
                segments: [
                  for (final option in BlockTypeGroup.values)
                    ButtonSegment(
                      value: option,
                      label: Text(
                        option.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
                selected: {group},
                onSelectionChanged: (value) {
                  setState(() => group = value.single);
                },
              ),
            ),
      items: items,
      gridKey: ValueKey((group, query)),
    );
  }
}

class _PickerPanel extends StatelessWidget {
  final Widget heading;
  final List<Widget> items;
  final VoidCallback onBack;
  final Key gridKey;
  final int columns;

  const _PickerPanel({
    required this.heading,
    required this.items,
    required this.onBack,
    required this.gridKey,
    this.columns = 3,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cellHeight = math.max(54.0, 28 + media.textScaler.scale(12) * 2);
    final usableHeight =
        media.size.height - media.viewInsets.bottom - media.padding.top;
    final gridHeight = math.max(cellHeight, usableHeight - 160);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            NexaToolButton(
              label: 'Back to tools',
              icon: Icons.arrow_back_rounded,
              onPressed: onBack,
            ),
            Expanded(child: heading),
          ],
        ),
        const SizedBox(height: 4),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'No matching blocks',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: gridHeight),
            child: GridView.count(
              key: gridKey,
              padding: const EdgeInsets.all(4),
              primary: false,
              shrinkWrap: true,
              crossAxisCount: columns,
              mainAxisExtent: cellHeight,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: items,
            ),
          ),
      ],
    );
  }
}

class _PickerTool extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? caption, disabledReason;
  final bool selected;

  const _PickerTool({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.caption,
    this.disabledReason,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final text = caption ?? label;
    final title = Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12, height: 1),
    );
    final tile = Semantics(
      selected: selected,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: selected
                ? color.onPrimaryContainer
                : color.onSurface,
            backgroundColor: selected
                ? color.primaryContainer
                : color.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: onPressed,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18),
              const SizedBox(height: 3),
              if (text.contains(' '))
                title
              else
                FittedBox(fit: BoxFit.scaleDown, child: title),
            ],
          ),
        ),
      ),
    );
    return disabledReason == null
        ? tile
        : Tooltip(
            message: '$label: $disabledReason',
            triggerMode: TooltipTriggerMode.tap,
            child: tile,
          );
  }
}

class _PillToolRail extends StatelessWidget {
  final PillMenu menu;
  final List<Widget> commands;
  const _PillToolRail({super.key, required this.menu, required this.commands});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: ValueKey('pill-${menu.name}'),
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Row(children: commands),
  );
}
