import 'package:flutter/material.dart';

/// Structured fields participate in the document's shared caret/keyboard reveal.
typedef EditorFieldFocus = void Function(
  GlobalKey key,
  TextEditingController controller,
  FocusNode focus,
);
