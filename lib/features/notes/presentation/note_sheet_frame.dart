import 'package:flutter/material.dart';

import '../../../app/visuals.dart';
import 'library_sheet_frame.dart';

Future<T?> showEditorNoteSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: builder,
);

class NoteSheetFrame extends StatelessWidget {
  static const rowHeight = 52.0;
  static const rowPadding = 6.0;
  static const rowInset = 8.0;
  static const rowIconSize = 20.0;

  const NoteSheetFrame({
    super.key,
    required this.title,
    required this.icon,
    required this.closeLabel,
    required this.body,
    this.headerAction,
    this.footer,
  });

  final String title, closeLabel;
  final IconData icon;
  final Widget body;
  final Widget? headerAction, footer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LibrarySheetFrame(
      compact: true,
      heightFraction: .70,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: title,
            leadingIcon: icon,
            action: headerAction,
            closeLabel: closeLabel,
            closeStyle: IconButton.styleFrom(
              foregroundColor: colors.onSurfaceVariant,
              backgroundColor: colors.surfaceContainerHigh,
              shape: NexaUi.noteActionShape,
            ),
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListTileTheme(
              data: const ListTileThemeData(
                contentPadding: EdgeInsets.symmetric(horizontal: rowInset),
                minLeadingWidth: rowIconSize,
                horizontalTitleGap: 10,
                minTileHeight: rowHeight,
                minVerticalPadding: rowPadding,
                shape: NexaUi.noteActionShape,
              ),
              child: body,
            ),
          ),
          if (footer case final actions?) ...[
            const SizedBox(height: 8),
            actions,
          ],
        ],
      ),
    );
  }
}

class NoteSheetMessage extends StatelessWidget {
  const NoteSheetMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: NoteSheetFrame.rowInset,
        vertical: 12,
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
