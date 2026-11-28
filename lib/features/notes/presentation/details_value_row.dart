import 'package:flutter/material.dart';

import '../domain/document_find.dart';
import '../domain/note_details.dart';
import 'block_copy_button.dart';
import 'document_find_highlights.dart';
import 'nexa_rich_text.dart';

/// Expanded reading rows have no editing controllers, focus nodes or Quill
/// documents. Collapsed cards don't mount these rows at all.
class DetailsValueRow extends StatelessWidget {
  final String blockId;
  final DetailEntry row;
  const DetailsValueRow({super.key, required this.blockId, required this.row});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget text(bool value) {
      final raw = value ? row.value : row.label;
      final style = TextStyle(
        fontFamily: 'Roboto',
        fontSize: value ? 15 : 12,
        height: value ? 1.35 : 1.25,
        color: value ? colors.onSurface : colors.onSurfaceVariant,
      );
      return NexaRichText(
        key: ValueKey(findDetailsField(blockId, row.id, value)),
        text: TextSpan(
          children: [
            plainFindSpan(
              context,
              findDetailsField(blockId, row.id, value),
              raw.isEmpty ? (value ? 'Value' : 'Label') : raw,
              style,
            ),
          ],
        ),
        style: style,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text(false), const SizedBox(height: 4), text(true)],
            ),
          ),
          detailsCopyButton(row),
        ],
      ),
    );
  }
}

Widget detailsCopyButton(DetailEntry row) => BlockCopyButton(
  key: ValueKey('detail-copy-${row.id}'),
  label: row.label.trim().isEmpty ? 'Copy value' : 'Copy ${row.label}',
  value: row.value,
  sensitive: true,
  compact: true,
);
