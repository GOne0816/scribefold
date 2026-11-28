import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'box.dart';

class BaselineProxy extends SingleChildRenderObjectWidget {
  const BaselineProxy({super.key, super.child, this.textStyle, this.padding});

  final TextStyle? textStyle;
  final EdgeInsets? padding;

  @override
  RenderBaselineProxy createRenderObject(BuildContext context) {
    return RenderBaselineProxy(null, textStyle!, padding);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderBaselineProxy renderObject,
  ) {
    renderObject
      ..textStyle = textStyle!
      ..padding = padding!;
  }
}

class RenderBaselineProxy extends RenderProxyBox {
  RenderBaselineProxy(
    RenderParagraph? super.child,
    TextStyle textStyle,
    EdgeInsets? padding,
  ) : _prototypePainter = TextPainter(
        text: TextSpan(text: ' ', style: textStyle),
        textDirection: TextDirection.ltr,
        strutStyle: StrutStyle.fromTextStyle(textStyle, forceStrutHeight: true),
      );

  final TextPainter _prototypePainter;

  set textStyle(TextStyle value) {
    if (_prototypePainter.text!.style == value) {
      return;
    }
    _prototypePainter.text = TextSpan(text: ' ', style: value);
    markNeedsLayout();
  }

  EdgeInsets? _padding;

  set padding(EdgeInsets value) {
    if (_padding == value) {
      return;
    }
    _padding = value;
    markNeedsLayout();
  }

  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) =>
      _prototypePainter.computeDistanceToActualBaseline(baseline);
  // SEE What happens + _padding?.top;

  @override
  void performLayout() {
    super.performLayout();
    _prototypePainter.layout();
  }

  @override
  void dispose() {
    super.dispose();
    _prototypePainter.dispose();
  }
}

class EmbedProxy extends SingleChildRenderObjectWidget {
  const EmbedProxy(Widget child, {super.key}) : super(child: child);

  @override
  RenderEmbedProxy createRenderObject(BuildContext context) =>
      RenderEmbedProxy(null);
}

class RenderEmbedProxy extends RenderProxyBox implements RenderContentProxyBox {
  RenderEmbedProxy(super.child);

  @override
  List<TextBox> getBoxesForSelection(TextSelection selection) {
    if (!selection.isCollapsed) {
      return <TextBox>[
        TextBox.fromLTRBD(0, 0, size.width, size.height, TextDirection.ltr),
      ];
    }

    final left = selection.extentOffset == 0 ? 0.0 : size.width;
    final right = selection.extentOffset == 0 ? 0.0 : size.width;
    return <TextBox>[
      TextBox.fromLTRBD(left, 0, right, size.height, TextDirection.ltr),
    ];
  }

  @override
  double getFullHeightForCaret(TextPosition position) => size.height;

  @override
  Offset getOffsetForCaret(TextPosition position, Rect caretPrototype) {
    assert(
      position.offset == 1 || position.offset == 0 || position.offset == -1,
    );
    return position.offset <= 0
        ? Offset.zero
        : Offset(size.width - caretPrototype.width, 0);
  }

  @override
  TextPosition getPositionForOffset(Offset offset) =>
      TextPosition(offset: offset.dx > size.width / 2 ? 1 : 0);

  @override
  TextRange getWordBoundary(TextPosition position) =>
      const TextRange(start: 0, end: 1);

  @override
  double get preferredLineHeight => size.height;
}

class RichTextProxy extends SingleChildRenderObjectWidget {
  /// Child argument should be an instance of RichText widget.
  const RichTextProxy({
    required RichText super.child,
    required this.textStyle,
    required this.textAlign,
    required this.textDirection,
    required this.locale,
    required this.strutStyle,
    required this.textScaler,
    this.textWidthBasis = TextWidthBasis.parent,
    this.textHeightBehavior,
    super.key,
  });

  final TextStyle textStyle;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final Locale locale;
  final StrutStyle strutStyle;
  final TextWidthBasis textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;

  @override
  RenderParagraphProxy createRenderObject(BuildContext context) {
    return RenderParagraphProxy(
      null,
      textStyle,
      textAlign,
      textDirection,
      textScaler,
      strutStyle,
      locale,
      textWidthBasis,
      textHeightBehavior,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderParagraphProxy renderObject,
  ) {
    renderObject
      ..textStyle = textStyle
      ..textAlign = textAlign
      ..textDirection = textDirection
      ..textScaler = textScaler
      ..locale = locale
      ..strutStyle = strutStyle
      ..textWidthBasis = textWidthBasis
      ..textHeightBehavior = textHeightBehavior;
  }
}

class RenderParagraphProxy extends RenderProxyBox
    implements RenderContentProxyBox {
  RenderParagraphProxy(
    RenderParagraph? super.child,
    TextStyle textStyle,
    TextAlign textAlign,
    TextDirection textDirection,
    TextScaler textScaler,
    StrutStyle strutStyle,
    Locale locale,
    TextWidthBasis textWidthBasis,
    TextHeightBehavior? textHeightBehavior,
  ) : _prototypePainter = TextPainter(
        text: TextSpan(text: ' ', style: textStyle),
        textAlign: textAlign,
        textDirection: textDirection,
        textScaler: textScaler,
        strutStyle: strutStyle,
        locale: locale,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
      );

  final TextPainter _prototypePainter;

  set textStyle(TextStyle value) {
    if (_prototypePainter.text!.style == value) {
      return;
    }
    _prototypePainter.text = TextSpan(text: ' ', style: value);
    markNeedsLayout();
  }

  set textAlign(TextAlign value) {
    if (_prototypePainter.textAlign == value) {
      return;
    }
    _prototypePainter.textAlign = value;
    markNeedsLayout();
  }

  set textDirection(TextDirection value) {
    if (_prototypePainter.textDirection == value) {
      return;
    }
    _prototypePainter.textDirection = value;
    markNeedsLayout();
  }

  set textScaler(TextScaler value) {
    if (_prototypePainter.textScaler == value) {
      return;
    }
    _prototypePainter.textScaler = value;
    markNeedsLayout();
  }

  set strutStyle(StrutStyle value) {
    if (_prototypePainter.strutStyle == value) {
      return;
    }
    _prototypePainter.strutStyle = value;
    markNeedsLayout();
  }

  set locale(Locale value) {
    if (_prototypePainter.locale == value) {
      return;
    }
    _prototypePainter.locale = value;
    markNeedsLayout();
  }

  set textWidthBasis(TextWidthBasis value) {
    if (_prototypePainter.textWidthBasis == value) {
      return;
    }
    _prototypePainter.textWidthBasis = value;
    markNeedsLayout();
  }

  set textHeightBehavior(TextHeightBehavior? value) {
    if (_prototypePainter.textHeightBehavior == value) {
      return;
    }
    _prototypePainter.textHeightBehavior = value;
    markNeedsLayout();
  }

  @override
  RenderParagraph? get child => super.child as RenderParagraph?;

  @override
  double get preferredLineHeight => _prototypePainter.preferredLineHeight;

  _PresentationMap get _map => _PresentationMap(child!.text);

  @override
  Offset getOffsetForCaret(TextPosition position, Rect caretPrototype) =>
      child!.getOffsetForCaret(
        TextPosition(
          offset: _map.visual(position.offset),
          affinity: position.affinity,
        ),
        caretPrototype,
      );

  @override
  TextPosition getPositionForOffset(Offset offset) {
    final position = child!.getPositionForOffset(offset);
    return TextPosition(
      offset: _map.source(position.offset),
      affinity: position.affinity,
    );
  }

  @override
  double? getFullHeightForCaret(TextPosition position) =>
      child!.getFullHeightForCaret(
        TextPosition(
          offset: _map.visual(position.offset),
          affinity: position.affinity,
        ),
      );

  final TextPainter _sourceWords = TextPainter(
    textDirection: TextDirection.ltr,
  );
  String? _wordText;
  @override
  TextRange getWordBoundary(TextPosition position) {
    final map = _map;
    if (map.decorations.isEmpty) return child!.getWordBoundary(position);
    if (_wordText != map.text) {
      _wordText = map.text;
      _sourceWords.text = TextSpan(text: map.text);
    }
    _sourceWords.locale = _prototypePainter.locale;
    _sourceWords.textDirection = _prototypePainter.textDirection;
    _sourceWords.layout();
    return _sourceWords.getWordBoundary(position);
  }

  @override
  List<TextBox> getBoxesForSelection(TextSelection selection) {
    final map = _map;
    return child!.getBoxesForSelection(
      selection.copyWith(
        baseOffset: map.visual(selection.baseOffset),
        extentOffset: map.visual(selection.extentOffset),
      ),
      boxHeightStyle: BoxHeightStyle.max,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final map = _map;
    for (final range in map.backgrounds) {
      final boxes = child!.getBoxesForSelection(
        TextSelection(baseOffset: range.start, extentOffset: range.end),
      );
      for (final box in boxes) {
        final rect = RRect.fromRectAndRadius(
          box.toRect().inflate(1.5).shift(offset),
          const Radius.circular(5),
        );
        context.canvas.drawRRect(rect, Paint()..color = range.color);
        if (range.border case final border?) {
          context.canvas.drawRRect(
            rect,
            Paint()
              ..color = border
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
        }
      }
    }
    super.paint(context, offset);
  }

  @override
  void performLayout() {
    super.performLayout();
    _prototypePainter.layout(
      minWidth: constraints.minWidth,
      maxWidth: constraints.maxWidth,
    );
  }

  @override
  void dispose() {
    super.dispose();
    _prototypePainter.dispose();
    _sourceWords.dispose();
  }
}

/// An inline control that occupies layout space but zero document characters.
/// RenderParagraphProxy maps every editable offset across these placeholders.
class DecorativeWidgetSpan extends WidgetSpan {
  const DecorativeWidgetSpan({
    required super.child,
    super.alignment = PlaceholderAlignment.middle,
  });
}

/// Theme-resolved marker paint, with no rectangular TextStyle background.
class RoundedBackgroundSpan extends TextSpan {
  final Color fill;
  final Color? border;
  const RoundedBackgroundSpan({
    required this.fill,
    this.border,
    super.text,
    super.style,
    super.recognizer,
    super.children,
    super.mouseCursor,
  });
}

class _PresentationMap {
  final decorations = <int>[];
  final backgrounds = <({int start, int end, Color color, Color? border})>[];
  final _text = StringBuffer();
  int _visual = 0;
  String get text => _text.toString();
  _PresentationMap(InlineSpan root) {
    _visit(root);
  }
  void _visit(InlineSpan span) {
    if (span is DecorativeWidgetSpan) {
      decorations.add(_visual++);
    } else if (span is TextSpan) {
      final start = _visual;
      final value = span.text ?? '';
      _text.write(value);
      _visual += value.length;
      if (span is RoundedBackgroundSpan && value.isNotEmpty) {
        if (backgrounds.isNotEmpty &&
            backgrounds.last.end == start &&
            backgrounds.last.color == span.fill &&
            backgrounds.last.border == span.border) {
          final prior = backgrounds.removeLast();
          backgrounds.add((
            start: prior.start,
            end: _visual,
            color: span.fill,
            border: span.border,
          ));
        } else {
          backgrounds.add((
            start: start,
            end: _visual,
            color: span.fill,
            border: span.border,
          ));
        }
      }
      for (final child in span.children ?? <InlineSpan>[]) {
        _visit(child);
      }
    } else {
      final value = span.toPlainText(includeSemanticsLabels: false);
      _text.write(value);
      _visual += value.length;
    }
  }

  int source(int position) =>
      position - decorations.where((p) => p < position).length;
  int visual(int position) {
    var result = position;
    for (final icon in decorations) {
      if (icon <= result) {
        result++;
      } else {
        break;
      }
    }
    return result;
  }
}
