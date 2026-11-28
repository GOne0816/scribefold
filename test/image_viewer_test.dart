import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/images/application/image_actions.dart';
import 'package:scribefold/features/images/application/image_importer.dart';
import 'package:scribefold/features/images/application/image_loader.dart';
import 'package:scribefold/features/images/domain/note_image.dart';
import 'package:scribefold/features/images/presentation/image_block.dart';
import 'package:scribefold/features/images/presentation/image_viewer.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';

import 'ui_test.dart' show MemoryLocalStore;

class _Actions extends ImageActions {
  int shares = 0, saves = 0;
  Completer<bool>? pending;
  bool result = false, fail = false;
  @override
  Future<bool> save(
    File file,
    NoteImage image,
    bool Function() available,
  ) async {
    saves++;
    if (fail) throw StateError('Storage unavailable');
    return pending == null ? result : pending!.future;
  }

  @override
  Future<void> share(
    File file,
    NoteImage image,
    Rect origin,
    bool Function() available,
  ) async {
    expect(origin.width, greaterThan(0));
    expect(available(), true);
    shares++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late File file;
  late NoteImage image;
  late Note note;
  late ProviderContainer container;
  late _Actions actions;
  late ImageRequest request;
  bool missing = false;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nexa-viewer');
    file = await File('test/fixtures/image-block.jpg')
        .copy('${directory.path}/photo.jpg');
    final bytes = await file.readAsBytes();
    image = NoteImage(
      id: sha256.convert(bytes).toString(),
      width: 600,
      height: 340,
      byteLength: bytes.length,
    );
    note = Note(
      title: 'Photo',
      blocks: [NoteBlock(kind: BlockKind.image, image: image)],
    );
    request = (owner: 'guest', noteId: note.id, image: image);
    actions = _Actions();
    missing = false;
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        imageActionsProvider.overrideWithValue(actions),
        noteImageFileProvider(request)
            .overrideWith((ref) async => missing ? null : file),
      ],
    );
    await container.read(notesProvider.notifier).load();
    await container.read(notesProvider.notifier).put(note);
    note = container.read(notesProvider).single;
  });
  tearDown(() async {
    container.dispose();
    await directory.delete(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ImageImporter.channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/share'),
          null,
        );
  });
  Future<void> launch(WidgetTester tester, {bool reducedMotion = false}) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showNoteImageViewer(context, note.id, image),
                child: const Text('Open image'),
              ),
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
        ),
      ),
    );
    final context = tester.element(find.text('Open image'));
    await tester.runAsync(() => precacheImage(FileImage(file), context));
    await tester.tap(find.text('Open image'));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
  }

  IconButton button(WidgetTester tester, String tooltip) => tester.widget(
    find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == tooltip,
    ),
  );
  InteractiveViewer zoom(WidgetTester tester) =>
      tester.widget(find.byType(InteractiveViewer));
  double scale(WidgetTester tester) =>
      zoom(tester).transformationController!.value.getMaxScaleOnAxis();

  testWidgets(
    'photo viewer supports double tap, zoom bounds, pinch, reset and rotation',
    (tester) async {
      await launch(tester);
      expect(scale(tester), 1);
      final target = find.byKey(const ValueKey('image-zoom-view'));
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(scale(tester), closeTo(2.5, .01));
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byTooltip('Zoom in'));
        await tester.pumpAndSettle();
      }
      expect(scale(tester), 5);
      expect(button(tester, 'Zoom in').onPressed, null);
      await tester.tap(find.text('500%'));
      await tester.pumpAndSettle();
      expect(scale(tester), 1);
      final center = tester.getCenter(target);
      final left = await tester.startGesture(
        center - const Offset(35, 0),
        pointer: 1,
      );
      final right = await tester.startGesture(
        center + const Offset(35, 0),
        pointer: 2,
      );
      await tester.pump();
      await left.moveBy(const Offset(-15, 0));
      await right.moveBy(const Offset(15, 0));
      await tester.pump();
      await left.moveBy(const Offset(-45, 0));
      await right.moveBy(const Offset(45, 0));
      await tester.pump();
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(scale(tester), greaterThan(1));
      expect(scale(tester), lessThanOrEqualTo(5));
      tester.view.physicalSize = const Size(920, 420);
      await tester.pumpAndSettle();
      expect(scale(tester), 1);
      await tester.tap(find.byTooltip('Close image'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
      expect(container.read(notesProvider).single.toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'exports handle cancel, single flight, error expiry and successful save',
    (tester) async {
      await launch(tester, reducedMotion: true);
      await tester.tap(find.byTooltip('Share image'));
      await tester.pumpAndSettle();
      expect(actions.shares, 1);
      await tester.tap(find.byTooltip('Save a copy'));
      await tester.pumpAndSettle();
      expect(
        find.text('Image saved'),
        findsNothing,
      ); // A canceled picker is quiet.
      actions.fail = true;
      await tester.tap(find.byTooltip('Save a copy'));
      await tester.pumpAndSettle();
      expect(find.text('Could not save image. Try again.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(const ValueKey('image-viewer-feedback')), findsNothing);
      actions.fail = false;
      actions.pending = Completer<bool>();
      await tester.tap(find.byTooltip('Save a copy'));
      await tester.pump();
      expect(button(tester, 'Save a copy').onPressed, null);
      expect(button(tester, 'Share image').onPressed, null);
      expect(actions.saves, 3);
      actions.pending!.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Image saved'), findsOneWidget);
      await tester.tap(find.byTooltip('Close image'));
      await tester.pumpAndSettle();
      await tester.pump(
        const Duration(seconds: 4),
      ); // No stale feedback/timers.
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'missing image can retry and parent purge closes private viewer',
    (tester) async {
      missing = true;
      await launch(tester);
      expect(find.text('Image unavailable'), findsOneWidget);
      expect(button(tester, 'Share image').onPressed, null);
      missing = false;
      await tester.tap(find.text('Retry image'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(button(tester, 'Share image').onPressed, isNotNull);
      await tester.runAsync(
        () => container
            .read(notesProvider.notifier)
            .put(note.copyWith(isPurged: true)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
      expect(find.text('Open image'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('image spacing preserves deliberate gaps only between blocks', (
    tester,
  ) async {
    final block = note.blocks.single.copyWith(gapAfter: 48);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: Column(
                children: [
                  ImageBlock(noteId: note.id, block: block),
                  ImageBlock(
                    noteId: note.id,
                    block: NoteBlock(
                      id: 'last',
                      kind: BlockKind.image,
                      image: image,
                      gapAfter: 48,
                    ),
                    isLast: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = tester.widget<Padding>(
      find.byKey(ValueKey('block-surface-${block.id}')),
    );
    final last = tester.widget<Padding>(
      find.byKey(const ValueKey('block-surface-last')),
    );
    expect(first.padding, const EdgeInsets.only(top: 4, bottom: 54));
    expect(last.padding, const EdgeInsets.only(top: 4, bottom: 6));
    expect(find.byTooltip('Add text below image'), findsNothing);
  });

  testWidgets(
    'account change closes viewer and reduced motion zoom is immediate',
    (tester) async {
      await launch(tester, reducedMotion: true);
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
      expect(scale(tester), 1.5);
      await tester.runAsync(
        () => container.read(notesProvider.notifier).load('another-account'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
      expect(find.text('Open image'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('verified export passes only managed JPEG and suppresses stale account actions', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(ImageImporter.channel, (call) async {
      calls.add(call);
      return true;
    });
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async {
        calls.add(call);
        return 'success';
      },
    );
    const exporter = ImageActions();
    expect(await exporter.save(file, image, () => false), false);
    await exporter.share(
      file,
      image,
      const Rect.fromLTWH(1, 2, 30, 40),
      () => false,
    );
    expect(calls, isEmpty);
    expect(await exporter.save(file, image, () => true), true);
    expect(calls.single.method, 'saveImage');
    expect(calls.single.arguments, {
      'source': file.path,
      'name': 'Nexa-Image-${image.id.substring(0, 12)}.jpg',
    });
    calls.clear();
    await exporter.share(
      file,
      image,
      const Rect.fromLTWH(1, 2, 30, 40),
      () => true,
    );
    expect(calls.single.method, 'share');
    expect(calls.single.arguments['paths'], [file.path]);
    expect(calls.single.arguments['mimeTypes'], ['image/jpeg']);
    calls.clear();
    await file.writeAsBytes([0, 1, 2]);
    await expectLater(
      exporter.save(file, image, () => true),
      throwsFormatException,
    );
    await expectLater(
      exporter.share(file, image, Rect.zero, () => true),
      throwsFormatException,
    );
    expect(calls, isEmpty);
  });
}
