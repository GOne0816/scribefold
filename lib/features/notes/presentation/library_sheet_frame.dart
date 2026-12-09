import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../app/visuals.dart';

void closeWorkspaceSheet(BuildContext context) {
  final route = ModalRoute.of(context), navigator = Navigator.of(context);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (context.mounted && route?.isActive == true) {
      navigator.removeRoute(route!);
    }
  });
}

/// Searchable library sheets stay above the IME instead of padding their
/// content into a tiny, overflowing column when the keyboard opens.
class LibrarySheetFrame extends StatelessWidget {
  final Widget child;
  final double heightFraction;
  final bool compact;
  const LibrarySheetFrame({
    super.key,
    required this.child,
    this.heightFraction = .72,
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final available = math.max(
      0.0,
      media.size.height - keyboard - media.padding.top - 32,
    );
    final height = math.min(media.size.height * heightFraction, available);
    final content = Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, compact ? 8 : 16),
      child: child,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: compact
          ? SafeArea(
              top: false,
              left: false,
              right: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height),
                child: content,
              ),
            )
          : SizedBox(height: height, child: content),
    );
  }
}

class LibraryManagementHeader extends StatelessWidget {
  const LibraryManagementHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.closeLabel,
    required this.searchHint,
    required this.onSearch,
  });

  final String title, subtitle, closeLabel, searchHint;
  final IconData icon;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NexaSheetHeader(
        title: title,
        subtitle: subtitle,
        leadingIcon: icon,
        leadingIconSize: NexaUi.iconSize,
        closeLabel: closeLabel,
        closeStyle: NexaUi.toolbarIconStyle(
          foreground: Theme.of(context).colorScheme.onSurfaceVariant,
          fill: Theme.of(context).colorScheme.surfaceContainerHigh,
        ),
        onClose: () => Navigator.pop(context),
      ),
      const SizedBox(height: 14),
      TextField(
        onChanged: onSearch,
        textInputAction: TextInputAction.search,
        decoration: NexaUi.fieldDecoration(context, hintText: searchHint)
            .copyWith(
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: NexaUi.iconSize,
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
      ),
      const SizedBox(height: 14),
    ],
  );
}

class LibraryItemsGrid extends StatelessWidget {
  const LibraryItemsGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final styles = Theme.of(context).textTheme;
      final titleSize = scaler.scale(styles.titleSmall?.fontSize ?? 14);
      final subtitleSize = scaler.scale(styles.bodySmall?.fontSize ?? 12);
      final minGridWidth = 270 * math.max(1, scaler.scale(14) / 14);
      return GridView.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: constraints.maxWidth >= minGridWidth ? 2 : 1,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: math.max(
            68,
            18 + titleSize * 2.6 + subtitleSize * 1.4,
          ),
        ),
        itemCount: itemCount,
        itemBuilder: itemBuilder,
      );
    },
  );
}

class LibraryItemTile extends StatelessWidget {
  const LibraryItemTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.optionsLabel,
    required this.onAction,
    this.enabled = true,
    this.onTap,
  });

  final String title, subtitle, optionsLabel;
  final bool enabled;
  final VoidCallback? onTap;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(noteCardCornerRadius);
    return Material(
      color: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        enabled: enabled,
        horizontalTitleGap: 2,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 0, 2, 0),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        titleTextStyle: theme.textTheme.titleSmall,
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        onTap: onTap,
        trailing: SizedBox.square(
          dimension: NexaUi.toolbarControlSize,
          child: PopupMenuButton<String>(
            enabled: enabled,
            tooltip: optionsLabel,
            position: PopupMenuPosition.under,
            clipBehavior: Clip.antiAlias,
            menuPadding: const EdgeInsets.all(6),
            icon: const Icon(Icons.more_horiz_rounded, size: NexaUi.iconSize),
            padding: EdgeInsets.zero,
            style: NexaUi.toolbarIconStyle(foreground: colors.onSurfaceVariant),
            onSelected: onAction,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'rename',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: NexaUi.iconSize),
                    SizedBox(width: 10),
                    Text('Rename'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: NexaUi.iconSize,
                      color: colors.error,
                    ),
                    const SizedBox(width: 10),
                    Text('Delete', style: TextStyle(color: colors.error)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
