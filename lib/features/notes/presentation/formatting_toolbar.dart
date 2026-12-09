import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';
import '../../../app/visuals.dart';
import '../../../app/motion.dart';
import 'block_tools.dart';

enum PillMenu {
  root,
  types,
  format,
  block,
  layout,
  clipboard,
  merge,
  move,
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
    PillMenu.move => 'Move block',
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
  final bool tableCellSelected, blockSelected, textSelected;
  final ValueChanged<PillMenu> onMenu;
  final VoidCallback onBack, onClose;
  final BlockTypeGroup? pickerGroup;
  final ValueChanged<BlockTypeGroup> onPickerGroup;
  final ValueChanged<BlockKind> onKind;
  final BlockKind? activeKind;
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
      onDuplicateBlock,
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
    this.blockSelected = false,
    this.textSelected = false,
    required this.onMenu,
    required this.onBack,
    required this.onClose,
    required this.pickerGroup,
    required this.onPickerGroup,
    required this.onKind,
    required this.activeKind,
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
    this.onDuplicateBlock,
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
  }) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 56,
      height: NexaUi.controlSize,
      child: Tooltip(
        message: tooltip,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: colors.onSurface,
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
      PillMenu.root => const <Widget>[],
      PillMenu.move => <Widget>[
        action(
          'Move block up',
          Icons.arrow_upward_rounded,
          canMoveUp ? onUp : null,
          caption: 'Up',
        ),
        action(
          'Move block down',
          Icons.arrow_downward_rounded,
          canMoveDown ? onDown : null,
          caption: 'Down',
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
    final showTextTools = formatEnabled && textSelected;
    final canMerge = onMergePrevious != null || onMergeNext != null;
    final writingDock =
        menu == PillMenu.root && !showTextTools && !blockSelected;
    final rootWidth = showTextTools ? 326.0 : 314.0;
    Widget group(
      String caption,
      String tooltip,
      IconData icon,
      VoidCallback? callback,
    ) => Expanded(
      child: _group(
        context,
        caption: caption,
        tooltip: tooltip,
        icon: icon,
        onPressed: callback,
      ),
    );
    final root = Row(
      children: [
        if (showTextTools) ...[
          for (final tool in [
            format('Bold', Icons.format_bold, q.Attribute.bold),
            format('Italic', Icons.format_italic, q.Attribute.italic),
            format(
              'Highlight',
              Icons.highlight,
              const q.BackgroundAttribute('#7562a8'),
            ),
            action(
              'Link',
              Icons.link_rounded,
              onLink,
              selected: activeFormats.contains('link'),
            ),
            action(
              'Text formatting',
              Icons.more_horiz_rounded,
              () => onMenu(PillMenu.format),
            ),
          ])
            Expanded(child: Center(child: tool)),
        ] else if (blockSelected) ...[
          group(
            'Move',
            'Move block',
            Icons.swap_vert_rounded,
            canMoveUp || canMoveDown ? () => onMenu(PillMenu.move) : null,
          ),
          group(
            'Duplicate',
            'Duplicate block',
            Icons.control_point_duplicate_rounded,
            onDuplicateBlock,
          ),
          group(
            'Merge',
            'Merge blocks',
            Icons.call_merge_rounded,
            canMerge ? () => onMenu(PillMenu.merge) : null,
          ),
          group(
            'More',
            'Block actions',
            Icons.more_horiz_rounded,
            () => onMenu(PillMenu.block),
          ),
        ],
        Expanded(
          child: Center(
            child: action('Finish editing', Icons.check_rounded, onDone),
          ),
        ),
      ],
    );
    final insertButton = writingDock;
    final edgeAligned = !showTextTools && !blockSelected;
    final radius = NexaUi.noteActionShape.borderRadius;
    final duration = NexaMotion.duration(context, NexaMotion.quick);
    return SafeArea(
      top: false,
      child: Align(
        alignment: edgeAligned ? Alignment.centerRight : Alignment.center,
        heightFactor: 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              key: const ValueKey('pill-root'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (insertButton && activeKind == BlockKind.table) ...[
                  action(
                    'Table tools',
                    Icons.table_chart_outlined,
                    () => onMenu(PillMenu.table),
                    selected: true,
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: AnimatedContainer(
                    key: const ValueKey('insert-action-surface'),
                    duration: duration,
                    curve: NexaMotion.curve,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      color: insertButton
                          ? Color.alphaBlend(
                              scheme.primary.withValues(alpha: .13),
                              scheme.surfaceContainer,
                            )
                          : scheme.surfaceContainer,
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(
                        color: insertButton
                            ? Colors.transparent
                            : scheme.outlineVariant,
                      ),
                    ),
                    child: NexaAnimatedSize(
                      alignment: Alignment.bottomRight,
                      child: KeyedSubtree(
                        key: surfaceKey,
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey(menu),
                          duration: duration,
                          curve: const Interval(.2, 1, curve: NexaMotion.curve),
                          tween: Tween(begin: 0, end: 1),
                          builder: (context, opacity, child) =>
                              Opacity(opacity: opacity, child: child),
                          child: insertButton
                              ? NexaNoteAction(
                                  key: const ValueKey('pill-add'),
                                  inserting: true,
                                  onPressed: () => onMenu(PillMenu.types),
                                )
                              : SizedBox(
                                  key: ValueKey(menu),
                                  width: math.min(
                                    constraints.maxWidth,
                                    switch (menu) {
                                      PillMenu.root => rootWidth,
                                      _ when menu.isGridMenu => 388,
                                      _ =>
                                        (commands.length + 1) *
                                                NexaUi.controlSize +
                                            39,
                                    },
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: switch (menu) {
                                      PillMenu.types => _BlockTypePicker(
                                        activeKind: activeKind,
                                        group: pickerGroup,
                                        onGroup: onPickerGroup,
                                        onKind: onKind,
                                        onTemplates: onTemplates,
                                        onBack: onBack,
                                        onTools: () => onMenu(PillMenu.block),
                                      ),
                                      PillMenu.root => root,
                                      _ when gridTitle != null => _PickerPanel(
                                        heading: NexaSectionLabel(gridTitle),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (menu == PillMenu.block &&
                                                formatEnabled)
                                              NexaToolButton(
                                                label: 'Text formatting',
                                                icon: Icons
                                                    .format_color_text_rounded,
                                                onPressed: () =>
                                                    onMenu(PillMenu.format),
                                              ),
                                            NexaToolButton(
                                              label: 'Close tools',
                                              icon: Icons.close_rounded,
                                              onPressed: onClose,
                                            ),
                                          ],
                                        ),
                                        onBack: onBack,
                                        gridKey: ValueKey('pill-${menu.name}'),
                                        columns: menu == PillMenu.format
                                            ? 4
                                            : 3,
                                        items: commands,
                                      ),
                                      _ => Row(
                                        children: [
                                          action(
                                            'Back to tools',
                                            Icons.arrow_back_rounded,
                                            onBack,
                                          ),
                                          Container(
                                            width: 1,
                                            height: 22,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                            ),
                                            color: scheme.outlineVariant,
                                          ),
                                          Expanded(
                                            child: _PillToolRail(
                                              menu: menu,
                                              commands: commands,
                                            ),
                                          ),
                                        ],
                                      ),
                                    },
                                  ),
                                ),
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
    );
  }
}

class _BlockTypePicker extends StatelessWidget {
  final BlockKind? activeKind;
  final ValueChanged<BlockKind> onKind;
  final VoidCallback? onTemplates;
  final VoidCallback onBack, onTools;
  final BlockTypeGroup? group;
  final ValueChanged<BlockTypeGroup> onGroup;

  const _BlockTypePicker({
    required this.activeKind,
    required this.onKind,
    required this.onTemplates,
    required this.onBack,
    required this.onTools,
    required this.group,
    required this.onGroup,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final group =
        this.group ??
        BlockTypeGroup.values
            .where((group) => group.kinds.contains(activeKind))
            .firstOrNull ??
        BlockTypeGroup.writing;
    final showTemplates = onTemplates != null && group == BlockTypeGroup.insert;
    final items = [
      for (final kind in group.kinds)
        _PickerTool(
          label: blockNames[kind]!,
          icon: blockIcons[kind]!,
          onPressed: () => onKind(kind),
          caption: kind == BlockKind.calculation ? 'Calculate' : null,
          selected: (activeKind ?? BlockKind.paragraph) == kind,
          inBlockPicker: true,
        ),
      if (showTemplates)
        _PickerTool(
          label: 'Templates',
          icon: Icons.dashboard_customize_outlined,
          onPressed: onTemplates,
          inBlockPicker: true,
        ),
    ];
    return _PickerPanel(
      onBack: onBack,
      heading: Row(
        children: [
          Expanded(
            child: SegmentedButton<BlockTypeGroup>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                shape: NexaUi.noteActionShape,
                side: BorderSide(color: color.outlineVariant),
                foregroundColor: color.onSurfaceVariant,
                selectedForegroundColor: color.onSurface,
                backgroundColor: Colors.transparent,
                selectedBackgroundColor: _selectedToolFill(color),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              segments: [
                for (final option in BlockTypeGroup.values)
                  ButtonSegment(
                    value: option,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        option.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: group == option
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
              selected: {group},
              onSelectionChanged: (value) => onGroup(value.single),
            ),
          ),
          NexaToolButton(
            label: 'Block actions',
            icon: Icons.more_horiz_rounded,
            onPressed: onTools,
          ),
        ],
      ),
      items: items,
      gridKey: ValueKey(group),
      compact: true,
    );
  }
}

class _PickerPanel extends StatelessWidget {
  final Widget heading;
  final List<Widget> items;
  final Widget? trailing;
  final VoidCallback onBack;
  final Key gridKey;
  final int columns;
  final bool compact;

  const _PickerPanel({
    required this.heading,
    required this.items,
    required this.onBack,
    required this.gridKey,
    this.columns = 3,
    this.compact = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cellHeight = compact
        ? math.max(
            NexaUi.controlSize,
            24 + media.textScaler.scale(13).ceilToDouble() * 2,
          )
        : math.max(54.0, 28 + media.textScaler.scale(12) * 2);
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
            ?trailing,
          ],
        ),
        SizedBox(height: compact ? 2 : 4),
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
              padding: EdgeInsets.symmetric(
                horizontal: 4,
                vertical: compact ? 2 : 4,
              ),
              primary: false,
              shrinkWrap: true,
              crossAxisCount: columns,
              mainAxisExtent: cellHeight,
              mainAxisSpacing: compact ? 3 : 4,
              crossAxisSpacing: 4,
              children: items,
            ),
          ),
      ],
    );
  }
}

Color _selectedToolFill(ColorScheme color) => Color.alphaBlend(
  color.primary.withValues(
    alpha: color.brightness == Brightness.dark ? .18 : .12,
  ),
  color.surfaceContainerLow,
);

class _PickerTool extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? caption, disabledReason;
  final bool selected, inBlockPicker;

  const _PickerTool({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.caption,
    this.disabledReason,
    this.selected = false,
    this.inBlockPicker = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final text = caption ?? label;
    final background = selected
        ? _selectedToolFill(color)
        : inBlockPicker
        ? color.onSurface.withValues(alpha: .045)
        : color.surfaceContainerLow;
    final title = Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: inBlockPicker ? 13 : 12,
        fontWeight: inBlockPicker ? FontWeight.w600 : null,
        height: 1,
      ),
    );
    final tile = Semantics(
      selected: selected,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: color.onSurface,
            backgroundColor: background,
            padding: EdgeInsets.symmetric(
              horizontal: 4,
              vertical: inBlockPicker ? 1 : 2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: onPressed,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: inBlockPicker ? 20 : 18),
              SizedBox(height: inBlockPicker ? 2 : 3),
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
  const _PillToolRail({required this.menu, required this.commands});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: ValueKey('pill-${menu.name}'),
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Row(children: commands),
  );
}
