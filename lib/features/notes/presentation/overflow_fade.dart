import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A card's opaque gradient, shared with its preview. Painting the matching
/// surface over the last 48 px gives the same blend without an offscreen texture
/// for every card. This scope moves with the card, so the gradient stays aligned.
class PreviewSurface extends SingleChildRenderObjectWidget {
  final Gradient gradient;
  final double borderWidth;
  const PreviewSurface({
    super.key,
    required this.gradient,
    this.borderWidth = 0,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPreviewSurface(gradient, borderWidth);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    final surface = renderObject as _RenderPreviewSurface;
    if (surface.gradient == gradient && surface.borderWidth == borderWidth) {
      return;
    }
    surface
      ..gradient = gradient
      ..borderWidth = borderWidth;
    // The surface's descendant needs a fresh overlay when its accent changes.
    void repaint(RenderObject object) {
      if (object is _RenderOverflowFade) object.markNeedsPaint();
      object.visitChildren(repaint);
    }

    surface.visitChildren(repaint);
  }
}

class _RenderPreviewSurface extends RenderProxyBox {
  Gradient gradient;
  double borderWidth;
  _RenderPreviewSurface(this.gradient, this.borderWidth);

  /// Follow the decoration's current animated value and its exact border bounds.
  (RenderBox, Gradient, double) get paintedSurface {
    RenderObject? object = parent;
    while (object != null) {
      if (object is RenderDecoratedBox && object.decoration is BoxDecoration) {
        final painted = (object.decoration as BoxDecoration).gradient;
        if (painted != null) return (object, painted, 0);
      }
      object = object.parent;
    }
    return (this, gradient, borderWidth);
  }
}

/// A preview viewport that only softens content actually cut off at its bottom.
/// Layout measures the real child, including rich text, lists and text scaling.
class OverflowFade extends SingleChildRenderObjectWidget {
  const OverflowFade({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOverflowFade();
}

class _RenderOverflowFade extends RenderProxyBox {
  bool _overflows = false;
  _RenderPreviewSurface? _surface;
  ui.Vertices? _blend;
  Size? _blendSize;

  static const _alpha = [0, 11, 40, 81, 127, 174, 215, 244, 255];

  @override
  bool get alwaysNeedsCompositing => _overflows && _surface == null;

  void _paintPreview(PaintingContext context, Offset offset) {
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      (context, offset) => context.paintChild(child!, offset),
    );
  }

  static Shader _shader(Rect bounds) {
    // A broad 48 px blend, with a smooth start and finish instead of a sudden
    // opacity drop. Tiny viewports still keep their top 40% fully readable.
    final extent = (bounds.height * .6).clamp(0.0, 48.0);
    return const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      // Sample a smoothstep curve so text blends into the card's own gradient.
      colors: [
        Colors.white,
        Color(0xF4FFFFFF),
        Color(0xD7FFFFFF),
        Color(0xAEFFFFFF),
        Color(0x80FFFFFF),
        Color(0x51FFFFFF),
        Color(0x28FFFFFF),
        Color(0x0BFFFFFF),
        Colors.transparent,
      ],
      stops: [0, .125, .25, .375, .5, .625, .75, .875, 1],
    ).createShader(
      Rect.fromLTRB(0, bounds.bottom - extent, bounds.right, bounds.bottom),
    );
  }

  @override
  void performLayout() {
    final compositing = alwaysNeedsCompositing;
    RenderObject? ancestor = parent;
    while (ancestor != null && ancestor is! _RenderPreviewSurface) {
      ancestor = ancestor.parent;
    }
    _surface = ancestor is _RenderPreviewSurface ? ancestor : null;
    if (child == null) {
      size = constraints.smallest;
      _overflows = false;
      if (compositing != alwaysNeedsCompositing) {
        markNeedsCompositingBitsUpdate();
      }
      return;
    }
    child!.layout(
      constraints.copyWith(minHeight: 0, maxHeight: double.infinity),
      parentUsesSize: true,
    );
    size = constraints.constrain(child!.size);
    _overflows = child!.size.height > size.height + .5;
    if (compositing != alwaysNeedsCompositing) markNeedsCompositingBitsUpdate();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    if (!_overflows) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }

    final surface = _surface;
    if (surface == null) {
      // General previews without an opaque card background retain alpha masking.
      final mask = (layer ??= ShaderMaskLayer()) as ShaderMaskLayer;
      mask
        ..shader = _shader(Offset.zero & size)
        ..maskRect = offset & size
        ..blendMode = BlendMode.dstIn;
      context.pushLayer(mask, _paintPreview, offset);
      return;
    }

    layer = null;
    _paintPreview(context, offset);
    if (_blendSize != size) {
      _blend?.dispose();
      _blendSize = size;
      final extent = (size.height * .6).clamp(0.0, 48.0);
      _blend = ui.Vertices(
        ui.VertexMode.triangleStrip,
        [
          for (var i = 0; i < _alpha.length; i++) ...[
            Offset(0, size.height - extent + extent * i / 8),
            Offset(size.width, size.height - extent + extent * i / 8),
          ],
        ],
        colors: [
          for (final alpha in _alpha) ...[
            Color.fromARGB(alpha, 255, 255, 255),
            Color.fromARGB(alpha, 255, 255, 255),
          ],
        ],
      );
    }
    final (background, gradient, border) = surface.paintedSurface;
    final local = MatrixUtils.transformPoint(
      getTransformTo(background),
      Offset.zero,
    );
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.drawVertices(
      _blend!,
      BlendMode.modulate,
      Paint()
        ..shader = gradient.createShader(
          (-local & background.size).inflate(border),
        ),
    );
    canvas.restore();
  }

  @override
  void dispose() {
    _blend?.dispose();
    super.dispose();
  }
}
