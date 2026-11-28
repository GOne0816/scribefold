import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/preferences.dart';

import '../../../app/visuals.dart';
import '../domain/note.dart';
import 'block_copy_button.dart';

/// Shared editor/history surfaces. Copy actions stay outside the text hit area.
class StructuredBlockFrame extends ConsumerWidget {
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
        return Container(
          key: key,
          padding: const EdgeInsets.fromLTRB(12, 6, 2, 6),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: accent.withValues(alpha: .6), width: 2),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Icon(
                  Icons.format_quote_rounded,
                  size: 16,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: child),
              if (preferences.quoteCopy) ...[
                const SizedBox(width: 4),
                BlockCopyButton(
                  key: ValueKey('copy-quote-${block.id}'),
                  label: 'Copy quote',
                  value: block.copyText,
                  compact: true,
                  controlSize: 24,
                ),
              ],
            ],
          ),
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
            borderRadius: BorderRadius.circular(NexaUi.blockRadius),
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
      case BlockKind.callout:
        final lineHeight = MediaQuery.textScalerOf(context).scale(16) * 1.4;
        return Container(
          key: key,
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(scheme.surface, accent, .11)!,
                Color.lerp(scheme.surface, accent, .045)!,
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: .24)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: lineHeight,
                child: Center(
                  child: Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 17,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: child),
              if (preferences.calloutCopy) ...[
                const SizedBox(width: 4),
                Padding(
                  padding: EdgeInsets.only(
                    top: lineHeight > 24 ? (lineHeight - 24) / 2 : 0,
                  ),
                  child: BlockCopyButton(
                    key: ValueKey('copy-callout-${block.id}'),
                    label: 'Copy callout',
                    value: block.copyText,
                    sensitive: true,
                    compact: true,
                    controlSize: 24,
                  ),
                ),
              ],
            ],
          ),
        );
      default:
        return child;
    }
  }
}
