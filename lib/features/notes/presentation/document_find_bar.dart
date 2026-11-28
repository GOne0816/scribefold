import 'package:flutter/material.dart';

/// Replaces the normal app bar while searching, keeping tools out of the typing
/// area. Controls keep full tap targets even on a narrow phone.
class DocumentFindBar extends StatelessWidget implements PreferredSizeWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final int count, current;
  final bool truncated;
  final VoidCallback onClose, onPrevious, onNext;
  const DocumentFindBar({
    super.key,
    required this.controller,
    required this.focus,
    required this.count,
    required this.current,
    required this.truncated,
    required this.onClose,
    required this.onPrevious,
    required this.onNext,
  });
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final description = count == 0
        ? 'No matches'
        : 'Result ${current + 1} of $count${truncated ? ' or more' : ''}';
    return AppBar(
      leadingWidth: 48,
      titleSpacing: 0,
      leading: IconButton(
        tooltip: 'Close find',
        onPressed: onClose,
        icon: const Icon(Icons.close_rounded),
      ),
      title: TextField(
        key: const ValueKey('find-in-note-input'),
        controller: controller,
        focusNode: focus,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => onNext(),
        enableSuggestions: false,
        autocorrect: false,
        style: const TextStyle(fontFamily: 'Roboto', fontSize: 16),
        decoration: InputDecoration(
          hintText: 'Find in note',
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          suffixIconConstraints: const BoxConstraints.tightFor(
            width: 40,
            height: 48,
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear find',
                  onPressed: () {
                    controller.clear();
                    focus.requestFocus();
                  },
                  icon: const Icon(Icons.backspace_outlined, size: 18),
                ),
        ),
      ),
      actions: [
        Tooltip(
          message: description,
          child: Semantics(
            liveRegion: true,
            label: description,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  count == 0
                      ? '0/0'
                      : '${current + 1}/$count${truncated ? '+' : ''}',
                  key: const ValueKey('find-result-count'),
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Previous match',
          onPressed: count == 0 ? null : onPrevious,
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
        ),
        IconButton(
          tooltip: 'Next match',
          onPressed: count == 0 ? null : onNext,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
      ],
    );
  }
}
