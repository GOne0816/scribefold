import 'package:flutter/material.dart';

import '../../../app/visuals.dart';

/// Shared chrome keeps the editing tools and temporary drop target aligned.
class EditorPillSurface extends StatelessWidget {
  final Widget child;
  final bool danger;
  const EditorPillSurface({
    super.key,
    required this.child,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(4),
      decoration: danger
          ? NexaUi.pillDecoration(context, danger: true)
          : BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
      child: child,
    );
  }
}
