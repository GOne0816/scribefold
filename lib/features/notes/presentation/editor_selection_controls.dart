import 'package:flutter/material.dart';

/// Quill draws handles in the route overlay, outside its editor tap region.
/// Keep those controls inside the editing interaction, including their native
/// 48 px touch targets, without changing their appearance or drag geometry.
class EditorSelectionControls extends MaterialTextSelectionControls {
  final _handles = {
    for (final type in TextSelectionHandleType.values) type: GlobalKey(),
  };

  @override
  Widget buildHandle(
    BuildContext context,
    TextSelectionHandleType type,
    double textHeight, [
    VoidCallback? onTap,
  ]) => TextFieldTapRegion(
    key: _handles[type],
    child: super.buildHandle(context, type, textHeight, onTap),
  );

  /// Quill puts the extra touch padding *outside* buildHandle. Protect that
  /// padding too; tapping the edge of a handle must not dismiss its selection.
  bool containsHandle(Offset point) {
    for (final key in _handles.values) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final paddingX = ((kMinInteractiveDimension - box.size.width) / 2).clamp(
        0.0,
        double.infinity,
      );
      final paddingY = ((kMinInteractiveDimension - box.size.height) / 2).clamp(
        0.0,
        double.infinity,
      );
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Rect.fromLTRB(
          -paddingX,
          -paddingY,
          box.size.width + paddingX,
          box.size.height + paddingY,
        ),
      );
      if (bounds.contains(point)) return true;
    }
    return false;
  }
}
