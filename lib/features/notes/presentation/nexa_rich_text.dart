import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

/// Read-only text uses the same rounded marker painter as the editable text.
class NexaRichText extends StatelessWidget {
  final TextSpan text;
  final TextStyle style;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow overflow;
  const NexaRichText({
    super.key,
    required this.text,
    required this.style,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });
  @override
  Widget build(BuildContext context) => q.RichTextProxy(
    textStyle: style,
    textAlign: textAlign,
    textDirection: Directionality.of(context),
    locale: Localizations.maybeLocaleOf(context) ?? const Locale('en'),
    strutStyle: StrutStyle.fromTextStyle(style),
    textScaler: MediaQuery.textScalerOf(context),
    child: RichText(
      text: TextSpan(style: style, children: [text]),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    ),
  );
}
