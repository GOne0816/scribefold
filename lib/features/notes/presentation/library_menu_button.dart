import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../app/visuals.dart';

class LibraryMenuButton extends StatelessWidget {
  const LibraryMenuButton({
    super.key,
    required this.activeFolder,
    required this.canUseTemplates,
    required this.enabled,
    required this.onSelected,
  });

  static const _folders = [
    (label: 'Notes', icon: Icons.notes_rounded),
    (label: 'Archive', icon: Icons.inventory_2_outlined),
    (label: 'Locked', icon: Icons.lock_outline_rounded),
    (label: 'Trash', icon: Icons.delete_outline_rounded),
  ];

  final String activeFolder;
  final bool canUseTemplates, enabled;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    PopupMenuItem<String> item(String value, String label, IconData icon) {
      final selected = value == activeFolder;
      final color = selected ? colors.primary : colors.onSurfaceVariant;
      return PopupMenuItem(
        value: value,
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Semantics(
          selected: selected,
          child: Row(
            children: [
              Icon(icon, color: color, size: NexaUi.iconSize),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: selected ? color : colors.onSurface,
                    fontWeight: selected ? FontWeight.w600 : null,
                  ),
                ),
              ),
              if (selected)
                Icon(Icons.check_rounded, size: NexaUi.iconSize, color: color),
            ],
          ),
        ),
      );
    }

    return SizedBox.square(
      dimension: NexaUi.toolbarControlSize,
      child: PopupMenuButton<String>(
        tooltip: 'Library tools',
        icon: const Icon(Icons.menu_book_rounded, size: NexaUi.iconSize),
        padding: EdgeInsets.zero,
        enabled: enabled,
        onOpened: () => FocusManager.instance.primaryFocus?.unfocus(),
        onSelected: onSelected,
        style: NexaUi.toolbarIconStyle(
          foreground: colors.primary,
          fill: colors.surfaceContainer,
        ),
        position: PopupMenuPosition.under,
        offset: const Offset(0, 4),
        constraints: const BoxConstraints(minWidth: 208, maxWidth: 252),
        clipBehavior: Clip.antiAlias,
        menuPadding: const EdgeInsets.all(6),
        color: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(noteCardCornerRadius),
          side: BorderSide(color: colors.outlineVariant),
        ),
        itemBuilder: (_) => [
          if (canUseTemplates)
            item('templates', 'Templates', Icons.dashboard_outlined),
          item('labels', 'Manage labels', Icons.label_outline_rounded),
          item('views', 'Saved views', Icons.bookmark_border_rounded),
          const PopupMenuDivider(height: 10),
          for (final folder in _folders)
            item(folder.label, folder.label, folder.icon),
        ],
      ),
    );
  }
}
