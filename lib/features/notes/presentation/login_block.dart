import 'package:flutter/material.dart';

import '../domain/note.dart';
import '../domain/login_details.dart';
import '../domain/document_find.dart';
import '../../../app/motion.dart';
import 'document_find_highlights.dart';
import 'nexa_rich_text.dart';
import 'block_copy_button.dart';
import 'block_drag_listener.dart';
import 'editor_field_focus.dart';

typedef LoginFieldFocus = EditorFieldFocus;

/// Filled entries take one compact row. Fields exist only while expanded, so a
/// long list stays scannable and obscured passwords never enter its preview.
class LoginBlock extends StatefulWidget {
  final NoteBlock block;
  final ValueChanged<LoginDetails>? onChanged;
  final LoginFieldFocus? onFieldFocus;
  final bool autofocus;
  final int? reorderIndex;
  final int collapseToken;
  const LoginBlock({
    super.key,
    required this.block,
    this.onChanged,
    this.onFieldFocus,
    this.autofocus = false,
    this.reorderIndex,
    this.collapseToken = 0,
  });
  @override
  State<LoginBlock> createState() => _LoginBlockState();
}

class _LoginBlockState extends State<LoginBlock> {
  late final List<TextEditingController> fields;
  late final List<FocusNode> focuses;
  final keys = List.generate(3, (_) => GlobalKey());
  late bool expanded;
  bool revealed = false;
  bool syncingFields = false;
  bool get editable => widget.onChanged != null;
  LoginDetails get data => widget.block.login!;
  bool get focused => focuses.any((f) => f.hasFocus);

  @override
  void initState() {
    super.initState();
    fields = [
      TextEditingController(text: data.platform),
      TextEditingController(text: data.account),
      TextEditingController(text: data.password),
    ];
    focuses = List.generate(3, (_) => FocusNode());
    expanded = data.isEmpty || widget.autofocus;
    for (var i = 0; i < 3; i++) {
      focuses[i].addListener(() {
        if (!mounted) return;
        setState(() {});
        if (focuses[i].hasFocus && !syncingFields) {
          widget.onFieldFocus?.call(keys[i], fields[i], focuses[i]);
        }
      });
      fields[i].addListener(() {
        if (focuses[i].hasFocus && !syncingFields) {
          widget.onFieldFocus?.call(keys[i], fields[i], focuses[i]);
        }
      });
    }
    if (widget.autofocus && editable) _focusFirst();
  }

  void _focusFirst() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && editable && !focused) focuses.first.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant LoginBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    final values = [data.platform, data.account, data.password];
    // Undo/history can replace focused field values during this build. Do not
    // send a caret callback back into the parent until synchronization ends.
    syncingFields = true;
    for (var i = 0; i < 3; i++) {
      if (fields[i].text != values[i]) {
        fields[i].value = TextEditingValue(
          text: values[i],
          selection: TextSelection.collapsed(
            offset: fields[i].selection.extentOffset.clamp(0, values[i].length),
          ),
        );
      }
    }
    syncingFields = false;
    if (widget.autofocus && !oldWidget.autofocus && !focused && editable) {
      expanded = true;
      _focusFirst();
    }
    if (widget.collapseToken != oldWidget.collapseToken) {
      for (final focus in focuses) {
        focus.unfocus();
      }
      expanded = false;
      revealed = false;
    }
  }

  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    for (final f in focuses) {
      f.dispose();
    }
    super.dispose();
  }

  void _collapse() {
    for (final f in focuses) {
      f.unfocus();
    }
    setState(() {
      expanded = false;
      revealed = false;
    });
  }

  Widget _summary(
    BuildContext context,
    String text,
    bool account,
    TextStyle style,
  ) {
    if (DocumentFindScope.maybeOf(context)?.result == null) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return NexaRichText(
      text: TextSpan(
        children: [
          plainFindSpan(
            context,
            findLoginField(widget.block.id, account),
            text,
            style,
          ),
        ],
      ),
      style: style,
      overflow: TextOverflow.clip,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget copy(int index) => BlockCopyButton(
      key: ValueKey(
        'login-copy-${index == 1 ? 'account' : 'password'}-${widget.block.id}',
      ),
      label: index == 1 ? 'Copy ID' : 'Copy password',
      icon: index == 1 ? Icons.person_outline_rounded : Icons.key_rounded,
      value: index == 1 ? data.account : data.password,
      sensitive: true,
      compact: true,
    );
    Widget field(int i, String hint, IconData icon) => TextField(
      key: keys[i],
      controller: fields[i],
      focusNode: focuses[i],
      readOnly: !editable,
      canRequestFocus: editable,
      obscureText: i == 2 && !revealed,
      enableSuggestions: i == 0,
      autocorrect: false,
      textCapitalization: TextCapitalization.none,
      keyboardType: i == 2 ? TextInputType.visiblePassword : TextInputType.text,
      textInputAction: i == 2 ? TextInputAction.done : TextInputAction.next,
      textAlignVertical: TextAlignVertical.center,
      scrollPadding: EdgeInsets.zero,
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: i == 0 ? 14 : 15,
        height: 1.3,
        fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w400,
      ),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        suffixIconConstraints: const BoxConstraints(minHeight: 44),
        suffixIcon: i == 0
            ? IconButton(
                tooltip: 'Collapse login details',
                onPressed: _collapse,
                icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 44,
                ),
                padding: EdgeInsets.zero,
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (i == 2)
                    TextFieldTapRegion(
                      child: IconButton(
                        tooltip: revealed ? 'Hide password' : 'Show password',
                        onPressed: () => setState(() => revealed = !revealed),
                        icon: Icon(
                          revealed
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 18,
                        ),
                        constraints: const BoxConstraints.tightFor(
                          width: 36,
                          height: 44,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  copy(i),
                ],
              ),
      ),
      onTapOutside: editable
          ? (_) {
              if (focuses[i].hasFocus) focuses[i].unfocus();
            }
          : null,
      onChanged: editable
          ? (_) => widget.onChanged!(
              LoginDetails(
                platform: fields[0].text,
                account: fields[1].text,
                password: fields[2].text,
              ),
            )
          : null,
      onSubmitted: (_) {
        if (!editable) return;
        if (i < 2) {
          focuses[i + 1].requestFocus();
        } else {
          _collapse();
        }
      },
    );
    final card = Container(
      key: ValueKey('block-surface-${widget.block.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .055),
        border: Border.all(color: colors.primary.withValues(alpha: .19)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: expanded
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                fieldRow(
                  0,
                  'Platform / site',
                  Icons.language_rounded,
                  field,
                  colors,
                ),
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: .45),
                ),
                fieldRow(
                  1,
                  'Email / username / ID',
                  Icons.person_outline_rounded,
                  field,
                  colors,
                ),
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: .45),
                ),
                fieldRow(2, 'Password', Icons.key_rounded, field, colors),
              ],
            )
          : Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Icon(
                      Icons.key_rounded,
                      size: 17,
                      color: colors.primary,
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => expanded = true),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _summary(
                          context,
                          data.platform.trim().isEmpty
                              ? 'Login details'
                              : data.platform,
                          false,
                          const TextStyle(
                            fontFamily: 'SpaceGrotesk',
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        _summary(
                          context,
                          data.account.isEmpty
                              ? 'Add email / username / ID'
                              : data.account,
                          true,
                          TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: 12,
                            height: 1.3,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                copy(1),
                copy(2),
                IconButton(
                  tooltip: editable
                      ? 'Edit login details'
                      : 'View login details',
                  onPressed: () => setState(() => expanded = true),
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 44,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                ),
              ],
            ),
    );
    // Match Details cards: reveal at native text size, clipping only the card's
    // height. Keep the same wrapper while focusing/typing so fields and their
    // keyboard connection are never replaced by an animation-mode change.
    // Find needs final geometry immediately for accurate match navigation.
    final content = DocumentFindScope.maybeOf(context)?.result != null
        ? card
        : NexaAnimatedSize(alignment: Alignment.topCenter, child: card);
    return widget.reorderIndex == null
        ? content
        : BlockDragListener(
            index: widget.reorderIndex!,
            enabled: !focused,
            child: content,
          );
  }

  /// Icons belong to the row, rather than InputDecorator's font-dependent
  /// prefix baseline. Expanded fields and compact summaries share one column.
  Widget fieldRow(
    int i,
    String hint,
    IconData icon,
    Widget Function(int, String, IconData) field,
    ColorScheme colors,
  ) => Row(
    children: [
      SizedBox(
        width: 30,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Icon(
            icon,
            key: ValueKey('login-leading-$i-${widget.block.id}'),
            size: 17,
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(child: field(i, hint, icon)),
    ],
  );
}
