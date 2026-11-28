import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note_link.dart';
import '../domain/document_find.dart';
import 'document_find_highlights.dart';
import 'note_link_dialog.dart';

/// Decided on pointer down, before an outside tap can blur the active field.
/// This avoids a separate read/edit mode and prevents links in other blocks
/// from navigating away while the user is typing or adjusting a selection.
class InlineLinkScope extends InheritedWidget {
  final bool Function() canOpen;
  const InlineLinkScope({
    super.key,
    required this.canOpen,
    required super.child,
  });
  static bool allowsOpening(BuildContext context) =>
      context.getInheritedWidgetOfExactType<InlineLinkScope>()?.canOpen() ??
      false;
  @override
  bool updateShouldNotify(InlineLinkScope oldWidget) => false;
}

class _LinkedTextSpan extends TextSpan {
  final String destination;
  const _LinkedTextSpan(this.destination, {required super.children});
}

/// Hit actual glyph boxes, not the nearest caret: tapping the empty end of a
/// linked line must still let the user start editing it. Visual-only suffix
/// icons count in paragraph offsets here, but never in the stored document.
String? inlineLinkAt(RenderBox? root, Offset globalPosition) {
  if (root == null || !root.attached || !root.hasSize) return null;
  final probe = BoxHitTestResult();
  root.hitTest(probe, position: root.globalToLocal(globalPosition));
  for (final hit in probe.path) {
    final paragraph = hit.target;
    if (paragraph is! RenderParagraph) continue;
    final point = paragraph.globalToLocal(globalPosition);
    var offset = 0;
    String? found;
    void visit(InlineSpan span, String? inherited) {
      final url = span is _LinkedTextSpan ? span.destination : inherited;
      if (span is TextSpan) {
        final start = offset;
        offset += span.text?.length ?? 0;
        if (url != null && offset > start) {
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: offset),
          );
          if (boxes.any((box) => box.toRect().contains(point))) found = url;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, url);
        }
      } else if (span is PlaceholderSpan) {
        offset++;
      }
    }

    visit(paragraph.text, null);
    if (found != null) return found;
  }
  return null;
}

bool openInlineLinkAt(BuildContext context, RenderBox? root, Offset position) {
  if (!InlineLinkScope.allowsOpening(context)) return false;
  final url = inlineLinkAt(root, position);
  if (url == null) return false;
  openNoteLink(context, url);
  return true;
}

InlineSpan inlinePresentationSpan(
  BuildContext context,
  q.Node node,
  int offset,
  String text,
  TextStyle? style,
  GestureRecognizer? recognizer,
  String blockId,
) {
  final attrs = {
    for (final e in node.style.attributes.entries) e.key: e.value.value,
  };
  return documentFindSpan(
    context,
    blockId,
    node.documentOffset + offset - 1,
    text,
    (part, match, last) => presentedSpan(
      context,
      part,
      style,
      attrs,
      recognizer: attrs['link'] == null ? recognizer : null,
      suffix:
          last &&
          offset + text.length == node.length &&
          node.next?.style.attributes['link']?.value != attrs['link'],
      keyName: 'inline-open-$blockId-${node.documentOffset}',
      findMatch: match,
    ),
  );
}

InlineSpan presentedSpan(
  BuildContext context,
  String text,
  TextStyle? style,
  Map attrs, {
  GestureRecognizer? recognizer,
  bool suffix = false,
  bool interactive = true,
  bool cardPreview = false,
  String? keyName,
  DocumentFindMatch? findMatch,
}) {
  final colors = Theme.of(context).colorScheme;
  final code = attrs['code'] == true;
  final highlight = attrs['background'] != null;
  final resolved = (style ?? const TextStyle()).copyWith(
    backgroundColor: Colors.transparent,
    fontFamily: code ? 'JetBrainsMono' : style?.fontFamily,
    color: findMatch != null
        ? colors.onSurface
        : code
        ? cardPreview
              ? colors.onSurface.withValues(alpha: .86)
              : colors.primary
        : style?.color,
  );
  final currentFind =
      findMatch != null &&
      DocumentFindScope.maybeOf(context)?.current?.sameLocation(findMatch) ==
          true;
  final InlineSpan content = highlight || code || findMatch != null
      ? q.RoundedBackgroundSpan(
          text: text,
          style: resolved,
          recognizer: recognizer,
          // Marker tint and outlined code have distinct silhouettes, even
          // when a note accent is close to the surrounding cool surfaces.
          fill: findMatch != null
              ? colors.primary.withValues(alpha: currentFind ? .38 : .18)
              : highlight
              ? colors.primary.withValues(
                  alpha: colors.brightness == Brightness.dark ? .34 : .22,
                )
              : cardPreview
              ? colors.onSurface.withValues(
                  alpha: colors.brightness == Brightness.dark ? .055 : .035,
                )
              : colors.surfaceContainerLowest,
          border: currentFind
              ? colors.primary.withValues(alpha: .65)
              : code
              ? cardPreview
                    ? colors.onSurface.withValues(alpha: .14)
                    : colors.outlineVariant.withValues(alpha: .85)
              : null,
        )
      : TextSpan(text: text, style: resolved, recognizer: recognizer);
  final raw = attrs['link'];
  final url = raw is String ? normalizeNoteLink(raw) : null;
  final linked = url == null || text.isEmpty
      ? content
      : _LinkedTextSpan(url, children: [content]);
  if (!suffix || url == null || text.isEmpty) return linked;
  final icon = Padding(
    padding: const EdgeInsets.only(left: 4, right: 1),
    child: Icon(
      linkedNoteId(url) == null
          ? Icons.north_east_rounded
          : Icons.arrow_forward_rounded,
      size: 12,
      color: colors.primary,
    ),
  );
  return TextSpan(
    style: resolved,
    children: [
      linked,
      q.DecorativeWidgetSpan(
        child: interactive
            ? InlineOpenLinkMarker(
                child: TextFieldTapRegion(
                  child: Tooltip(
                    message: linkedNoteId(url) == null
                        ? 'Open in browser'
                        : 'Open linked note',
                    child: GestureDetector(
                      key: keyName == null ? null : ValueKey(keyName),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => openNoteLink(context, url),
                      child: icon,
                    ),
                  ),
                ),
              )
            : icon,
      ),
    ],
  );
}

class InlineOpenLinkMarker extends SingleChildRenderObjectWidget {
  const InlineOpenLinkMarker({super.key, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _InlineOpenLinkRender();
}

class _InlineOpenLinkRender extends RenderProxyBox {}

/// Prevent the editor's ancestor tap recognizer from moving the caret or
/// opening the keyboard when a decorative launch control is tapped.
bool hitsInlineOpenControl(RenderBox? editor, Offset globalPosition) {
  if (editor == null || !editor.attached || !editor.hasSize) return false;
  final probe = BoxHitTestResult();
  editor.hitTest(probe, position: editor.globalToLocal(globalPosition));
  return probe.path.any((entry) => entry.target is _InlineOpenLinkRender);
}

/// Reading text keeps hold-to-drag; only the inline launch controls receive
/// pointer events inside the editor. Focused text keeps native gestures.
class ReadingPointerGate extends SingleChildRenderObjectWidget {
  final bool reading;
  const ReadingPointerGate({
    super.key,
    required this.reading,
    required super.child,
  });
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _ReadingGate(reading);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    (renderObject as _ReadingGate).reading = reading;
  }
}

class _ReadingGate extends RenderProxyBox {
  bool reading;
  _ReadingGate(this.reading);
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!reading) return super.hitTest(result, position: position);
    if (!size.contains(position)) return false;
    final probe = BoxHitTestResult();
    child?.hitTest(probe, position: position);
    if (probe.path.any((entry) => entry.target is _InlineOpenLinkRender)) {
      return child?.hitTest(result, position: position) ?? false;
    }
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
