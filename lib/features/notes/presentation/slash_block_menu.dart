import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/note.dart';
import 'block_tools.dart';

const _aliases = {
  BlockKind.checklist: ['todo', 'task'],
  BlockKind.calculation: ['math', 'calculate'],
  BlockKind.heading1: ['h1'],
  BlockKind.heading2: ['h2'],
  BlockKind.heading3: ['h3'],
  BlockKind.paragraph: ['paragraph'],
};

class SlashBlockMenu extends StatelessWidget {
  const SlashBlockMenu({
    super.key,
    required this.query,
    required this.caret,
    required this.bottomInset,
    required this.onKind,
    required this.onTemplates,
  });

  final String query;
  final Rect caret;
  final double bottomInset;
  final ValueChanged<BlockKind> onKind;
  final VoidCallback onTemplates;

  @override
  Widget build(BuildContext context) {
    final search = query.toLowerCase();
    final kinds = [
      for (final kind in blockNames.keys)
        if (blockNames[kind]!.toLowerCase().contains(search) ||
            (_aliases[kind]?.any((name) => name.contains(search)) ?? false))
          kind,
    ];
    final templates = 'templates'.contains(search);
    final colors = Theme.of(context).colorScheme;
    return CustomSingleChildLayout(
      delegate: _SlashPosition(caret, bottomInset),
      child: TextFieldTapRegion(
        child: Material(
          color: colors.surfaceContainer,
          elevation: 3,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: ListTileTheme(
            data: ListTileThemeData(
              dense: true,
              minTileHeight: 44,
              minLeadingWidth: 16,
              horizontalTitleGap: 8,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              iconColor: colors.onSurfaceVariant,
              titleTextStyle: Theme.of(context).textTheme.bodySmall,
            ),
            child: ListView(
              key: ValueKey(search),
              shrinkWrap: true,
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                if (kinds.isEmpty && !templates)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: Text('No matches'),
                  ),
                for (final kind in kinds)
                  ListTile(
                    title: Text(blockNames[kind]!),
                    leading: Icon(blockIcons[kind], size: 16),
                    onTap: () => onKind(kind),
                  ),
                if (templates)
                  ListTile(
                    title: const Text('Templates'),
                    leading: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 16,
                    ),
                    onTap: onTemplates,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SlashPosition extends SingleChildLayoutDelegate {
  const _SlashPosition(this.caret, this.bottomInset);

  final Rect caret;
  final double bottomInset;

  static const margin = 8.0;
  static const maxHeight = 184.0;

  double _floor(Size size) => math.max(margin, size.height - bottomInset);

  bool _placeAbove(Rect rect, double floor) =>
      floor - rect.bottom < maxHeight + margin &&
      rect.top > floor - rect.bottom;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final floor = _floor(constraints.biggest);
    final height = _placeAbove(caret, floor)
        ? caret.top - 2 * margin
        : floor - caret.bottom - margin;
    return BoxConstraints.tightFor(
      width: (constraints.maxWidth - 2 * margin).clamp(0.0, 208.0),
    ).copyWith(minHeight: 0, maxHeight: height.clamp(0.0, maxHeight));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final floor = _floor(size);
    if (caret.bottom < 0 || caret.top > floor) {
      return Offset(-childSize.width - 1, 0);
    }
    return Offset(
      caret.left.clamp(
        margin,
        math.max(margin, size.width - childSize.width - margin),
      ),
      _placeAbove(caret, floor)
          ? caret.top - childSize.height - margin
          : caret.bottom + margin,
    );
  }

  @override
  bool shouldRelayout(covariant _SlashPosition oldDelegate) =>
      caret != oldDelegate.caret || bottomInset != oldDelegate.bottomInset;
}
