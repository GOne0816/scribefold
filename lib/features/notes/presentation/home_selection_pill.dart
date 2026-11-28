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
              if (!lockedOnly)
                action(
                  'Lock notes',
                  Icons.lock_outline_rounded,
                  () => onAction('lock'),
                ),
              if (!lockedOnly)
                action(
                  'Labels',
                  Icons.label_outline_rounded,
                  () => onAction('labels'),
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
              action(
                'Accent color',
                Icons.palette_outlined,
                () => onMenu(SelectionMenu.colors),
              ),
              action(
                'Resize cards',
                Icons.aspect_ratio_rounded,
                () => onMenu(SelectionMenu.sizes),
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
    return Container(
      key: const ValueKey('home-selection-pill'),
      padding: const EdgeInsets.all(6),
      decoration: NexaUi.pillDecoration(context),
      child: Row(
        children: [
          Badge(
            label: Semantics(
              label: '$count notes selected',
              child: Text('$count'),
            ),
            backgroundColor: scheme.primary,
            textColor: scheme.onPrimary,
            child: working
                ? const SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : menu == SelectionMenu.actions
                ? action('Clear selection', Icons.close_rounded, onClear)
                : action(
                    'Back to selection actions',
                    Icons.keyboard_double_arrow_left_rounded,
                    () => onMenu(SelectionMenu.actions),
                  ),
          ),
          Container(
            width: 1,
            height: 22,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            color: scheme.primary.withValues(alpha: .25),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0, .05, .95, 1],
                ).createShader(bounds),
                child: PillMenuTransition(
                  child: SingleChildScrollView(
                    key: ValueKey('selection-${menu.name}'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(children: items),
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
