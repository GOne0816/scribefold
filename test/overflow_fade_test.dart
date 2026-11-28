import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/presentation/overflow_fade.dart';

void main() {
  Future<List<int>> capture(
    WidgetTester tester, {
    required double contentHeight,
    double viewportHeight = 100,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: const ValueKey('preview'),
            child: SizedBox(
              width: 100,
              height: viewportHeight,
              child: ColoredBox(
                color: Colors.black,
                child: ClipRect(
                  child: OverflowFade(
                    child: SizedBox(
                      height: contentHeight,
                      child: const ColoredBox(color: Color(0xFFFF0000)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return (await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('preview')),
          )
          .toImage(pixelRatio: 1);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final red = List.generate(
        image.height,
        (y) => data!.getUint8((y * image.width + 50) * 4),
      );
      image.dispose();
      return red;
    }))!;
  }

  testWidgets('overflow blends smoothly across the final forty-eight pixels', (
    tester,
  ) async {
    final red = await capture(tester, contentHeight: 200);
    expect(red.take(52), everyElement(255));
    expect(red[64], inExclusiveRange(200, 230));
    expect(red[76], inExclusiveRange(100, 150));
    expect(red[88], lessThan(50));
    expect(red[99], lessThan(5));
    for (var y = 53; y < red.length; y++) {
      expect(red[y], lessThanOrEqualTo(red[y - 1]));
    }
  });

  testWidgets('fitting content stays fully opaque after overflow disappears', (
    tester,
  ) async {
    await capture(tester, contentHeight: 200);
    final fitting = await capture(tester, contentHeight: 100);
    expect(fitting, everyElement(255));
    final short = await capture(tester, contentHeight: 98);
    expect(short.take(98), everyElement(255));
    expect(short.skip(98), everyElement(0));
  });

  testWidgets('tiny previews keep a clear beginning above the blend', (
    tester,
  ) async {
    final red = await capture(tester, contentHeight: 100, viewportHeight: 20);
    expect(red.take(8), everyElement(255));
    expect(red.last, lessThan(20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('card surface blends match masking without offscreen layers', (
    tester,
  ) async {
    const gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xff153a45), Color(0xff25203c)],
    );
    Future<List<int>> pixels(bool surface, {double height = 220}) async {
      final body = Padding(
        padding: const EdgeInsets.fromLTRB(17, 41, 17, 25),
        child: SizedBox(
          height: 100,
          child: OverflowFade(
            child: SizedBox(
              height: height,
              child: const ColoredBox(color: Color(0xffdd8a45)),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: const ValueKey('surface'),
              child: SizedBox(
                width: 200,
                child: DecoratedBox(
                  decoration: const BoxDecoration(gradient: gradient),
                  child: surface
                      ? PreviewSurface(gradient: gradient, child: body)
                      : body,
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.layers.whereType<ShaderMaskLayer>().length,
        surface || height <= 100 ? 0 : 1,
      );
      return (await tester.runAsync(() async {
        final image = await tester
            .renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('surface')),
            )
            .toImage(pixelRatio: 1);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final result = bytes!.buffer.asUint8List().toList();
        image.dispose();
        return result;
      }))!;
    }

    final masked = await pixels(false);
    final direct = await pixels(true);
    // Vertex alpha and shader interpolation differ by at most rounding.
    for (var i = 0; i < masked.length; i++) {
      expect((masked[i] - direct[i]).abs(), lessThanOrEqualTo(2));
    }
    // Re-layout must discard masking when formerly overflowing text now fits.
    final fitting = await pixels(true, height: 80);
    expect(fitting, await pixels(false, height: 80));
    expect(tester.takeException(), isNull);
  });
}
