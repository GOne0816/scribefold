import 'package:flutter/material.dart';

import '../domain/document_find.dart';
import '../domain/note_details.dart';
import 'block_copy_button.dart';
import 'document_find_highlights.dart';
import 'nexa_rich_text.dart';

enum DetailValueStyle { standard, card, cardExtra, identifier }

/// Expanded reading rows have no editing controllers, focus nodes or Quill
/// documents. Collapsed cards don't mount these rows at all.
class DetailsValueRow extends StatelessWidget {
  final String blockId;
  final DetailEntry row;
  final DetailValueStyle style;
  final bool groupDigits;
  const DetailsValueRow({
    super.key,
    required this.blockId,
    required this.row,
    this.style = DetailValueStyle.standard,
    this.groupDigits = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final card = style != DetailValueStyle.standard;
    final primary = style == DetailValueStyle.identifier;
    final extra = style == DetailValueStyle.cardExtra;
    final finding = DocumentFindScope.maybeOf(context)?.result != null;
    Widget text(bool value) {
      final raw = value ? row.value : row.label;
      final displayed = value && groupDigits && !finding ? _group(raw) : raw;
      final style = TextStyle(
        fontFamily: value && primary
            ? 'JetBrainsMono'
            : value
            ? 'SpaceGrotesk'
            : 'Roboto',
        fontSize: value
            ? (primary
                  ? 20
                  : card
                  ? 13
                  : 15)
            : (card ? 10 : 11),
        letterSpacing: card ? (value ? (primary ? .25 : .1) : .7) : null,
        fontWeight: value ? FontWeight.w500 : FontWeight.w400,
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
              displayed.isEmpty
                  ? card && value
                        ? '—'
                        : value
                        ? 'Value'
                        : 'Label'
                  : card && !extra && !value && !finding
                  ? displayed.toUpperCase()
                  : displayed,
              style,
            ),
          ],
        ),
        style: style,
      );
    }

    return Material(
      color: card ? Colors.transparent : colors.surface.withValues(alpha: .46),
      borderRadius: BorderRadius.circular(11),
      child: BlockCopyButton(
        label: row.label.trim().isEmpty ? 'Copy value' : 'Copy ${row.label}',
        value: row.value,
        sensitive: true,
        quiet: true,
        dimValueOnCopy: true,
        showValueIcon: !card,
        valueInsets: card
            ? const EdgeInsets.all(5)
            : const EdgeInsets.fromLTRB(10, 9, 8, 9),
        valueLabel: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [text(false), const SizedBox(height: 3), text(true)],
        ),
      ),
    );
  }

  static String _group(String value) {
    if (!RegExp(r'^[0-9]{13,19}$').hasMatch(value)) return value;
    return RegExp(r'.{1,4}')
        .allMatches(value)
        .map((match) => match.group(0)!)
        .join(' ');
  }
}
