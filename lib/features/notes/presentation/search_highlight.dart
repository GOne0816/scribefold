import 'package:flutter/material.dart';

import '../domain/search_query.dart';

/// A quiet highlight inherits each note's readable foreground in both themes.
class SearchHighlight extends StatelessWidget {
  final String text;
  final SearchQuery query;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow overflow;
  const SearchHighlight({
    super.key,
    required this.text,
    required this.query,
    required this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final range in query.highlights(text)) {
      if (range.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, range.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(range.start, range.end),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            backgroundColor: colors.primary.withValues(
              alpha: colors.brightness == Brightness.dark ? .32 : .24,
            ),
          ),
        ),
      );
      cursor = range.end;
    }
    if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
