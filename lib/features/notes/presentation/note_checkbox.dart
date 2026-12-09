import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A text-sized circular mark; callers supply balanced spacing around the row.
class NoteCheckbox extends StatelessWidget {
  final bool checked;
  final ValueChanged<bool?>? onChanged;
  final double width, height, size, trailingGap;
  const NoteCheckbox({
    super.key,
    required this.checked,
    this.onChanged,
    this.width = 30,
    this.height = 22.4,
    this.size = 22,
    this.trailingGap = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mark = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: checked ? colors.primary : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          width: 1.5,
          color: checked
              ? colors.primary
              : colors.onSurfaceVariant.withValues(alpha: .7),
        ),
      ),
      child: checked
          ? Icon(Icons.check_rounded, size: size * .75, color: colors.onPrimary)
          : null,
    );
    final visual = trailingGap == 0
        ? Align(alignment: AlignmentDirectional.centerStart, child: mark)
        : Padding(
            padding: EdgeInsetsDirectional.only(end: trailingGap),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: mark,
            ),
          );
    return Semantics(
      checked: checked,
      label: onChanged == null
          ? null
          : checked
          ? 'Mark incomplete'
          : 'Mark complete',
      child: SizedBox(
        width: width,
        height: height,
        child: onChanged == null
            ? visual
            : TextFieldTapRegion(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged!(!checked);
                  },
                  child: visual,
                ),
              ),
      ),
    );
  }
}
