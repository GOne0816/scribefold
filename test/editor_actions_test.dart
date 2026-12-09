import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_link.dart';
import 'package:scribefold/features/notes/presentation/block_copy_button.dart';
import 'package:scribefold/features/notes/presentation/note_checkbox.dart';
import 'package:scribefold/features/notes/presentation/block_drag_feedback.dart';
import 'package:scribefold/features/notes/presentation/note_link_dialog.dart';
import 'package:scribefold/features/notes/presentation/inline_presentation.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  final copies = <String>[], sensitiveCopies = <String>[], opened = <String>[];
  var canOpen = true;
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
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
    copies.clear();
    sensitiveCopies.clear();
    opened.clear();
    canOpen = true;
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
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copies.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(NoteClipboard.channel, (call) async {
      sensitiveCopies.add((call.arguments as Map)['text'] as String);
      return null;
    });
    messenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return canOpen;
    });
  });
  tearDown(() {
    container.dispose();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final channel in [
      SystemChannels.platform,
      NoteClipboard.channel,
      launcher,
    ]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
  Future<void> open(
    WidgetTester tester,
    Note note, {
    double width = 420,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1040);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await container.read(notesProvider.notifier).put(note);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('actions-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Note saved() => container.read(notesProvider).single;
  q.QuillEditor editor(WidgetTester tester, [int index = 0]) => tester
      .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
      .elementAt(index);
  Future<void> select(
    WidgetTester tester,
    int start,
    int end, [
    int index = 0,
  ]) async {
    final e = editor(tester, index);
    e.focusNode.requestFocus();
    e.controller.updateSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      q.ChangeSource.local,
    );
    await tester.pumpAndSettle();
  }

  Finder linkField(String name) => find.byKey(ValueKey('link-$name'));

  test('link normalization accepts common destinations and rejects unusable schemes', () {
    expect(
      normalizeNoteLink(' example.com/docs?a=1#part '),
      'https://example.com/docs?a=1#part',
    );
    expect(
      normalizeNoteLink('hello@example.test'),
      'mailto:hello@example.test',
    );
    expect(
      normalizeNoteLink('mailto:hello@example.test?subject=Hi'),
      'mailto:hello@example.test?subject=Hi',
    );
    expect(normalizeNoteLink('http://localhost:8080'), 'http://localhost:8080');
    for (final invalid in [
      '',
      'https://',
      'http:///path',
      'javascript:alert(1)',
      'file:///tmp/a',
      'https://bad host.test',
      'mailto:',
      'https:example.com',
      'hello',
    ]) {
      expect(normalizeNoteLink(invalid), isNull, reason: invalid);
    }
  });

  testWidgetsAtFixedTime(
    'link selected words, edit from caret, copy/open and remove without text loss',
    (tester) async {
      await open(
        tester,
        Note(title: 'Links', blocks: [NoteBlock.text('Visit Nexa today')]),
      );
      await select(tester, 7, 11);
      await tapPill(tester, 'Link');
      expect(
        tester.widget<TextField>(linkField('label')).controller!.text,
        'Nexa',
      );
      await tester.enterText(linkField('destination'), 'example.com');
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.text, 'Visit Nexa today');
      expect(
        saved().blocks.single.delta.singleWhere((op) => op['insert'] == 'Nexa'),
        {
          'insert': 'Nexa',
          'attributes': {'link': 'https://example.com'},
        },
      );
      await select(tester, 9, 9);
      await tapPill(tester, 'Link');
      expect(find.text('Edit link'), findsOneWidget);
      expect(
        tester.widget<TextField>(linkField('label')).controller!.text,
        'Nexa',
      );
      await tester.tap(find.byTooltip('Copy link'));
      await tester.pumpAndSettle();
      expect(copies, ['https://example.com']);
      await tester.tap(find.byTooltip('Open link'));
      await tester.pumpAndSettle();
      expect(opened, ['https://example.com']);
      await tester.enterText(
        linkField('destination'),
        'https://nexa.example.test/notes',
      );
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();
      expect(
        saved().blocks.single.delta.toString(),
        contains('https://nexa.example.test/notes'),
      );
      await select(tester, 8, 8);
      await tapPill(tester, 'Link');
      await tester.tap(find.text('Remove link'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.text, 'Visit Nexa today');
      expect(
        saved().blocks.single.delta.toString(),
        isNot(contains('attributes')),
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(
        saved().blocks.single.delta.toString(),
        contains('https://nexa.example.test/notes'),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'insert link at caret is one undo step and later typing is unlinked',
    (tester) async {
      await open(
        tester,
        Note(title: 'Insert link', blocks: [NoteBlock.text('Before ')]),
      );
      await select(tester, 8, 8);
      await tapPill(tester, 'Link');
      await tester.enterText(linkField('label'), 'Docs');
      await tester.enterText(linkField('destination'), 'docs.example.test');
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.copyText, 'Before Docs');
      final c = editor(tester).controller;
      final at = c.selection.start;
      c.replaceText(at, 0, ' after', TextSelection.collapsed(offset: at + 6));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.delta.last['insert'], ' after\n');
      expect(saved().blocks.single.delta.last['attributes'], isNull);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.copyText, 'Before ');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'invalid links stay in form and Cancel restores selection without mutation',
    (tester) async {
      final note = Note(
        title: 'Validate',
        blocks: [NoteBlock.text('Selected words')],
      );
      await open(tester, note);
      await select(tester, 1, 9);
      await tapPill(tester, 'Link');
      await tester.enterText(linkField('destination'), 'https://');
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteLinkDialog), findsOneWidget);
      expect(
        find.text('Enter a website or email, e.g. example.com.'),
        findsOneWidget,
      );
      expect(saved().toJson(), note.toJson());
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        editor(tester).controller.selection,
        const TextSelection(baseOffset: 1, extentOffset: 9),
      );
      expect(saved().toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'failed link launch stays editable and does not mutate the note',
    (tester) async {
      final block = NoteBlock(
        delta: [
          {
            'insert': 'Docs',
            'attributes': {'link': 'https://example.test'},
          },
          {'insert': '\n'},
        ],
      );
      final note = Note(title: 'Open link', blocks: [block]);
      await open(tester, note);
      await select(tester, 2, 2);
      await tapPill(tester, 'Link');
      canOpen = false;
      await tester.tap(find.byTooltip('Open link'));
      await tester.pumpAndSettle();
      expect(find.text('No app could open this link.'), findsOneWidget);
      expect(saved().toJson(), note.toJson());
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'editing a link spans styled fragments while preserving their formatting',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Styled link',
          blocks: [
            NoteBlock(
              delta: [
                {
                  'insert': 'Read ',
                  'attributes': {
                    'bold': true,
                    'link': 'https://old.example.test',
                  },
                },
                {
                  'insert': 'docs',
                  'attributes': {'link': 'https://old.example.test'},
                },
                {'insert': '.\n'},
              ],
            ),
          ],
        ),
      );
      await select(tester, 2, 2);
      await tapPill(tester, 'Link');
      expect(
        tester.widget<TextField>(linkField('label')).controller!.text,
        'Read docs',
      );
      await tester.enterText(linkField('destination'), 'new.example.test');
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.delta, [
        {
          'insert': 'Read ',
          'attributes': {'bold': true, 'link': 'https://new.example.test'},
        },
        {
          'insert': 'docs',
          'attributes': {'link': 'https://new.example.test'},
        },
        {'insert': '.\n'},
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'an open link form cannot write into a switched account',
    (tester) async {
      await open(
        tester,
        Note(title: 'Account switch', blocks: [NoteBlock.text('Private text')]),
      );
      await select(tester, 1, 8);
      await tapPill(tester, 'Link');
      await tester.enterText(linkField('destination'), 'example.test');
      await container.read(notesProvider.notifier).load('other');
      await tester.pumpAndSettle();
      if (find.text('Save link').evaluate().isNotEmpty) {
        await tester.tap(find.text('Save link'));
        await tester.pumpAndSettle();
      }
      expect(container.read(notesProvider), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'quote and callout copying preserves exact text and selection',
    (tester) async {
      final note = Note(
        title: 'Copy blocks',
        blocks: [
          NoteBlock.text('A quote\nwith two lines.  ', kind: BlockKind.quote),
          NoteBlock.text('A useful\ncallout.  ', kind: BlockKind.callout),
          NoteBlock.text(
            'Email: example@test\nPassword: sample-only',
            kind: BlockKind.callout,
          ),
        ],
      );
      await open(tester, note);
      await select(tester, 1, 5);
      await tester.tap(find.byTooltip('Copy quote'));
      await tester.pumpAndSettle();
      expect(
        editor(tester).controller.selection,
        const TextSelection(baseOffset: 1, extentOffset: 5),
      );
      expect(editor(tester).focusNode.hasFocus, true);
      await tester.tap(
        find.byKey(ValueKey('copy-callout-${note.blocks[1].id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('copy-callout-${note.blocks[2].id}')),
      );
      await tester.pumpAndSettle();
      expect(copies, [note.blocks.first.copyText]);
      expect(sensitiveCopies, [
        note.blocks[1].copyText,
        note.blocks.last.copyText,
      ]);
      expect(saved().toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'checkbox toggles without editing text and Undo restores it',
    (tester) async {
      final note = Note(
        title: 'Checklist',
        blocks: [NoteBlock.text('A useful task', kind: BlockKind.checklist)],
      );
      await open(tester, note);
      await tester.tap(
        find.byKey(ValueKey('checkbox-${note.blocks.single.id}')),
      );
      await tester.pumpAndSettle();
      expect(saved().blocks.single.checked, true);
      expect(saved().blocks.single.text, 'A useful task');
      expect(
        tester
            .widget<NoteCheckbox>(
              find.byKey(ValueKey('checkbox-${note.blocks.single.id}')),
            )
            .checked,
        true,
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.checked, false);
      expect(saved().blocks.single.text, 'A useful task');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'trailing open icon works while reading and selecting without changing text offsets',
    (tester) async {
      final block = NoteBlock(
        delta: [
          {'insert': 'Visit '},
          {
            'insert': 'Nexa',
            'attributes': {'link': 'https://example.test'},
          },
          {'insert': ' today\n'},
        ],
      );
      final note = Note(title: 'Open directly', blocks: [block]);
      await open(tester, note);
      final icon = find.descendant(
        of: find.byKey(ValueKey(block.id)),
        matching: find.byType(InlineOpenLinkMarker),
      );
      await tester.tap(icon);
      await tester.pumpAndSettle();
      expect(opened, ['https://example.test']);
      expect(editor(tester).focusNode.hasFocus, false);
      await select(tester, 7, 11);
      final before = editor(tester).controller.document.toPlainText();
      await tester.tap(icon);
      await tester.pumpAndSettle();
      expect(
        editor(tester).controller.selection,
        const TextSelection(baseOffset: 7, extentOffset: 11),
      );
      expect(editor(tester).focusNode.hasFocus, true);
      expect(editor(tester).controller.document.toPlainText(), before);
      expect(
        editor(tester).config.editorKey!.currentState!.renderEditor
            .getWordBoundary(const TextPosition(offset: 9)),
        const TextRange(start: 7, end: 11),
      );
      expect(saved().toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'linked words open with one tap while reading and stay editable without a mode toggle',
    (tester) async {
      final block = NoteBlock(
        delta: [
          {'insert': 'Read '},
          {
            'insert': 'Docs',
            'attributes': {'link': 'https://docs.example.test'},
          },
          {'insert': ' and more\n'},
        ],
      );
      final note = Note(title: 'Automatic links', blocks: [block]);
      await open(tester, note);
      Offset character(int at) {
        final render = editor(tester)
            .config
            .editorKey!
            .currentState!
            .renderEditor;
        final a = render.getLocalRectForCaret(TextPosition(offset: at));
        final b = render.getLocalRectForCaret(TextPosition(offset: at + 1));
        return render.localToGlobal(Offset((a.left + b.left) / 2, a.center.dy));
      }

      await tester.tapAt(character(7));
      await tester.pumpAndSettle();
      expect(opened, ['https://docs.example.test']);
      expect(editor(tester).focusNode.hasFocus, false);
      expect(tester.testTextInput.isVisible, false);
      expect(saved().toJson(), note.toJson());
      // A normal text tap still starts editing immediately, with no Edit step.
      await tester.tapAt(character(13));
      await tester.pumpAndSettle();
      expect(editor(tester).focusNode.hasFocus, true);
      expect(tester.testTextInput.isVisible, true);
      await tester.tapAt(character(7));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(editor(tester).controller.selection.isCollapsed, true);
      final c = editor(tester).controller;
      c.updateSelection(
        const TextSelection(baseOffset: 6, extentOffset: 10),
        q.ChangeSource.local,
      );
      await tester.pump();
      await tapPill(tester, 'Bold');
      expect(c.selection, const TextSelection(baseOffset: 6, extentOffset: 10));
      expect(c.document.collectStyle(6, 4).attributes['bold']?.value, true);
      expect(opened, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'editing another block or title makes a linked text tap edit instead of navigate',
    (tester) async {
      final linked = NoteBlock(
        delta: [
          {
            'insert': 'Linked words',
            'attributes': {'link': 'https://example.test'},
          },
          {'insert': '\n'},
        ],
      );
      await open(
        tester,
        Note(
          title: 'No editing interruption',
          blocks: [NoteBlock.text('Writing here'), linked],
        ),
      );
      q.QuillEditor linkedEditor() =>
          tester.widgetList<q.QuillEditor>(find.byType(q.QuillEditor)).last;
      Offset linkPosition() {
        final render =
            linkedEditor().config.editorKey!.currentState!.renderEditor;
        return render.localToGlobal(
          render.getLocalRectForCaret(const TextPosition(offset: 4)).center,
        );
      }

      editor(tester).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tester.tapAt(linkPosition());
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(linkedEditor().focusNode.hasFocus, true);
      final title = find.widgetWithText(TextField, 'No editing interruption');
      await tester.tap(title);
      await tester.pumpAndSettle();
      await tester.tapAt(linkPosition());
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(linkedEditor().focusNode.hasFocus, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'wrapped mixed-style links use glyph bounds and preserve Unicode source offsets',
    (tester) async {
      final block = NoteBlock(
        delta: [
          {'insert': '🙂 '},
          {
            'insert': 'A long linked label that wraps ',
            'attributes': {'link': 'https://wrapped.example.test'},
          },
          {
            'insert': 'and stays one destination',
            'attributes': {
              'link': 'https://wrapped.example.test',
              'bold': true,
              'code': true,
            },
          },
          {'insert': '\n'},
        ],
      );
      final note = Note(title: 'Wrapped link', blocks: [block]);
      await open(tester, note, width: 320);
      final render = editor(tester)
          .config
          .editorKey!
          .currentState!
          .renderEditor;
      final caret = render.getLocalRectForCaret(const TextPosition(offset: 40));
      await tester.tapAt(render.localToGlobal(caret.center));
      await tester.pumpAndSettle();
      expect(opened, ['https://wrapped.example.test']);
      expect(saved().toJson(), note.toJson());
      // Empty space after the linked line is not part of its tap target.
      final end = render.getLocalRectForCaret(
        TextPosition(offset: editor(tester).controller.document.length - 1),
      );
      await tester.tapAt(
        render.localToGlobal(Offset(render.size.width - 2, end.center.dy)),
      );
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(editor(tester).focusNode.hasFocus, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'each inline link has its own minimal launch control',
    (tester) async {
      final block = NoteBlock(
        delta: [
          {'insert': 'Read '},
          {
            'insert': 'Docs',
            'attributes': {'link': 'https://docs.example.test'},
          },
          {'insert': ' and '},
          {
            'insert': 'Support',
            'attributes': {'link': 'https://support.example.test'},
          },
          {'insert': '\n'},
        ],
      );
      final note = Note(title: 'Inline destinations', blocks: [block]);
      await open(tester, note);
      final icons = find.descendant(
        of: find.byKey(ValueKey(block.id)),
        matching: find.byType(InlineOpenLinkMarker),
      );
      expect(icons, findsNWidgets(2));
      expect(
        tester.getCenter(icons.last).dx,
        greaterThan(tester.getCenter(icons.first).dx),
      );
      expect(
        tester.getCenter(icons.last).dy,
        closeTo(tester.getCenter(icons.first).dy, 1),
      );
      await tester.tap(icons.first);
      await tester.pumpAndSettle();
      await tester.tap(icons.last);
      await tester.pumpAndSettle();
      expect(opened, [
        'https://docs.example.test',
        'https://support.example.test',
      ]);
      expect(find.byType(BottomSheet), findsNothing);
      expect(saved().toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'reading layout separates heading levels and aligns mixed nested markers',
    (tester) async {
      final parent = NoteBlock.text(
        'Numbered parent',
        kind: BlockKind.numbered,
      );
      final task = NoteBlock.text(
        'Nested task',
        kind: BlockKind.checklist,
        depth: 1,
      );
      final bullet = NoteBlock.text(
        'Nested bullet',
        kind: BlockKind.bullet,
        depth: 1,
      );
      final child = NoteBlock.text('Task details', depth: 2);
      final anchor = NoteBlock.text('Paragraph above sections');
      final h1 = NoteBlock.text('Major', kind: BlockKind.heading1);
      final h2 = NoteBlock.text('Subsection', kind: BlockKind.heading2);
      final h3 = NoteBlock.text('Small section', kind: BlockKind.heading3);
      final b1 = NoteBlock.text('After major');
      final b2 = NoteBlock.text('After subsection');
      final b3 = NoteBlock.text('After small section');
      await open(
        tester,
        Note(
          title: 'Reading hierarchy',
          blocks: [parent, bullet, task, child, anchor, h1, b1, h2, b2, h3, b3],
        ),
      );
      Finder textOf(NoteBlock block) => find.descendant(
        of: find.byKey(ValueKey(block.id)),
        matching: find.byType(q.QuillEditor),
      );
      double left(NoteBlock block) => tester.getTopLeft(textOf(block)).dx;
      expect(left(bullet), greaterThan(left(parent)));
      expect(left(task), closeTo(left(bullet), .5));
      expect(left(child), closeTo(left(task), .5));

      Finder surface(NoteBlock block) =>
          find.byKey(ValueKey('block-surface-${block.id}'));
      double gap(NoteBlock previous, NoteBlock next) =>
          tester.getTopLeft(surface(next)).dy -
          tester.getBottomLeft(surface(previous)).dy;
      expect(gap(anchor, h1), greaterThan(gap(b1, h2)));
      expect(gap(b1, h2), greaterThan(gap(b2, h3)));
      expect(gap(h1, b1), lessThan(gap(anchor, h1)));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'compact headers and plain checkbox rows align with their content',
    (tester) async {
      final task = NoteBlock.text('A simple task', kind: BlockKind.checklist);
      final child = NoteBlock.text('Details under the task', depth: 1);
      final quote = NoteBlock.text('One clear thought.', kind: BlockKind.quote);
      final callout = NoteBlock.text(
        'A small reminder.',
        kind: BlockKind.callout,
      );
      await open(
        tester,
        Note(title: 'Less chrome', blocks: [task, child, quote, callout]),
        width: 320,
        scale: 1.5,
      );
      expect(find.text('Quote'), findsNothing);
      expect(find.text('Callout'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(ValueKey('block-frame-${quote.id}'))).height,
        lessThan(66),
      );
      expect(
        tester
            .getSize(find.byKey(ValueKey('block-frame-${callout.id}')))
            .height,
        lessThan(76),
      );
      final mark = find.descendant(
        of: find.byKey(ValueKey('checkbox-${task.id}')),
        matching: find.byType(AnimatedContainer),
      );
      final e = editor(tester);
      final render = e.config.editorKey!.currentState!.renderEditor;
      final caret = render.getLocalRectForCaret(const TextPosition(offset: 1));
      expect(
        tester.getCenter(mark).dy,
        closeTo(render.localToGlobal(caret.center).dy, 1),
      );
      final parentText = tester
          .getTopLeft(
            find.descendant(
              of: find.byKey(ValueKey(task.id)),
              matching: find.byType(q.QuillEditor),
            ),
          )
          .dx;
      final childText = tester
          .getTopLeft(
            find.descendant(
              of: find.byKey(ValueKey(child.id)),
              matching: find.byType(q.QuillEditor),
            ),
          )
          .dx;
      expect(childText, closeTo(parentText, 1));
      await tester.tapAt(tester.getTopLeft(mark) + const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(saved().blocks.first.checked, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'login icons align with the text line on narrow large-text fields',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.login,
        login: const LoginDetails(
          platform: 'Instagram',
          account: 'hello@example.test',
          password: 'sample-only',
        ),
      );
      await open(
        tester,
        Note(title: 'Aligned', blocks: [block]),
        width: 320,
        scale: 1.5,
      );
      await tester.tap(find.byTooltip('Edit login details'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        final hint = [
          'Platform / site',
          'Email / username / ID',
          'Password',
        ][i];
        final input = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == hint,
        );
        final text = find.descendant(
          of: input,
          matching: find.byType(EditableText),
        );
        final icon = find.byKey(ValueKey('login-leading-$i-${block.id}'));
        expect(
          tester.getCenter(icon).dy,
          closeTo(tester.getCenter(text).dy, 1),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgetsAtFixedTime(
    'left swipe copies visible text and retains a private block copy',
    (tester) async {
      final root = NoteBlock.text('First line');
      await open(
        tester,
        Note(
          title: 'Swipe sample',
          blocks: [
            root,
            NoteBlock.text('Second line', depth: 1),
            NoteBlock(
              kind: BlockKind.login,
              depth: 1,
              login: const LoginDetails(
                platform: 'Sample site',
                account: 'sample',
                password: 'sample-value',
              ),
            ),
          ],
        ),
      );
      final surface = find.byKey(ValueKey('block-surface-${root.id}'));
      final gesture = await tester.startGesture(tester.getCenter(surface));
      await tester.pump(const Duration(milliseconds: 675));
      await gesture.moveBy(const Offset(-94, 0));
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(copies, ['First line\nSecond line']);
      expect(sensitiveCopies, isEmpty);
      expect(container.read(blockClipboardProvider)?.instantiate(0).length, 3);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'short left swipe copies subtree and pastes into another note with one Undo',
    (tester) async {
      final root = NoteBlock(
        kind: BlockKind.checklist,
        checked: true,
        delta: [
          {
            'insert': 'Parent',
            'attributes': {'bold': true},
          },
          {'insert': '\n'},
        ],
      );
      final child = NoteBlock.text(
        'Nested callout',
        kind: BlockKind.callout,
        depth: 1,
      );
      final source = Note(
        title: 'Copy source',
        blocks: [root, child, NoteBlock.text('Keep here')],
      );
      final destination = Note(title: 'Paste destination');
      await container.read(notesProvider.notifier).put(destination);
      await open(tester, source);
      final surface = find.byKey(ValueKey('block-surface-${root.id}'));
      final gesture = await tester.startGesture(tester.getCenter(surface));
      await tester.pump(const Duration(milliseconds: 675));
      await gesture.moveBy(const Offset(0, 12));
      await tester.pumpAndSettle();
      expect(find.byType(BlockDragFeedback), findsOneWidget);
      expect(find.byKey(const ValueKey('drag-copy-icon')), findsNothing);
      await gesture.moveBy(const Offset(-88, 0));
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsOneWidget);
      expect(
        tester
            .widget<BlockDragFeedback>(find.byType(BlockDragFeedback))
            .motion
            .value
            .copy,
        true,
      );
      await expectLater(
        find.byKey(const ValueKey('actions-capture')),
        matchesGoldenFile('goldens/swipe-copy.png'),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == source.id)
            .toJson(),
        source.toJson(),
      );
      expect(container.read(blockClipboardProvider), isNotNull);
      expect(copies, ['Parent\nNested callout']);
      expect(sensitiveCopies, isEmpty);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(destination.title));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Paste block');
      Note result() => container
          .read(notesProvider)
          .firstWhere((n) => n.id == destination.id);
      expect(result().blocks.map((b) => b.text), ['Parent', 'Nested callout']);
      expect(result().blocks.map((b) => b.depth), [0, 1]);
      expect(result().blocks.first.checked, true);
      expect(result().blocks.first.delta, root.delta);
      expect(
        result().blocks.map((b) => b.id).toSet().intersection({
          root.id,
          child.id,
        }),
        isEmpty,
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(result().blocks.single.copyText, '');
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      expect(result().blocks.map((b) => b.text), ['Parent', 'Nested callout']);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'returning or cancelling a swipe does not copy delete or reorder the block',
    (tester) async {
      final block = NoteBlock.text('Keep this intact');
      final note = Note(
        title: 'Safe drag',
        blocks: [block, NoteBlock.text('Second')],
      );
      await open(tester, note);
      final surface = find.byKey(ValueKey('block-surface-${block.id}'));
      for (final cancelled in [false, true]) {
        final origin = tester.getCenter(surface);
        final gesture = await tester.startGesture(origin);
        await tester.pump(const Duration(milliseconds: 675));
        await gesture.moveBy(const Offset(0, 12));
        await tester.pumpAndSettle();
        await gesture.moveBy(const Offset(-88, 0));
        await tester.pumpAndSettle();
        expect(find.text('Copy'), findsOneWidget);
        if (cancelled) {
          await gesture.cancel();
        } else {
          await gesture.moveTo(origin);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<BlockDragFeedback>(find.byType(BlockDragFeedback))
                .motion
                .value
                .armed,
            false,
          );
          await gesture.up();
        }
        await tester.pumpAndSettle();
        expect(container.read(blockClipboardProvider), isNull);
        expect(saved().toJson(), note.toJson());
        expect(find.byType(BlockDragFeedback), findsNothing);
      }
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'wrapped inline icons preserve Unicode caret positions handles and IME composition',
    (tester) async {
      const before = 'नमस्ते 🌱 words before a long ';
      const linked = 'linked phrase that wraps over another line';
      const after = ' and ending words';
      final block = NoteBlock(
        delta: [
          {'insert': before},
          {
            'insert': linked,
            'attributes': {'link': 'https://example.test'},
          },
          {'insert': '$after\n'},
        ],
      );
      final text = '$before$linked$after';
      await open(
        tester,
        Note(title: 'Inline editing', blocks: [block]),
        width: 320,
      );
      final e = editor(tester);
      e.focusNode.requestFocus();
      await tester.pumpAndSettle();
      final render = e.config.editorKey!.currentState!.renderEditor;
      for (final offset in [
        1,
        before.length + 1,
        before.length + 10,
        text.length + 1,
      ]) {
        final caret = render.getLocalRectForCaret(TextPosition(offset: offset));
        final hit = render.getPositionForOffset(
          render.localToGlobal(Offset(caret.left + .1, caret.center.dy)),
        );
        expect(hit.offset, offset, reason: 'UTF-16 document offset $offset');
      }
      final inside = before.length + 10;
      final caret = render.getLocalRectForCaret(TextPosition(offset: inside));
      await tester.longPressAt(render.localToGlobal(caret.center));
      await tester.pumpAndSettle();
      final selected = e.controller.selection;
      expect(selected.isCollapsed, false);
      final handles = find.byWidgetPredicate(
        (w) => w is GestureDetector && w.onPanUpdate != null,
      );
      expect(handles, findsNWidgets(2));
      final gesture = await tester.startGesture(tester.getCenter(handles.last));
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(45, 24));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(e.controller.selection.end, greaterThan(selected.end));
      expect(e.focusNode.hasFocus, true);
      expect(saved().blocks.single.text, text);
      final insertion = before.length + 1;
      e.controller.updateSelection(
        TextSelection.collapsed(offset: insertion),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      final composed =
          '\u200b$before'
          'é$linked$after\n';
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: composed,
          selection: TextSelection.collapsed(offset: insertion + 1),
          composing: TextRange(start: insertion, end: insertion + 1),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        saved().blocks.single.copyText,
        '$before'
        'é$linked$after',
      );
      expect(saved().blocks.single.delta.toString(), isNot(contains('\ufffc')));
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        saved().blocks.single.copyText,
        '$before'
        'é$linked$after',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'one trailing link icon survives styled fragments and active IME composition',
    (tester) async {
      final block = NoteBlock(
        delta: [
          {'insert': 'Read '},
          {
            'insert': 'the ',
            'attributes': {'link': 'https://example.test', 'bold': true},
          },
          {
            'insert': 'guide',
            'attributes': {'link': 'https://example.test'},
          },
          {'insert': ' today.\n'},
        ],
      );
      await open(
        tester,
        Note(title: 'Trailing link', blocks: [block]),
        width: 320,
      );
      final e = editor(tester);
      e.focusNode.requestFocus();
      await tester.pumpAndSettle();
      final render = e.config.editorKey!.currentState!.renderEditor;
      final icon = find.byType(InlineOpenLinkMarker);
      expect(icon, findsOneWidget);
      const end = 1 + 'Read the guide'.length;
      final lastCharacter = render.getLocalRectForCaret(
        const TextPosition(offset: end - 1),
      );
      final nextText = render.getLocalRectForCaret(
        const TextPosition(offset: end),
      );
      expect(
        tester.getRect(icon).left,
        greaterThan(render.localToGlobal(lastCharacter.topLeft).dx),
      );
      expect(
        tester.getRect(icon).right,
        lessThanOrEqualTo(render.localToGlobal(nextText.topLeft).dx + 1),
      );
      for (final offset in [6, 9, end - 1, end, end + 1]) {
        final caret = render.getLocalRectForCaret(TextPosition(offset: offset));
        final position = render.getPositionForOffset(
          render.localToGlobal(Offset(caret.left + .1, caret.center.dy)),
        );
        expect(position.offset, offset);
      }
      // Composition can end at the link boundary or in its final styled node.
      for (final range in [
        const TextRange(start: 10, end: end),
        const TextRange(start: 10, end: end - 1),
      ]) {
        e.controller.updateSelection(
          TextSelection.collapsed(offset: range.end),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: e.controller.document.toPlainText(),
            selection: TextSelection.collapsed(offset: range.end),
            composing: range,
          ),
        );
        await tester.pumpAndSettle();
        expect(icon, findsOneWidget);
        final rendered = tester.widgetList<RichText>(
          find.descendant(
            of: find.byType(q.QuillEditor),
            matching: find.byType(RichText),
          ),
        );
        for (final rich in rendered) {
          expect(
            rich.text.toPlainText(includePlaceholders: false),
            isNot(contains('\ufffc')),
          );
        }
        expect(saved().blocks.single.delta, block.delta);
        await tester.tap(icon);
        await tester.pumpAndSettle();
        expect(e.focusNode.hasFocus, true);
      }
      expect(opened, ['https://example.test', 'https://example.test']);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.delta, block.delta);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  test(
    'copy-icon preferences persist independently across app sessions',
    () async {
      final preferences = container.read(preferencesProvider);
      final controller = container.read(editorPreferencesProvider.notifier);
      expect(container.read(editorPreferencesProvider).quoteCopy, true);
      expect(container.read(editorPreferencesProvider).calloutCopy, true);
      await controller.setQuoteCopy(false);
      expect(container.read(editorPreferencesProvider).calloutCopy, true);
      await controller.setCalloutCopy(false);
      final reloaded = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(preferences)],
      );
      expect(reloaded.read(editorPreferencesProvider).quoteCopy, false);
      expect(reloaded.read(editorPreferencesProvider).calloutCopy, false);
      await reloaded
          .read(editorPreferencesProvider.notifier)
          .setQuoteCopy(true);
      expect(reloaded.read(editorPreferencesProvider).calloutCopy, false);
      reloaded.dispose();
    },
  );

  testWidgetsAtFixedTime(
    'Settings toggles hide Quote and Callout copy icons without changing note data',
    (tester) async {
      final note = Note(
        title: 'Choose the chrome',
        blocks: [
          NoteBlock.text('A useful quote', kind: BlockKind.quote),
          NoteBlock.text('Remember this', kind: BlockKind.callout),
          NoteBlock.text('final n = 1;', kind: BlockKind.code),
        ],
      );
      await open(tester, note);
      expect(find.byTooltip('Copy quote'), findsOneWidget);
      expect(find.byTooltip('Copy callout'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings and account'));
      await tester.pumpAndSettle();
      for (final id in ['quote', 'callout']) {
        final toggle = find.byKey(ValueKey('$id-copy-toggle'));
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        await tester.tap(toggle);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byTooltip('Close settings'));
      await tester.tap(find.byTooltip('Close settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy quote'), findsNothing);
      expect(find.byTooltip('Copy callout'), findsNothing);
      expect(find.byTooltip('Copy code'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('actions-capture')),
        matchesGoldenFile('goldens/copy-buttons-off.png'),
      );
      expect(saved().toJson(), note.toJson());
      await container
          .read(editorPreferencesProvider.notifier)
          .setQuoteCopy(true);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy quote'), findsOneWidget);
      expect(find.byTooltip('Copy callout'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dx in [-88.0, 88.0]) {
    testWidgetsAtFixedTime(
      'horizontal ${dx < 0 ? 'copy' : 'delete'} ignores vertical movement in the reorder engine',
      (tester) async {
        final blocks = List.generate(14, (i) => NoteBlock.text('Paragraph $i'));
        final note = Note(title: 'Only one gesture', blocks: blocks);
        await open(tester, note);
        Finder surface(int index) =>
            find.byKey(ValueKey('block-surface-${blocks[index].id}'));
        final previous = tester.getRect(surface(0));
        final next = tester.getRect(surface(2));
        final held = tester.getRect(surface(1));
        final scroll = tester
            .widget<CustomScrollView>(find.byType(CustomScrollView))
            .controller!;
        final offset = scroll.offset;
        final gesture = await tester.startGesture(held.center);
        await tester.pump(const Duration(milliseconds: 675));
        await gesture.moveBy(Offset(dx, 0));
        await tester.pumpAndSettle();
        final lifted = tester.getRect(
          find.byKey(const ValueKey('drag-feedback')),
        );
        await gesture.moveBy(const Offset(0, 500));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(tester.getRect(surface(0)), previous);
        expect(tester.getRect(surface(2)), next);
        expect(
          tester.getRect(find.byKey(const ValueKey('drag-feedback'))),
          lifted,
        );
        expect(scroll.offset, offset);
        expect(saved().toJson(), note.toJson());
        await gesture.moveBy(const Offset(0, -650));
        await tester.pumpAndSettle();
        expect(tester.getRect(surface(2)), next);
        expect(
          tester.getRect(find.byKey(const ValueKey('drag-feedback'))),
          lifted,
        );
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(saved().toJson(), note.toJson());
        expect(container.read(blockClipboardProvider), isNull);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  for (final direction in [-1, 1]) {
    testWidgetsAtFixedTime(
      'swipe action is centred in the reveal area ${direction < 0 ? 'left' : 'right'}',
      (tester) async {
        await open(
          tester,
          Note(
            title: 'Aligned actions',
            blocks: [
              NoteBlock.text('A clear direction'),
              NoteBlock.text('Next'),
            ],
          ),
          width: 320,
          scale: 1.5,
        );
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(q.QuillEditor).first),
        );
        await tester.pump(const Duration(milliseconds: 675));
        await gesture.moveBy(Offset(direction * 112, 0));
        await tester.pumpAndSettle();
        final slot = tester.getRect(
          find.byKey(const ValueKey('swipe-action-slot')),
        );
        final icon = tester.getRect(
          find.byKey(const ValueKey('swipe-action-icon')),
        );
        final label = tester.getRect(
          find.byKey(const ValueKey('swipe-action-label')),
        );
        expect(slot.contains(icon.topLeft), true);
        expect(slot.contains(label.bottomRight), true);
        expect((icon.left + label.right) / 2, closeTo(slot.center.dx, .1));
        expect(icon.center.dy, closeTo(slot.center.dy, .1));
        expect(label.center.dy, closeTo(slot.center.dy, .1));
        await expectLater(
          find.byKey(const ValueKey('actions-capture')),
          matchesGoldenFile(
            'goldens/swipe-slot-${direction < 0 ? 'copy' : 'delete'}.png',
          ),
        );
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgetsAtFixedTime(
    'new note accents can be selected and round-trip through note JSON',
    (tester) async {
      final note = Note(
        title: 'A fresh palette',
        blocks: [NoteBlock.text('Keep the color.')],
      );
      await open(tester, note);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      for (final color in ['mint', 'peach', 'coral', 'slate']) {
        await tester.longPress(find.text(note.title));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('More selection actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Accent color'));
        await tester.pumpAndSettle();
        final swatch = find.byTooltip('${accentNames[color]} accent');
        await tester.ensureVisible(swatch);
        await tester.pumpAndSettle();
        await tester.tap(swatch);
        await tester.pumpAndSettle();
        expect(saved().color, color);
        expect(Note.fromJson(saved().toJson()).color, color);
        for (final mode in [Brightness.dark, Brightness.light]) {
          final scheme = notePaperTheme(color, brightness: mode).colorScheme;
          final a = scheme.onSurface.computeLuminance(),
              b = scheme.surface.computeLuminance();
          final contrast = a > b
              ? (a + .05) / (b + .05)
              : (b + .05) / (a + .05);
          expect(contrast, greaterThan(7));
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'circular checklist rows have balanced breathing room at large text sizes',
    (tester) async {
      final tasks = List.generate(
        3,
        (i) => NoteBlock.text('Task $i', kind: BlockKind.checklist),
      );
      await open(
        tester,
        Note(title: 'Plain checklist', blocks: tasks),
        width: 320,
        scale: 1.5,
      );
      for (var i = 0; i < 2; i++) {
        final first = tester.getRect(find.byType(q.QuillEditor).at(i));
        final next = tester.getRect(find.byType(q.QuillEditor).at(i + 1));
        expect(next.top - first.bottom, closeTo(9, .1));
      }
      final mark = find.descendant(
        of: find.byKey(ValueKey('checkbox-${tasks.first.id}')),
        matching: find.byType(AnimatedContainer),
      );
      final widget = tester.widget<AnimatedContainer>(mark);
      expect((widget.decoration as BoxDecoration).shape, BoxShape.circle);
      expect(tester.getSize(mark), const Size(33, 33));
      final text = tester.getRect(find.byType(q.QuillEditor).first);
      final circle = tester.getRect(mark);
      expect(text.left - circle.right, closeTo(12, .1));
      expect(circle.center.dy, closeTo(text.top + 33.6 / 2, 1));
      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(saved().blocks.first.checked, true);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.first.checked, false);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'short swipes need the threshold and vertical reorder cannot become deletion',
    (tester) async {
      final block = NoteBlock.text('Keep this paragraph');
      final note = Note(
        title: 'Swipe safety',
        blocks: [block, NoteBlock.text('Second')],
      );
      await open(tester, note, width: 320);
      final surface = find.byKey(ValueKey('block-surface-${block.id}'));
      for (final distance in [-50.0, 50.0]) {
        final gesture = await tester.startGesture(tester.getCenter(surface));
        await tester.pump(const Duration(milliseconds: 675));
        await gesture.moveBy(Offset(distance, 8));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<BlockDragFeedback>(find.byType(BlockDragFeedback))
              .motion
              .value
              .armed,
          false,
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(saved().toJson(), note.toJson());
        expect(container.read(blockClipboardProvider), isNull);
      }
      final gesture = await tester.startGesture(tester.getCenter(surface));
      await tester.pump(const Duration(milliseconds: 675));
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      await gesture.moveBy(const Offset(88, 0));
      await tester.pumpAndSettle();
      final motion = tester
          .widget<BlockDragFeedback>(find.byType(BlockDragFeedback))
          .motion
          .value;
      expect(motion.axis, BlockDragAxis.vertical);
      expect(motion.armed, false);
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(saved().toJson(), note.toJson());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'main pill fits stable tool groups without hiding the keyboard at 320 px',
    (tester) async {
      await open(
        tester,
        Note(title: 'Quiet tools', blocks: [NoteBlock.text('A thought')]),
        width: 320,
      );
      await select(tester, 1, 5);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final hides = tester.testTextInput.log
          .where((c) => c.method == 'TextInput.hide')
          .length;
      await tapPill(tester, 'Copy block');
      await tester.tap(find.byTooltip('Back to tools'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy and paste'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to tools'));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Add content to note').hitTestable(),
        findsOneWidget,
      );
      expect(find.byTooltip('Finish editing').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Text formatting'), findsNothing);
      expect(find.byTooltip('Block actions'), findsNothing);
      expect(find.byTooltip('Move block up'), findsNothing);
      await tapPill(tester, 'Block actions');
      expect(find.byTooltip('Move block up'), findsOneWidget);
      expect(find.byTooltip('Move block down'), findsOneWidget);
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.hide')
            .length,
        hides,
      );
      expect(editor(tester).focusNode.hasFocus, true);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime(
      'drag highlight keeps nested wrapped text inside its bounds ${mode.name}',
      (tester) async {
        final quote = NoteBlock.text(
          'A thoughtful quote that wraps naturally across several lines.',
          kind: BlockKind.quote,
          depth: 1,
        );
        await open(
          tester,
          Note(
            title: 'A steady lift',
            blocks: [NoteBlock.text('Parent'), quote, NoteBlock.text('Next')],
          ),
          width: 320,
          scale: 1.5,
        );
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        final field = find.descendant(
          of: find.byKey(ValueKey(quote.id)),
          matching: find.byType(q.QuillEditor),
        );
        final oldBounds = tester.getRect(field);
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(ValueKey('block-surface-${quote.id}'))),
        );
        await tester.pump(const Duration(milliseconds: 675));
        await gesture.moveBy(const Offset(0, 24));
        await tester.pumpAndSettle();
        final newBounds = tester.getRect(field);
        expect(newBounds.left, closeTo(oldBounds.left, .1));
        expect(newBounds.width, closeTo(oldBounds.width, .1));
        expect(newBounds.height, closeTo(oldBounds.height, .1));
        final background = tester.getRect(
          find.byKey(const ValueKey('drag-feedback-surface')),
        );
        expect(background.left, lessThan(newBounds.left));
        expect(background.right, greaterThanOrEqualTo(newBounds.right));
        expect(background.top, lessThanOrEqualTo(newBounds.top));
        expect(background.bottom, greaterThanOrEqualTo(newBounds.bottom));
        await expectLater(
          find.byKey(const ValueKey('actions-capture')),
          matchesGoldenFile('goldens/drag-alignment-${mode.name}.png'),
        );
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    for (final scale in [1.0, 1.5]) {
      testWidgetsAtFixedTime(
        'writing rhythm and distinct marks ${mode.name} $scale',
        (tester) async {
          final marked = NoteBlock(
            delta: [
              {'insert': 'Keep '},
              {
                'insert': 'this thought',
                'attributes': {'background': '#ffff00'},
              },
              {'insert': ' and run '},
              {
                'insert': 'flutter run',
                'attributes': {'code': true},
              },
              {'insert': '.\n'},
            ],
          );
          final bullets = [
            NoteBlock.text('A clear first step', kind: BlockKind.bullet),
            NoteBlock.text(
              'A nested detail that can wrap naturally.',
              kind: BlockKind.bullet,
              depth: 1,
            ),
          ];
          final callout = NoteBlock.text(
            'Keep the next step in focus.\nSmall actions make room for bigger ideas.',
            kind: BlockKind.callout,
          );
          final note = Note(
            title: 'Room to think.',
            blocks: [
              marked,
              NoteBlock(
                delta: [
                  {'insert': 'Read '},
                  {
                    'insert': 'the ',
                    'attributes': {
                      'link': 'https://example.test',
                      'bold': true,
                    },
                  },
                  {
                    'insert': 'brief',
                    'attributes': {'link': 'https://example.test'},
                  },
                  {'insert': ' for context.\n'},
                ],
              ),
              NoteBlock.text('Sketch the idea', kind: BlockKind.checklist),
              NoteBlock.text(
                'Keep what matters',
                kind: BlockKind.checklist,
                checked: true,
              ),
              ...bullets,
              callout,
            ],
          );
          await open(tester, note, width: scale == 1 ? 360 : 320, scale: scale);
          await container.read(themeModeProvider.notifier).set(mode);
          await tester.pumpAndSettle();
          for (final bullet in bullets) {
            final dot = tester.getRect(
              find.byKey(ValueKey('bullet-dot-${bullet.id}')),
            );
            final content = tester.getRect(
              find.descendant(
                of: find.byKey(ValueKey(bullet.id)),
                matching: find.byType(q.QuillEditor),
              ),
            );
            expect(dot.width, closeTo(5.44 * scale, .01));
            expect(content.left - dot.right, closeTo(8, .1));
            expect(dot.center.dy, closeTo(content.top + 11.2 * scale, .5));
          }
          expect(find.text('Callout'), findsOneWidget);
          await tester.tap(find.byTooltip('Copy callout'));
          await tester.pumpAndSettle();
          expect(sensitiveCopies.last, callout.copyText);
          expect(saved().toJson(), note.toJson());
          await tester.pump(const Duration(seconds: 3));
          await expectLater(
            find.byKey(const ValueKey('actions-capture')),
            matchesGoldenFile(
              'goldens/writing-rhythm-${mode.name}${scale == 1 ? '' : '-large'}.png',
            ),
          );
          // Painting must not add visible backticks/embeds or disturb real handles.
          final e = editor(tester);
          e.controller.updateSelection(
            const TextSelection(baseOffset: 6, extentOffset: 15),
            q.ChangeSource.local,
          );
          e.focusNode.requestFocus();
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Bold'));
          await tester.pumpAndSettle();
          expect(
            e.controller.selection,
            const TextSelection(baseOffset: 6, extentOffset: 15),
          );
          expect(saved().blocks.first.text, marked.text);
          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          await expectLater(
            find.byKey(const ValueKey('actions-capture')),
            matchesGoldenFile(
              'goldens/writing-home-${mode.name}${scale == 1 ? '' : '-large'}.png',
            ),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgetsAtFixedTime(
    'markers and code remain distinct across every accent',
    (tester) async {
      for (final brightness in Brightness.values) {
        for (final accent in accents.keys) {
          final theme = notePaperTheme(accent, brightness: brightness);
          late q.RoundedBackgroundSpan marker, code, both, card;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              themeAnimationDuration: Duration.zero,
              home: Builder(
                builder: (context) {
                  marker = presentedSpan(
                    context,
                    'mark',
                    const TextStyle(fontSize: 16),
                    {'background': '#ffff00'},
                  ) as q.RoundedBackgroundSpan;
                  code = presentedSpan(
                    context,
                    'code',
                    const TextStyle(fontSize: 16),
                    {'code': true},
                  ) as q.RoundedBackgroundSpan;
                  both = presentedSpan(
                    context,
                    'both',
                    const TextStyle(fontSize: 16),
                    {'code': true, 'background': '#ffff00'},
                  ) as q.RoundedBackgroundSpan;
                  card = presentedSpan(
                    context,
                    'card code',
                    const TextStyle(fontSize: 13),
                    {'code': true},
                    cardPreview: true,
                  ) as q.RoundedBackgroundSpan;
                  return const SizedBox();
                },
              ),
            ),
          );
          expect(marker.border, isNull);
          expect(code.border, isNotNull);
          expect(code.style!.fontFamily, 'JetBrainsMono');
          expect(marker.fill, isNot(code.fill));
          expect(both.fill, marker.fill);
          expect(both.border, code.border);
          final ink = code.style!.color!.computeLuminance();
          final paper = code.fill.computeLuminance();
          final contrast = ink > paper
              ? (ink + .05) / (paper + .05)
              : (paper + .05) / (ink + .05);
          expect(
            contrast,
            greaterThanOrEqualTo(4.5),
            reason: '$accent $brightness',
          );
          expect(card.style!.color, isNot(code.style!.color));
          expect(card.fill.a, lessThan(.06));
          for (final amount
              in brightness == Brightness.dark ? [.23, .09] : [.24, .10]) {
            final surface = Color.lerp(
              theme.colorScheme.surface,
              accents[accent],
              amount,
            )!;
            final chip = Color.alphaBlend(card.fill, surface);
            final text = Color.alphaBlend(card.style!.color!, chip);
            final a = text.computeLuminance(), b = chip.computeLuminance();
            final contrast = a > b
                ? (a + .05) / (b + .05)
                : (b + .05) / (a + .05);
            expect(
              contrast,
              greaterThanOrEqualTo(4.5),
              reason: 'card $accent $brightness $amount',
            );
          }
        }
      }
    },
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime('editor action polish visuals ${mode.name}', (
      tester,
    ) async {
      await open(
        tester,
        Note(
          title: 'Little details.',
          blocks: [
            NoteBlock(
              delta: [
                {'insert': 'A place for '},
                {
                  'insert': 'every idea.',
                  'attributes': {'background': '#ffff00'},
                },
                {'insert': '\n'},
              ],
            ),
            NoteBlock(
              delta: [
                {
                  'insert': 'Read the project notes',
                  'attributes': {'link': 'https://example.com/notes'},
                },
                {'insert': '\n'},
              ],
            ),
            NoteBlock.text(
              'Keep the next step clear.',
              kind: BlockKind.checklist,
            ),
            NoteBlock.text(
              'Celebrate the small wins.',
              kind: BlockKind.checklist,
              checked: true,
            ),
            NoteBlock.text(
              'Make it simple,\nbut make it useful.',
              kind: BlockKind.quote,
            ),
            NoteBlock.text(
              'Remember the things that matter.',
              kind: BlockKind.callout,
            ),
          ],
        ),
      );
      await container.read(themeModeProvider.notifier).set(mode);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('actions-capture')),
        matchesGoldenFile('goldens/editor-actions-${mode.name}.png'),
      );
      await select(tester, 1, 8);
      await tapPill(tester, 'Link');
      await tester.enterText(linkField('destination'), 'example.com');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('actions-capture')),
        matchesGoldenFile('goldens/link-form-${mode.name}.png'),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
