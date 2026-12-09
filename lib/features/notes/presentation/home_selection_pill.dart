import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../app/visuals.dart';
import '../../../app/motion.dart';
import '../domain/note.dart';

enum SelectionMenu { actions, colors, sizes }

/// Replaces the home capture button during selection without covering cards
/// with a modal. Nested choices stay in the same horizontally scrolling rail.
class HomeSelectionPill extends StatelessWidget {
  final int count;
  final SelectionMenu menu;
  final bool archived, allPinned, trashed, enabled, working, lockedOnly;
  final String? color;
  final TileSize? size;
  final ValueChanged<SelectionMenu> onMenu;
  final ValueChanged<String> onAction;
  final VoidCallback onClear;
  const HomeSelectionPill({
    super.key,
    required this.count,
    required this.menu,
    required this.archived,
    this.trashed = false,
    this.lockedOnly = false,
    this.enabled = true,
    this.working = false,
    required this.allPinned,
    required this.color,
    required this.size,
    required this.onMenu,
    required this.onAction,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget action(
      String name,
      IconData icon,
      VoidCallback tap, {
      bool selected = false,
    }) => NexaToolButton(
      label: name,
      icon: icon,
      onPressed: enabled ? tap : null,
      selected: selected,
      danger: name == 'Delete forever',
    );
    final items = trashed
        ? <Widget>[
            action(
              'Restore notes',
              Icons.restore_rounded,
              () => onAction('restore'),
            ),
            action(
              'Delete forever',
              Icons.delete_forever_rounded,
              () => onAction('purge'),
            ),
          ]
        : switch (menu) {
            SelectionMenu.actions => <Widget>[
              action(
                'Pin / unpin',
                allPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                () => onAction('pin'),
              ),
              action(
                archived ? 'Unarchive' : 'Archive',
                archived ? Icons.unarchive_outlined : Icons.archive_outlined,
                () => onAction('archive'),
              ),
              action(
                'Move to Trash',
                Icons.delete_outline_rounded,
                () => onAction('delete'),
              ),
            ],
            SelectionMenu.colors => <Widget>[
              for (final e in accents.entries)
                SizedBox.square(
                  dimension: 48,
                  child: IconButton(
                    tooltip: '${accentNames[e.key]} accent',
                    onPressed: enabled
                        ? () => onAction('color:${e.key}')
                        : null,
                    icon: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: e.value,
                        shape: BoxShape.circle,
                      ),
                      child: color == e.key
                          ? Icon(Icons.check_rounded, color: noteInk, size: 18)
                          : null,
                    ),
                  ),
                ),
            ],
            SelectionMenu.sizes => <Widget>[
              for (final entry in <TileSize, (String, IconData)>{
                TileSize.auto: (
                  'Auto · fit content',
                  Icons.auto_awesome_outlined,
                ),
                TileSize.small: ('Small', Icons.crop_square_rounded),
                TileSize.wide: ('Wide', Icons.crop_landscape_rounded),
                TileSize.tall: ('Tall', Icons.crop_portrait_rounded),
                TileSize.large: ('Large', Icons.open_in_full_rounded),
              }.entries)
                action(
                  entry.value.$1,
                  entry.value.$2,
                  () => onAction('size:${entry.key.name}'),
                  selected: size == entry.key,
                ),
            ],
          };
    final root = trashed || menu == SelectionMenu.actions;
    final controls = working
        ? const SizedBox.square(
            dimension: NexaUi.controlSize,
            child: Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        : root
        ? action('Clear selection', Icons.close_rounded, onClear)
        : action(
            'Back to selection actions',
            Icons.arrow_back_rounded,
            () => onMenu(SelectionMenu.actions),
          );
    final rail = SingleChildScrollView(
      key: ValueKey(menu),
      scrollDirection: Axis.horizontal,
      child: Row(children: items),
    );
    return Container(
      key: const ValueKey('home-selection-pill'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: NexaUi.pillDecoration(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showLabel = constraints.maxWidth >= 324;
          return Row(
            children: [
              controls,
              SizedBox(
                width: showLabel ? 80 : 32,
                child: Semantics(
                  label: count == 1
                      ? '1 note selected'
                      : '$count notes selected',
                  excludeSemantics: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$count',
                          style: TextStyle(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (showLabel)
                          Text(
                            ' selected',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: root ? rail : PillMenuTransition(child: rail)),
              if (root && !trashed)
                SizedBox.square(
                  dimension: NexaUi.controlSize,
                  child: PopupMenuButton<String>(
                    tooltip: 'More selection actions',
                    enabled: enabled,
                    icon: const Icon(Icons.more_horiz_rounded),
                    iconSize: NexaUi.iconSize,
                    shape: NexaUi.noteActionShape,
                    onSelected: (action) {
                      switch (action) {
                        case 'colors':
                          onMenu(SelectionMenu.colors);
                        case 'sizes':
                          onMenu(SelectionMenu.sizes);
                        default:
                          onAction(action);
                      }
                    },
                    itemBuilder: (context) => [
                      if (!lockedOnly) ...[
                        _moreItem(
                          'labels',
                          'Labels',
                          Icons.label_outline_rounded,
                        ),
                        _moreItem(
                          'lock',
                          'Lock notes',
                          Icons.lock_outline_rounded,
                        ),
                      ],
                      _moreItem(
                        'colors',
                        'Accent color',
                        Icons.palette_outlined,
                      ),
                      _moreItem(
                        'sizes',
                        'Resize cards',
                        Icons.aspect_ratio_rounded,
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

PopupMenuItem<String> _moreItem(String value, String label, IconData icon) =>
    PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: NexaUi.iconSize),
          const SizedBox(width: 12),
          Flexible(child: Text(label)),
        ],
      ),
    );
