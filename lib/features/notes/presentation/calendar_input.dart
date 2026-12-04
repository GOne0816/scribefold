import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor_field_focus.dart';

class CalendarInput extends StatefulWidget {
  const CalendarInput({
    super.key,
    required this.controller,
    required this.decoration,
    required this.validator,
    this.onFieldFocus,
    this.enabled = true,
    this.onSubmitted,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
    this.textInputAction = TextInputAction.done,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FormFieldValidator<String> validator;
  final EditorFieldFocus? onFieldFocus;
  final bool enabled;
  final VoidCallback? onSubmitted;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final TextInputAction textInputAction;
  final TextCapitalization textCapitalization;

  @override
  State<CalendarInput> createState() => _CalendarInputState();
}

class _CalendarInputState extends State<CalendarInput> {
  final _inputKey = GlobalKey();
  late final _focus = FocusNode()..addListener(_focusChanged);

  void _focusChanged() {
    if (_focus.hasFocus) {
      widget.onFieldFocus?.call(_inputKey, widget.controller, _focus);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    key: _inputKey,
    focusNode: _focus,
    enabled: widget.enabled,
    controller: widget.controller,
    decoration: widget.decoration,
    validator: widget.validator,
    keyboardType: widget.keyboardType,
    inputFormatters: widget.inputFormatters,
    maxLength: widget.maxLength,
    textInputAction: widget.textInputAction,
    textCapitalization: widget.textCapitalization,
    onFieldSubmitted: widget.onSubmitted == null
        ? null
        : (_) => widget.onSubmitted!(),
  );
}
