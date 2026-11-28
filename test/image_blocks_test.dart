import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/images/application/image_importer.dart';
import 'package:scribefold/features/images/data/image_files.dart';
import 'package:scribefold/features/images/domain/note_image.dart';
import 'package:scribefold/features/images/presentation/note_image_view.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

// Keep native/file boundary completion synchronous in widget tests. The real
// atomic file implementation is covered by the filesystem tests above.
class _WidgetImageFiles extends ImageFiles {
  _WidgetImageFiles(super.directory);
  @override
  Future<File?> existing(String owner, NoteImage image) async {
    final value = file(owner, image);
    return value.existsSync() ? value : null;
  }

  @override
  Future<File> write(String owner, NoteImage image, Uint8List bytes) async {
    final value = file(owner, image);
    value.parent.createSync(recursive: true);
    value.writeAsBytesSync(bytes);
    return value;
  }
}

class _MediaStore extends MemoryLocalStore {
  final ImageFiles _images;
  @override
  ImageFiles get images => _images;
  _MediaStore(Directory directory) : _images = _WidgetImageFiles(directory);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List bytes;
  late NoteImage image;
  late Directory directory;
  setUpAll(() async {
    bytes = await File('test/fixtures/image-block.jpg').readAsBytes();
    image = NoteImage(
      id: sha256.convert(bytes).toString(),
      width: 600,
      height: 340,
      byteLength: bytes.length,
    );
    for (final family in ['SpaceGrotesk', 'JetBrainsMono']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    final doc = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      doc.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await doc.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nexa-images');
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ImageImporter.channel, null);
    await directory.delete(recursive: true);
  });
  test('image-only notes, private clipboard and history keep small portable references', () {
    final block = NoteBlock(
      kind: BlockKind.image,
      image: image,
      gapAfter: 24,
      depth: 1,
    );
    final note = Note(blocks: [block]);
    expect(note.isEmpty, false);
    expect(Note(blocks: [NoteBlock(kind: BlockKind.image)]).isEmpty, true);
    final restored = Note.fromJson(
      jsonDecode(jsonEncode(note.toJson())) as Map<String, dynamic>,
    );
    expect(restored.blocks.single.image, image);
    expect(jsonEncode(note.toJson()).length, lessThan(1000));
    expect(jsonEncode(note.toJson()), isNot(contains(base64Encode(bytes))));
    final revision = NoteRevision.capture(
      note,
      note.updatedAt + 1,
      RevisionReason.automatic,
    );
    expect(revision.applyTo(note).blocks.single.image, image);
    final copy = BlockCopy(
      'guest',
      jsonEncode([block.toJson()]),
    ).instantiate(0).single;
    expect(copy.id, isNot(block.id));
    expect(copy.image, image);
    expect(copy.depth, 0);
    expect(copy.gapAfter, 24);
    expect(noteMarkdown(note), contains('![Image](images/${image.id}.jpg)'));
    expect(
      block.copyWith(kind: BlockKind.paragraph).toJson().containsKey('image'),
      false,
    );
  });
  test('managed files persist privately, migrate guest assets, and reject damage/traversal', () async {
    final files = ImageFiles(directory);
    await files.write('guest', image, bytes);
    expect(await files.existing('another-user', image), null);
    final reopened = await ImageFiles(directory).existing('guest', image);
    expect(await reopened!.readAsBytes(), bytes);
    await files.copyWorkspace('guest', 'account');
    expect(
      await (await files.existing('account', image))!.readAsBytes(),
      bytes,
    );
    await expectLater(
      files.write('guest', image, Uint8List.fromList([...bytes]..[10] ^= 1)),
      throwsFormatException,
    );
    expect(
      () => NoteImage.fromJson({...image.toJson(), 'id': '../escape'}),
      throwsFormatException,
    );
    expect(
      () => NoteImage.fromJson({...image.toJson(), 'height': 0}),
      throwsFormatException,
    );
    expect(
      () => NoteImage.fromJson({...image.toJson(), 'byteLength': 614401}),
      throwsFormatException,
    );
  });
  test('picker supports cancel and validates native dimensions without persisting originals', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      ImageImporter.channel,
      (_) async => null,
    );
    expect(await const ImageImporter().pick(), null);
    messenger.setMockMethodCallHandler(ImageImporter.channel, (call) async {
      expect(call.method, 'pickImage');
      return {'bytes': bytes, 'width': 600, 'height': 340};
    });
    expect((await const ImageImporter().pick())!.image, image);
    messenger.setMockMethodCallHandler(
      ImageImporter.channel,
      (_) async => {'bytes': bytes, 'width': 999999, 'height': 1},
    );
    await expectLater(const ImageImporter().pick(), throwsFormatException);
  });

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'image insertion full-width ratio replace cancel undo copy and export ${light ? 'light' : 'dark'}',
      (tester) async {
        tester.view.physicalSize = const Size(420, 920);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({
          'welcomed': true,
          'theme_mode': light ? 'light' : 'dark',
        });
        final store = _MediaStore(directory);
        final container = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            preferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(notesProvider.notifier).load();
        if (light) {
          await container.read(themeModeProvider.notifier).set(ThemeMode.light);
        }
        final note = Note(
          title: 'Room for ideas',
          color: 'cyan',
          blocks: [NoteBlock()],
        );
        await container.read(notesProvider.notifier).put(note);
        var picks = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ImageImporter.channel, (call) async {
              if (call.method == 'pickImage') {
                picks++;
                expect(call.arguments, {
                  'source': picks == 1 ? 'gallery' : 'googlePhotos',
                });
                if (picks == 3) {
                  throw PlatformException(code: 'photos_unavailable');
                }
                return picks == 1
                    ? {'bytes': bytes, 'width': 600, 'height': 340}
                    : null;
              }
              return null;
            });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const RepaintBoundary(
              key: ValueKey('image-capture'),
              child: NexaApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final imageContext = tester.element(find.byType(NexaApp));
        await tester.runAsync(() async {
          final file = await store.images.write('guest', image, bytes);
          await precacheImage(
            ResizeImage(FileImage(file), width: 372),
            imageContext,
          );
          await precacheImage(
            ResizeImage(FileImage(file), width: 146),
            imageContext,
          );
          await precacheImage(FileImage(file), imageContext);
        });
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        await tapPill(tester, 'Image', settle: false);
        await tester.pumpAndSettle();
        expect(picks, 0); // No native picker before choosing a source.
        await expectLater(
          find.byKey(const ValueKey('image-capture')),
          matchesGoldenFile(
            'goldens/image-source-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.byKey(const ValueKey('image-source-gallery')));
        // Complete the private copy and codec I/O outside the fake frame clock.
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
        });
        await tester.pumpAndSettle();
        final saved = container.read(notesProvider).single;
        expect(saved.blocks.length, 1); // Reuse the empty paragraph.
        expect(saved.blocks.single.image, image);
        expect(
          await tester.runAsync(() => store.images.existing('guest', image)),
          isNotNull,
        );
        final view = find.byType(NoteImageView);
        expect(view, findsOneWidget);
        expect(
          tester
              .widget<RawImage>(
                find.descendant(of: view, matching: find.byType(RawImage)),
              )
              .image,
          isNotNull,
        );
        final rect = tester.getRect(view);
        expect(rect.width, 372);
        expect(rect.height, closeTo(372 * 340 / 600, .1));
        expect(find.byTooltip('Add text below image'), findsNothing);
        final surface = tester.getRect(
          find.byKey(ValueKey('block-surface-${saved.blocks.single.id}')),
        );
        expect(surface.height, closeTo(rect.height + 10, .1));
        final replace = find.byTooltip('Replace image');
        expect(tester.getSize(replace), const Size(48, 48));
        expect(
          tester
              .widget<Opacity>(
                find
                    .ancestor(of: replace, matching: find.byType(Opacity))
                    .first,
              )
              .opacity,
          .55,
        );
        expect(find.byTooltip('Text formatting').hitTestable(), findsOneWidget);
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 60));
        });
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('image-capture')),
          matchesGoldenFile(
            'goldens/image-editor-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.byTooltip('Replace image'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(picks, 1);
        expect(container.read(notesProvider).single.blocks.single.image, image);
        await tester.tap(find.byTooltip('Replace image'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('image-source-googlePhotos')),
        );
        await tester.pumpAndSettle();
        expect(container.read(notesProvider).single.blocks.single.image, image);
        expect(picks, 2);
        await tester.tap(find.byTooltip('Replace image'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('image-source-googlePhotos')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Google Photos is not available. Choose Gallery or Files instead.',
          ),
          findsOneWidget,
        );
        expect(container.read(notesProvider).single.blocks.single.image, image);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(container.read(notesProvider).single.blocks.single.image, null);
        await tester.tap(find.byTooltip('Redo'));
        await tester.pumpAndSettle();
        expect(container.read(notesProvider).single.blocks.single.image, image);
        final hold = await tester.startGesture(
          tester.getCenter(find.byType(NoteImageView)),
        );
        await tester.pump(const Duration(milliseconds: 700));
        await hold.up();
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close image'), findsNothing);
        await tester.tap(find.byType(NoteImageView));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close image'), findsOneWidget);
        await expectLater(
          find.byKey(const ValueKey('image-capture')),
          matchesGoldenFile(
            'goldens/image-viewer-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.byTooltip('Close image'));
        await tester.pumpAndSettle();
        await tapPill(tester, 'Copy block');
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });
        await tester.pumpAndSettle();
        expect(container.read(blockClipboardProvider), isNotNull);
        await tapPill(tester, 'Text');
        expect(
          container.read(notesProvider).single.blocks.last.kind,
          BlockKind.paragraph,
        );
        expect(find.byType(q.QuillEditor), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        });
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('image-capture')),
          matchesGoldenFile(
            'goldens/image-home-${light ? 'light' : 'dark'}.png',
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
