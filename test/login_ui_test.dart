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
import 'package:scribefold/features/notes/presentation/block_copy_button.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/notes/presentation/login_block.dart';
import 'package:scribefold/app/motion.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  final copied = <String>[];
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
    copied.clear();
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
        .setMockMethodCallHandler(NoteClipboard.channel, (call) async {
          expect(call.method, 'copySensitive');
          copied.add((call.arguments as Map)['text'] as String);
          return null;
        });
  });
  tearDown(() {
    container.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NoteClipboard.channel, null);
  });
  NoteBlock login(String platform, [String account = 'player@example.test']) =>
      NoteBlock(
        kind: BlockKind.login,
        login: LoginDetails(
          platform: platform,
          account: account,
          password: '  sample: = secret  ',
        ),
      );
  Finder field(String hint) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == hint,
  );
  Future<void> open(
    WidgetTester tester,
    Note note, {
    double width = 420,
    double height = 920,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, height);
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
          key: ValueKey('login-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Note saved() => container.read(notesProvider).single;

  testWidgetsAtFixedTime(
    'login disclosure matches Details height motion and keeps the keyboard while typing',
    (tester) async {
      final block = login('Synthetic account');
      await open(tester, Note(title: 'Login motion', blocks: [block]));
      final animated = find.descendant(
        of: find.byType(LoginBlock),
        matching: find.byType(AnimatedSize),
      );
      final closedHeight = tester.getSize(animated).height;
      final before = saved().toJson();
      final header = find.byKey(ValueKey('login-toggle-${block.id}'));
      final interaction = tester.widget<InkWell>(
        find.descendant(of: header, matching: find.byType(InkWell)),
      );
      expect(interaction.splashFactory, NoSplash.splashFactory);
      expect(interaction.highlightColor, Colors.transparent);
      expect(interaction.focusColor, Colors.transparent);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
      await tester.tap(header);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final partialHeight = tester.getSize(animated).height;
      expect(partialHeight, greaterThan(closedHeight));
      expect(tester.hasRunningAnimations, true);
      await tester.pumpAndSettle();
      final openHeight = tester.getSize(animated).height;
      expect(partialHeight, lessThan(openHeight));
      await tester.tap(field('Email / username / ID'));
      await tester.pumpAndSettle();
      final focus = tester
          .widget<TextField>(field('Email / username / ID'))
          .focusNode;
      tester.testTextInput.log.clear();
      await tester.enterText(
        field('Email / username / ID'),
        'synthetic@example.test',
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('Email / username / ID')).focusNode,
        same(focus),
      );
      expect(tester.testTextInput.isVisible, true);
      expect(
        tester.testTextInput.log.where(
          (call) =>
              call.method == 'TextInput.hide' ||
              call.method == 'TextInput.clearClient',
        ),
        isEmpty,
      );
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('Password')).focusNode!.hasFocus,
        true,
      );
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
      await tester.tap(header);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.getSize(animated).height, greaterThan(closedHeight));
      expect(tester.getSize(animated).height, lessThan(openHeight));
      expect(field('Password'), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.getSize(animated).height, closedHeight);
      await tester.tap(find.byTooltip('Edit login details'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field('Password')).obscureText, true);
      expect(saved().blocks.single.login!.account, 'synthetic@example.test');
      expect(before['blocks'], isNot(saved().toJson()['blocks']));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'login disclosure respects reduced motion without changing saved content',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final block = login('Synthetic reduced motion');
      await open(tester, Note(title: 'No motion login', blocks: [block]));
      final before = saved().toJson();
      expect(
        find.descendant(
          of: find.byType(LoginBlock),
          matching: find.byType(NexaAnimatedSize),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(LoginBlock),
          matching: find.byType(AnimatedSize),
        ),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Edit login details'));
      await tester.pump();
      expect(field('Password'), findsOneWidget);
      await tester.tap(find.byTooltip('Collapse login details'));
      await tester.pump();
      expect(field('Password'), findsNothing);
      expect(saved().toJson(), before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'direct fields save, hide, collapse and copy with small icons',
    (tester) async {
      await open(tester, Note(title: 'My accounts'));
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Login details');
      expect(field('Platform / site'), findsOneWidget);
      await tester.enterText(field('Platform / site'), 'Instagram');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(field('Email / username / ID'))
            .focusNode!
            .hasFocus,
        true,
      );
      await tester.enterText(field('Email / username / ID'), 'my.handle');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await tester.enterText(field('Password'), '  sample: = secret  ');
      expect(tester.widget<TextField>(field('Password')).obscureText, true);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field('Password')).obscureText, false);
      await tester.tap(find.byTooltip('Copy password'));
      await tester.pumpAndSettle();
      expect(copied, ['  sample: = secret  ']);
      expect(
        tester.widget<TextField>(field('Password')).focusNode!.hasFocus,
        true,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(field('Password'), findsNothing);
      expect(
        tester
            .getSize(
              find.byKey(ValueKey('block-surface-${saved().blocks.single.id}')),
            )
            .height,
        lessThanOrEqualTo(64),
      );
      expect(saved().blocks.single.login!.platform, 'Instagram');
      expect(saved().blocks.single.login!.account, 'my.handle');
      expect(saved().blocks.single.login!.password, '  sample: = secret  ');
      await tester.tap(find.byTooltip('Copy ID'));
      await tester.pumpAndSettle();
      expect(copied.last, 'my.handle');
      expect(find.text('Copy ID'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'add another login preserves a filled login and normal prose',
    (tester) async {
      await open(tester, Note(title: 'Add account', blocks: [login('Steam')]));
      await tester.tap(find.byTooltip('Edit login details'));
      await tester.pumpAndSettle();
      await tester.tap(field('Email / username / ID'));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Login details');
      expect(saved().blocks.length, 2);
      expect(saved().blocks.first.login!.platform, 'Steam');
      expect(saved().blocks.last.login!.isEmpty, true);
      await tapPill(tester, 'Text');
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '\u200bKeep this paragraph\n',
          selection: TextSelection.collapsed(offset: 20),
        ),
      );
      await tester.pumpAndSettle();
      editor.focusNode.requestFocus();
      await tapPill(tester, 'Login details');
      expect(
        saved().blocks.where((b) => b.text == 'Keep this paragraph'),
        hasLength(1),
      );
      expect(saved().blocks.last.kind, BlockKind.login);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'convert a labelled Callout and Undo without retyping or data loss',
    (tester) async {
      const original = 'Site: GitHub\nUsername: coder\nPassword:  sample: =  ';
      await open(
        tester,
        Note(
          title: 'Convert account',
          blocks: [NoteBlock.text(original, kind: BlockKind.callout)],
        ),
      );
      tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .focusNode
          .requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Login details');
      expect(saved().blocks.single.login!.platform, 'GitHub');
      expect(saved().blocks.single.login!.password, ' sample: =  ');
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.kind, BlockKind.callout);
      expect(saved().blocks.single.copyText, original);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'find the last of 40 accounts and copy without scrolling through the note',
    (tester) async {
      final note = Note(
        title: 'All accounts',
        blocks: [for (var i = 0; i < 40; i++) login('Platform $i', 'user$i')],
      );
      await open(tester, note);
      await tester.tap(find.byTooltip('Find login'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Platform or username'), 'user39');
      await tester.pumpAndSettle();
      expect(find.text('1 login'), findsOneWidget);
      final result = find.byKey(
        ValueKey('login-result-${note.blocks.last.id}'),
      );
      expect(result, findsOneWidget);
      await tester.tap(
        find.descendant(of: result, matching: find.byTooltip('Copy password')),
      );
      await tester.pumpAndSettle();
      expect(copied, ['  sample: = secret  ']);
      expect(saved().toJson(), note.toJson());
      await tester.enterText(field('Platform or username'), 'secret');
      await tester.pumpAndSettle();
      expect(find.text('No matching logins'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('login-search-results')),
        findsOneWidget,
      );
      await container.read(notesProvider.notifier).load('other-account');
      await tester.pumpAndSettle();
      expect(field('Platform or username'), findsNothing);
      expect(find.text('Platform 39'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'login fields stay above keyboard and do not jump when it closes',
    (tester) async {
      final last = login('Discord');
      await open(
        tester,
        Note(
          title: 'Visible fields',
          blocks: [
            for (var i = 0; i < 9; i++)
              NoteBlock.text('Paragraph $i with some detail.'),
            last,
          ],
        ),
      );
      await tester.ensureVisible(find.byKey(ValueKey(last.id)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit login details'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(field('Password'));
      await tester.tap(field('Password'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      await tester.enterText(field('Password'), 'typed while keyboard is open');
      await tester.pumpAndSettle();
      final editable = tester.renderObject<RenderBox>(
        find.descendant(
          of: field('Password'),
          matching: find.byType(EditableText),
        ),
      );
      expect(
        editable.localToGlobal(Offset.zero).dy + editable.size.height,
        lessThan(tester.getTopLeft(find.byType(FormattingToolbar)).dy),
      );
      final before = tester.getTopLeft(field('Password')).dy;
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(field('Password')).dy, closeTo(before, .5));
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime('compact login visual review ${mode.name}', (
      tester,
    ) async {
      await open(
        tester,
        Note(
          title: 'Every account.\nOne place.',
          blocks: [
            NoteBlock.text('Keep your everyday logins together.'),
            for (final platform in [
              'Instagram',
              'Facebook',
              'Spotify',
              'Discord',
              'Steam',
              'GitHub',
            ])
              login(
                platform,
                platform == 'GitHub' ? 'nexa-dev' : 'hello@example.test',
              ),
          ],
        ),
      );
      await container.read(themeModeProvider.notifier).set(mode);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('login-capture')),
        matchesGoldenFile('goldens/logins-${mode.name}.png'),
      );
      await tester.tap(find.byTooltip('Edit login details').first);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('login-capture')),
        matchesGoldenFile('goldens/login-fields-${mode.name}.png'),
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgetsAtFixedTime(
    'move and drag-delete a login then Undo preserves fields',
    (tester) async {
      final first = login('Instagram');
      final second = login('Steam');
      await open(
        tester,
        Note(title: 'Reorder logins', blocks: [first, second]),
      );
      await tester.tap(find.byTooltip('Edit login details').first);
      await tester.pumpAndSettle();
      await tester.tap(field('Platform / site'));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Move block down');
      expect(saved().blocks.last.id, first.id);
      expect(saved().blocks.last.login!.toJson(), first.login!.toJson());
      await tapPill(tester, 'Finish editing');
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey('block-surface-${second.id}'))),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveBy(const Offset(0, 12));
      await tester.pumpAndSettle();
      await gesture.moveBy(const Offset(88, 0));
      await tester.pump(const Duration(milliseconds: 160));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(saved().blocks, hasLength(1));
      expect(saved().blocks.single.id, first.id);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.first.login!.toJson(), second.login!.toJson());
      expect(saved().blocks.last.login!.toJson(), first.login!.toJson());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'expanded login and search fit narrow screens with large text',
    (tester) async {
      await open(
        tester,
        Note(title: 'Accounts', blocks: [login('Instagram'), login('GitHub')]),
        width: 320,
        scale: 1.5,
      );
      await tester.tap(find.byTooltip('Edit login details').first);
      await tester.pumpAndSettle();
      expect(field('Password'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Collapse login details'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Find login'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(720, 340);
      tester.view.viewInsets = const FakeViewPadding(bottom: 160);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
