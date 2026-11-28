import 'dart:math' as math;

import 'package:flutter/material.dart';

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
  const LibrarySheetFrame({
    super.key,
    required this.child,
    this.heightFraction = .72,
  });
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final available = math.max(
      0.0,
      media.size.height - keyboard - media.padding.top - 32,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: math.min(media.size.height * heightFraction, available),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: child,
        ),
      ),
    );
  }
}
