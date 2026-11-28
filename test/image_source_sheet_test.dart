import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/images/application/image_importer.dart';
import 'package:scribefold/features/images/presentation/image_source_sheet.dart';

void main() {
  for (final source in ImageSource.values) {
    testWidgets(
      'source chooser opens ${source.name} and native cancel stays cancelled',
      (tester) async {
        ImageSource? chosen;
        var calls = 0;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(ImageImporter.channel, (call) async {
          expect(call.method, 'pickImage');
          expect(call.arguments, {'source': source.name});
          calls++;
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(ImageImporter.channel, null),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: notePaperTheme('violet', brightness: Brightness.dark),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    chosen = await chooseImageSource(context);
                    if (chosen != null) {
                      await const ImageImporter().pick(source: chosen!);
                    }
                  },
                  child: const Text('Add image'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Add image'));
        await tester.pumpAndSettle();
        expect(calls, 0);
        await tester.tap(find.byKey(ValueKey('image-source-${source.name}')));
        await tester.pumpAndSettle();
        expect(chosen, source);
        expect(calls, 1);
        expect(
          find.byKey(ValueKey('image-source-${source.name}')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('source chooser close never launches a native picker', (
    tester,
  ) async {
    var calls = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ImageImporter.channel, (_) async {
      calls++;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(ImageImporter.channel, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final source = await chooseImageSource(context);
                if (source != null) {
                  await const ImageImporter().pick(source: source);
                }
              },
              child: const Text('Add image'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Add image'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(calls, 0);
  });
}
