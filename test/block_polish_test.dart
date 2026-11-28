import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/credential_fields.dart';
import 'package:scribefold/features/notes/presentation/block_copy_button.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  final platformCopies = <String>[];
  final sensitiveCopies = <String>[];
  var failSensitive = false;
  setUpAll(() async {
    for (final family in ['SpaceGrotesk', 'JetBrainsMono']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    final font = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    platformCopies.clear();
    sensitiveCopies.clear();
    failSensitive = false;
    SharedPreferences.setMockInitialValues({'welcomed': true});
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            platformCopies.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NoteClipboard.channel, (call) async {
          expect(call.method, 'copySensitive');
          if (failSensitive) throw PlatformException(code: 'clipboard');
          sensitiveCopies.add((call.arguments as Map)['text'] as String);
          return null;
        });
  });
  tearDown(() {
    container.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NoteClipboard.channel, null);
  });

  Future<void> open(
    WidgetTester tester,
    Note note, {
    double width = 420,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await container.read(notesProvider.notifier).put(note);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('block-polish-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Finder editorFor(NoteBlock block) => find.descendant(
    of: find.byKey(ValueKey(block.id)),
    matching: find.byType(q.QuillEditor),
  );
  Note fixture() => Note(
    title: 'Details, clearly.',
    blocks: [
      NoteBlock.text(
        "const greeting = 'Hello';\n\n  print(greeting);",
        kind: BlockKind.code,
      ),
      NoteBlock.text(
        'A clear thought,\nwith room to breathe.',
        kind: BlockKind.quote,
      ),
      NoteBlock.text(
        'Email: demo@example.test\nPassword:  sample: =  ',
        kind: BlockKind.callout,
      ),
    ],
  );

  test('credential labels preserve values and refuse ambiguous pairs', () {
    final fields = CredentialFields.parse(
      'Mail: demo@example.test\nPassword:  sample: =  ',
    )!;
    expect(fields.account, 'demo@example.test');
    expect(fields.password, ' sample: =  ');
    expect(fields.isEmail, true);
    expect(
      CredentialFields.parse('Username: someone\nPwd: value')!.isEmail,
      false,
    );
    expect(
      CredentialFields.parse('Email: one\nEmail: two\nPassword: value'),
      isNull,
    );
    expect(
      CredentialFields.parse('Email: one\nPassword: value\nPass: other'),
      isNull,
    );
    expect(
      CredentialFields.parse('A sentence about email and password.'),
      isNull,
    );
    expect(CredentialFields.parse('Email: one\nPassword:'), isNull);
  });
  test('copying code drops only the required terminal newline', () {
    const text = '  print("hello");  \n\n';
    expect(NoteBlock.text(text, kind: BlockKind.code).copyText, text);
    expect(NoteBlock().copyText, isEmpty);
  });

  testWidgetsAtFixedTime(
    'copy code preserves whitespace and the selected text range',
    (tester) async {
      final note = fixture();
      await open(tester, note);
      final editor = tester.widget<q.QuillEditor>(editorFor(note.blocks.first));
      editor.focusNode.requestFocus();
      editor.controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 6),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy code'));
      await tester.pumpAndSettle();
      expect(platformCopies, [note.blocks.first.copyText]);
      expect(sensitiveCopies, isEmpty);
      expect(
        editor.controller.selection,
        const TextSelection(baseOffset: 1, extentOffset: 6),
      );
      expect(editor.focusNode.hasFocus, true);
      expect(find.byTooltip('Copy code: copied'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(milliseconds: 2100));
      expect(find.byTooltip('Copy code'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'Callout has only whole-block copy, without login shortcuts',
    (tester) async {
      final note = fixture();
      await open(tester, note);
      final editor = tester.widget<q.QuillEditor>(editorFor(note.blocks.last));
      editor.focusNode.requestFocus();
      editor.controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 6),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy email'), findsNothing);
      expect(find.byTooltip('Copy password'), findsNothing);
      await tester.tap(find.byTooltip('Copy callout'));
      await tester.pumpAndSettle();
      expect(sensitiveCopies, [note.blocks.last.copyText]);
      expect(platformCopies, isEmpty);
      expect(editor.focusNode.hasFocus, true);
      expect(editor.controller.selection.isCollapsed, false);
      expect(container.read(notesProvider).single.toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'failed Callout copy retries and clears inline feedback',
    (tester) async {
      final note = fixture();
      await open(tester, note);
      failSensitive = true;
      await tester.tap(find.byTooltip('Copy callout'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy failed. Retry'), findsOneWidget);
      expect(platformCopies, isEmpty);
      failSensitive = false;
      await tester.tap(find.byTooltip('Copy failed. Retry'));
      await tester.pumpAndSettle();
      expect(sensitiveCopies, [note.blocks.last.copyText]);
      await tester.pump(const Duration(milliseconds: 2100));
      expect(find.byTooltip('Copy callout'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime('list layout visual review ${mode.name}', (
      tester,
    ) async {
      final note = Note(
        title: 'Lists, aligned.',
        blocks: [
          NoteBlock.text('Start with one clear task', kind: BlockKind.numbered),
          NoteBlock.text(
            'Add a useful detail under the parent item',
            kind: BlockKind.bullet,
            depth: 1,
          ),
          NoteBlock.text('This text follows the same column.', depth: 2),
          NoteBlock.text('Then take the next step', kind: BlockKind.numbered),
          NoteBlock.text('A continuation under its parent.', depth: 1),
          for (var i = 3; i <= 12; i++)
            NoteBlock.text('Step $i', kind: BlockKind.numbered),
        ],
      );
      await open(tester, note);
      await container.read(themeModeProvider.notifier).set(mode);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('block-polish-capture')),
        matchesGoldenFile('goldens/list-polish-${mode.name}.png'),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgetsAtFixedTime(
      'structured surfaces and credential actions ${mode.name}',
      (tester) async {
        await open(tester, fixture());
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('block-polish-capture')),
          matchesGoldenFile('goldens/block-polish-${mode.name}.png'),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgetsAtFixedTime(
    'nested list columns line up and double-digit markers stay on one line',
    (tester) async {
      final first = NoteBlock.text('First item', kind: BlockKind.numbered);
      final bullet = NoteBlock.text(
        'A wrapped sub-item with a little more detail',
        kind: BlockKind.bullet,
        depth: 1,
      );
      final paragraph = NoteBlock.text(
        'Continuation under the bullet',
        depth: 2,
      );
      final continuation = NoteBlock.text(
        'Continuation under the number',
        depth: 1,
      );
      final others = List.generate(
        11,
        (i) => NoteBlock.text('Item ${i + 2}', kind: BlockKind.numbered),
      );
      final blocks = [first, bullet, paragraph, continuation, ...others];
      await open(
        tester,
        Note(title: 'Nested lists', blocks: blocks),
        width: 320,
        scale: 1.5,
      );
      final firstText = tester.getTopLeft(editorFor(first)).dx;
      final bulletText = tester.getTopLeft(editorFor(bullet)).dx;
      expect(
        tester
            .getTopLeft(find.byKey(ValueKey('block-surface-${bullet.id}')))
            .dx,
        closeTo(firstText, .5),
      );
      expect(
        tester.getTopLeft(editorFor(paragraph)).dx,
        closeTo(bulletText, .5),
      );
      expect(
        tester.getTopLeft(editorFor(continuation)).dx,
        closeTo(firstText, .5),
      );
      for (final block in [first, ...others]) {
        await tester.ensureVisible(editorFor(block));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(editorFor(block)).dx, closeTo(firstText, .5));
        expect(
          tester.getTopLeft(find.byKey(ValueKey('number-${block.id}'))).dy,
          closeTo(tester.getTopLeft(editorFor(block)).dy, .5),
        );
        expect(
          tester.getRect(editorFor(block)).right,
          lessThanOrEqualTo(296.5),
        );
      }
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('number-${others.last.id}')))
            .data,
        '12.',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'deep lists and copy actions fit narrow screens with large text',
    (tester) async {
      final note = fixture();
      final deep = List.generate(
        7,
        (depth) => NoteBlock.text(
          'Nested item',
          kind: BlockKind.numbered,
          depth: depth,
        ),
      );
      final continued = NoteBlock.text('Readable continuation', depth: 6);
      await open(
        tester,
        note.copyWith(blocks: [...note.blocks, ...deep, continued]),
        width: 320,
        scale: 1.5,
      );
      for (final label in ['Copy code', 'Copy quote', 'Copy callout']) {
        final finder = find.byTooltip(label);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        expect(tester.getRect(finder).right, lessThanOrEqualTo(296.5));
        expect(tester.takeException(), isNull);
      }
      await tester.ensureVisible(editorFor(continued));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(editorFor(continued)).width,
        greaterThanOrEqualTo(90),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a completed older copy cannot claim a newly edited value was copied',
    (tester) async {
      final pending = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            NoteClipboard.channel,
            (_) => pending.future,
          );
      Future<void> show(String value) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BlockCopyButton(
              label: 'Copy password',
              value: value,
              sensitive: true,
            ),
          ),
        ),
      );
      await show('first sample');
      await tester.tap(find.text('Copy password'));
      await tester.pump();
      await show('changed sample');
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('Copied'), findsNothing);
      expect(find.text('Copy password'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
