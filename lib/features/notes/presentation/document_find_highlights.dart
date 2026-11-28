import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/document_find.dart';

/// Search state is presentation-only and never enters note JSON, Undo or sync.
class DocumentFindScope extends InheritedWidget {
  final VoidCallback? onOpenFind;
  final DocumentFindResult? result;
  final DocumentFindMatch? current;
  const DocumentFindScope({
    super.key,
    this.onOpenFind,
    required this.result,
    required this.current,
    required super.child,
  });
  static DocumentFindScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DocumentFindScope>();
  @override
  bool updateShouldNotify(DocumentFindScope oldWidget) =>
      result != oldWidget.result || current != oldWidget.current;
}

/// Split only visual spans, preserving exact source positions, attributes, IME
/// composition and a single trailing link icon across each original text run.
InlineSpan documentFindSpan(
  BuildContext context,
  String fieldId,
  int sourceStart,
  String text,
  InlineSpan Function(String text, DocumentFindMatch? match, bool last) build,
) {
  final ranges = DocumentFindScope.maybeOf(context)?.result?.byField[fieldId];
  if (ranges == null || ranges.isEmpty || text.isEmpty) {
    return build(text, null, true);
  }
  final children = <InlineSpan>[];
  var cursor = 0;
  for (final match in ranges) {
    final start = (match.range.start - sourceStart).clamp(0, text.length);
    final end = (match.range.end - sourceStart).clamp(0, text.length);
    if (end <= start || end <= cursor) continue;
    if (start > cursor) {
      children.add(build(text.substring(cursor, start), null, false));
    }
    children.add(build(text.substring(start, end), match, end == text.length));
    cursor = end;
    if (cursor == text.length) break;
  }
  if (cursor < text.length) {
    children.add(build(text.substring(cursor), null, true));
  }
  return TextSpan(children: children);
}

TextStyle findTextStyle(
  BuildContext context,
  TextStyle style,
  DocumentFindMatch match,
) {
  final selected =
      DocumentFindScope.maybeOf(context)?.current?.sameLocation(match) == true;
  return style.copyWith(
    backgroundColor: Theme.of(context).colorScheme.primary
        .withValues(alpha: selected ? .38 : .18),
  );
}

InlineSpan plainFindSpan(
  BuildContext context,
  String fieldId,
  String text,
  TextStyle style,
) => documentFindSpan(
  context,
  fieldId,
  0,
  text,
  (part, match, _) => match == null
      ? TextSpan(text: part, style: style)
      : q.RoundedBackgroundSpan(
          text: part,
          style: style,
          fill: findTextStyle(context, style, match).backgroundColor!,
          border:
              DocumentFindScope.maybeOf(context)?.current
                      ?.sameLocation(match) ==
                  true
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .65)
              : null,
        ),
);

/// The title is a native TextField; build its transient highlights without
/// replacing text, selection, composing range or the title's stored value.
class FindTitleController extends TextEditingController {
  FindTitleController({super.text});
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final scope = DocumentFindScope.maybeOf(context);
    if (scope?.result == null) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      children: [
        documentFindSpan(
          context,
          findTitleField,
          0,
          text,
          (part, match, _) => TextSpan(
            text: part,
            style: match == null
                ? null
                : findTextStyle(context, style ?? const TextStyle(), match),
          ),
        ),
      ],
    );
  }
}

class OpenNoteFindIntent extends Intent {
  const OpenNoteFindIntent();
}

const documentFindShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.keyF, control: true): OpenNoteFindIntent(),
  SingleActivator(LogicalKeyboardKey.keyF, meta: true): OpenNoteFindIntent(),
};
Map<Type, Action<Intent>> documentFindActions(BuildContext context) => {
  OpenNoteFindIntent: CallbackAction<OpenNoteFindIntent>(
    onInvoke: (_) {
      DocumentFindScope.maybeOf(context)?.onOpenFind?.call();
      return null;
    },
  ),
};
