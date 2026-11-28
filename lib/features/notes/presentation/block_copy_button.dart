import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class NoteClipboard {
  static const channel = MethodChannel('com.scribefold.notes/clipboard');
  static Future<void> copy(String value, {bool sensitive = false}) async {
    if (sensitive &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      // Android can suppress the preview of credentials in its clipboard UI.
      // Do not silently fall back to an unmarked copy if native copying fails.
      await channel.invokeMethod<void>('copySensitive', {'text': value});
    } else {
      await Clipboard.setData(ClipboardData(text: value));
    }
  }
}

/// Feedback stays inside the button, never above the typing tools or in a toast
/// containing the copied value. A tap also preserves the editor's selection.
class BlockCopyButton extends StatefulWidget {
  final String label, value;
  final bool sensitive, compact;
  final IconData icon;
  final double controlSize;
  const BlockCopyButton({
    super.key,
    required this.label,
    required this.value,
    this.sensitive = false,
    this.compact = false,
    this.icon = Icons.content_copy_rounded,
    this.controlSize = 44,
  });
  @override
  State<BlockCopyButton> createState() => _BlockCopyButtonState();
}

class _BlockCopyButtonState extends State<BlockCopyButton> {
  Timer? timer;
  bool busy = false, copied = false, failed = false;
  int revision = 0;
  @override
  void didUpdateWidget(covariant BlockCopyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      revision++;
      timer?.cancel();
      busy = copied = failed = false;
    }
  }

  Future<void> copy() async {
    final request = ++revision;
    timer?.cancel();
    setState(() {
      busy = true;
      copied = failed = false;
    });
    try {
      await NoteClipboard.copy(widget.value, sensitive: widget.sensitive);
      if (!mounted || request != revision) return;
      setState(() {
        busy = false;
        copied = true;
      });
    } catch (_) {
      if (!mounted || request != revision) return;
      setState(() {
        busy = false;
        failed = true;
      });
    }
    timer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          copied = failed = false;
        });
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      copied
          ? Icons.check_rounded
          : failed
          ? Icons.refresh_rounded
          : widget.icon,
      size: 18,
    );
    final label = copied
        ? 'Copied'
        : failed
        ? 'Copy failed. Retry'
        : widget.label;
    return TextFieldTapRegion(
      child: widget.compact
          ? IconButton(
              tooltip: copied ? '${widget.label}: copied' : label,
              onPressed: busy || widget.value.isEmpty ? null : copy,
              constraints: BoxConstraints.tightFor(
                width: widget.controlSize,
                height: widget.controlSize,
              ),
              style: IconButton.styleFrom(
                minimumSize: Size.square(widget.controlSize),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              padding: EdgeInsets.zero,
              icon: icon,
            )
          : OutlinedButton.icon(
              onPressed: busy || widget.value.isEmpty ? null : copy,
              icon: icon,
              label: Text(label),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
    );
  }
}
