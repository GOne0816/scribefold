import 'package:flutter/material.dart';

/// Shared geometry/chrome. Document line spacing remains owned by the editor.
abstract final class NexaUi {
  static const pageInset = 24.0;
  static const panelRadius = 24.0;
  static const blockRadius = 20.0;
  static const sheetRadius = 28.0;
  static const controlSize = 48.0;
  static const iconSize = 20.0;
  static InputDecoration fieldDecoration(
    BuildContext context, {
    String? hintText,
    String? labelText,
  }) {
    final colors = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      hintText: hintText,
      labelText: labelText,
      filled: true,
      fillColor: colors.surfaceContainer,
      contentPadding: const EdgeInsets.all(16),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: colors.primary),
      ),
    );
  }

  static BoxDecoration pillDecoration(
    BuildContext context, {
    bool danger = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: danger ? scheme.errorContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: danger ? scheme.error : scheme.outlineVariant),
    );
  }
}

class NexaPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const NexaPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexaUi.panelRadius),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class NexaSheetHeader extends StatelessWidget {
  final String title, closeLabel, backLabel;
  final String? subtitle;
  final IconData? leadingIcon;
  final bool enabled;
  final VoidCallback? onClose, onBack;
  const NexaSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.onClose,
    this.onBack,
    this.closeLabel = 'Close',
    this.backLabel = 'Back',
    this.enabled = true,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: backLabel,
              onPressed: enabled ? onBack : null,
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
          if (leadingIcon != null) ...[
            Icon(
              leadingIcon,
              size: 22,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          IconButton(
            tooltip: closeLabel,
            onPressed: enabled ? onClose : null,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
      if (subtitle case final text? when text.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ],
  );
}

class NexaSectionLabel extends StatelessWidget {
  final String text;
  const NexaSectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

/// Keep both tool rails' hit areas, selected states and icons identical.
class NexaToolButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected, danger;
  final String? disabledReason;
  const NexaToolButton({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.selected = false,
    this.danger = false,
    this.disabledReason,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final button = SizedBox.square(
      dimension: NexaUi.controlSize,
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        isSelected: selected,
        style: IconButton.styleFrom(
          foregroundColor: danger ? colors.error : colors.onSurface,
          disabledForegroundColor: colors.onSurface.withValues(alpha: .32),
          backgroundColor: selected
              ? colors.primary.withValues(alpha: .22)
              : Colors.transparent,
          shape: const CircleBorder(),
        ),
        icon: Icon(icon, size: NexaUi.iconSize),
      ),
    );
    return onPressed == null && disabledReason != null
        ? Tooltip(
            message: '$label: $disabledReason',
            triggerMode: TooltipTriggerMode.tap,
            child: button,
          )
        : button;
  }
}
