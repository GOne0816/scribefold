import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/preferences.dart';

import '../domain/note.dart';
import 'block_copy_button.dart';

/// Shared editor/history surfaces. Copy actions stay outside the text hit area.
class StructuredBlockFrame extends ConsumerWidget {
  static const surfaceRadius = 8.0;

  final NoteBlock block;
  final Widget child;
  const StructuredBlockFrame({
    super.key,
    required this.block,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(editorPreferencesProvider);
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final key = ValueKey('block-frame-${block.id}');
    switch (block.kind) {
      case BlockKind.quote:
      case BlockKind.callout:
        final quote = block.kind == BlockKind.quote;
        return QuoteCalloutFrame(
          key: key,
          quote: quote,
          action: (quote ? preferences.quoteCopy : preferences.calloutCopy)
              ? BlockCopyButton(
                  key: ValueKey(
                    quote
                        ? 'copy-quote-${block.id}'
                        : 'copy-callout-${block.id}',
                  ),
                  label: quote ? 'Copy quote' : 'Copy callout',
                  value: block.copyText,
                  sensitive: !quote,
                  compact: true,
                  controlSize: 24,
                )
              : null,
          child: child,
        );
      case BlockKind.code:
        final text = block.copyText;
        final lines = text.isEmpty ? 0 : text.split('\n').length;
        return Container(
          key: key,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: scheme.brightness == Brightness.dark
                ? scheme.surfaceContainerLowest
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(
              StructuredBlockFrame.surfaceRadius,
            ),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: .65),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(left: 14, right: 4),
                color: accent.withValues(alpha: .055),
                child: Row(
                  children: [
                    Icon(Icons.code_rounded, size: 16, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lines > 0
                            ? 'Code · $lines ${lines == 1 ? 'line' : 'lines'}'
                            : 'Code',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    BlockCopyButton(
                      key: ValueKey('copy-code-${block.id}'),
                      label: 'Copy code',
                      value: text,
                      compact: true,
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: .35),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: child,
              ),
            ],
          ),
        );
      default:
        return child;
    }
  }
}

/// Gives quotes and callouts distinct layouts in the editor and previews.
class QuoteCalloutFrame extends StatelessWidget {
  const QuoteCalloutFrame({
    super.key,
    required this.quote,
    required this.child,
    this.compact = false,
    this.action,
  });

  static const previewPadding = EdgeInsets.symmetric(vertical: 2);
  static const previewIconSize = 14.0;
  static const previewGap = 6.0;
  static const previewMaxLines = 3;
  static const calloutLabel = 'Callout';
  static const calloutBodyGap = 3.0;
  static const calloutPreviewLabelStyle = TextStyle(
    fontFamily: 'SpaceGrotesk',
    fontSize: 11,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );

  final bool quote, compact;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    if (!quote) {
      final content = Padding(
        padding: compact
            ? previewPadding
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: compact ? previewIconSize : 16,
                    color: accent,
                  ),
                ),
                const SizedBox(width: previewGap),
                Expanded(
                  child: Text(
                    calloutLabel,
                    style: calloutPreviewLabelStyle.copyWith(
                      fontSize: compact ? null : 12,
                      color: accent,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
            const SizedBox(height: calloutBodyGap),
            child,
          ],
        ),
      );
      if (compact) return content;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .075),
          borderRadius: BorderRadius.circular(
            StructuredBlockFrame.surfaceRadius,
          ),
        ),
        child: content,
      );
    }

    final icon = Icon(
      Icons.format_quote_rounded,
      size: compact ? previewIconSize : 17,
      color: accent,
    );
    final content = Padding(
      padding: compact
          ? previewPadding
          : EdgeInsetsDirectional.fromSTEB(12, 8, action == null ? 12 : 6, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(padding: const EdgeInsets.only(top: 1), child: icon),
          ),
          SizedBox(width: compact ? previewGap : 9),
          Expanded(child: child),
          if (action != null) ...[const SizedBox(width: 4), action!],
        ],
      ),
    );
    if (compact) return content;
    return Stack(
      children: [
        PositionedDirectional(
          start: 1,
          top: 6,
          bottom: 6,
          width: 2,
          child: ColoredBox(color: accent.withValues(alpha: .72)),
        ),
        content,
      ],
    );
  }
}
