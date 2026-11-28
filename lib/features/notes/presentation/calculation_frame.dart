import 'package:flutter/material.dart';

import '../domain/calculation.dart';
import 'block_copy_button.dart';

/// Reuses the document editor. Its element stays in the same Wrap slot when a
/// longer expression/result needs another line, preserving selection and IME.
class CalculationFrame extends StatelessWidget {
  final String expression;
  final Widget child;
  const CalculationFrame({
    super.key,
    required this.expression,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = Calculation.evaluate(expression);
    const expressionStyle = TextStyle(
      fontFamily: 'JetBrainsMono',
      fontSize: 16,
      height: 1.4,
    );
    final resultStyle = expressionStyle.copyWith(
      color: scheme.primary,
      fontWeight: FontWeight.w500,
    );
    double width(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final measured = painter.width;
      painter.dispose();
      return measured;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 2, 8, 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: .035),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .35)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.calculate_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Calculation',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              TextFieldTapRegion(
                child: IconButton(
                  tooltip: 'Calculation help',
                  icon: const Icon(Icons.help_outline_rounded, size: 18),
                  onPressed: () => _help(context),
                ),
              ),
            ],
          ),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: .55),
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              final result = value.result;
              final resultWidth = result == null
                  ? 0.0
                  : width(result, resultStyle) +
                        width('=', expressionStyle) +
                        56;
              final inline =
                  result != null &&
                  !expression.contains('\n') &&
                  width(expression, expressionStyle) + resultWidth + 16 <=
                      constraints.maxWidth;
              final footerWidth = inline ? resultWidth : constraints.maxWidth;
              final textTop =
                  ((44 - MediaQuery.textScalerOf(context).scale(16) * 1.4) / 2)
                      .clamp(0.0, 22.0);
              return Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: inline
                        ? (constraints.maxWidth - footerWidth - 8).clamp(
                            0.0,
                            constraints.maxWidth,
                          )
                        : constraints.maxWidth,
                    child: child,
                  ),
                  if (result != null)
                    SizedBox(
                      width: footerWidth,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: textTop),
                            child: Text(
                              '=',
                              style: expressionStyle.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(top: textTop),
                              child: Text(
                                result,
                                key: const ValueKey('calculation-result'),
                                style: resultStyle,
                              ),
                            ),
                          ),
                          BlockCopyButton(
                            label: 'Copy result',
                            value: result,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                  if (value.error != null)
                    SizedBox(
                      width: constraints.maxWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6, right: 8),
                        child: Text(
                          value.error!,
                          key: const ValueKey('calculation-result'),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  void _help(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Quick calculation'),
      content: const Text(
        'Use +, −, ×, ÷, brackets and decimals.\n\n10% means 0.1. For example: 200 × 10% = 20.\n\nResults are rounded to 12 decimal places. Enter leaves this block.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}
